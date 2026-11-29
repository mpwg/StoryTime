// SPDX-License-Identifier: AGPL-3.0-only

import AVFoundation
import Foundation
import Observation

enum PlaybackPosition {
    static func clamp(_ value: TimeInterval, duration: TimeInterval?) -> TimeInterval? {
        guard value.isFinite else { return nil }
        return min(max(0, value), duration ?? .infinity)
    }
}

@Observable final class PodcastPlayer {
    private let library: Library
    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var itemObserver: NSKeyValueObservation?
    @ObservationIgnored private var controlObserver: NSKeyValueObservation?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private var targetPosition: TimeInterval?
    @ObservationIgnored private var seekRevision = 0
    @ObservationIgnored private var lastSaved: TimeInterval = 0

    private(set) var current: EpisodeKey?
    private(set) var position: TimeInterval = 0
    private(set) var duration: TimeInterval?
    private(set) var wantsPlayback = false
    private(set) var isPlaying = false
    private(set) var message: String?

    var didFinish: Bool { current.map { library.completedEpisodes.contains(library.canonicalEpisodeKey(for: $0)) } ?? false }
    var title: String? { current.flatMap(library.episode(for:))?.title }

    init(library: Library) {
        self.library = library
        current = library.lastEpisode
        if let current { position = library.position(for: current) }

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) {
            [weak self] time in
            MainActor.assumeIsolated { self?.updatePosition(time.seconds) }
        }
        controlObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                isPlaying = player.timeControlStatus == .playing
            }
        }
    }

    isolated deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    func play(_ key: EpisodeKey) {
        library.setPlaybackQueue([])
        begin(key, fromStart: library.completedEpisodes.contains(key))
    }

    func playSeries(_ parts: [EpisodeKey], resume: Bool) {
        let first = resume ? SeriesPlaybackQueue.start(in: parts, resuming: library.latestUnfinishedEpisode(in: parts), completed: library.completedEpisodes) : parts.first
        guard let first else { return }
        library.setPlaybackQueue(parts)
        begin(first, fromStart: !resume)
    }

    func playPart(_ key: EpisodeKey, in parts: [EpisodeKey]) {
        library.setPlaybackQueue(parts)
        begin(key, fromStart: library.completedEpisodes.contains(key))
    }

    func toggle() {
        guard let current else { return }
        if wantsPlayback {
            wantsPlayback = false
            player.pause()
            if targetPosition == nil, let time = player.currentItem?.currentTime().seconds, time.isFinite {
                position = time
            }
            save()
        } else {
            begin(current, fromStart: didFinish)
        }
    }

    private func begin(_ key: EpisodeKey, fromStart: Bool) {
        let key = library.canonicalEpisodeKey(for: key)
        guard let episode = library.episode(for: key) else { return }
        let needsItem = current != key || player.currentItem == nil || player.currentItem?.status == .failed
        if needsItem {
            save()
            install(episode, key: key)
        }
        if fromStart {
            library.setCompleted(key, completed: false)
            position = 0
            targetPosition = 0
            save()
        }
        wantsPlayback = true
        startIfReady()
    }

    func skip(by seconds: TimeInterval) {
        seek(to: position + seconds)
    }

    func seek(to requested: TimeInterval) {
        guard let next = PlaybackPosition.clamp(requested, duration: duration) else { return }
        position = next
        if let current, didFinish, next < (duration ?? .infinity) {
            library.setCompleted(current, completed: false)
        }
        targetPosition = next
        save()
        if let item = player.currentItem, item.status == .readyToPlay {
            startIfReady()
        }
    }

    func save() {
        guard let current else { return }
        library.remember(current, at: position)
        lastSaved = position
    }

    private func install(_ episode: Episode, key: EpisodeKey) {
        player.pause()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        seekRevision += 1
        current = key
        position = library.position(for: key)
        lastSaved = position
        targetPosition = position > 0 ? position : nil
        duration = nil
        message = nil
        isPlaying = false
        let item = AVPlayerItem(url: episode.audioURL)
        player.replaceCurrentItem(with: item)
        itemObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, player.currentItem === item else { return }
                if item.status == .failed {
                    wantsPlayback = false
                    message = "This episode could not be played. Try again when the audio is available."
                } else {
                    updateDuration()
                    startIfReady()
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish(key) }
        }
        save()
    }

    private func startIfReady() {
        guard let item = player.currentItem, item.status == .readyToPlay else { return }
        if let targetPosition {
            guard let target = PlaybackPosition.clamp(targetPosition, duration: duration) else { return }
            seekRevision += 1
            let revision = seekRevision
            player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) {
                [weak self] finished in
                Task { @MainActor [weak self] in
                    guard let self, finished, seekRevision == revision else { return }
                    self.targetPosition = nil
                    position = target
                    save()
                    if wantsPlayback { player.play() }
                }
            }
        } else if wantsPlayback {
            player.play()
        }
    }

    private func updateDuration() {
        if let seconds = player.currentItem?.duration.seconds, seconds.isFinite, seconds > 0 {
            duration = seconds
        }
    }

    private func updatePosition(_ seconds: TimeInterval) {
        guard player.currentItem != nil, targetPosition == nil, seconds.isFinite, seconds >= 0 else { return }
        updateDuration()
        position = seconds
        if abs(position - lastSaved) >= 5 { save() }
    }

    private func finish(_ key: EpisodeKey) {
        guard current == key else { return }
        wantsPlayback = false
        isPlaying = false
        if let duration { position = duration }
        save()
        library.setCompleted(key, completed: true)
        if let next = SeriesPlaybackQueue.next(after: library.canonicalEpisodeKey(for: key), in: library.playbackQueue) {
            begin(next, fromStart: library.completedEpisodes.contains(next))
        }
    }
}
