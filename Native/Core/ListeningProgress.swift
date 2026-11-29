import Foundation

public struct ListeningProgress: Codable, Equatable, Sendable {
    private struct Position: Codable, Equatable, Sendable {
        let episode: String
        let seconds: Double
    }

    private var positions: [String: Position] = [:]

    public init() {}

    public mutating func record(series: String, episode: String, seconds: Double) {
        guard seconds.isFinite, seconds >= 0 else { return }
        positions[series] = Position(episode: episode, seconds: seconds)
    }

    public func resume(series: String, episodes: [String]) -> (episode: String, seconds: Double)? {
        guard let position = positions[series], episodes.contains(position.episode) else { return nil }
        return (position.episode, position.seconds)
    }
}
