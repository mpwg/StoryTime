import { expect, test } from "bun:test";
import { discoverFeedUrl, fetchMedia, importFeed, parseFeed } from "./rss";

test("liest RSS-Episoden und löst Medienlinks relativ zu xml:base auf", () => {
  const feed = parseFeed(`<?xml version="1.0"?>
    <rss xmlns:podcast="https://podcastindex.org/namespace/1.0">
      <channel xml:base="https://media.example.org/shows/">
        <title>Früher &amp; heute</title>
        <item xml:base="/stories/">
          <title>Die Überraschung</title><guid isPermaLink="false">story-01</guid>
          <description><![CDATA[Ein <b>spannendes</b> Abenteuer]]></description>
          <pubDate>Sun, 29 Nov 2026 09:30:00 +0100</pubDate>
          <link>episode-01</link>
          <enclosure type="video/mp4" url="trailer.mp4"/>
          <enclosure type="audio/mpeg" url="episode-01.mp3"/>
          <podcast:transcript type="text/vtt" url="de.vtt" language="de"/>
          <podcast:transcript type="application/json" url="../data/en.json" language="en"/>
        </item>
        <item><title>Zweite Folge</title><pubDate>unbekannt</pubDate></item>
      </channel>
    </rss>`, "https://example.org/feed.xml");

  expect(feed).toMatchObject({ url: "https://example.org/feed.xml", title: "Früher & heute" });
  expect(feed.episodes[0]).toEqual({
    id: "story-01",
    title: "Die Überraschung",
    description: "Ein <b>spannendes</b> Abenteuer",
    publishedAt: "2026-11-29T08:30:00.000Z",
    audioUrl: "https://media.example.org/stories/episode-01.mp3",
    episodeUrl: "https://media.example.org/stories/episode-01",
    transcripts: [
      { url: "https://media.example.org/stories/de.vtt", type: "text/vtt", language: "de" },
      { url: "https://media.example.org/data/en.json", type: "application/json", language: "en" },
    ],
  });
  expect(feed.episodes[1]).toMatchObject({ title: "Zweite Folge", publishedAt: null, audioUrl: null, episodeUrl: null, transcripts: [] });
});

test("liest Atom-Episoden mit Enclosure, Alternativlink und Podcast-Namespace", () => {
  const feed = parseFeed(`<feed xmlns="http://www.w3.org/2005/Atom" xmlns:p="https://podcastindex.org/namespace/1.0">
    <title>Hörgeschichten</title><entry><id>urn:story:1</id><title>Folge eins</title>
      <updated>2026-11-29T09:30:00Z</updated>
      <summary>Über das Hören</summary>
      <link href="/episode"/><link rel="enclosure" href="audio" type="audio/ogg"/>
      <p:transcript url="/transcript" type="text/plain"/>
    </entry></feed>`, "https://example.org/feeds/atom.xml");

  expect(feed.episodes).toEqual([{
    id: "urn:story:1", title: "Folge eins", publishedAt: "2026-11-29T09:30:00.000Z",
    description: "Über das Hören", episodeUrl: "https://example.org/episode",
    audioUrl: "https://example.org/feeds/audio", transcripts: [{ url: "https://example.org/transcript", type: "text/plain" }],
  }]);
});

test("berechnet denselben Ersatzschlüssel nach dem Umsortieren von Folgen", () => {
  const episodes = ["<item><title>Eins</title></item>", "<item><title>Zwei</title></item>"];
  const parse = (items: string[]) => parseFeed(`<rss><channel><title>StoryTime</title>${items.join("")}</channel></rss>`, "https://example.org/rss");
  expect(parse(episodes).episodes.map(({ id }) => id)).toEqual(parse(episodes.toReversed()).episodes.map(({ id }) => id).reverse());
  expect(new Set(parse(episodes).episodes.map(({ id }) => id)).size).toBe(2);
});

test("überspringt nicht öffentliche und aktive URLs innerhalb eines Feeds", () => {
  const feed = parseFeed(`<rss><channel><item>
    <link>javascript:alert(1)</link><enclosure type="audio/mpeg" url="http://127.0.0.1/episode.mp3"/>
    <podcast:transcript type="text/plain" url="https://user:pass@example.org/story"/>
  </item></channel></rss>`, "https://example.org/rss");
  expect(feed.episodes[0]).toMatchObject({ episodeUrl: null, audioUrl: null, transcripts: [] });
});

test("weist ungültige Feed-Dokumente zurück", () => {
  expect(() => parseFeed("<rss><channel></rss>", "https://example.org/rss")).toThrow();
  expect(() => parseFeed("<html></html>", "https://example.org/rss")).toThrow();
});

test("findet RSS-Autodiscovery im HTML-Kopf mit relativer URL und HTML-Entitäten", () => {
  const html = `<!doctype html><html><head>
    <!-- <link rel="alternate" type="application/rss+xml" href="/bad"> -->
    <link rel="alternate" type="text/html" href="/elsewhere">
    <link href='../rss?show=1&amp;lang=de' TYPE='Application/RSS+XML' rel='Alternate'>
    <base href="/shows/details/">
  </head><body></body></html>`;
  expect(discoverFeedUrl(html, "https://example.org/moved/index.html")).toBe("https://example.org/shows/rss?show=1&lang=de");
});

test("verwirft privaten Feed-Kandidaten und nimmt den nächsten öffentlichen", () => {
  const html = `<head><link rel=alternate type=application/rss+xml href="http://localhost/rss">
    <link rel=alternate type=application/atom+xml href="//example.net/atom"></head>`;
  expect(discoverFeedUrl(html, "https://example.org/podcast")).toBe("https://example.net/atom");
});

test("bevorzugt den ausdrücklich beschrifteten RSS-Link der Sendung vor dem Senderfeed", () => {
  const html = `<head><link rel="alternate" type="application/rss+xml" href="/master/feed"></head>
    <body><a href="https://podcasts.apple.com/us/podcast/designed-in-california/id6805068234">Apple Podcasts</a>
    <a href="/designed/feed" title="Subscribe via RSS"><img src="/rss.svg"></a></body>`;
  expect(discoverFeedUrl(html, "https://relay.fm/designed")).toBe("https://relay.fm/designed/feed");
});

test("erkennt einen beschrifteten RSS-Link mit sichtbarem Text und überspringt private Ziele", () => {
  const html = `<head><link rel="alternate" type="application/rss+xml" href="/master/feed"></head>
    <body><a aria-label="RSS" href="http://127.0.0.1/rss">Versteckt</a>
    <a href="/story/feed">Subscribe via <span>RSS</span></a></body>`;
  expect(discoverFeedUrl(html, "https://example.org/story")).toBe("https://example.org/story/feed");
});

test("findet bei fehlendem RSS-Link die Seite einer Sendung bei Apple Podcasts", () => {
  const html = `<body><a href="https://podcasts.apple.com.evil.example/gb/podcast/wrong/id123">Imitation</a>
    <a href="https://podcasts.apple.com/gb/new">Katalog</a>
    <a href="https://podcasts.apple.com/gb/podcast/the-rest-is-history/id1537788786">Apple Podcasts</a></body>`;
  expect(discoverFeedUrl(html, "https://therestishistory.com/")).toBe("https://podcasts.apple.com/gb/podcast/the-rest-is-history/id1537788786");
});

test("bevorzugt den öffentlich angekündigten RSS-Feed vor einem Apple-Podcasts-Link", () => {
  const html = `<head><link rel="alternate" type="application/rss+xml" href="/stories.xml"></head>
    <body><a href="https://podcasts.apple.com/gb/podcast/stories/id123">Apple Podcasts</a></body>`;
  expect(discoverFeedUrl(html, "https://example.org/stories")).toBe("https://example.org/stories.xml");
});

test.each([
  "file:///etc/passwd", "https://user:pass@example.org/rss", "http://localhost./rss",
  "http://foo.local/rss", "http://127.1/rss", "http://0x7f000001/rss", "http://10.0.0.1/rss",
  "http://169.254.169.254/rss", "http://100.64.17.5/rss", "http://172.16.0.1/rss",
  "http://192.168.0.1/rss", "http://198.18.0.1/rss", "http://[::1]/rss",
  "http://[::ffff:127.0.0.1]/rss", "http://[fc00::1]/rss", "http://[fe80::1]/rss",
])("blockiert die nicht öffentliche Adresse %s vor einem Netzwerkzugriff", async (url) => {
  await expect(importFeed(url)).rejects.toThrow(/öffentliche HTTP/);
  await expect(fetchMedia(url, 1024)).rejects.toThrow(/öffentliche HTTP/);
});

test("weist ungültige Größenlimits vor einem Netzwerkzugriff zurück", async () => {
  await expect(fetchMedia("https://example.org/audio.mp3", 0)).rejects.toThrow(/Größenlimit/);
});
