// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

nonisolated struct EpisodeSeries: Identifiable, Sendable {
    struct Part: Identifiable, Sendable {
        let number: Int
        let episode: Episode
        var id: Episode.ID { episode.id }
    }

    let title: String
    let parts: [Part]
    var id: Episode.ID { parts[0].id }

    static func detect(in episodes: [Episode]) -> [EpisodeSeries] {
        let parser = TitleParser()
        var seen: Set<Episode.ID> = []
        let candidates: [Candidate] = episodes.enumerated().compactMap { index, episode in
            guard seen.insert(episode.id).inserted else { return nil }
            return parser.candidate(for: episode, at: index)
        }

        return Dictionary(grouping: candidates, by: \.base.key).values
            .flatMap(seriesWithSharedBase)
            .sorted { $0.index < $1.index }
            .map(\.series)
    }

    private struct Title {
        let text: String
        let key: String

        init(_ text: String) {
            self.text = text
            self.key = text.replacingOccurrences(of: "’", with: "'")
                .folding(options: [.caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        }
    }

    private struct Candidate {
        let part: Part
        let index: Int
        let title: Title
        let base: Title
    }

    private typealias LocatedSeries = (index: Int, series: EpisodeSeries)

    private static func seriesWithSharedBase(_ candidates: [Candidate]) -> [LocatedSeries] {
        var specificSeries: [LocatedSeries] = []
        var rest: [Candidate] = []
        for matches in Dictionary(grouping: candidates, by: \.title.key).values {
            let series = matches[0].title.key == matches[0].base.key ? [] : makeSeries(from: matches, title: \.title)
            if series.isEmpty {
                rest.append(contentsOf: matches)
            } else {
                specificSeries.append(contentsOf: series)
            }
        }
        return specificSeries + makeSeries(from: rest, title: \.base)
    }

    private static func makeSeries(from candidates: [Candidate], title: KeyPath<Candidate, Title>) -> [LocatedSeries] {
        let starts = candidates.lazy.filter { $0.part.number == 1 }.prefix(2).count
        let runs = starts < 2 ? [candidates] : splitAtRestarts(candidates)

        return runs.compactMap { run in
            let byPart = Dictionary(grouping: run, by: \.part.number)
            let ordered = byPart.values.compactMap { $0.count == 1 ? $0.first : nil }
                .sorted { $0.part.number < $1.part.number }
            guard ordered.count >= 2,
                  let first = ordered.first,
                  let firstIndex = ordered.map(\.index).min() else { return nil }
            return (firstIndex, EpisodeSeries(title: first[keyPath: title].text, parts: ordered.map(\.part)))
        }
    }

    private static func splitAtRestarts(_ candidates: [Candidate]) -> [[Candidate]] {
        // Publication dates establish chronology when all are available. For ties or
        // incomplete dates, feeds are assumed to list the newest episodes first.
        let useDates = candidates.allSatisfy { $0.part.episode.published != nil }
        let chronological = candidates.sorted {
            if useDates,
               let lhs = $0.part.episode.published,
               let rhs = $1.part.episode.published,
               lhs != rhs {
                return lhs < rhs
            }
            return $0.index > $1.index
        }

        var runs: [[Candidate]] = []
        for candidate in chronological {
            if candidate.part.number == 1 { runs.append([]) }
            if !runs.isEmpty { runs[runs.count - 1].append(candidate) }
        }
        return runs
    }

    private struct TitleParser {
        private let episodeNumber = /^[0-9]+\.\s+/
        private let partInParentheses = /\s*\((?i:part|teil)\s+([0-9]+)(?:\s*,\s*([^()]+))?\)$/
        private let trailingPart = /(?:\s*[:,–—-]\s*|\s+)(?i:part|teil)\s+([0-9]+)$/
        private let bonusPrefix = /^(?i:bonus)\b/
        private let bonusTag = /(?i:\[bonus\]|\(bonus\))/

        func candidate(for episode: Episode, at index: Int) -> Candidate? {
            var text = episode.title.trimmingCharacters(in: .whitespacesAndNewlines)[...]
            if let prefix = text.prefixMatch(of: episodeNumber) {
                text = text[prefix.range.upperBound...]
            }

            let number: Int?
            let label: Substring?
            let heading: String
            if let part = text.firstMatch(of: partInParentheses) {
                number = Int(part.1)
                label = part.2
                heading = normalizedWhitespace(text[..<part.range.lowerBound])
            } else if let part = text.firstMatch(of: trailingPart) {
                number = Int(part.1)
                label = nil
                heading = normalizedWhitespace(text[..<part.range.lowerBound])
            } else {
                return nil
            }

            guard let number, number > 0, !heading.isEmpty, !heading.contains(bonusTag),
                  heading.prefixMatch(of: bonusPrefix) == nil else { return nil }
            let components = heading.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            if components.count == 2, normalizedWhitespace(components[1]).prefixMatch(of: bonusPrefix) != nil {
                return nil
            }

            let title: Title
            let base: Title
            if let label {
                let titleText = normalizedWhitespace(label)
                guard !titleText.isEmpty else { return nil }
                title = Title(titleText)
                base = title
            } else {
                title = Title(heading)
                let prefix = components.first.map(normalizedWhitespace) ?? ""
                base = prefix.isEmpty || prefix == heading ? title : Title(prefix)
            }
            return Candidate(part: Part(number: number, episode: episode), index: index, title: title, base: base)
        }

        private func normalizedWhitespace(_ text: Substring) -> String {
            text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
    }
}
