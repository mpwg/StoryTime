// SPDX-License-Identifier: AGPL-3.0-only

enum SeriesPlaybackQueue {
    static func start(in parts: [EpisodeKey], resuming: EpisodeKey?, completed: Set<EpisodeKey>) -> EpisodeKey? {
        if let resuming, parts.contains(resuming), !completed.contains(resuming) { return resuming }
        return parts.first { !completed.contains($0) }
    }

    static func next(after current: EpisodeKey, in parts: [EpisodeKey]) -> EpisodeKey? {
        guard let index = parts.firstIndex(of: current) else { return nil }
        return parts.dropFirst(index + 1).first
    }
}
