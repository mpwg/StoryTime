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
                if fields.contains(where: { $0.localizedStandardContains(String(term)) }) { return true }
                guard let year = Int(term) else { return false }
                if period?.years.contains(year) == true { return true }
                return contributions.lazy.flatMap(\.episodes).compactMap(\.finding.period).contains {
                    $0.startYear <= year && year <= $0.endYear
                }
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
        enum ID: Hashable {
            case series(EpisodeKey)
            case episode(EpisodeKey)
        }

        enum Content {
            case series(EpisodeSeries)
            case episode(Episode)
        }

        struct EpisodeFinding: Identifiable {
            let episode: Episode
            let finding: EpisodeAnalysis.Finding

            var id: Episode.ID { episode.id }
        }

        let podcastID: Podcast.ID
        let podcastTitle: String
        let content: Content
        let episodes: [EpisodeFinding]

        var isPrimary: Bool { episodes.contains { $0.finding.isPrimary } }

        var id: ID {
            switch content {
            case let .series(series): .series(EpisodeKey(podcastID: podcastID, episodeID: series.id))
            case let .episode(episode): .episode(EpisodeKey(podcastID: podcastID, episodeID: episode.id))
            }
        }

        var seriesID: EpisodeSeries.ID? {
            if case let .series(series) = content { return series.id }
            return nil
        }

        var episodeID: Episode.ID? {
            if case let .episode(episode) = content { return episode.id }
            return nil
        }
    }

    static var catalogTopics: [AnalysisTopic] {
        catalog.map { topic in
            let context = ([topic.parent, topic.period?.label].compactMap { $0 } + topic.aliases + topic.tags)
                .joined(separator: ", ")
            return AnalysisTopic(id: topic.id, title: topic.title, context: context)
        }
    }

    private let topics: [Topic]

    init(
        podcasts: [Podcast],
        seriesByPodcast: [Podcast.ID: [EpisodeSeries]]? = nil,
        analyses: [EpisodeKey: EpisodeAnalysis] = [:]
    ) {
        let catalogByID = Dictionary(uniqueKeysWithValues: Self.catalog.map { ($0.id, $0) })
        var topicsByID: [Topic.ID: Topic] = [:]
        for podcast in podcasts {
            let findings = podcast.episodes.flatMap { episode -> [Contribution.EpisodeFinding] in
                let key = EpisodeKey(podcastID: podcast.id, episodeID: episode.id)
                return (analyses[key]?.topics ?? []).map {
                    Contribution.EpisodeFinding(episode: episode, finding: $0)
                }
            }
            guard !findings.isEmpty else { continue }
            let series = seriesByPodcast.map { $0[podcast.id] ?? [] } ?? EpisodeSeries.detect(in: podcast.episodes)
            for (id, episodes) in Dictionary(grouping: findings, by: \.finding.topic.id) {
                guard let identity = episodes.first?.finding.topic else { continue }
                let topic = catalogByID[id] ?? Topic(
                    id: identity.id, title: identity.title, aliases: [], tags: [], parent: nil, period: nil
                )
                topicsByID[id, default: topic].contributions.append(
                    contentsOf: Self.contributions(for: podcast, series: series, episodes: episodes)
                )
            }
        }
        topics = topicsByID.values.sorted {
            let first = $0.period?.years.lowerBound ?? Int.max
            let second = $1.period?.years.lowerBound ?? Int.max
            return first == second ? ($0.title, $0.id) < ($1.title, $1.id) : first < second
        }
    }

    func search(_ query: String) -> [Topic] { topics.filter { $0.matches(query) } }

    private static func contributions(
        for podcast: Podcast, series: [EpisodeSeries], episodes: [Contribution.EpisodeFinding]
    ) -> [Contribution] {
        let primaryEpisodes = Dictionary(
            episodes.lazy.filter(\.finding.isPrimary).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var groupedIDs: Set<Episode.ID> = []
        var contributions: [Contribution] = []
        for group in series {
            let matching = group.parts.compactMap { primaryEpisodes[$0.id] }
            guard matching.count >= 2 else { continue }
            groupedIDs.formUnion(matching.map(\.id))
            contributions.append(Contribution(
                podcastID: podcast.id, podcastTitle: podcast.title, content: .series(group), episodes: matching
            ))
        }
        contributions.append(contentsOf: episodes.lazy.filter { !groupedIDs.contains($0.id) }.map {
            Contribution(
                podcastID: podcast.id, podcastTitle: podcast.title, content: .episode($0.episode), episodes: [$0]
            )
        })
        return contributions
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
