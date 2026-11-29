// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Observation

nonisolated struct Episode: Codable, Equatable, Identifiable, Sendable {
    let id: String
    var title: String
    var summary: String
    var published: Date?
    var audioURL: URL
    var transcriptURLs: [URL]
    var hosts: [String]? = nil
    var author: String? = nil
}

struct Podcast: Codable, Equatable, Identifiable {
    let id: UUID
    let address: URL
    var redirectAddress: URL?
    var alternateAddresses: Set<URL>?
    var mergedPodcastIDs: Set<ID>?
    var title: String
    var episodes: [Episode]
    var description: String? = nil
    var author: String? = nil
    var hosts: [String]? = nil

    var addresses: Set<URL> {
        (alternateAddresses ?? []).union([address, redirectAddress].compactMap { $0 })
    }

    func includes(_ id: ID) -> Bool {
        self.id == id || mergedPodcastIDs?.contains(id) == true
    }
}

struct EpisodeKey: Codable, Hashable {
    let podcastID: Podcast.ID
    let episodeID: Episode.ID
}

nonisolated enum FeedImportError: LocalizedError, Equatable {
    case invalidAddress, network, invalidFeed, noEpisodes

    var errorDescription: String? {
        switch self {
        case .invalidAddress: "Enter a valid HTTP or HTTPS feed address."
        case .network: "The feed could not be downloaded. Check the address and your connection, then try again."
        case .invalidFeed: "This address did not return a valid RSS or Atom feed."
        case .noEpisodes: "This feed does not contain any playable audio episodes."
        }
    }
}

nonisolated struct FeedClient: Sendable {
    let fetch: @Sendable (URL) async throws -> (Data, URL)

    static let live = FeedClient { address in
        #if DEBUG
        if let fixture = HistoricalAnalysisUITestFixture.feed(at: address) { return (fixture, address) }
        #endif
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 45
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: requestAddress(for: address))
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw FeedImportError.network
        }
        return (data, response.url ?? address)
    }

    private static func requestAddress(for address: URL) -> URL {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if address.absoluteString == "https://example.invalid/storytime-ui-test",
           let profile = environment["STORYTIME_UI_TEST_PROFILE"], UUID(uuidString: profile) != nil,
           let supplied = environment["STORYTIME_PUBLIC_FEED"], let url = URL(string: supplied),
           url.scheme == "https", url.host() != nil {
            return url
        }
        #endif
        return address
    }

    @concurrent func read(_ address: URL) async throws -> (ParsedFeed, URL) {
        let data: Data
        let base: URL
        do {
            (data, base) = try await fetch(address)
        } catch {
            try Task.checkCancellation()
            throw FeedImportError.network
        }
        return (try FeedParser.parse(data, baseURL: base), base)
    }
}

@Observable final class Library {
    private struct AppliedImport {
        let generation: Int
        let podcastID: Podcast.ID
    }

    private struct Listening: Codable {
        var lastEpisode: EpisodeKey?
        var positions: [EpisodeKey: TimeInterval] = [:]
        var completed: Set<EpisodeKey>?
        var queue: [EpisodeKey]?
        var recent: [EpisodeKey]?
    }

    private(set) var podcasts: [Podcast] = []
    private(set) var storageMessage: String?
    var lastEpisode: EpisodeKey? { listening.lastEpisode.map(canonicalEpisodeKey(for:)) }
    var completedEpisodes: Set<EpisodeKey> {
        Set((listening.completed ?? []).map(canonicalEpisodeKey(for:)))
    }
    var playbackQueue: [EpisodeKey] { (listening.queue ?? []).map(canonicalEpisodeKey(for:)) }
    private var listening = Listening()
    private let directory: URL?
    var analysisDirectory: URL? { directory }
    private var canWriteLibrary = true
    private var canWriteListening = true
    private var listeningNeedsSave = false
    private var importGeneration = 0
    private var appliedImports: [URL: AppliedImport] = [:]

    convenience init() {
        self.init(directory: URL.applicationSupportDirectory.appending(path: "StoryTime", directoryHint: .isDirectory))
    }

    init(directory: URL?) {
        self.directory = directory
        guard let directory else { return }
        do {
            podcasts = try Self.load([Podcast].self, from: "Library.json", in: directory) ?? []
        } catch {
            canWriteLibrary = false
            storageMessage = "The saved podcast library could not be opened."
        }
        do {
            listening = try Self.load(Listening.self, from: "Listening.json", in: directory) ?? Listening()
        } catch {
            canWriteListening = false
            storageMessage = "The saved listening positions could not be opened."
        }
    }

    func podcast(for id: Podcast.ID) -> Podcast? {
        podcasts.first { $0.includes(id) }
    }

    func canonicalEpisodeKey(for key: EpisodeKey) -> EpisodeKey {
        EpisodeKey(podcastID: podcast(for: key.podcastID)?.id ?? key.podcastID, episodeID: key.episodeID)
    }

    func episode(for key: EpisodeKey) -> Episode? {
        podcast(for: key.podcastID)?.episodes.first { $0.id == key.episodeID }
    }

    func position(for key: EpisodeKey) -> TimeInterval {
        let canonical = canonicalEpisodeKey(for: key)
        if let previous = listening.lastEpisode, canonicalEpisodeKey(for: previous) == canonical,
           let latest = listening.positions[previous] { return latest }
        if let position = listening.positions[canonical] { return position }
        let merged = podcast(for: canonical.podcastID)?.mergedPodcastIDs ?? []
        return merged.compactMap {
            listening.positions[EpisodeKey(podcastID: $0, episodeID: key.episodeID)]
        }.max() ?? 0
    }

    func remember(_ key: EpisodeKey, at position: TimeInterval) {
        let key = canonicalEpisodeKey(for: key)
        guard position.isFinite, position >= 0 else { return }
        if listening.lastEpisode != key {
            var recent = listening.recent ?? []
            if let previous = listening.lastEpisode, recent.isEmpty {
                recent.append(previous)
            }
            recent.removeAll { canonicalEpisodeKey(for: $0) == key }
            recent.insert(key, at: 0)
            listening.recent = recent
            listening.lastEpisode = key
            listeningNeedsSave = true
        }
        if listening.positions[key] != position {
            listening.positions[key] = position
            listeningNeedsSave = true
        }
        persistListening()
    }

    func latestUnfinishedEpisode(in parts: [EpisodeKey]) -> EpisodeKey? {
        let available = Set(parts).subtracting(completedEpisodes)
        let recent = listening.recent ?? [lastEpisode].compactMap { $0 }
        return recent.lazy.map(canonicalEpisodeKey(for:)).first(where: available.contains) ??
            parts.last { available.contains($0) && position(for: $0) > 0 }
    }

    func setCompleted(_ key: EpisodeKey, completed: Bool) {
        let key = canonicalEpisodeKey(for: key)
        var finished = completedEpisodes
        if completed { finished.insert(key) } else { finished.remove(key) }
        guard finished != completedEpisodes else { return }
        listening.completed = finished
        listeningNeedsSave = true
        persistListening()
    }

    func setPlaybackQueue(_ parts: [EpisodeKey]) {
        guard parts != playbackQueue else { return }
        listening.queue = parts
        listeningNeedsSave = true
        persistListening()
    }

    private func persistListening() {
        guard listeningNeedsSave, canWriteListening else { return }
        do {
            try persist(listening, as: "Listening.json")
            listeningNeedsSave = false
        } catch {
            storageMessage = "The listening position could not be saved."
        }
    }

    @discardableResult
    func importFeed(_ input: String, client: FeedClient = .live) async throws -> Podcast.ID {
        guard let address = URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = address.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = address.host(), !host.isEmpty else { throw FeedImportError.invalidAddress }

        importGeneration += 1
        let generation = importGeneration
        let (feed, base) = try await client.read(address)
        try Task.checkCancellation()
        if let newer = [appliedImports[address], appliedImports[base]].compactMap({ $0 })
            .filter({ $0.generation > generation }).max(by: { $0.generation < $1.generation }) {
            return podcast(for: newer.podcastID)?.id ?? newer.podcastID
        }
        let id = try merge(feed, address: address, redirectAddress: base == address ? nil : base)
        let applied = AppliedImport(generation: generation, podcastID: id)
        appliedImports[address] = applied
        appliedImports[base] = applied
        return id
    }

    @discardableResult
    func merge(_ feed: ParsedFeed, address: URL, redirectAddress: URL? = nil) throws -> Podcast.ID {
        guard canWriteLibrary else { throw CocoaError(.fileWriteUnknown) }
        let addresses = Set([address, redirectAddress].compactMap { $0 })
        let matching = podcasts.filter { !$0.addresses.isDisjoint(with: addresses) }
        var podcast = matching.first ??
            Podcast(id: UUID(), address: address, title: feed.title, episodes: [])
        podcast.title = feed.title
        podcast.description = feed.description
        podcast.author = feed.author
        podcast.hosts = feed.hosts
        if let redirectAddress { podcast.redirectAddress = redirectAddress }
        podcast.alternateAddresses = matching.reduce(addresses) { $0.union($1.addresses) }
            .subtracting([podcast.address])
        podcast.mergedPodcastIDs = matching.reduce(into: Set<Podcast.ID>()) { ids, match in
            ids.insert(match.id)
            ids.formUnion(match.mergedPodcastIDs ?? [])
        }.subtracting([podcast.id])
        var seen = Set<Episode.ID>()
        podcast.episodes = (feed.episodes + matching.flatMap(\.episodes)).filter { seen.insert($0.id).inserted }
        let merged = podcast.mergedPodcastIDs ?? []
        var updated = podcasts.filter { !merged.contains($0.id) }
        if let index = updated.firstIndex(where: { $0.id == podcast.id }) {
            updated[index] = podcast
        } else {
            updated.append(podcast)
        }
        try persist(updated, as: "Library.json")
        podcasts = updated
        return podcast.id
    }

    private func persist<Value: Encodable>(_ value: Value, as filename: String) throws {
        guard let directory else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appending(path: filename), options: .atomic)
    }

    private static func load<Value: Decodable>(_ type: Value.Type, from filename: String, in directory: URL) throws -> Value? {
        do {
            let data = try Data(contentsOf: directory.appending(path: filename))
            return try JSONDecoder().decode(type, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }
}
