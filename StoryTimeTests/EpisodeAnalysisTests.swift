// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

struct EpisodeAnalysisTests {
    @Test func cleansHTMLAndRemovesLinkDestinationsBeforeAnalysis() {
        let description = """
            <p>Florence Nightingale&nbsp;&amp; Mary Seacole <a href="https://example.com/?x=secret">worked together</a>.</p>
            <script>remoteScript()</script><div>https://example.com/feed?token=secret</div>
            <p>&ldquo;Some caf&eacute;s stayed open.&rdquo; &#x2014; true.</p>
            """
        #expect(EpisodeAnalysisEngine.clean(description) ==
                "Florence Nightingale & Mary Seacole worked together. “Some cafés stayed open.” — true.")
    }

    @Test func emptyDescriptionsBypassGeneration() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            Issue.record("An empty description entered generation")
            return []
        }, match: { _, _ in .new })

        let result = try await analyze(engine, "<img src='https://example.com/a'> &nbsp; https://example.com", catalog: [])

        #expect(result.topics.isEmpty)
    }

    @Test func rejectsPromotionalMentionsAndFabricatedEvidence() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [
                .init(title: "Napoleon", context: "French emperor", relevance: .mention,
                      passage: 0),
                .init(title: "The Hundred Days", context: "French Empire", relevance: .primary,
                      passage: 99),
            ]
        }, match: { _, _ in .new })

        let result = try await analyze(engine, "Join our club for more about Napoleon.", catalog: [])

        #expect(result.topics.isEmpty)
    }

    @Test func usesCatalogIdentityForAnAlternateTitleAndValidatesEachClaim() async throws {
        let catalog = [AnalysisTopic(id: "suez", title: "Suez Crisis", context: "Egypt, 1956")]
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [
                .init(title: "Tripartite Aggression", context: "Egypt’s nationalisation of the canal",
                      relevance: .primary, passage: 0,
                      period: .init(startYear: 1956, endYear: 1956, passage: 0),
                      people: [
                          .init(name: "Gamal Abdel Nasser", role: "Egyptian president",
                                passage: 1),
                          .init(name: "Anthony Eden", role: "Prime minister",
                                passage: 1),
                      ]),
            ]
        }, match: { _, _ in .existing(id: "suez") })

        let result = try await analyze(engine, """
            Egypt’s nationalisation of the canal in 1956 prompted a war.
            President Gamal Abdel Nasser nationalised the canal.
            """, catalog: catalog)
        let finding = try #require(result.topics.first)

        #expect(finding.topic == catalog[0])
        #expect(finding.isPrimary)
        #expect(finding.evidence.quote == "Egypt’s nationalisation of the canal in 1956 prompted a war.")
        #expect(finding.period == .init(startYear: 1956, endYear: 1956,
                                       evidence: .init(quote: "Egypt’s nationalisation of the canal in 1956 prompted a war.")))
        #expect(finding.people == [
            .init(name: "Gamal Abdel Nasser", role: "Egyptian president",
                  evidence: .init(quote: "President Gamal Abdel Nasser nationalised the canal.")),
        ])
    }

    @Test func unsupportedYearDoesNotBecomeAnInferredDate() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [
                .init(title: "Crimean War", context: "European alliance in Crimea", relevance: .primary,
                      passage: 0,
                      period: .init(startYear: 1853, endYear: 1856, passage: 1)),
            ]
        }, match: { _, _ in .new })

        let result = try await analyze(engine, """
            The Crimean War started in 1853. Counted in 1853, 1856 soldiers were listed.
            """, catalog: [])

        #expect(result.topics.count == 1)
        #expect(result.topics.first?.period == nil)
    }

    @Test func aQuantityDoesNotBecomeAnExactYear() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "Crimean War", context: "European alliance in Crimea", relevance: .primary,
                   passage: 0, period: .init(startYear: 1856, endYear: 1856, passage: 0))]
        }, match: { _, _ in .new })

        let result = try await analyze(engine, "At the fort, 1856 soldiers surrendered.", catalog: [])

        #expect(result.topics.first?.period == nil)
    }

    @Test func anExplicitBCERangeKeepsItsEraAndOrder() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "Greco-Persian Wars", context: "Invasion of Greece", relevance: .primary,
                   passage: 0, period: .init(startYear: -480, endYear: -479, passage: 0))]
        }, match: { _, _ in .new })

        let quote = "The invasion of Greece lasted from 480 to 479 BCE."
        let result = try await analyze(engine, quote, catalog: [])

        #expect(result.topics.first?.period == .init(startYear: -480, endYear: -479, evidence: .init(quote: quote)))
    }

    @Test(arguments: [
        ("What caused the renewal of trade in spring 1854?", 1854),
        ("It’s 1985, and the company faces a change in leadership.", 1985),
    ])
    func seasonalAndNarrativeDatePhrasesSupportTheirExactYear(quote: String, year: Int) async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "A historical change", context: "A documented change", relevance: .primary,
                   passage: 0, period: .init(startYear: year, endYear: year, passage: 0))]
        }, match: { _, _ in .new })

        let result = try await analyze(engine, quote, catalog: [])

        #expect(result.topics.first?.period == .init(startYear: year, endYear: year, evidence: .init(quote: quote)))
    }

    @Test func aPrimarySubjectCanKeepAnExplicitSceneYearOmittedByTheModel() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [
                .init(title: "Change in leadership", context: "A company’s transition", relevance: .primary, passage: 0),
                .init(title: "Early computing", context: "Industry background", relevance: .secondary, passage: 2),
            ]
        }, match: { _, _ in .new })
        let scene = "It’s 1985, and the company faces a change in leadership."
        let result = try await engine.analyze(.init(title: "Change in Leadership",
            description: scene + " The company’s early computing background also matters.",
            podcastTitle: "Past Voices", published: nil), catalog: [])

        #expect(result.topics.first?.period == .init(startYear: 1985, endYear: 1985, evidence: .init(quote: scene)))
        #expect(result.topics.last?.period == nil)
    }

    @Test func aMalformedCatalogChoiceKeepsGroundedSubjectWithANewIdentity() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "The Terror", context: "The French Revolution", relevance: .primary,
                   passage: 0)]
        }, match: { _, _ in .existing(id: "invented") })

        let result = try await analyze(engine,
            "The guillotine became a symbol of the revolution.",
            catalog: [.init(id: "terror", title: "Reign of Terror", context: "French Revolution")]
        )

        let topic = try #require(result.topics.first?.topic)
        #expect(topic.title == "The Terror")
        #expect(UUID(uuidString: topic.id) != nil)
    }

    @Test func keepsGroundedSubjectWhenCatalogReconciliationIsIndeterminate() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "Founding of the field school", context: "Archaeological education", relevance: .primary,
                   passage: 0)]
        }, match: { _, _ in .uncertain })

        let result = try await analyze(engine, "A field school opened for the excavation.",
                                       catalog: [.init(id: "university", title: "The original university")])

        #expect(result.topics.first?.topic.title == "Founding of the field school")
    }

    @Test func linksABroaderTopicWithoutReplacingTheSpecificSubject() async throws {
        let catalog = [AnalysisTopic(id: "civil-war", title: "American Civil War", context: "United States, 1861–1865")]
        let engine = EpisodeAnalysisEngine(extract: { input in
            #expect(input.relatedEpisodes == ["The American Civil War began in 1861."])
            return [.init(title: "Battle of Gettysburg", context: "A battle in Pennsylvania",
                          relevance: .primary, passage: 1)]
        }, match: { _, _ in .contextual(parentID: "civil-war", passage: 0) })
        let result = try await engine.analyze(.init(
            title: "Gettysburg in the American Civil War", description: "The Battle of Gettysburg was fought in Pennsylvania.",
            podcastTitle: "Past Voices", published: nil, relatedEpisodes: ["The American Civil War began in 1861."]
        ), catalog: catalog)

        #expect(Set(result.topics.map(\.topic.title)) == ["American Civil War", "Battle of Gettysburg"])
        #expect(result.topics.first { $0.topic.id == "civil-war" }?.evidence ==
                .init(quote: "Gettysburg in the American Civil War", source: .title))
    }

    @Test func identifiesDatedAndUndatedCatalogTopicsCompatibleWithTheYear() {
        let early = AnalysisTopic(id: "early", title: "A historical event", context: "1793–1794, a cultural shift")
        let later = AnalysisTopic(id: "later", title: "Another historical event", context: "1853–1856, a military alliance")
        let undated = AnalysisTopic(id: "undated", title: "A period of legend", context: "Britain")

        let options = EpisodeAnalysisEngine.curatedOptions([early, later, undated], year: 1854)

        #expect(options.dated == [later])
        #expect(options.undated == [undated])
    }

    @Test func rejectsASelectedCatalogTopicFromAnotherEraAndKeepsTheGroundedSubject() async throws {
        let catalog = [
            AnalysisTopic(id: "earlier", title: "An earlier revolt", context: "1793–1794"),
            AnalysisTopic(id: "later", title: "A later revolt", context: "1853–1856"),
        ]
        let anchor = "In 1854, opposition to the government became an organized revolt."
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "The later revolt", context: "Organized opposition", relevance: .primary, passage: 0)]
        }, match: { _, _ in .existing(id: "earlier") })

        let result = try await analyze(engine, anchor, catalog: catalog)

        let finding = try #require(result.topics.first)
        #expect(UUID(uuidString: finding.topic.id) != nil)
        #expect(finding.evidence.quote == anchor)
        #expect(finding.period?.startYear == 1854)
    }

    @Test func anUndatedFindingCannotInheritASelectedCatalogPeriod() async throws {
        let anchor = "A small portable radio was designed for the home market."
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "Design of the portable radio", context: "Consumer electronics", relevance: .primary, passage: 0)]
        }, match: { _, _ in .existing(id: "expedition") })

        let result = try await analyze(engine, anchor,
            catalog: [.init(id: "expedition", title: "An expedition", context: "1779")])

        let finding = try #require(result.topics.first)
        #expect(UUID(uuidString: finding.topic.id) != nil)
        #expect(finding.evidence.quote == anchor)
        #expect(finding.period == nil)
    }

    @Test func reservesStableIDsAndReconcilesAlternateNamesAcrossWindows() async throws {
        let firstQuote = "The Rhineland was taken by the Romans."
        let secondQuote = "Roman rule along the Rhine shaped trade."
        let engine = EpisodeAnalysisEngine(extract: { input in
            let passages = input.passages
            if passages.count > 1 {
                throw EpisodeAnalysisEngine.AnalysisError.contextSizeExceeded
            }
            if passages.first?.text == firstQuote {
                return [.init(title: "Roman Rhineland", context: "Roman rule around the Rhine", relevance: .primary,
                              passage: 0)]
            }
            return [.init(title: "Roman rule by the Rhine", context: "Roman provinces of the Rhine", relevance: .primary,
                          passage: 1)]
        }, match: { proposal, options in
            if proposal.passage == 1, let first = options.first {
                return .existing(id: first.id)
            }
            return .new
        })
        let description = firstQuote + "\n\n" + secondQuote

        let first = try await analyze(engine, description, catalog: [])
        let repeated = try await analyze(engine, description, catalog: [])

        #expect(first.topics.count == 1)
        let topic = try #require(first.topics.first?.topic)
        #expect(topic.title == "Roman Rhineland")
        #expect(UUID(uuidString: topic.id) != nil)
        #expect(repeated.topics == first.topics)
    }

    @Test func propagatesCancellationInsteadOfReturningPartialAnalysis() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in throw CancellationError() },
                                           match: { _, _ in .new })
        await #expect(throws: CancellationError.self) {
            try await analyze(engine, "The Crimean campaign ended at Sevastopol.", catalog: [])
        }
    }

    @Test func titleCanGroundAResultWhilePodcastAndPublicationCannot() async throws {
        let engine = EpisodeAnalysisEngine(extract: { input in
            #expect(input.podcastTitle == "Battles of 1901")
            #expect(input.publicationDate == "1901-01-01")
            return [.init(title: "Alesia", context: "Gaul", relevance: .primary, passage: 0,
                          period: .init(startYear: 1901, endYear: 1901, passage: 1))]
        }, match: { _, _ in .new })
        let result = try await engine.analyze(.init(title: "How the Siege of Alesia Ended", description: "",
            podcastTitle: "Battles of 1901", published: Date(timeIntervalSince1970: -2_177_452_800)), catalog: [])

        let finding = try #require(result.topics.first)
        #expect(finding.evidence == .init(quote: "How the Siege of Alesia Ended", source: .title))
        #expect(finding.period == nil)
    }

    @Test func personalizedFeedContextDoesNotTurnHostsIntoHistoricalPeople() async throws {
        let engine = EpisodeAnalysisEngine(extract: { input in
            #expect(input.hosts == ["Morgan Carter"])
            #expect(input.podcastDescription == "Presented by Morgan Carter.")
            #expect(input.podcastAuthor == "An archive")
            return [
                .init(title: "Morgan Carter", context: "The episode presenter", relevance: .primary, passage: 1),
                .init(title: "Alesia", context: "Gaul", relevance: .primary, passage: 0,
                      people: [
                          .init(name: "Morgan Carter", role: "Host of this episode", passage: 1),
                          .init(name: "Julius Caesar", role: "Roman commander", passage: 0),
                      ]),
            ]
        }, match: { _, _ in .new })
        let result = try await engine.analyze(.init(
            title: "Alesia was besieged by the Roman commander Julius Caesar.",
            description: "Join Morgan Carter to hear the story.",
            podcastTitle: "Archaeology", published: nil, podcastDescription: "<p>Presented by Morgan Carter.</p>",
            podcastAuthor: "An archive", hosts: ["Morgan Carter"]
        ), catalog: [])

        #expect(result.topics.map(\.topic.title) == ["Alesia"])
        #expect(result.topics.first?.people.map(\.name) == ["Julius Caesar"])
    }

    @Test func questionsOnlySupportRolesThatIdentifyThePerson() async throws {
        let engine = EpisodeAnalysisEngine(extract: { _ in
            [.init(title: "A disputed discovery", context: "An early archaeological dig", relevance: .primary,
                   passage: 0, people: [
                       .init(name: "Morgan Carter", role: "founder", passage: 0),
                       .init(name: "Jamie Robin", role: "archaeologist", passage: 1),
                   ])]
        }, match: { _, _ in .new })

        let result = try await analyze(engine, """
            Was Morgan Carter the founder of the field school?
            Why did archaeologist Jamie Robin open the dig to visitors?
            """, catalog: [])

        #expect(result.topics.first?.people.map(\.name) == ["Jamie Robin"])
    }

    private func analyze(_ engine: EpisodeAnalysisEngine, _ description: String,
                         catalog: [AnalysisTopic]) async throws -> EpisodeAnalysis {
        try await engine.analyze(.init(title: "", description: description, podcastTitle: "", published: nil),
                                 catalog: catalog)
    }
}
