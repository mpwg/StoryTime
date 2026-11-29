// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

@MainActor
struct HistoricalAnalysisQueueTests {
    @Test func refreshAndReopenReuseCompletedAnalysisUntilFeedContentChanges() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let client = EpisodeAnalysisClient(availability: { nil }, analyze: { input, _ in
            await recorder.record(input.description)
            return EpisodeAnalysis(topics: [])
        })
        let podcast = fixture()
        var queue = HistoricalAnalysisQueue(directory: directory, client: client)
        queue.update(podcasts: [podcast])
        queue.update(podcasts: [podcast])
        try await wait { queue.completedCount == 1 }
        queue.update(podcasts: [podcast])
        #expect(await recorder.values == ["An expedition crossed the Atlantic in 1492."])

        queue = HistoricalAnalysisQueue(directory: directory, client: client)
        queue.update(podcasts: [podcast])
        #expect(queue.completedCount == 1)

        var updated = podcast
        updated.episodes[0].summary = "A different account of the 1492 expedition."
        queue.update(podcasts: [updated])
        try await wait { queue.completedCount == 1 }
        #expect(await recorder.values == [
            "An expedition crossed the Atlantic in 1492.", "A different account of the 1492 expedition."
        ])
    }

    @Test func retrySavesCompletedResultsAfterTemporaryWriteFailure() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let client = EpisodeAnalysisClient(availability: { nil }, analyze: { input, _ in
            await recorder.record(input.title)
            return EpisodeAnalysis(topics: [])
        })
        let podcast = fixture()
        let queue = HistoricalAnalysisQueue(directory: directory, client: client)
        try Data().write(to: directory)
        queue.update(podcasts: [podcast])
        try await wait { queue.completedCount == 1 }
        #expect(queue.storageMessage != nil)

        try FileManager.default.removeItem(at: directory)
        queue.retry()
        #expect(queue.storageMessage == nil)
        let reopened = HistoricalAnalysisQueue(directory: directory, client: client)
        reopened.update(podcasts: [podcast])
        #expect(reopened.completedCount == 1)
        #expect(await recorder.values == ["An Atlantic Journey"])
    }

    @Test func seriesProvidesNearbyFeedContextWhileKeepingEpisodeEvidenceSeparate() {
        var podcast = fixture()
        podcast.episodes[0].title = "Atlantic Voyages: Departures (Part 1)"
        let sibling = Episode(id: "return", title: "Atlantic Voyages: Homeward (Part 2)",
                              summary: "A second voyage left in 1493.", published: nil,
                              audioURL: URL(string: "https://example.test/return.mp3")!, transcriptURLs: [])
        podcast.episodes.append(sibling)
        let series = EpisodeSeries.detect(in: podcast.episodes).first
        let input = EpisodeAnalysisInput(episode: podcast.episodes[0], podcast: podcast, series: series)
        #expect(input.description == "An expedition crossed the Atlantic in 1492.")
        #expect(input.relatedEpisodes == ["Atlantic Voyages: Homeward (Part 2)\nA second voyage left in 1493."])
    }

    @Test func importedShowContextIsRestoredAndUpdatedForAnalysis() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = fixture()
        var feed = ParsedFeed(title: source.title, episodes: source.episodes,
                              description: "Hosted by Avery Park.", author: "The Archive Studio", hosts: ["Avery Park"])
        let library = Library(directory: directory)
        try library.merge(feed, address: source.address)
        let reopened = Library(directory: directory)
        let recorder = Recorder()
        let queue = HistoricalAnalysisQueue(directory: directory, client: EpisodeAnalysisClient(
            availability: { nil },
            analyze: { input, _ in
                #expect(input.podcastAuthor == "The Archive Studio")
                #expect(input.podcastDescription == "Hosted by Avery Park.")
                await recorder.record(input.hosts.joined(separator: ", "))
                return EpisodeAnalysis(topics: [])
            }
        ))

        queue.update(podcasts: reopened.podcasts)
        try await wait { queue.completedCount == 1 }
        feed.episodes[0].hosts = ["Robin Ellis"]
        try reopened.merge(feed, address: source.address)
        queue.update(podcasts: reopened.podcasts)
        try await wait { queue.completedCount == 1 }
        #expect(await recorder.values == ["Avery Park", "Robin Ellis"])
    }

    @Test func pauseSurvivesReopenAndResumeRunsPendingWork() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recorder = Recorder()
        let client = EpisodeAnalysisClient(availability: { nil }, analyze: { input, _ in
            await recorder.record(input.title)
            return EpisodeAnalysis(topics: [])
        })
        let podcast = fixture()
        let first = HistoricalAnalysisQueue(directory: directory, client: client)
        first.pause()
        first.update(podcasts: [podcast])
        #expect(first.pendingCount == 1)

        let reopened = HistoricalAnalysisQueue(directory: directory, client: client)
        reopened.update(podcasts: [podcast])
        #expect(reopened.isPaused)
        #expect(await recorder.values.isEmpty)
        reopened.resume()
        try await wait { reopened.completedCount == 1 }
        #expect(await recorder.values == ["An Atlantic Journey"])
    }

    @Test func failedEpisodesCanBeRetriedIndependentlyOfFeedImport() async throws {
        let recorder = Recorder()
        let client = EpisodeAnalysisClient(availability: { nil }, analyze: { input, _ in
            if await recorder.record(input.title) == 1 { throw CocoaError(.fileReadUnknown) }
            return EpisodeAnalysis(topics: [])
        })
        let queue = HistoricalAnalysisQueue(directory: nil, client: client)
        queue.update(podcasts: [fixture()])
        try await wait { queue.failedCount == 1 }
        #expect(queue.completedCount == 0)
        queue.retry()
        try await wait { queue.completedCount == 1 }
        #expect(queue.failedCount == 0)
    }

    private func fixture() -> Podcast {
        Podcast(id: UUID(), address: URL(string: "https://example.test/feed")!, title: "History",
                episodes: [Episode(id: "expedition", title: "An Atlantic Journey",
                                   summary: "An expedition crossed the Atlantic in 1492.", published: nil,
                                   audioURL: URL(string: "https://example.test/episode.mp3")!, transcriptURLs: [])])
    }

    private func wait(until predicate: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while !predicate(), clock.now < deadline {
            try await clock.sleep(for: .milliseconds(10))
        }
        try #require(predicate())
    }

    private actor Recorder {
        private(set) var values: [String] = []

        @discardableResult
        func record(_ value: String) -> Int {
            values.append(value)
            return values.count
        }
    }
}
