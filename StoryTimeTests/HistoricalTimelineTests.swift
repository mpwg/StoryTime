// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

@MainActor
struct HistoricalTimelineTests {
    @Test func crimeanWarAliasesFindTheSameDatedTopic() throws {
        let timeline = HistoricalTimeline(podcasts: [podcast([
            episode("1", "The Charge of the Light Brigade: Opening (Part 1)"),
            episode("2", "The Charge of the Light Brigade: Battle (Part 2)"),
        ])])
        let topic = try #require(timeline.search("Crimean War").first)
        #expect(topic.id == "crimean-war")
        #expect(topic.period?.years == 1853...1856)
        #expect(topic.period?.source.host() == "www.nationalarchives.gov.uk")
        #expect(topic.contributions.count == 1)
        for alias in ["Krimkrieg", "Crimean War", "Crimea"] {
            #expect(timeline.search(alias).map(\.id) == [topic.id])
        }
        #expect(timeline.search("military history").map(\.id) == [topic.id])
    }

    @Test func distinct1956TopicsAndUndatedLegendKeepTheirIdentity() {
        let timeline = HistoricalTimeline(podcasts: [podcast([
            episode("a", "King Arthur: The Legend (Part 1)"),
            episode("b", "King Arthur: Merlin (Part 2)"),
            episode("c", "The Suez Crisis: Part One (Part 1)"),
            episode("d", "The Suez Crisis: Part Two (Part 2)"),
            episode("e", "Revolution in the Soviet Empire: The Hungarian Uprising (Part 1)"),
            episode("f", "Revolution in the Soviet Empire: Revenge (Part 2)"),
        ])])
        #expect(Set(timeline.search("").filter { $0.period?.years == 1956...1956 }.map(\.id))
            == Set(["suez-crisis", "hungarian-uprising"]))
        #expect(timeline.search("Arthur").first?.id == "arthurian-legend")
        #expect(timeline.search("Arthur").first?.period == nil)
        #expect(timeline.search("").last?.id == "arthurian-legend")
    }

    @Test func aBonusEpisodeIsOptionalAndStaysAnIndividualContribution() throws {
        let parts = [
            episode("1", "The Charge of the Light Brigade: Opening (Part 1)"),
            episode("4", "The Charge of the Light Brigade: Battle (Part 4)"),
        ]
        let withoutBonus = HistoricalTimeline(podcasts: [podcast(parts)])
        #expect(withoutBonus.search("Crimea").first?.contributions.count == 1)

        let bonus = episode("bonus", "The Squire", summary: "A bonus episode about the Crimean War.")
        let withBonus = HistoricalTimeline(podcasts: [podcast(parts + [bonus])])
        let topic = try #require(withBonus.search("Crimea").first)
        #expect(topic.contributions.count == 2)
        #expect(topic.contributions.last?.episodeID == "bonus")
        #expect(topic.contributions.last?.evidence == .description)
    }

    @Test func parentThemeAndRelatedEpisodeAppearInSearch() {
        let timeline = HistoricalTimeline(podcasts: [podcast([
            episode("a", "The Terror: Opening (Part 1)"),
            episode("b", "The Terror: Fall (Part 6)"),
            episode("c", "The Rise and Fall of Hungarian Football: Opening (Part 1)"),
            episode("d", "The Rise and Fall of Hungarian Football: Aftermath (Part 2)"),
        ])])
        #expect(timeline.search("French Revolution").first?.period?.years == 1793...1794)
        #expect(timeline.search("Hungary").first?.contributions.map(\.episodeID) == ["d"])
    }

    private func podcast(_ episodes: [Episode]) -> Podcast {
        Podcast(id: UUID(), address: URL(string: "https://example.com/stories.xml")!,
                title: "The Rest Is History", episodes: episodes)
    }

    private func episode(_ id: String, _ title: String, summary: String = "") -> Episode {
        Episode(id: id, title: title, summary: summary, published: nil,
                audioURL: URL(string: "https://example.com/episode.mp3")!, transcriptURLs: [])
    }
}
