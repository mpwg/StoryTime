import Foundation
import Testing
@testable import StoryTimeCore

@Test func resumesLatestPartAfterRestoringLibrary() throws {
    var progress = ListeningProgress()
    progress.record(series: "crimea", episode: "part1", seconds: 42)
    progress.record(series: "crimea", episode: "part2", seconds: 15)
    let restored = try JSONDecoder().decode(ListeningProgress.self, from: JSONEncoder().encode(progress))
    #expect(restored.resume(series: "crimea", episodes: ["part1", "part2"])?.episode == "part2")
    #expect(restored.resume(series: "crimea", episodes: ["part1", "part2"])?.seconds == 15)
    #expect(restored.resume(series: "crimea", episodes: ["part1"]) == nil)
}

@Test func rejectsInvalidPlaybackPositions() {
    var progress = ListeningProgress()
    progress.record(series: "crimea", episode: "part1", seconds: 15)
    progress.record(series: "crimea", episode: "part2", seconds: .nan)
    #expect(progress.resume(series: "crimea", episodes: ["part1", "part2"])?.episode == "part1")
}
