// SPDX-License-Identifier: AGPL-3.0-only

import CryptoKit
import Foundation
import Observation

extension EpisodeAnalysisInput {
    @MainActor init(episode: Episode, podcast: Podcast, series: EpisodeSeries? = nil) {
        let relatedEpisodes = series?.parts.filter { $0.id != episode.id }.prefix(2).map { part in
            "\(part.episode.title.prefix(180))\n\(part.episode.summary.prefix(350))"
        } ?? []
        self.init(title: episode.title, description: episode.summary, podcastTitle: podcast.title,
                  published: episode.published, podcastDescription: podcast.description,
                  podcastAuthor: podcast.author, hosts: episode.hosts ?? podcast.hosts ?? [],
                  episodeAuthor: episode.author, relatedEpisodes: relatedEpisodes)
    }
}

@Observable final class HistoricalAnalysisQueue {
    private(set) var analyses: [EpisodeKey: EpisodeAnalysis] = [:]
    private(set) var totalCount = 0
    private(set) var failedCount = 0
    private(set) var isPaused = false
    private(set) var isWorking = false
    private(set) var unavailableMessage: String?
    private(set) var storageMessage: String?

    var completedCount: Int { analyses.count }
    var pendingCount: Int { totalCount - completedCount - failedCount }
    var canRetrySave: Bool { storageMessage != nil && canWrite }

    private struct CacheKey: Codable, Hashable {
        let podcastID: Podcast.ID
        let episodeDigest: String
    }

    private struct Entry: Codable {
        let revision: String
        let analysis: EpisodeAnalysis
    }

    private struct Cache: Codable {
        var paused = false
        var entries: [CacheKey: Entry] = [:]
    }

    private struct Job {
        let key: EpisodeKey
        let cacheKey: CacheKey
        let revision: String
        let input: EpisodeAnalysisInput
    }

    @ObservationIgnored private var cache = Cache()
    @ObservationIgnored private var canWrite = true
    @ObservationIgnored private var jobs: [Job] = []
    @ObservationIgnored private var revisions: [EpisodeKey: String] = [:]
    @ObservationIgnored private var failures: [EpisodeKey: String] = [:]
    @ObservationIgnored private var isActive = true
    @ObservationIgnored private var worker: Task<Void, Never>?

    private let file: URL?
    private let client: EpisodeAnalysisClient

    init(directory: URL?, client: EpisodeAnalysisClient = .live) {
        file = directory?.appending(path: "HistoricalAnalysis.json")
        self.client = client
        guard let file else { return }
        do {
            cache = try JSONDecoder().decode(Cache.self, from: Data(contentsOf: file))
            isPaused = cache.paused
        } catch CocoaError.fileReadNoSuchFile {
        } catch {
            canWrite = false
            storageMessage = "Saved historical analysis could not be opened."
        }
    }

    func update(podcasts: [Podcast], seriesByPodcast: [Podcast.ID: [EpisodeSeries]]? = nil) {
        var jobs: [Job] = []
        var cachedAnalyses: [EpisodeKey: EpisodeAnalysis] = [:]
        var migrated = false
        for podcast in podcasts {
            let series = seriesByPodcast?[podcast.id] ?? EpisodeSeries.detect(in: podcast.episodes)
            let seriesByEpisode = Dictionary(
                series.flatMap { group in group.parts.map { ($0.id, group) } },
                uniquingKeysWith: { first, _ in first }
            )
            for episode in podcast.episodes {
                let input = EpisodeAnalysisInput(episode: episode, podcast: podcast, series: seriesByEpisode[episode.id])
                let key = EpisodeKey(podcastID: podcast.id, episodeID: episode.id)
                let cacheKey = CacheKey(podcastID: podcast.id, episodeDigest: Self.digest(episode.id))
                let revision = Self.revision(of: input)
                let job = Job(key: key, cacheKey: cacheKey, revision: revision, input: input)
                jobs.append(job)

                if let entry = cache.entries[cacheKey], entry.revision == revision {
                    cachedAnalyses[key] = entry.analysis
                } else {
                    let previousKeys = (podcast.mergedPodcastIDs ?? []).sorted { $0.uuidString < $1.uuidString }.map {
                        CacheKey(podcastID: $0, episodeDigest: cacheKey.episodeDigest)
                    }
                    if let previous = previousKeys.first(where: { cache.entries[$0]?.revision == revision }),
                       let entry = cache.entries.removeValue(forKey: previous) {
                        cache.entries[cacheKey] = entry
                        cachedAnalyses[key] = entry.analysis
                        migrated = true
                    }
                }
            }
        }
        self.jobs = jobs.sorted {
            let left = $0.input.published ?? .distantPast
            let right = $1.input.published ?? .distantPast
            if left != right { return left > right }
            return ($0.cacheKey.podcastID.uuidString, $0.cacheKey.episodeDigest) <
                ($1.cacheKey.podcastID.uuidString, $1.cacheKey.episodeDigest)
        }
        revisions = Dictionary(uniqueKeysWithValues: jobs.map { ($0.key, $0.revision) })
        failures = failures.filter { revisions[$0.key] == $0.value && cachedAnalyses[$0.key] == nil }
        if analyses != cachedAnalyses { analyses = cachedAnalyses }
        totalCount = jobs.count
        failedCount = failures.count
        if migrated { persist() }
        startIfNeeded()
    }

    func setActive(_ active: Bool) {
        isActive = active
        if active { startIfNeeded() } else { worker?.cancel() }
    }

    func pause() {
        guard !isPaused else { return }
        isPaused = true
        cache.paused = true
        persist()
        worker?.cancel()
    }

    func resume() {
        isPaused = false
        if cache.paused {
            cache.paused = false
            persist()
        }
        startIfNeeded()
    }

    func retry() {
        if canRetrySave { persist() }
        failures.removeAll()
        failedCount = 0
        startIfNeeded()
    }

    private func startIfNeeded() {
        guard worker == nil, !isPaused, isActive else { return }
        guard pendingCount > 0 else {
            unavailableMessage = nil
            return
        }
        unavailableMessage = client.availability()
        guard unavailableMessage == nil else { return }
        isWorking = true
        worker = Task { [weak self] in await self?.processPendingJobs() }
    }

    private func processPendingJobs() async {
        defer {
            worker = nil
            isWorking = false
            if Task.isCancelled { startIfNeeded() }
        }
        while !Task.isCancelled, let job = jobs.first(where: {
            analyses[$0.key] == nil && failures[$0.key] == nil
        }) {
            if let message = client.availability() {
                unavailableMessage = message
                return
            }
            do {
                let result = try await client.analyze(job.input, knownTopics())
                try Task.checkCancellation()
                guard revisions[job.key] == job.revision else { continue }
                cache.entries[job.cacheKey] = Entry(revision: job.revision, analysis: result)
                persist()
                analyses[job.key] = result
            } catch {
                guard !Task.isCancelled, revisions[job.key] == job.revision else { continue }
                failures[job.key] = job.revision
                failedCount = failures.count
            }
        }
    }

    private func knownTopics() -> [AnalysisTopic] {
        var topics = HistoricalTimeline.catalogTopics
        var seen = Set(topics.map(\.id))
        for topic in analyses.values.flatMap(\.topics).map(\.topic).sorted(by: { $0.id < $1.id }) {
            if seen.insert(topic.id).inserted { topics.append(topic) }
        }
        return topics
    }

    private func persist() {
        guard let file, canWrite else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(cache).write(to: file, options: .atomic)
            storageMessage = nil
        } catch {
            storageMessage = "Historical analysis could not be saved."
        }
    }

    private static func revision(of input: EpisodeAnalysisInput) -> String {
        let fields = [input.title, input.description, input.podcastTitle,
                      input.published.map { String($0.timeIntervalSinceReferenceDate) } ?? "",
                      input.podcastDescription ?? "", input.podcastAuthor ?? "", input.episodeAuthor ?? "",
                      String(input.hosts.count)] + input.hosts + input.relatedEpisodes
        return digest(fields.map { "\($0.utf8.count):\($0)" }.joined())
    }

    private static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
