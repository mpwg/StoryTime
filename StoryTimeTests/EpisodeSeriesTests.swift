// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

struct EpisodeSeriesTests {
    @Test func groupsNumberedEpisodesWithDifferentSubtitles() throws {
        let parts = [
            episode("4", "724. The Charge of the Light Brigade: The Aftermath (Part 4)"),
            episode("3", "723. The Charge of the Light Brigade: The Charge (Part 3)"),
            episode("2", "722. The Charge of the Light Brigade: Into the Valley (Part 2)"),
            episode("1", "721. The Charge of the Light Brigade: Before the Battle (Part 1)"),
        ]

        let series = try #require(EpisodeSeries.detect(in: parts).only)
        #expect(series.title == "The Charge of the Light Brigade")
        #expect(series.id == "1")
        #expect(series.parts.map(\.number) == [1, 2, 3, 4])
        #expect(series.parts.map(\.id) == ["1", "2", "3", "4"])
    }

    @Test func acceptsARunWithoutTheFirstPart() throws {
        let parts = [
            episode("7", "App’s Mac OS Crisis: A New Direction (Part 7)"),
            episode("6", "App's Mac OS Crisis: The Decision (Part 6)"),
        ]

        let series = try #require(EpisodeSeries.detect(in: parts).only)
        #expect(series.title == "App's Mac OS Crisis")
        #expect(series.parts.map(\.number) == [6, 7])
    }

    @Test func usesTheSeriesNameInThePartLabel() throws {
        let parts = [
            episode("4", "The Library in Your Pocket (Part 4, Origin of the iPod)"),
            episode("2", "Finding the Right Hardware (Part 2, Origin of the iPod)"),
        ]

        let series = try #require(EpisodeSeries.detect(in: parts).only)
        #expect(series.title == "Origin of the iPod")
        #expect(series.parts.map(\.number) == [2, 4])
    }

    @Test func ordersPartsAcrossGapsAndEqualPublicationDates() throws {
        let parts = [
            episode("1", "Die Küste (Teil 1)", day: 2),
            episode("4", "Die Küste – Teil 4", day: 2),
            episode("2", "die  Küste: Teil 2", day: 2),
        ]

        let series = try #require(EpisodeSeries.detect(in: parts).only)
        #expect(series.title == "Die Küste")
        #expect(series.parts.map(\.number) == [1, 2, 4])
    }

    @Test func excludesBonusEpisodesEvenWhenTheyUseAPartNumber() throws {
        let parts = [
            episode("3", "Harbour Stories: The Return (Part 3)"),
            episode("bonus", "Harbour Stories: Bonus Interview (Part 2)"),
            episode("2", "Harbour Stories: The Departure (Part 2)"),
            episode("extra", "Harbour Stories: Behind the Scenes"),
            episode("1", "Harbour Stories: The Port (Part 1)"),
        ]

        let series = try #require(EpisodeSeries.detect(in: parts).only)
        #expect(series.parts.map(\.id) == ["1", "2", "3"])
    }

    @Test func splitsRepeatedPartOneByPublicationDate() {
        let parts = [
            episode("old-2", "Harbour Stories (Part 2)", day: 2),
            episode("new-1", "Harbour Stories (Part 1)", day: 3),
            episode("new-2", "Harbour Stories (Part 2)", day: 4),
            episode("old-1", "Harbour Stories (Part 1)", day: 1),
        ]

        let series = EpisodeSeries.detect(in: parts)
        #expect(Set(series.map(\.id)) == ["old-1", "new-1"])
        #expect(series.first { $0.id == "old-1" }?.parts.map(\.id) == ["old-1", "old-2"])
        #expect(series.first { $0.id == "new-1" }?.parts.map(\.id) == ["new-1", "new-2"])
    }

    @Test func usesNewestFirstFeedOrderToSplitRunsOnTheSameDay() {
        let parts = [
            episode("new-2", "Harbour Stories (Part 2)", day: 1),
            episode("new-1", "Harbour Stories (Part 1)", day: 1),
            episode("old-2", "Harbour Stories (Part 2)", day: 1),
            episode("old-1", "Harbour Stories (Part 1)", day: 1),
        ]

        let series = EpisodeSeries.detect(in: parts)
        #expect(series.map(\.id) == ["new-1", "old-1"])
        #expect(series.map { $0.parts.map(\.id) } == [["new-1", "new-2"], ["old-1", "old-2"]])
    }

    @Test func keepsDifferentSpecificStemsWithinASharedTitlePrefix() {
        let parts = [
            episode("roads-2", "The Archive: Roman Roads (Part 2)"),
            episode("ships-2", "The Archive: Sailing Ships (Part 2)"),
            episode("roads-1", "The Archive: Roman Roads (Part 1)"),
            episode("ships-1", "The Archive: Sailing Ships (Part 1)"),
        ]

        let series = EpisodeSeries.detect(in: parts)
        #expect(series.map(\.title) == ["The Archive: Roman Roads", "The Archive: Sailing Ships"])
        #expect(series.map { $0.parts.map(\.id) } == [["roads-1", "roads-2"], ["ships-1", "ships-2"]])
    }

    @Test func leavesCompetingPartNumbersOutsideTheSeries() throws {
        let parts = [
            episode("3", "Harbour Stories (Part 3)"),
            episode("2b", "Harbour Stories (Part 2)"),
            episode("2a", "Harbour Stories (Part 2)"),
            episode("1", "Harbour Stories (Part 1)"),
            episode("1", "Harbour Stories (Part 1)"),
        ]

        let series = try #require(EpisodeSeries.detect(in: parts).only)
        #expect(series.parts.map(\.id) == ["1", "3"])
    }

    @Test func requiresAtLeastTwoDistinctPositiveExplicitPartNumbers() {
        let parts = [
            episode("lonely", "Harbour Stories (Part 1)"),
            episode("zero", "Harbour Stories (Part 0)"),
            episode("title", "Harbour Stories 2"),
            episode("unrelated", "The Other Archive (Teil 2)"),
            episode("duplicate", "The Other Archive (Teil 2)"),
        ]

        #expect(EpisodeSeries.detect(in: parts).isEmpty)
    }

    private func episode(_ id: String, _ title: String, day: TimeInterval? = nil) -> Episode {
        Episode(
            id: id,
            title: title,
            summary: "",
            published: day.map { Date(timeIntervalSince1970: $0 * 86_400) },
            audioURL: URL(string: "https://example.test/audio/\(id).mp3")!,
            transcriptURLs: []
        )
    }
}

private extension Array {
    var only: Element? { count == 1 ? first : nil }
}
