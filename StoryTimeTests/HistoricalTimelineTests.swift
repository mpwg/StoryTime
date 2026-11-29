// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

@MainActor
struct HistoricalTimelineTests {
    @Test func historicalLookingTitlesWithIrrelevantDescriptionsDoNotCreateTopics() {
        let timeline = HistoricalTimeline(podcasts: [podcast([
            episode("a", "The Charge of the Light Brigade: Opening (Part 1)", summary: "A guide to theater lighting."),
            episode("b", "The Charge of the Light Brigade: Finale (Part 2)", summary: "A tour of backstage equipment."),
        ])])
        #expect(timeline.search("").isEmpty)
    }

    @Test func crimeanWarAliasesFindTheSameSourcedTopic() throws {
        let feed = podcast([episode("1", "A Misunderstood Order")])
        let dateQuote = EpisodeAnalysis.Evidence(quote: "The cavalry charge took place in 1854.")
        let finding = finding("crimean-war", quote: "The battle was fought in Crimea.",
                              period: .init(startYear: 1854, endYear: 1854, evidence: dateQuote))
        let timeline = timeline(feed, findings: ["1": [finding]])
        let topic = try #require(timeline.search("Crimean War").first)
        #expect(topic.id == "crimean-war")
        #expect(topic.period?.years == 1853...1856)
        #expect(topic.period?.source.host() == "www.nationalarchives.gov.uk")
        #expect(topic.contributions.first?.episodes.first?.finding.period?.startYear == 1854)
        for alias in ["Krimkrieg", "Crimean War", "Crimea", "military history"] {
            #expect(timeline.search(alias).map(\.id) == [topic.id])
        }
    }

    @Test func distinct1956TopicsAndUndatedLegendKeepTheirIdentity() {
        let feed = podcast([
            episode("a", "The Legend"), episode("b", "The Canal"), episode("c", "The Revolution"),
        ])
        let timeline = timeline(feed, findings: [
            "a": [finding("arthurian-legend", quote: "King Arthur gathers his knights.")],
            "b": [finding("suez-crisis", quote: "Egypt took control of the Suez Canal.")],
            "c": [finding("hungarian-uprising", quote: "In 1956 Hungarians rose up against Soviet control.")],
        ])
        #expect(Set(timeline.search("").filter { $0.period?.years == 1956...1956 }.map(\.id))
            == Set(["suez-crisis", "hungarian-uprising"]))
        #expect(timeline.search("Arthur").first?.id == "arthurian-legend")
        #expect(timeline.search("Arthur").first?.period == nil)
        #expect(timeline.search("").last?.id == "arthurian-legend")
    }

    @Test func twoPrimaryPartsCreateOneSeriesContributionWithOnlyTheirEvidence() throws {
        let feed = podcast([
            episode("1", "A History: Opening (Part 1)"),
            episode("2", "A History: The Middle (Part 2)"),
            episode("3", "A History: Interlude (Part 3)"),
            episode("4", "A History: Finale (Part 4)"),
            episode("bonus", "The Squire"),
        ])
        let timeline = timeline(feed, findings: [
            "1": [finding("crimean-war", quote: "The cavalry assembled.")],
            "3": [finding("crimean-war", quote: "A song later remembered the war.", isPrimary: false)],
            "4": [finding("crimean-war", quote: "We revisit the charge.")],
            "bonus": [finding("crimean-war", quote: "The squire fought in Crimea.", isPrimary: false)],
        ])
        let topic = try #require(timeline.search("Crimea").first)
        #expect(topic.contributions.count == 3)
        #expect(topic.contributions.first?.seriesID == "1")
        #expect(topic.contributions.first?.episodes.map(\.id) == ["1", "4"])
        #expect(topic.contributions.compactMap(\.episodeID) == ["3", "bonus"])
        #expect(topic.contributions.last?.episodes.first?.finding.evidence.quote == "The squire fought in Crimea.")
    }

    @Test func onePrimaryPartAndOneRelatedPartStayIndividual() throws {
        let feed = podcast([
            episode("a", "A Revolution: Opening (Part 1)"),
            episode("b", "A Revolution: Fall (Part 2)"),
        ])
        let timeline = timeline(feed, findings: [
            "a": [finding("terror", quote: "A wave of political executions swept France.")],
            "b": [finding("terror", quote: "The decree came after the Terror.", isPrimary: false)],
        ])
        let topic = try #require(timeline.search("French Revolution").first)
        #expect(topic.period?.years == 1793...1794)
        #expect(topic.contributions.allSatisfy { $0.seriesID == nil })
        #expect(topic.contributions.compactMap(\.episodeID) == ["a", "b"])
    }

    @Test func anIndividualFirstPartDoesNotIdentifyAsASeriesInBacklinks() throws {
        let feed = podcast([
            episode("a", "A History: Opening (Part 1)"),
            episode("b", "A History: Fall (Part 2)"),
        ])
        let timeline = timeline(feed, findings: [
            "a": [finding("terror", quote: "The Terror began.")],
        ])
        let contribution = try #require(timeline.search("Terror").first?.contributions.first)
        #expect(contribution.seriesID == nil)
        #expect(contribution.episodeID == "a")
    }

    @Test func newTopicStaysUndatedAndKeepsEpisodePeriodAndPeopleEvidence() throws {
        let feed = podcast([episode("a", "An Experimental Workshop")])
        let identity = AnalysisTopic(id: "weimar-bauhaus", title: "Bauhaus in Weimar")
        let quote = EpisodeAnalysis.Evidence(quote: "The Weimar Bauhaus operated from 1919 to 1925.")
        let roleQuote = EpisodeAnalysis.Evidence(quote: "The founder was Walter Gropius.")
        let finding = EpisodeAnalysis.Finding(
            topic: identity, isPrimary: true, evidence: quote,
            period: .init(startYear: 1919, endYear: 1925, evidence: quote),
            people: [.init(name: "Walter Gropius", role: "Founder", evidence: roleQuote)]
        )
        let timeline = timeline(feed, findings: ["a": [finding]])
        let topic = try #require(timeline.search("Bauhaus").first)
        let episodeFinding = try #require(topic.contributions.first?.episodes.first)
        #expect(topic.id == identity.id)
        #expect(topic.period == nil)
        #expect(timeline.search("Bauhaus 1924").map(\.id) == [identity.id])
        #expect(timeline.search("1926").isEmpty)
        #expect(episodeFinding.episode.title == "An Experimental Workshop")
        #expect(episodeFinding.finding.period?.startYear == 1919)
        #expect(episodeFinding.finding.period?.endYear == 1925)
        #expect(episodeFinding.finding.period?.evidence.quote == quote.quote)
        #expect(episodeFinding.finding.people.first?.role == "Founder")
        #expect(episodeFinding.finding.people.first?.evidence.quote == roleQuote.quote)
    }

    @Test func oneSemanticIdentityCanCollectEpisodesFromDifferentPodcasts() throws {
        let first = podcast([episode("1", "The First Story")])
        let second = podcast([episode("1", "A Different Story")])
        let firstTopic = AnalysisTopic(id: "example-event", title: "First Event Name")
        let alternateTopic = AnalysisTopic(id: firstTopic.id, title: "Alternate Event Name")
        let timeline = HistoricalTimeline(podcasts: [first, second], analyses: [
            EpisodeKey(podcastID: first.id, episodeID: "1"): EpisodeAnalysis(topics: [
                .init(topic: firstTopic, isPrimary: true, evidence: .init(quote: "The first source."),
                      period: nil, people: []),
            ]),
            EpisodeKey(podcastID: second.id, episodeID: "1"): EpisodeAnalysis(topics: [
                .init(topic: alternateTopic, isPrimary: true, evidence: .init(quote: "The second source."),
                      period: nil, people: []),
            ]),
        ])
        let topics = timeline.search("")
        let topic = try #require(topics.first)
        #expect(topics.map(\.id) == [firstTopic.id])
        #expect(topic.contributions.map(\.podcastID) == [first.id, second.id])
        #expect(Set(topic.contributions.map(\.id)).count == 2)
    }

    private func timeline(_ feed: Podcast, findings: [Episode.ID: [EpisodeAnalysis.Finding]]) -> HistoricalTimeline {
        HistoricalTimeline(
            podcasts: [feed],
            analyses: Dictionary(uniqueKeysWithValues: findings.map { episodeID, topics in
                (EpisodeKey(podcastID: feed.id, episodeID: episodeID), EpisodeAnalysis(topics: topics))
            })
        )
    }

    private func finding(
        _ id: String, quote: String, isPrimary: Bool = true, period: EpisodeAnalysis.Period? = nil
    ) -> EpisodeAnalysis.Finding {
        let topic = HistoricalTimeline.catalogTopics.first { $0.id == id } ?? AnalysisTopic(id: id, title: id)
        return EpisodeAnalysis.Finding(topic: topic, isPrimary: isPrimary, evidence: .init(quote: quote),
                                       period: period, people: [])
    }

    private func podcast(_ episodes: [Episode]) -> Podcast {
        Podcast(id: UUID(), address: URL(string: "https://example.com/stories.xml")!,
                title: "A History Podcast", episodes: episodes)
    }

    private func episode(_ id: String, _ title: String, summary: String = "") -> Episode {
        Episode(id: id, title: title, summary: summary, published: nil,
                audioURL: URL(string: "https://example.com/episode.mp3")!, transcriptURLs: [])
    }
}
