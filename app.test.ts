import { expect, test } from "bun:test";
import { createApp } from "./app";

const enc = new TextEncoder();

function feed(url: string) {
  const title = new URL(url).hostname;
  return {
    title, url,
    episodes: [{
      id: "episode", title: title + " Folge", description: "", publishedAt: "2026-01-01T00:00:00.000Z",
      episodeUrl: url, audioUrl: url + "/audio",
      transcripts: title === "one.example" ? [{ url: url + "/text", type: "text/vtt" }] : [],
    }],
  };
}

function setup() {
  const transcribed: string[] = [];
  const app = createApp({
    databasePath: ":memory:",
    importFeed: async (url) => feed(url),
    fetchMedia: async (url) => ({ bytes: enc.encode(url), contentType: "text/vtt" }),
    parseTranscript: () => [{ start: 15, end: 19, text: "Napoleon kam 1799 an die Macht." }],
    transcribeAudio: async (bytes) => {
      transcribed.push(new TextDecoder().decode(bytes));
      return [{ start: 30, end: 35, text: "Steve Jobs führte den iPod ein." }];
    },
    indexTranscript: (segments) => segments.map((segment) => ({
      ...segment, kind: "period" as const, label: "1799", yearStart: 1799, yearEnd: 1799, excerpt: segment.text,
    })),
    normalizeSearch: (text) => text.toLowerCase(),
  });
  const call = (route: string, data?: object) => app.fetch(new Request("http://localhost" + route, data
    ? { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(data) }
    : undefined));
  const add = async (name: string) => {
    const response = await call("/api/import", { url: "https://" + name + ".example" });
    expect(response.status).toBe(202);
    return (await response.json()).id as string;
  };
  const library = async (podcast: string, q = "") =>
    (await call("/api/library?" + new URLSearchParams({ podcast, q }))).json();
  return { app, call, add, library, transcribed };
}

test("imports once, prefers RSS transcript, falls back to speech and exposes search evidence", async () => {
  const { app, add, library, transcribed } = setup();
  const first = await add("one");
  expect(await add("one")).toBe(first);
  const second = await add("two");
  await app.idle();
  const history = await library(first, "napoleon");
  expect(history.episodes).toHaveLength(1);
  expect(history.episodes[0].hits[0].start).toBe(15);
  expect(history.episodes[0].periods[0].yearStart).toBe(1799);
  expect(history.episodes[0].transcriptSource).toBe("feed");
  expect((await library(first, "Steve Jobs")).episodes).toHaveLength(0);
  expect((await library(second, "Steve Jobs")).episodes[0].transcriptSource).toBe("generated");
  expect(transcribed).toEqual(["https://two.example/audio"]);
  app.close();
});

test("podcasts overlap only through an explicit direct relationship in either direction", async () => {
  const { app, call, add, library } = setup();
  const first = await add("one");
  const second = await add("two");
  const third = await add("three");
  await app.idle();
  expect((await library(first)).episodes).toHaveLength(1);
  await call("/api/relations", { podcast: first, related: second, linked: true });
  await call("/api/relations", { podcast: second, related: third, linked: true });
  expect((await library(first)).episodes.map((episode: { podcastId: string }) => episode.podcastId).sort())
    .toEqual([first, second].sort());
  expect((await library(second)).episodes).toHaveLength(3);
  await call("/api/relations", { podcast: second, related: first, linked: false });
  expect((await library(first)).episodes).toHaveLength(1);
  app.close();
});
