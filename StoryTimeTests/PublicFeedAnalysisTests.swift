// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import FoundationModels
import Testing
@testable import StoryTime

@MainActor
@Suite(.serialized)
struct PublicFeedAnalysisTests {
    private static let historyFeed = "STORYTIME_PUBLIC_HISTORY_FEED"
    private static let designFeed = "STORYTIME_PUBLIC_DESIGN_FEED"
    private let client = EpisodeAnalysisClient.live

    @Test(.enabled(if: ProcessInfo.processInfo.environment["STORYTIME_PUBLIC_HISTORY_FEED"] != nil))
    func publicHistoryFeedLinksFourPartsToTheSourcedCrimeanWarTopic() async throws {
        let podcast = try await readPodcast(Self.historyFeed)
        #expect(podcast.title == "The Rest Is History")
        let detected = EpisodeSeries.detect(in: podcast.episodes).first {
            $0.title.localizedStandardContains("Charge of the Light Brigade")
        }
        let series = try #require(detected, "The public feed must contain the Charge of the Light Brigade series.")
        #expect(series.parts.map(\.number) == [1, 2, 3, 4])

        var analyses: [EpisodeKey: EpisodeAnalysis] = [:]
        var commanders: Set<String> = []
        var findingsByPart: [String] = []
        let commandRoles = ["command", "leader", "led"]
        let cavalryRoles = commandRoles + ["cavalry", "order"]
        let expectedCommanders = [("Raglan", commandRoles), ("Cardigan", cavalryRoles), ("Lucan", cavalryRoles)]
        for part in series.parts {
            guard let result = await analyze(part.episode, label: "Charge of the Light Brigade, Part \(part.number)",
                                             podcast: podcast, series: series,
                                             catalog: HistoricalTimeline.catalogTopics) else {
                continue
            }
            analyses[EpisodeKey(podcastID: podcast.id, episodeID: part.id)] = result
            let labels = findingLabels(result)
            findingsByPart.append("Part \(part.number) [\(labels)]")
            let omitsHosts = excludesHosts(["Tom Holland", "Dominic Sandbrook"], from: result)
            #expect(omitsHosts, "Expected the analysis to omit hosting credits in part \(part.number). \(labels)")
            let omitsReignOfTerror = !result.topics.contains { $0.topic.id == "terror" }
            #expect(omitsReignOfTerror, "The Crimean campaign is distinct from the Reign of Terror. \(labels)")
            let people = result.topics.lazy.flatMap(\.people)
            for (name, roleTerms) in expectedCommanders {
                let groundedPerson = people.contains { person in
                    person.name.localizedStandardContains(name)
                        && roleTerms.contains { person.role.localizedStandardContains($0) }
                        && person.evidence.quote.localizedStandardContains(name)
                        && isGrounded(person.evidence, in: part.episode)
                }
                if groundedPerson { commanders.insert(name) }
            }

            if part.number == 1 {
                let hasOutbreakYear = result.topics.contains { finding in
                    guard finding.isPrimary, finding.topic.title.localizedStandardContains("Crimean War"),
                          let period = finding.period else { return false }
                    return period.startYear == 1854 && period.endYear == 1854
                        && period.evidence.quote.contains("1854") && isGrounded(period.evidence, in: part.episode)
                }
                #expect(hasOutbreakYear, "Part 1 explicitly names 1854 for the outbreak. \(labels)")
            }

            let primary = result.topics.first { $0.topic.id == "crimean-war" && $0.isPrimary }
            guard let finding = primary else {
                Issue.record("Expected a primary Crimean War finding for part \(part.number), found \(labels).")
                continue
            }
            let grounded = isGrounded(finding.evidence, in: part.episode)
            #expect(grounded, "Expected verbatim feed evidence for part \(part.number).")
        }
        let partsSummary = findingsByPart.joined(separator: " | ")
        #expect(commanders.count >= 2, "Expected at least two Crimean commanders with feed evidence. \(partsSummary)")

        let timeline = HistoricalTimeline(podcasts: [podcast], analyses: analyses)
        for alias in ["Krimkrieg", "Crimean War", "Crimea"] {
            let match = timeline.search(alias).first { $0.id == "crimean-war" }
            let topic = try #require(match, "Expected to find the Crimean War when searching for \(alias).")
            #expect(topic.dateLabel == "1853–1856")
            #expect(topic.period?.sourceName == "The National Archives")
            let showsFourPartSeries = topic.contributions.contains {
                guard case let .series(relatedSeries) = $0.content else { return false }
                return relatedSeries.parts.map(\.number) == [1, 2, 3, 4] && $0.episodes.count == 4
            }
            #expect(showsFourPartSeries, "Expected the four-part series when searching for \(alias).")
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["STORYTIME_PUBLIC_DESIGN_FEED"] != nil))
    func publicDesignFeedFindsDistinctTopicsAndGroundsDatesAndPeople() async throws {
        let podcast = try await readPodcast(Self.designFeed)
        #expect(podcast.title == "Designed in California")
        let hosts = ["Jason Snell", "Myke Hurley"]
        let series = EpisodeSeries.detect(in: podcast.episodes)

        var catalog = HistoricalTimeline.catalogTopics
        let curatedIDs = Set(catalog.map(\.id))
        var knownTopicIDs = curatedIDs
        var managementTopicIDs: Set<String> = []
        var foundDeparture = false
        var foundSculley = false
        for title in ["Out of Control", "Who’s the Boss?"] {
            let episode = try selectEpisode(title, from: podcast.episodes)
            let group = series.first { $0.parts.contains { $0.id == episode.id } }
            guard let result = await analyze(episode, label: title, podcast: podcast, series: group,
                                             catalog: catalog) else {
                continue
            }
            let management = result.topics.filter { finding in
                finding.isPrimary && ["Jobs", "Sculley", "Apple", "Macintosh", "Mac business"].contains {
                    finding.topic.title.localizedStandardContains($0)
                }
            }
            let groundedManagement = management.filter { isGrounded($0.evidence, in: episode) }
            let labels = findingLabels(result)
            let hasPrimaryEvidence = !groundedManagement.isEmpty
            #expect(hasPrimaryEvidence, "Expected a primary Jobs-era Apple management topic with evidence in \(title). \(labels)")

            let hasSourceDate = result.topics.contains { finding in
                guard finding.isPrimary, isGrounded(finding.evidence, in: episode),
                      let period = finding.period else { return false }
                return period.startYear == 1985 && period.endYear == 1985
                    && period.evidence.quote.contains("1985") && isGrounded(period.evidence, in: episode)
            }
            #expect(hasSourceDate, "Expected 1985 grounded in the feed description in \(title). \(labels)")

            let omitsHosts = excludesHosts(hosts, from: result)
            #expect(omitsHosts, "Expected the analysis to omit hosting credits in \(title). \(labels)")
            let newSubjects = result.topics.allSatisfy { !curatedIDs.contains($0.topic.id) }
            #expect(newSubjects, "Expected Apple’s management history to remain distinct from the curated subjects. \(labels)")

            let departureTerms = ["exit", "depart", "leav", "left", "oust", "resign", "remov", "fired", "end of"]
            let describesDeparture = groundedManagement.contains { finding in
                finding.topic.title.localizedStandardContains("Jobs")
                    && departureTerms.contains { finding.topic.title.localizedStandardContains($0) }
            }
            let identifiesSculley = result.topics.lazy.flatMap(\.people).contains {
                $0.name.localizedStandardContains("John Sculley")
                    && ($0.role.localizedStandardContains("CEO") || $0.role.localizedStandardContains("chief executive"))
                    && $0.evidence.quote.localizedStandardContains("John Sculley")
                    && $0.evidence.quote.localizedStandardContains("CEO")
                    && isGrounded($0.evidence, in: episode)
            }
            foundDeparture = foundDeparture || describesDeparture
            foundSculley = foundSculley || identifiesSculley
            managementTopicIDs.formUnion(groundedManagement.map(\.topic.id))
            catalog.append(contentsOf: result.topics.map(\.topic).filter { knownTopicIDs.insert($0.id).inserted })
        }
        #expect(foundDeparture, "Expected an evidenced association with Jobs’s departure in the two episodes.")
        #expect(foundSculley, "Expected a feed citation identifying John Sculley as CEO in the two episodes.")

        let episode = try selectEpisode("Shades of White", from: podcast.episodes)
        let group = series.first { $0.parts.contains { $0.id == episode.id } }
        guard let result = await analyze(episode, label: "Shades of White", podcast: podcast, series: group,
                                         catalog: catalog) else {
            return
        }
        let primary = result.topics.first {
            $0.isPrimary && $0.topic.title.localizedStandardContains("iPod")
        }
        let labels = findingLabels(result)
        let omitsHosts = excludesHosts(hosts, from: result)
        #expect(omitsHosts, "Expected the analysis to omit hosting credits in Shades of White. \(labels)")
        let newSubjects = result.topics.allSatisfy { !curatedIDs.contains($0.topic.id) }
        #expect(newSubjects, "Expected iPod design to remain distinct from the curated subjects. \(labels)")
        let finding = try #require(primary, "Expected a primary iPod design topic, found \(labels).")
        let distinctTopic = !managementTopicIDs.contains(finding.topic.id)
        #expect(distinctTopic)
        let grounded = isGrounded(finding.evidence, in: episode)
        #expect(grounded, "Expected verbatim feed evidence for the iPod design topic.")
        #expect(finding.period == nil, "The iPod episode description supplies no historical year.")
        let identifiesIve = result.topics.lazy.flatMap(\.people).contains {
            let role = $0.role
            let choseWhiteAesthetic = role.localizedStandardContains("white")
                && role.localizedStandardContains("aesthetic")
            return $0.name.localizedStandardContains("Jony Ive")
                && (role.localizedStandardContains("design") || choseWhiteAesthetic)
                && $0.evidence.quote.localizedStandardContains("Jony Ive")
                && $0.evidence.quote.localizedStandardContains("designer")
                && isGrounded($0.evidence, in: episode)
        }
        #expect(identifiesIve, "Expected evidence for Jony Ive’s design role, found \(labels).")
    }

    private func readPodcast(_ variable: String) async throws -> Podcast {
        let unavailable = client.availability()
        try #require(unavailable == nil, "The on-device model is unavailable for this live test.")
        let value = ProcessInfo.processInfo.environment[variable]
        guard let value, let address = URL(string: value), address.scheme == "https", address.host() != nil else {
            Issue.record("Set \(variable) to a public HTTPS feed address.")
            throw PublicFeedTestError.invalidAddress
        }
        let (feed, base) = try await FeedClient.live.read(address)
        let library = Library(directory: nil)
        let id = try library.merge(feed, address: address, redirectAddress: base)
        let podcast = library.podcast(for: id)
        return try #require(podcast, "The public feed must be imported into the temporary library.")
    }

    private func analyze(_ episode: Episode, label: String, podcast: Podcast, series: EpisodeSeries?,
                         catalog: [AnalysisTopic]) async -> EpisodeAnalysis? {
        let input = EpisodeAnalysisInput(episode: episode, podcast: podcast, series: series)
        do {
            return try await client.analyze(input, catalog)
        } catch EpisodeAnalysisEngine.AnalysisError.contentRestricted {
            Issue.record("The on-device model restricted content when analyzing \(label).")
        } catch EpisodeAnalysisEngine.AnalysisError.contextSizeExceeded {
            Issue.record("The on-device model ran out of context when analyzing \(label).")
        } catch LanguageModelError.guardrailViolation {
            Issue.record("The on-device model reported a guardrail violation for \(label).")
        } catch LanguageModelError.refusal {
            Issue.record("The on-device model declined to analyze \(label).")
        } catch LanguageModelError.contextSizeExceeded {
            Issue.record("The on-device model ran out of context when analyzing \(label).")
        } catch {
            Issue.record("Analysis failed for \(label) (\(type(of: error))).")
        }
        return nil
    }

    private func selectEpisode(_ title: String, from episodes: [Episode]) throws -> Episode {
        let episode = episodes.first { $0.title.localizedStandardContains(title) }
        return try #require(episode, "Expected an episode named \(title) in the feed.")
    }

    private func isGrounded(_ evidence: EpisodeAnalysis.Evidence, in episode: Episode) -> Bool {
        let source: String
        switch evidence.source {
        case .title: source = episode.title
        case .description: source = EpisodeAnalysisEngine.clean(episode.summary)
        }
        let quote = comparable(evidence.quote)
        return !quote.isEmpty && comparable(source).contains(quote)
    }

    private func comparable(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "“", with: "\"")
            .replacingOccurrences(of: "”", with: "\"")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    private func excludesHosts(_ hosts: [String], from analysis: EpisodeAnalysis) -> Bool {
        !analysis.topics.contains { finding in
            hosts.contains { host in
                finding.topic.title.localizedStandardContains(host)
                    || finding.people.contains { $0.name.localizedStandardContains(host) }
            }
        }
    }

    private func findingLabels(_ analysis: EpisodeAnalysis) -> String {
        guard !analysis.topics.isEmpty else { return "no topics" }
        return analysis.topics.map { finding in
            let priority = finding.isPrimary ? "primary" : "secondary"
            let date = finding.period.map { "\($0.startYear)–\($0.endYear)" } ?? "undated"
            let people = finding.people.map { "\($0.name) [\($0.role)]" }.joined(separator: ", ")
            return "\(finding.topic.title) (\(finding.topic.id), \(priority), \(date), people \(people))"
        }.joined(separator: " / ")
    }

    private enum PublicFeedTestError: Error {
        case invalidAddress
    }
}
