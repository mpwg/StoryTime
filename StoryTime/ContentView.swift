// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

private enum Destination: Hashable {
    case podcast(Podcast.ID), history
}

private enum BrowserSelection: Hashable {
    case episode(Episode.ID), series(EpisodeSeries.ID), topic(HistoricalTimeline.Topic.ID)
}

struct ContentView: View {
    let library: Library
    let player: PodcastPlayer
    let analysis: HistoricalAnalysisQueue

    @State private var destination: Destination?
    @State private var selection: BrowserSelection?
    @State private var grouping: [Podcast.ID: [EpisodeSeries]] = [:]
    @State private var history = HistoricalTimeline(podcasts: [])
    @State private var query = ""
    @State private var importing = false
    @State private var refreshing = false
    @State private var refreshError: String?
    @Environment(\.scenePhase) private var scenePhase

    private var podcast: Podcast? {
        guard case let .podcast(id) = destination else { return nil }
        return library.podcast(for: id)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $destination) {
                Section("Subscriptions") {
                    ForEach(library.podcasts) { podcast in
                        Label(podcast.title, systemImage: "waveform")
                            .tag(Destination.podcast(podcast.id))
                            .accessibilityIdentifier("podcastRow")
                    }
                }
                Label("Historical Timeline", systemImage: "clock")
                    .tag(Destination.history)
                    .accessibilityIdentifier("historyDestination")
            }
            .navigationTitle("Podcasts")
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            .toolbar {
                ToolbarItem {
                    Button("Add Feed", systemImage: "plus") { importing = true }
                        .accessibilityIdentifier("addFeed")
                }
            }
        } content: {
            if destination == .history {
                HistoricalTopicList(
                    dated: history.search(query).filter { $0.period != nil },
                    undated: history.search(query).filter { $0.period == nil },
                    query: $query,
                    selection: $selection
                )
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HistoricalAnalysisStatus(analysis: analysis)
                }
            } else if let podcast {
                PodcastContents(podcast: podcast, series: grouping[podcast.id] ?? [], selection: $selection)
                    .toolbar {
                        ToolbarItem {
                            Button("Refresh Feed", systemImage: "arrow.clockwise") {
                                Task { await refresh(podcast) }
                            }
                            .disabled(refreshing)
                            .accessibilityIdentifier("refreshFeed")
                        }
                    }
            } else {
                ContentUnavailableView {
                    Label("Podcasts", systemImage: "waveform")
                } description: {
                    Text(library.podcasts.isEmpty ? "Add a podcast’s RSS or Atom feed to start listening." : "Select a podcast from the sidebar.")
                } actions: {
                    Button("Add Feed") { importing = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        } detail: {
            BrowserDetail(
                podcast: podcast, series: podcast.flatMap { grouping[$0.id] } ?? [],
                topics: history.search(""), selection: selection, library: library, player: player,
                openTopic: { id in
                    query = ""
                    destination = .history
                    selection = .topic(id)
                }
            )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PlayerBar(player: player)
                .background(.regularMaterial)
        }
        .sheet(isPresented: $importing) {
            ImportSheet(library: library) { id in
                destination = .podcast(id)
                importing = false
            }
        }
        .alert("Could Not Refresh", isPresented: Binding(
            get: { refreshError != nil },
            set: { if !$0 { refreshError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(refreshError ?? "")
        }
        .overlay(alignment: .top) {
            if let message = library.storageMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .padding(10)
                    .background(.regularMaterial, in: .rect(cornerRadius: 8))
                    .padding()
            }
        }
        .onChange(of: library.podcasts, initial: true) {
            grouping = Dictionary(uniqueKeysWithValues: library.podcasts.map {
                ($0.id, EpisodeSeries.detect(in: $0.episodes))
            })
            analysis.update(podcasts: library.podcasts, seriesByPodcast: grouping)
            rebuildHistory()
        }
        .onChange(of: analysis.analyses) {
            rebuildHistory()
        }
        .onAppear {
            if destination == nil {
                destination = (library.lastEpisode?.podcastID ?? library.podcasts.first?.id).map(Destination.podcast)
            }
        }
        .onChange(of: destination) {
            switch (destination, selection) {
            case (.history, .topic): break
            default: selection = nil
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { analysis.setActive(true) }
            if scenePhase == .background { analysis.setActive(false) }
            if scenePhase != .active { player.save() }
        }
    }

    private func rebuildHistory() {
        history = HistoricalTimeline(podcasts: library.podcasts, seriesByPodcast: grouping, analyses: analysis.analyses)
    }

    private func refresh(_ podcast: Podcast) async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            try await library.importFeed(podcast.address.absoluteString)
        } catch is CancellationError {
        } catch {
            refreshError = (error as? FeedImportError)?.errorDescription ?? "Changes to the library could not be saved."
        }
    }
}

private struct PodcastContents: View {
    let podcast: Podcast
    let series: [EpisodeSeries]
    @Binding var selection: BrowserSelection?

    var body: some View {
        let grouped = Set(series.flatMap { $0.parts.map(\.id) })
        List(selection: $selection) {
            if !series.isEmpty {
                Section("Series") {
                    ForEach(series) { collection in
                        DisclosureGroup {
                            ForEach(collection.parts) { part in
                                EpisodeRow(episode: part.episode)
                                    .tag(BrowserSelection.episode(part.id))
                            }
                        } label: {
                            Button {
                                selection = .series(collection.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(collection.title).font(.headline)
                                    Text("\(collection.parts.count) parts")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("seriesRow")
                        }
                    }
                }
            }
            Section("Episodes") {
                ForEach(podcast.episodes.filter { !grouped.contains($0.id) }) { episode in
                    EpisodeRow(episode: episode)
                        .tag(BrowserSelection.episode(episode.id))
                }
            }
        }
        .navigationTitle(podcast.title)
        .navigationSplitViewColumnWidth(min: 270, ideal: 330)
    }
}

private struct EpisodeRow: View {
    let episode: Episode

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(episode.title).font(.headline)
            if let date = episode.published {
                Text(date, format: .dateTime.day().month().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
        .accessibilityIdentifier("episodeRow")
    }
}

private struct HistoricalTopicList: View {
    let dated: [HistoricalTimeline.Topic]
    let undated: [HistoricalTimeline.Topic]
    @Binding var query: String
    @Binding var selection: BrowserSelection?

    var body: some View {
        List(selection: $selection) {
            ForEach(dated) { topic in
                HistoricalTopicRow(topic: topic).tag(BrowserSelection.topic(topic.id))
            }
            if !undated.isEmpty {
                Section("Undated") {
                    ForEach(undated) { topic in
                        HistoricalTopicRow(topic: topic).tag(BrowserSelection.topic(topic.id))
                    }
                }
            }
        }
        .overlay {
            if dated.isEmpty && undated.isEmpty {
                if query.isEmpty {
                    ContentUnavailableView("No Historical Topics", systemImage: "clock",
                                           description: Text("Topics appear as StoryTime analyzes episode feeds."))
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .navigationTitle("Historical Timeline")
        .searchable(text: $query, prompt: "Search Historical Topics")
        .navigationSplitViewColumnWidth(min: 270, ideal: 330)
    }
}

private struct HistoricalAnalysisStatus: View {
    let analysis: HistoricalAnalysisQueue

    var body: some View {
        if analysis.pendingCount > 0 || analysis.failedCount > 0 || analysis.storageMessage != nil {
            VStack(alignment: .leading, spacing: 6) {
                Divider()
                if let message = analysis.storageMessage {
                    Label(message, systemImage: "exclamationmark.triangle")
                }
                if let message = analysis.unavailableMessage {
                    Label(message, systemImage: "info.circle")
                } else if analysis.isPaused {
                    Text("Historical analysis paused")
                } else if analysis.isWorking {
                    ProgressView(value: Double(analysis.completedCount), total: Double(analysis.totalCount)) {
                        Text("Analyzing episode feeds")
                    } currentValueLabel: {
                        Text("\(analysis.completedCount) of \(analysis.totalCount) analyzed")
                    }
                }
                if analysis.failedCount > 0 {
                    Text("\(analysis.failedCount) episodes could not be analyzed.")
                }
                HStack {
                    if analysis.isPaused {
                        Button("Resume Analysis", action: analysis.resume)
                    } else if analysis.isWorking {
                        Button("Pause Analysis", action: analysis.pause)
                    }
                    if analysis.canRetrySave ||
                        (!analysis.isPaused && (analysis.failedCount > 0 || analysis.unavailableMessage != nil)) {
                        Button("Retry Analysis", action: analysis.retry)
                    }
                }
            }
            .font(.callout)
            .padding([.horizontal, .bottom], 12)
            .background(.regularMaterial)
        }
    }
}

private struct HistoricalTopicRow: View {
    let topic: HistoricalTimeline.Topic

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(topic.title).font(.headline)
            if let period = topic.period {
                Text(period.label)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("topic-\(topic.id)")
    }
}

private struct BrowserDetail: View {
    let podcast: Podcast?
    let series: [EpisodeSeries]
    let topics: [HistoricalTimeline.Topic]
    let selection: BrowserSelection?
    let library: Library
    let player: PodcastPlayer
    let openTopic: (HistoricalTimeline.Topic.ID) -> Void

    var body: some View {
        switch selection {
        case let .topic(id):
            if let topic = topics.first(where: { $0.id == id }) {
                HistoricalTopicDetail(topic: topic, library: library, player: player)
            }
        case let .series(id):
            if let podcast, let group = series.first(where: { $0.id == id }) {
                let connected = topics.filter { topic in
                    topic.contributions.contains { $0.seriesID == group.id && $0.podcastID == podcast.id }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(group.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        ForEach(connected) { topic in
                            Button("\(topic.title) · \(topic.dateLabel)", systemImage: "clock") {
                                openTopic(topic.id)
                            }
                            .accessibilityIdentifier("openTopic-\(topic.id)")
                        }
                        SeriesContents(series: group, podcastID: podcast.id, library: library, player: player)
                    }
                    .frame(maxWidth: 650, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(28)
                }
                .navigationTitle("Series")
            }
        case let .episode(id):
            if let podcast {
                let key = EpisodeKey(podcastID: podcast.id, episodeID: id)
                let parts = series.first { $0.parts.contains { $0.id == id } }?.parts.map {
                    EpisodeKey(podcastID: podcast.id, episodeID: $0.id)
                }
                let connected = topics.filter { topic in
                    topic.contributions.contains {
                        $0.podcastID == key.podcastID && $0.episodes.contains { $0.id == key.episodeID }
                    }
                }
                EpisodeDetail(key: key, parts: parts, topics: connected, library: library, player: player,
                              openTopic: openTopic)
            }
        case nil:
            ContentUnavailableView("Select an Item", systemImage: "headphones")
        }
    }
}

private struct EpisodeDetail: View {
    let key: EpisodeKey
    let parts: [EpisodeKey]?
    let topics: [HistoricalTimeline.Topic]
    let library: Library
    let player: PodcastPlayer
    let openTopic: (HistoricalTimeline.Topic.ID) -> Void

    var body: some View {
        if let episode = library.episode(for: key) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let date = episode.published {
                        Text(date, format: .dateTime.day().month(.wide).year())
                            .foregroundStyle(.secondary)
                    }
                    Text(episode.title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    let shouldResume = library.position(for: key) > 0 && !library.completedEpisodes.contains(key)
                    Button(shouldResume ? "Resume Episode" : "Play Episode", systemImage: "play.fill") {
                        if let parts { player.playPart(key, in: parts) } else { player.play(key) }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("playEpisode")
                    ForEach(topics) { topic in
                        Button("\(topic.title) · \(topic.dateLabel)", systemImage: "clock") { openTopic(topic.id) }
                            .accessibilityIdentifier("openTopic-\(topic.id)")
                    }
                    if !episode.summary.isEmpty {
                        Text(episode.summary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: 650, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(28)
            }
            .navigationTitle("Episode")
        } else {
            ContentUnavailableView("Select an Episode", systemImage: "headphones")
        }
    }
}

private struct ImportSheet: View {
    let library: Library
    let onImport: (Podcast.ID) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var addressFocused: Bool
    @State private var address = ""
    @State private var message: String?
    @State private var submitting = false
    @State private var operation: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Feed Address", text: $address, prompt: Text("https://"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($addressFocused)
                        .onSubmit(submit)
                        .accessibilityIdentifier("feedAddress")
                } footer: {
                    if let message {
                        Label(message, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add Podcast Feed")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if submitting {
                        ProgressView()
                            .accessibilityLabel("Importing")
                    } else {
                        Button("Import", action: submit)
                            .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("importFeed")
                    }
                }
            }
            .onAppear { addressFocused = true }
            .onDisappear { operation?.cancel() }
        }
    }

    private func submit() {
        guard !submitting, !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        message = nil
        submitting = true
        operation = Task {
            defer { submitting = false }
            do {
                let id = try await library.importFeed(address)
                onImport(id)
            } catch is CancellationError {
            } catch {
                message = (error as? FeedImportError)?.errorDescription ?? "Changes to the library could not be saved."
            }
        }
    }
}
