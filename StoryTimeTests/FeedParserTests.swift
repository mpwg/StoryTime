// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import Testing
@testable import StoryTime

struct FeedParserTests {
    @Test func importsRSSEpisodeMetadata() throws {
        let feed = try parse("""
            <rss version="2.0" xmlns:captions="https://podcastindex.org/namespace/1.0">
              <channel>
                <title>Geschichte &amp; Geschichten</title>
                <item>
                  <title>Die Überfahrt</title>
                  <description><![CDATA[Schiffe und Küsten]]></description>
                  <guid isPermaLink="false"> voyage-1 </guid>
                  <pubDate>Mon, 01 Jan 2024 01:00:00 +0100</pubDate>
                  <enclosure url="audio/voyage.mp3" type="audio/mpeg" length="100" />
                  <captions:transcript url="/transcripts/voyage.vtt" type="text/vtt" />
                  <captions:transcript url="texts/voyage.txt" type="text/plain" />
                  <captions:transcript url="/transcripts/voyage.vtt" type="text/vtt" />
                </item>
              </channel>
            </rss>
            """)

        #expect(feed.title == "Geschichte & Geschichten")
        #expect(feed.episodes.count == 1)
        let episode = try #require(feed.episodes.first)
        #expect(episode.title == "Die Überfahrt")
        #expect(episode.summary == "Schiffe und Küsten")
        #expect(episode.id == "voyage-1")
        #expect(episode.published == Date(timeIntervalSince1970: 1_704_067_200))
        #expect(episode.audioURL.absoluteString == "https://example.test/feeds/audio/voyage.mp3")
        #expect(episode.transcriptURLs.map(\.absoluteString) == [
            "https://example.test/transcripts/voyage.vtt",
            "https://example.test/feeds/texts/voyage.txt",
        ])
    }

    @Test func importsRSSShowContextAndEpisodeHostOverrides() throws {
        let feed = try parse("""
            <rss xmlns:people="https://podcastindex.org/namespace/1.0"
                 xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
              <channel>
                <title>Field Notes</title>
                <description>Voices from the archive with Avery Park and Morgan Lee.</description>
                <itunes:author>The Archive Studio</itunes:author>
                <people:person>Avery Park</people:person>
                <people:person role="Co-Host">Morgan Lee</people:person>
                <people:person role="guest">Drew Bell</people:person>
                <item><guid>regular</guid><enclosure url="regular.mp3" /></item>
                <item>
                  <guid>guest-host</guid><enclosure url="guest.mp3" />
                  <itunes:author>Robin Ellis and Taylor Jones</itunes:author>
                  <people:person role="Host">Robin Ellis</people:person>
                  <people:person role="guest">Taylor Jones</people:person>
                </item>
                <item>
                  <guid>guest-only</guid><enclosure url="guest-only.mp3" />
                  <people:person role="guest">Taylor Jones</people:person>
                </item>
              </channel>
            </rss>
            """)

        #expect(feed.description == "Voices from the archive with Avery Park and Morgan Lee.")
        #expect(feed.author == "The Archive Studio")
        #expect(feed.hosts == ["Avery Park", "Morgan Lee"])
        #expect(feed.episodes.map(\.hosts) == [nil, ["Robin Ellis"], []])
        #expect(feed.episodes.map(\.author) == [nil, "Robin Ellis and Taylor Jones", nil])
    }

    @Test func importsNamespacedAtomWithScopedBaseURL() throws {
        let feed = try parse("""
            <a:feed xmlns:a="http://www.w3.org/2005/Atom" xml:base="https://media.example.test/archive/">
              <a:title>Chronik</a:title>
              <a:subtitle>Avery Park presents stories from the coast.</a:subtitle>
              <a:author><a:name>The Archive Studio</a:name><a:email>studio@example.test</a:email></a:author>
              <a:author><a:name>Avery Park</a:name></a:author>
              <a:entry xml:base="voyages/">
                <a:title>Überfahrt</a:title>
                <a:id>urn:episode:voyage</a:id>
                <a:author><a:name>Avery Park</a:name></a:author>
                <a:author><a:name>Morgan Lee</a:name></a:author>
                <a:updated>2024-01-02T00:00:00Z</a:updated>
                <a:published>2024-01-01T01:00:00.500+01:00</a:published>
                <a:summary type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml">Vom <em>Hafen</em> zur Küste</div></a:summary>
                <a:link rel="alternate" href="index.html" />
                <a:link rel="enclosure" href="cover.jpg" type="image/jpeg" />
                <a:link rel="enclosure" href="voyage.m4a" type="audio/mp4" xml:base="parts/" />
              </a:entry>
              <a:entry>
                <a:title>Rückfahrt</a:title>
                <a:id>urn:episode:return</a:id>
                <a:source><a:author><a:name>Robin Ellis</a:name></a:author></a:source>
                <a:updated>2024-01-01T00:00:00Z</a:updated>
                <a:content>Die Rückfahrt beginnt</a:content>
                <a:link rel="enclosure" href="return.mp3" />
              </a:entry>
            </a:feed>
            """)

        #expect(feed.title == "Chronik")
        #expect(feed.description == "Avery Park presents stories from the coast.")
        #expect(feed.author == "The Archive Studio, Avery Park")
        #expect(feed.episodes.map(\.id) == ["urn:episode:voyage", "urn:episode:return"])
        let voyage = try #require(feed.episodes.first)
        #expect(voyage.author == "Avery Park, Morgan Lee")
        #expect(voyage.summary == "Vom Hafen zur Küste")
        #expect(voyage.published == Date(timeIntervalSince1970: 1_704_067_200.5))
        #expect(voyage.audioURL.absoluteString == "https://media.example.test/archive/voyages/parts/voyage.m4a")
        let returnTrip = try #require(feed.episodes.last)
        #expect(returnTrip.author == "Robin Ellis")
        #expect(returnTrip.summary == "Die Rückfahrt beginnt")
        #expect(returnTrip.published == Date(timeIntervalSince1970: 1_704_067_200))
        #expect(returnTrip.audioURL.absoluteString == "https://media.example.test/archive/return.mp3")
    }

    @Test func usesResolvedAudioURLWhenIdentifierIsMissing() throws {
        let feed = try parse("""
            <rss><channel><title>Chronik</title>
              <item><title>Eine Folge</title><enclosure url="episode.mp3" /></item>
              <item><title>Dieselbe Folge</title><guid> </guid><enclosure url="/feeds/episode.mp3" /></item>
            </channel></rss>
            """)

        #expect(feed.episodes.map(\.id) == ["https://example.test/feeds/episode.mp3"])
    }

    @Test func episodeIdentitySurvivesMediaURLChanges() throws {
        let previous = try parse("""
            <rss><channel><title>Chronik</title>
              <item><guid>episode-1</guid><enclosure url="old.mp3" /></item>
            </channel></rss>
            """)
        let current = try parse("""
            <rss><channel><title>Chronik</title>
              <item><guid>episode-1</guid><enclosure url="new.mp3" /></item>
            </channel></rss>
            """)

        let previousEpisode = try #require(previous.episodes.first)
        let currentEpisode = try #require(current.episodes.first)
        #expect(previousEpisode.id == currentEpisode.id)
        #expect(previousEpisode.audioURL != currentEpisode.audioURL)
    }

    @Test func ignoresForeignElementsAndUnplayableMedia() throws {
        let feed = try parse("""
            <rss xmlns:foreign="urn:example:foreign"><channel><title>Chronik</title>
              <foreign:item><enclosure url="hidden.mp3" type="audio/mpeg" /></foreign:item>
              <item><title>Nur Text</title><link>https://example.test/article</link></item>
              <item><title>Video</title><enclosure url="video.mp4" type="video/mp4" /></item>
              <item><title>Lokaler Pfad</title><enclosure url="file:///records/episode.mp3" type="audio/mpeg" /></item>
              <item>
                <title>Audio</title>
                <pubDate>Kein Datum</pubDate>
                <enclosure url="https://example.test/media?id=1&amp;quality=high" type="audio/mpeg" />
                <foreign:transcript url="wrong.vtt" type="text/vtt" />
              </item>
            </channel></rss>
            """)

        #expect(feed.episodes.map(\.title) == ["Audio"])
        let episode = try #require(feed.episodes.first)
        #expect(episode.published == nil)
        #expect(episode.audioURL.absoluteString == "https://example.test/media?id=1&quality=high")
        #expect(episode.transcriptURLs.isEmpty)
    }

    @Test func importsRSSDescriptionFallbacks() throws {
        let feed = try parse("""
            <rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:content="http://purl.org/rss/1.0/modules/content/">
              <channel><title>Chronik</title>
                <item>
                  <title>Eine Folge</title>
                  <itunes:summary>Eine iTunes-Zusammenfassung</itunes:summary>
                  <enclosure url="one.mp3" type="application/octet-stream" />
                </item>
                <item>
                  <title>Eine weitere Folge</title>
                  <description> </description>
                  <content:encoded><![CDATA[Eine Beschreibung]]></content:encoded>
                  <enclosure url="two.mp3" type="audio/mpeg" />
                </item>
              </channel>
            </rss>
            """)

        #expect(feed.episodes.map(\.summary) == ["Eine iTunes-Zusammenfassung", "Eine Beschreibung"])
    }

    @Test func importsDefaultAtomNamespace() throws {
        let feed = try parse("""
            <feed xmlns="http://www.w3.org/2005/Atom">
              <title>Chronik</title>
              <entry><id>urn:episode:one</id><link rel="enclosure" type="audio/mpeg" href="one.mp3" /></entry>
            </feed>
            """)

        #expect(feed.title == "Chronik")
        #expect(feed.episodes.map(\.id) == ["urn:episode:one"])
    }

    @Test(arguments: ["01 Jan 24 00:00 GMT", "Mon, 01 Jan 2024 00:00:00 UT", "31 Dec 2023 19:00:00 EST"])
    func acceptsRSSPublicationDateVariants(_ publication: String) throws {
        let feed = try parse("""
            <rss><channel><title>Chronik</title><item>
              <pubDate>\(publication)</pubDate>
              <enclosure url="episode.mp3" />
            </item></channel></rss>
            """)

        #expect(feed.episodes.first?.published == Date(timeIntervalSince1970: 1_704_067_200))
    }

    @Test(arguments: [
        "<rss><channel>",
        "<html><title>Website</title></html>",
        "<rss><item /></rss>",
        "<rss><channel><item><enclosure url=\"episode.mp3\" /></item></channel></rss>nach dem Dokument",
    ])
    func rejectsMalformedOrUnrecognizedDocuments(_ xml: String) {
        #expect(throws: FeedImportError.invalidFeed) {
            try parse(xml)
        }
    }

    @Test func rejectsFeedWithoutAudioEpisodes() {
        #expect(throws: FeedImportError.noEpisodes) {
            try parse("<rss><channel><title>Chronik</title><item><title>Nur Text</title></item></channel></rss>")
        }
    }

    @Test func leavesExternalEntitiesUnresolved() throws {
        let externalText = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try Data("External fixture text".utf8).write(to: externalText)
        defer { try? FileManager.default.removeItem(at: externalText) }

        let feed = try parse("""
            <!DOCTYPE rss [<!ENTITY externalText SYSTEM "\(externalText.absoluteString)">]>
            <rss><channel><title>Chronik&externalText;</title>
              <item><enclosure url="episode.mp3" type="audio/mpeg" /></item>
            </channel></rss>
            """)

        #expect(feed.title == "Chronik")
    }

    private func parse(_ xml: String) throws -> ParsedFeed {
        let url = try #require(URL(string: "https://example.test/feeds/show.xml"))
        return try FeedParser.parse(Data(xml.utf8), baseURL: url)
    }
}
