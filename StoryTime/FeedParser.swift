// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

nonisolated struct ParsedFeed: Sendable {
    var title: String
    var episodes: [Episode]
    var description: String? = nil
    var author: String? = nil
    var hosts: [String]? = nil
}

nonisolated enum FeedParser {
    static func parse(_ data: Data, baseURL: URL) throws -> ParsedFeed {
        let reader = XMLFeedReader(baseURL: baseURL)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = reader

        guard parser.parse(), parser.parserError == nil, reader.isFeedDocument else {
            throw FeedImportError.invalidFeed
        }
        guard !reader.episodes.isEmpty else {
            throw FeedImportError.noEpisodes
        }
        return ParsedFeed(title: reader.title ?? "Untitled Podcast", episodes: reader.episodes,
                          description: reader.feedDescription, author: reader.feedAuthor,
                          hosts: reader.feedHosts.isEmpty ? nil : reader.feedHosts)
    }
}

private nonisolated final class XMLFeedReader: NSObject, XMLParserDelegate {
    private static let atomNamespace = "http://www.w3.org/2005/Atom"
    private static let podcastNamespace = "https://podcastindex.org/namespace/1.0"
    private static let iTunesNamespace = "http://www.itunes.com/dtds/podcast-1.0.dtd"
    private static let contentNamespace = "http://purl.org/rss/1.0/modules/content/"
    private static let audioExtensions: Set<String> = [
        "aac", "aif", "aiff", "caf", "flac", "m4a", "m4b", "mp3", "oga", "ogg", "opus", "wav",
    ]

    private enum ElementKind {
        case rss, channel, item, atom, feedAuthor, entry, entryAuthor, entrySource, sourceAuthor, other
    }

    private struct Element {
        var kind: ElementKind
        let baseURL: URL
    }

    private enum TextField {
        case feedTitle, feedDescription, feedSummary, feedAuthor, feedHost
        case title, identifier, summary, iTunesSummary, content, published, updated, author, sourceAuthor, host, otherPerson
    }

    private struct TextCapture {
        let field: TextField
        let depth: Int
        var text = ""
    }

    private struct EpisodeDraft {
        var text: [TextField: String] = [:]
        var audioURL: URL?
        var transcriptURLs: [URL] = []
        var hosts: [String]?
        var authors: [String] = []
        var sourceAuthors: [String] = []

        var author: String? {
            let credits = authors.isEmpty ? sourceAuthors : authors
            return credits.isEmpty ? nil : credits.joined(separator: ", ")
        }
    }

    private(set) var title: String?
    var feedDescription: String? { feedText[.feedDescription] ?? feedText[.feedSummary] }
    var feedAuthor: String? { feedAuthors.isEmpty ? nil : feedAuthors.joined(separator: ", ") }
    private(set) var feedHosts: [String] = []
    private(set) var episodes: [Episode] = []
    private(set) var isFeedDocument = false
    private let baseURL: URL
    private var elements: [Element] = []
    private var capture: TextCapture?
    private var feedText: [TextField: String] = [:]
    private var feedAuthors: [String] = []
    private var episode = EpisodeDraft()
    private var episodeIDs: Set<String> = []
    private lazy var rssDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    init(baseURL: URL) {
        self.baseURL = baseURL
    }

    func parser(
        _ parser: XMLParser,
        didStartElement name: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String]
    ) {
        let parent = elements.last
        let inheritedBase = parent?.baseURL ?? baseURL
        let elementBase = Self.webURL(attributes["xml:base"], relativeTo: inheritedBase) ?? inheritedBase
        let namespace = namespaceURI ?? ""
        var element = Element(kind: .other, baseURL: elementBase)

        switch (parent?.kind, namespace, name) {
        case (nil, "", "rss"):
            element.kind = .rss
        case (.rss, "", "channel"):
            element.kind = .channel
            isFeedDocument = true
        case (nil, Self.atomNamespace, "feed"):
            element.kind = .atom
            isFeedDocument = true
        case (.channel, "", "item"):
            element.kind = .item
            episode = EpisodeDraft()
        case (.atom, Self.atomNamespace, "entry"):
            element.kind = .entry
            episode = EpisodeDraft()
        case (.channel, "", "title"), (.atom, Self.atomNamespace, "title"):
            captureText(.feedTitle)
        case (.channel, "", "description"), (.atom, Self.atomNamespace, "subtitle"):
            captureText(.feedDescription)
        case (.channel, Self.iTunesNamespace, "summary"):
            captureText(.feedSummary)
        case (.channel, Self.iTunesNamespace, "author"), (.feedAuthor, Self.atomNamespace, "name"):
            captureText(.feedAuthor)
        case (.atom, Self.atomNamespace, "author"):
            element.kind = .feedAuthor
        case (.entry, Self.atomNamespace, "author"):
            element.kind = .entryAuthor
        case (.entryAuthor, Self.atomNamespace, "name"):
            captureText(.author)
        case (.entry, Self.atomNamespace, "source"):
            element.kind = .entrySource
        case (.entrySource, Self.atomNamespace, "author"):
            element.kind = .sourceAuthor
        case (.sourceAuthor, Self.atomNamespace, "name"):
            captureText(.sourceAuthor)
        case (.channel, Self.podcastNamespace, "person"), (.atom, Self.podcastNamespace, "person"):
            if Self.isHost(attributes) { captureText(.feedHost) }
        case (.item, _, _):
            readEpisodeField(.item, name: name, namespace: namespace, attributes: attributes, base: elementBase)
        case (.entry, _, _):
            readEpisodeField(.entry, name: name, namespace: namespace, attributes: attributes, base: elementBase)
        default:
            break
        }

        elements.append(element)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        capture?.text.append(string)
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        capture?.text.append(String(decoding: data, as: UTF8.self))
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if let capture, capture.depth == elements.count {
            let text = capture.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                switch capture.field {
                case .feedTitle: title = text
                case .feedDescription, .feedSummary: feedText[capture.field] = text
                case .feedAuthor:
                    if !feedAuthors.contains(text) { feedAuthors.append(text) }
                case .author:
                    if !episode.authors.contains(text) { episode.authors.append(text) }
                case .sourceAuthor:
                    if !episode.sourceAuthors.contains(text) { episode.sourceAuthors.append(text) }
                case .feedHost:
                    if !feedHosts.contains(text) { feedHosts.append(text) }
                case .host:
                    var hosts = episode.hosts ?? []
                    if !hosts.contains(text) { hosts.append(text) }
                    episode.hosts = hosts
                case .otherPerson:
                    if episode.hosts == nil { episode.hosts = [] }
                default: episode.text[capture.field] = text
                }
            }
            self.capture = nil
        }

        switch elements.popLast()?.kind {
        case .item:
            finishEpisode(published: episode.text[.published].flatMap(rssDate))
        case .entry:
            let published = episode.text[.published].flatMap(Self.atomDate)
                ?? episode.text[.updated].flatMap(Self.atomDate)
            finishEpisode(published: published)
        default:
            break
        }
    }

    private func captureText(_ field: TextField) {
        capture = TextCapture(field: field, depth: elements.count + 1)
    }

    private func readEpisodeField(
        _ container: ElementKind,
        name: String,
        namespace: String,
        attributes: [String: String],
        base: URL
    ) {
        switch (container, namespace, name) {
        case (.item, "", "title"), (.entry, Self.atomNamespace, "title"):
            captureText(.title)
        case (.item, "", "guid"), (.entry, Self.atomNamespace, "id"):
            captureText(.identifier)
        case (.item, "", "description"), (.entry, Self.atomNamespace, "summary"):
            captureText(.summary)
        case (.item, Self.iTunesNamespace, "summary"):
            captureText(.iTunesSummary)
        case (.item, Self.iTunesNamespace, "author"):
            captureText(.author)
        case (.item, Self.contentNamespace, "encoded"):
            captureText(.content)
        case (.entry, Self.atomNamespace, "content") where attributes["src"] == nil:
            let type = attributes["type"] ?? "text"
            if ["text", "html", "xhtml"].contains(type) || type.hasPrefix("text/") {
                captureText(.content)
            }
        case (.item, "", "pubDate"), (.entry, Self.atomNamespace, "published"):
            captureText(.published)
        case (.entry, Self.atomNamespace, "updated"):
            captureText(.updated)
        case (.item, "", "enclosure"):
            readAudio(attributes["url"], type: attributes["type"], base: base)
        case (.entry, Self.atomNamespace, "link") where attributes["rel"] == "enclosure":
            readAudio(attributes["href"], type: attributes["type"], base: base)
        case (_, Self.podcastNamespace, "person"):
            captureText(Self.isHost(attributes) ? .host : .otherPerson)
        case (_, Self.podcastNamespace, "transcript"):
            if let url = Self.webURL(attributes["url"], relativeTo: base), !episode.transcriptURLs.contains(url) {
                episode.transcriptURLs.append(url)
            }
        default:
            break
        }
    }

    private static func isHost(_ attributes: [String: String]) -> Bool {
        let group = (attributes["group"] ?? "cast").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let role = (attributes["role"] ?? "host").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return group == "cast" && ["host", "co-host", "cohost"].contains(role)
    }

    private func readAudio(_ value: String?, type: String?, base: URL) {
        guard episode.audioURL == nil, let url = Self.webURL(value, relativeTo: base) else { return }
        let mediaType = type?.split(separator: ";", maxSplits: 1).first?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let hasAudioExtension = Self.audioExtensions.contains(url.pathExtension.lowercased())
        let isGenericType = ["", "application/octet-stream", "binary/octet-stream", "application/ogg"].contains(mediaType)
        if mediaType.hasPrefix("audio/") || (isGenericType && hasAudioExtension) {
            episode.audioURL = url
        }
    }

    private func finishEpisode(published: Date?) {
        guard let url = episode.audioURL else { return }
        let id = episode.text[.identifier] ?? url.absoluteString
        guard episodeIDs.insert(id).inserted else { return }

        episodes.append(Episode(
            id: id,
            title: episode.text[.title] ?? "Untitled Episode",
            summary: episode.text[.summary] ?? episode.text[.iTunesSummary] ?? episode.text[.content] ?? "",
            published: published,
            audioURL: url,
            transcriptURLs: episode.transcriptURLs,
            hosts: episode.hosts,
            author: episode.author
        ))
    }

    private static func webURL(_ value: String?, relativeTo base: URL) -> URL? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty,
              let url = URL(string: value, relativeTo: base)?.absoluteURL,
              let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme),
              let host = url.host(),
              !host.isEmpty else { return nil }
        return url
    }

    private func rssDate(_ text: String) -> Date? {
        for format in ["EEE, d MMM yy HH:mm:ss z", "d MMM yy HH:mm:ss z", "EEE, d MMM yy HH:mm z", "d MMM yy HH:mm z"] {
            rssDateFormatter.dateFormat = format
            if let date = rssDateFormatter.date(from: text) {
                return date
            }
        }
        return nil
    }

    private static func atomDate(_ text: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
            ?? (try? Date.ISO8601FormatStyle().parse(text))
    }
}
