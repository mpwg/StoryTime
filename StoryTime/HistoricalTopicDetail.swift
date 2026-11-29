// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

struct HistoricalTopicDetail: View {
    let topic: HistoricalTimeline.Topic
    let library: Library
    let player: PodcastPlayer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(topic.title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(topic.dateLabel)
                    .font(.title2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("historicalPeriod")
                if let parent = topic.parent {
                    Text(parent)
                        .foregroundStyle(.secondary)
                }
                if let period = topic.period {
                    Link(destination: period.source) {
                        Label(period.sourceName, systemImage: "doc.text")
                    }
                }
                if !topic.tags.isEmpty {
                    Text(topic.tags.formatted(.list(type: .and)))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                ForEach(topic.contributions.filter(\.isPrimary)) { contribution in
                    Divider()
                    TopicContributionView(contribution: contribution, library: library, player: player)
                }

                let related = topic.contributions.filter { !$0.isPrimary }
                if !related.isEmpty {
                    Text("Further Listening")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    ForEach(related) { contribution in
                        TopicContributionView(contribution: contribution, library: library, player: player)
                    }
                }
            }
            .frame(maxWidth: 650, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(28)
        }
        .navigationTitle("Historical Topic")
    }
}

private struct TopicContributionView: View {
    let contribution: HistoricalTimeline.Contribution
    let library: Library
    let player: PodcastPlayer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(contribution.podcastTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
            switch contribution.content {
            case let .series(series):
                Text(series.title)
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                SeriesContents(series: series, podcastID: contribution.podcastID, library: library, player: player)
            case let .episode(episode):
                Button(episode.title, systemImage: "play.circle") {
                    player.play(EpisodeKey(podcastID: contribution.podcastID, episodeID: episode.id))
                }
            }
            Text("Feed Evidence")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 4)
            ForEach(contribution.episodes) { entry in
                VStack(alignment: .leading, spacing: 8) {
                    if contribution.seriesID != nil {
                        Text(entry.episode.title)
                            .font(.subheadline.bold())
                            .accessibilityIdentifier("historicalEvidenceEpisode")
                    }
                    FeedFindingEvidence(finding: entry.finding)
                }
            }
        }
    }
}

private struct FeedFindingEvidence: View {
    let finding: EpisodeAnalysis.Finding

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FeedExcerpt(evidence: finding.evidence, identifier: "historicalTopicEvidence")
            if let period = finding.period {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Period Described")
                        .font(.subheadline.bold())
                    Text(periodLabel(period))
                        .monospacedDigit()
                        .accessibilityIdentifier("historicalCoveragePeriod")
                    FeedExcerpt(evidence: period.evidence, identifier: "historicalPeriodEvidence")
                }
            }
            ForEach(finding.people, id: \.name) { person in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(person.name) · \(person.role)")
                        .font(.subheadline.bold())
                        .accessibilityIdentifier("historicalPerson")
                    FeedExcerpt(evidence: person.evidence, identifier: "historicalPersonEvidence")
                }
            }
        }
    }

    private func periodLabel(_ period: EpisodeAnalysis.Period) -> String {
        let first = yearLabel(period.startYear)
        let last = yearLabel(period.endYear)
        return period.startYear == period.endYear ? first : "\(first)–\(last)"
    }

    private func yearLabel(_ year: Int) -> String {
        year < 0 ? String(localized: "\(String(year.magnitude)) BCE") : String(year)
    }
}

private struct FeedExcerpt: View {
    let evidence: EpisodeAnalysis.Evidence
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch evidence.source {
            case .title: Text("Episode Title")
            case .description: Text("Episode Description")
            }
            Text("“\(evidence.quote)”")
                .textSelection(.enabled)
                .accessibilityIdentifier(identifier)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

struct SeriesContents: View {
    let series: EpisodeSeries
    let podcastID: Podcast.ID
    let library: Library
    let player: PodcastPlayer

    private var keys: [EpisodeKey] {
        series.parts.map { key(for: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("Play Series", systemImage: "play.fill") {
                    player.playSeries(keys, resume: false)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("playSeries")

                Button("Continue Listening", systemImage: "play.circle") {
                    player.playSeries(keys, resume: true)
                }
                .buttonStyle(.bordered)
                .disabled(!keys.contains { library.position(for: $0) > 0 } ||
                          keys.allSatisfy(library.completedEpisodes.contains))
                .accessibilityIdentifier("resumeSeries")
            }
            ForEach(series.parts) { part in
                Button {
                    player.playPart(key(for: part), in: keys)
                } label: {
                    Label {
                        Text(part.episode.title)
                    } icon: {
                        Text(String(part.number))
                            .font(.caption.monospacedDigit())
                            .frame(minWidth: 20)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("seriesPart-\(part.number)")
            }
        }
    }

    private func key(for part: EpisodeSeries.Part) -> EpisodeKey {
        EpisodeKey(podcastID: podcastID, episodeID: part.id)
    }
}
