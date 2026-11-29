// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

struct HistoricalTimeline {
    struct Topic: Identifiable {
        let id: String
        let title: String
        let aliases: [String]
        let tags: [String]
        let parent: String?
        let period: Period?
        var contributions: [Contribution] = []

        var dateLabel: String { period?.label ?? "Undated" }

        func matches(_ query: String) -> Bool {
            let terms = query.split(whereSeparator: \.isWhitespace)
            let fields = [title, parent ?? "", dateLabel] + aliases + tags
            return terms.allSatisfy { term in
                fields.contains { $0.localizedStandardContains(String(term)) }
            }
        }
    }

    struct Period: Equatable {
        let years: ClosedRange<Int>
        let sourceName: String
        let source: URL

        var label: String {
            let first = years.lowerBound
            let last = years.upperBound
            return first == last ? String(first) : "\(first)–\(last)"
        }
    }

    struct Contribution: Identifiable {
        enum Evidence: Equatable {
            case title, description

            var label: String {
                switch self {
                case .title: "Matched by title"
                case .description: "Matched by description"
                }
            }
        }

        enum Content {
            case series(EpisodeSeries)
            case episode(Episode)
        }

        let podcastID: Podcast.ID
        let podcastTitle: String
        let content: Content
        let evidence: Evidence

        var id: EpisodeKey {
            switch content {
            case let .series(series): EpisodeKey(podcastID: podcastID, episodeID: series.id)
            case let .episode(episode): EpisodeKey(podcastID: podcastID, episodeID: episode.id)
            }
        }

        var episodeID: Episode.ID? {
            if case let .episode(episode) = content { return episode.id }
            return nil
        }
    }

    private let topics: [Topic]

    init(podcasts: [Podcast], seriesByPodcast: [Podcast.ID: [EpisodeSeries]]? = nil) {
        let grouped = seriesByPodcast ?? Dictionary(uniqueKeysWithValues: podcasts.map {
            ($0.id, EpisodeSeries.detect(in: $0.episodes))
        })
        topics = Self.catalog.compactMap { entry in
            var topic = entry
            for podcast in podcasts {
                let series = grouped[podcast.id] ?? []
                let matching = series.filter { Self.seriesMatches($0, topic: topic.id, podcast: podcast.title) }
                for match in matching {
                    topic.contributions.append(Contribution(
                        podcastID: podcast.id, podcastTitle: podcast.title, content: .series(match), evidence: .title
                    ))
                }
                let groupedIDs = Set(matching.flatMap { $0.parts.map(\.id) })
                for episode in podcast.episodes where !groupedIDs.contains(episode.id) {
                    if let evidence = Self.episodeMatch(episode, topic: topic.id,
                                                        podcast: podcast.title, hasSeries: !matching.isEmpty) {
                        topic.contributions.append(Contribution(
                            podcastID: podcast.id, podcastTitle: podcast.title, content: .episode(episode),
                            evidence: evidence
                        ))
                    }
                }
            }
            return topic.contributions.isEmpty ? nil : topic
        }.sorted {
            let first = $0.period?.years.lowerBound ?? Int.max
            let second = $1.period?.years.lowerBound ?? Int.max
            return first == second ? ($0.title, $0.id) < ($1.title, $1.id) : first < second
        }
    }

    func search(_ query: String) -> [Topic] { topics.filter { $0.matches(query) } }

    private static func seriesMatches(_ series: EpisodeSeries, topic: Topic.ID, podcast: String) -> Bool {
        let title = series.title.lowercased()
        switch topic {
        case "crimean-war": return title == "the charge of the light brigade" || title == "charge of the light brigade"
        case "terror":
            return title == "the terror" && (podcast == "The Rest Is History" || series.parts.contains {
                "\($0.episode.title) \($0.episode.summary)".localizedStandardContains("French Revolution")
            })
        case "suez-crisis": return title == "the suez crisis" || title == "suez crisis"
        case "hungarian-uprising":
            return title == "hungarian uprising" || (title == "revolution in the soviet empire" && series.parts.contains {
                $0.episode.title.localizedStandardContains("Hungarian Uprising")
            })
        case "arthurian-legend": return title == "king arthur" || title == "arthurian legend"
        case "cook-death": return title == "the death of captain cook" || title == "death of captain cook"
        default: return false
        }
    }

    private static func episodeMatch(
        _ episode: Episode, topic: Topic.ID, podcast: String, hasSeries: Bool
    ) -> Contribution.Evidence? {
        let title = episode.title.lowercased()
        switch topic {
        case "crimean-war":
            if title.contains("charge of the light brigade") || title.contains("crimean war") {
                return .title
            }
            let bonus = ["tennyson", "the squire", "fashion", "dress"].contains { title.contains($0) }
            guard bonus else { return nil }
            if episode.summary.localizedStandardContains("Crimean War") ||
                episode.summary.localizedStandardContains("Light Brigade") { return .description }
            if hasSeries, podcast == "The Rest Is History",
               title.contains("tennyson") || title.contains("the squire") || title.contains("crimean") {
                return .title
            }
            return nil
        case "terror":
            return title.contains("reign of terror") || title.contains("terrorherrschaft") ? .title : nil
        case "suez-crisis":
            return title.contains("suez crisis") ? .title : nil
        case "hungarian-uprising":
            if title.contains("hungarian uprising") || title.contains("hungarian revolution") { return .title }
            if title.contains("the rise and fall of hungarian football"),
               title.range(of: #"\bpart\s+2\b"#, options: .regularExpression) != nil { return .title }
            return nil
        case "arthurian-legend":
            return title.contains("king arthur") || title.contains("arthurian legend") ? .title : nil
        case "cook-death":
            if title.contains("death of captain cook") { return .title }
            if title.contains("captain cook"), title.range(of: #"\bpart\s+\d+\b"#, options: .regularExpression) == nil,
               hasSeries { return .title }
            return nil
        default:
            return nil
        }
    }

    private static let catalog: [Topic] = [
        Topic(id: "crimean-war", title: "Crimean War", aliases: ["Krimkrieg", "Crimea"],
              tags: ["Military History", "19th Century"], parent: nil,
              period: Period(years: 1853...1856, sourceName: "The National Archives",
                             source: URL(string: "https://www.nationalarchives.gov.uk/explore-the-collection/explore-by-time-period/victorians/the-crimean-war/")!)),
        Topic(id: "terror", title: "Reign of Terror", aliases: ["The Terror", "Terrorherrschaft"],
              tags: ["Revolution", "France"], parent: "French Revolution",
              period: Period(years: 1793...1794, sourceName: "Assemblée nationale",
                             source: URL(string: "https://www.assemblee-nationale.fr/dyn/histoire-et-patrimoine/revolution-francaise/la-terreur")!)),
        Topic(id: "suez-crisis", title: "Suez Crisis", aliases: ["Suez", "Sueskrise"],
              tags: ["Cold War", "Egypt"], parent: nil,
              period: Period(years: 1956...1956, sourceName: "The National Archives",
                             source: URL(string: "https://www.nationalarchives.gov.uk/education/education-sessions/suez-crisis-1956/")!)),
        Topic(id: "hungarian-uprising", title: "Hungarian Uprising", aliases: ["Hungarian Revolution", "Ungarnaufstand", "Hungary"],
              tags: ["Cold War", "Revolution"], parent: nil,
              period: Period(years: 1956...1956, sourceName: "Office of the Historian",
                             source: URL(string: "https://history.state.gov/historicaldocuments/frus1955-57v25/d255")!)),
        Topic(id: "arthurian-legend", title: "Arthurian Legend", aliases: ["King Arthur", "Artussage"],
              tags: ["Legends", "Britain"], parent: nil, period: nil),
        Topic(id: "cook-death", title: "Death of Captain Cook", aliases: ["Captain Cook", "James Cook"],
              tags: ["Exploration", "Hawaii"], parent: nil,
              period: Period(years: 1779...1779, sourceName: "Royal Museums Greenwich",
                             source: URL(string: "https://www.rmg.co.uk/collections/objects/rmgc-object-128777")!)),
    ]
}
