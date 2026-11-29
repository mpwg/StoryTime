// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

@MainActor
struct SeriesPlaybackTests {
    @Test func orderedQueueResumesTheLastUnfinishedPartThenContinues() {
        let podcast = UUID()
        let parts = (1...4).map { EpisodeKey(podcastID: podcast, episodeID: "part-\($0)") }
        let finished = Set(parts.prefix(1))
        #expect(SeriesPlaybackQueue.start(in: parts, resuming: nil, completed: finished) == parts[1])
        #expect(SeriesPlaybackQueue.start(in: parts, resuming: parts[2], completed: finished) == parts[2])
        #expect(SeriesPlaybackQueue.next(after: parts[1], in: parts) == parts[2])
        #expect(SeriesPlaybackQueue.next(after: parts[3], in: parts) == nil)
    }
}
