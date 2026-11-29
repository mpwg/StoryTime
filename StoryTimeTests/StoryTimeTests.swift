// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

@MainActor
struct LibraryTests {
    private let address = URL(string: "https://example.com/podcast.xml")!
    private let episode = Episode(id: "intro", title: "Introduction", summary: "",
                                  published: nil, audioURL: URL(string: "https://example.com/e.mp3")!,
                                  transcriptURLs: [])

    @Test func refreshMergesEpisodesAndKeepsPositionAcrossLaunches() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let library = Library(directory: file)
        try library.merge(ParsedFeed(title: "Stories", episodes: [episode]), address: address)
        let podcast = try #require(library.podcasts.first)
        let key = EpisodeKey(podcastID: podcast.id, episodeID: episode.id)
        library.remember(key, at: 38)
        var edited = episode
        edited.title = "Revised introduction"
        var older = episode
        older = Episode(id: "older", title: "Archive", summary: "", published: nil,
                        audioURL: older.audioURL, transcriptURLs: [])
        try library.merge(ParsedFeed(title: "Stories", episodes: [edited, older, edited]), address: address)
        try library.merge(ParsedFeed(title: "Stories", episodes: [edited]), address: address)

        let restored = Library(directory: file)
        #expect(restored.podcasts.map(\.id) == [podcast.id])
        #expect(restored.podcasts.first?.episodes.map(\.title) == [edited.title, older.title])
        #expect(restored.lastEpisode == key)
        #expect(restored.position(for: key) == 38)
    }

    @Test func feedsThatConvergeAtARedirectKeepBothLibrariesAndListeningPositions() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = Library(directory: directory)
        let replacement = URL(string: "https://example.org/new.xml")!
        let archive = Episode(id: "archive", title: "Archive", summary: "", published: nil,
                              audioURL: episode.audioURL, transcriptURLs: [])
        let oldID = try library.merge(ParsedFeed(title: "Old", episodes: [archive]), address: address)
        let newID = try library.merge(ParsedFeed(title: "New", episodes: [episode]), address: replacement)
        let newKey = EpisodeKey(podcastID: newID, episodeID: episode.id)
        library.remember(newKey, at: 43)
        let combinedID = try library.merge(ParsedFeed(title: "Combined", episodes: [episode]),
                                            address: address, redirectAddress: replacement)

        let restored = Library(directory: directory)
        #expect(restored.podcasts.count == 1)
        #expect(restored.podcasts.first?.episodes.map(\.id) == ["intro", "archive"])
        #expect(restored.lastEpisode == EpisodeKey(podcastID: combinedID, episodeID: "intro"))
        #expect(restored.position(for: EpisodeKey(podcastID: combinedID, episodeID: "intro")) == 43)
        #expect(restored.episode(for: EpisodeKey(podcastID: oldID, episodeID: "archive"))?.id == "archive")
    }

    @Test func failedImportsPreserveExistingEpisodesAndPosition() async throws {
        let library = Library(directory: nil)
        try library.merge(ParsedFeed(title: "Stories", episodes: [episode]), address: address)
        let original = library.podcasts
        let key = EpisodeKey(podcastID: try #require(original.first).id, episodeID: episode.id)
        library.remember(key, at: 42)

        let invalid = FeedClient { [address] _ in (Data("<html/>".utf8), address) }
        await #expect(throws: FeedImportError.invalidFeed) {
            try await library.importFeed(address.absoluteString, client: invalid)
        }
        let offline = FeedClient { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: FeedImportError.network) {
            try await library.importFeed(address.absoluteString, client: offline)
        }
        #expect(library.podcasts == original)
        #expect(library.position(for: key) == 42)
    }

    @Test func retrySavesPositionAfterTemporaryStorageError() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let library = Library(directory: file)
        try Data().write(to: file)
        let key = EpisodeKey(podcastID: UUID(), episodeID: "intro")
        library.remember(key, at: 20)
        #expect(library.storageMessage != nil)
        try FileManager.default.removeItem(at: file)
        library.remember(key, at: 20)
        #expect(Library(directory: file).position(for: key) == 20)
    }

    @Test func slowerEarlierRefreshKeepsTheNewerFeedData() async throws {
        let library = Library(directory: nil)
        let (started, start) = AsyncStream.makeStream(of: Bool.self)
        let (releaseEarlier, release) = AsyncStream.makeStream(of: Bool.self)
        let earlier = FeedClient { address in
            start.yield(true)
            start.finish()
            for await _ in releaseEarlier {}
            return (Self.feed(named: "Earlier"), address)
        }
        async let old = library.importFeed(address.absoluteString, client: earlier)
        for await _ in started {}
        defer { release.finish() }
        let newer = FeedClient { address in (Self.feed(named: "Newer"), address) }
        let id = try await library.importFeed(address.absoluteString, client: newer)
        release.finish()
        #expect(try await old == id)
        #expect(library.podcasts.map(\.title) == ["Newer"])
    }

    nonisolated private static func feed(named name: String) -> Data {
        Data("""
        <rss version="2.0"><channel><title>\(name)</title><item><guid>intro</guid>
        <title>Introduction</title><enclosure url="episode.mp3" type="audio/mpeg"/>
        </item></channel></rss>
        """.utf8)
    }

    @Test func seriesResumeRemembersTheLatestUnfinishedPartAfterOtherPlaybackAndRestart() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = Library(directory: directory)
        let podcastID = UUID()
        let parts = ["1", "2", "3"].map { EpisodeKey(podcastID: podcastID, episodeID: $0) }
        library.remember(parts[2], at: 30)
        library.remember(parts[1], at: 12)
        library.remember(EpisodeKey(podcastID: UUID(), episodeID: "other"), at: 50)

        let restored = Library(directory: directory)
        #expect(restored.latestUnfinishedEpisode(in: parts) == parts[1])
        restored.setCompleted(parts[1], completed: true)
        #expect(restored.latestUnfinishedEpisode(in: parts) == parts[2])
    }

    @Test func seekingClampsPositionAndRejectsIndefiniteValues() {
        #expect(PlaybackPosition.clamp(-1, duration: 45) == 0)
        #expect(PlaybackPosition.clamp(80, duration: 45) == 45)
        #expect(PlaybackPosition.clamp(20, duration: nil) == 20)
        #expect(PlaybackPosition.clamp(.nan, duration: nil) == nil)
    }
}
