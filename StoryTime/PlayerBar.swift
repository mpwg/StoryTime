// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

struct PlayerBar: View {
    let player: PodcastPlayer
    @State private var previewPosition: TimeInterval?
    @State private var scrubbing = false

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            if let title = player.title {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) {
                        PlayerTitle(title: title, player: player)
                            .frame(minWidth: 150, idealWidth: 220, maxWidth: 300, alignment: .leading)
                        PlayerButtons(player: player)
                        progress
                            .frame(minWidth: 160, maxWidth: .infinity)
                    }
                    VStack(spacing: 8) {
                        HStack {
                            PlayerTitle(title: title, player: player)
                            Spacer()
                            PlayerButtons(player: player)
                        }
                        progress
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .onChange(of: player.current) {
                    scrubbing = false
                    previewPosition = nil
                }
            } else {
                Label("Nothing Playing", systemImage: "headphones")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(14)
            }
        }
    }

    private var progress: some View {
        HStack(spacing: 10) {
            PlaybackTime(seconds: previewPosition ?? player.position)
                .accessibilityIdentifier("playbackPosition")
            Slider(
                value: Binding(
                    get: { previewPosition ?? player.position },
                    set: { position in
                        if scrubbing { previewPosition = position } else { player.seek(to: position) }
                    }
                ),
                in: 0...max(1, player.duration ?? player.position)
            ) {
                Text("Playback Position")
            } onEditingChanged: { editing in
                scrubbing = editing
                if !editing, let previewPosition {
                    player.seek(to: previewPosition)
                    self.previewPosition = nil
                }
            }
            .labelsHidden()
            .disabled(player.duration == nil)
            .accessibilityIdentifier("playbackSlider")
            PlaybackTime(seconds: player.duration)
                .foregroundStyle(.secondary)
        }
    }
}

private struct PlayerTitle: View {
    let title: String
    let player: PodcastPlayer

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            if let message = player.message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if player.wantsPlayback && !player.isPlaying {
                Text("Loading Audio…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PlayerButtons: View {
    let player: PodcastPlayer

    var body: some View {
        HStack(spacing: 12) {
            Button("Back 15 Seconds", systemImage: "gobackward.15") { player.skip(by: -15) }
                .accessibilityIdentifier("skipBack")
            Button(
                player.wantsPlayback ? "Pause" : "Play",
                systemImage: player.wantsPlayback ? "pause.fill" : "play.fill",
                action: player.toggle
            )
            .font(.title3)
            .accessibilityIdentifier("togglePlayback")
            Button("Forward 30 Seconds", systemImage: "goforward.30") { player.skip(by: 30) }
                .accessibilityIdentifier("skipForward")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
}

private struct PlaybackTime: View {
    let seconds: TimeInterval?

    var body: some View {
        Text(seconds.map { Duration.seconds($0).formatted(.time(pattern: .minuteSecond)) } ?? "–:––")
            .font(.caption.monospacedDigit())
            .fixedSize()
    }
}
