// SPDX-License-Identifier: AGPL-3.0-only

import AVFoundation
import Foundation
import Testing
@testable import StoryTime

@MainActor
struct PodcastPlayerTests {
    @Test func endOfEpisodeStartsTheNextPartAndRecordsCompletion() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let library = Library(directory: directory)
        let episodes = try ["1", "3"].map { id in
            let file = directory.appending(path: "\(id).wav")
            try writeSilence(to: file, frames: id == "1" ? 4_000 : 16_000)
            return Episode(id: id, title: "Part \(id)", summary: "", published: nil,
                           audioURL: file, transcriptURLs: [])
        }
        let id = try library.merge(ParsedFeed(title: "Series", episodes: episodes),
                                   address: URL(string: "https://example.com/series.xml")!)
        let parts = episodes.map { EpisodeKey(podcastID: id, episodeID: $0.id) }
        let player = PodcastPlayer(library: library)
        player.playSeries(parts, resume: false)

        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(10))
        while player.current != parts[1] && clock.now < deadline {
            try await clock.sleep(for: .milliseconds(50))
        }
        #expect(player.current == parts[1])
        #expect(library.completedEpisodes.contains(parts[0]))
        let restored = Library(directory: directory)
        #expect(restored.lastEpisode == parts[1])
        #expect(restored.playbackQueue == parts)
    }

    private func writeSilence(to url: URL, frames: AVAudioFrameCount) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        let samples = try #require(buffer.floatChannelData?[0])
        samples.initialize(repeating: 0, count: Int(frames))
        buffer.frameLength = frames
        let audio = try AVAudioFile(forWriting: url, settings: format.settings)
        try audio.write(from: buffer)
    }
}
