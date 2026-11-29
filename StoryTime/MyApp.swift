// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI

@main struct StoryTimeApp: App {
    @State private var library: Library
    @State private var player: PodcastPlayer
    @State private var analysis: HistoricalAnalysisQueue

    init() {
        let library = Self.makeLibrary()
        _library = State(initialValue: library)
        _player = State(initialValue: PodcastPlayer(library: library))
        #if DEBUG
        let client = HistoricalAnalysisUITestFixture.client ?? .live
        #else
        let client = EpisodeAnalysisClient.live
        #endif
        _analysis = State(initialValue: HistoricalAnalysisQueue(directory: library.analysisDirectory, client: client))
    }

    private static func makeLibrary() -> Library {
        #if DEBUG
        if let profile = ProcessInfo.processInfo.environment["STORYTIME_UI_TEST_PROFILE"],
           let id = UUID(uuidString: profile) {
            let directory = URL.temporaryDirectory.appending(path: "StoryTimeUITests", directoryHint: .isDirectory)
            return Library(directory: directory.appending(path: id.uuidString, directoryHint: .isDirectory))
        }
        #endif
        return Library()
    }

    var body: some Scene {
        WindowGroup("StoryTime") {
            ContentView(library: library, player: player, analysis: analysis)
        }
        .defaultSize(width: 1080, height: 700)
    }
}
