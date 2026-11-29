import { Database } from "bun:sqlite";
import type { Feed, FeedEpisode } from "./rss";
import type { IndexEntry } from "./indexing";
import type { Segment } from "./transcript";

type Dependencies = {
  databasePath: string;
  importFeed: (url: string) => Promise<Feed>;
  fetchMedia: (url: string, maxBytes: number) => Promise<{ bytes: Uint8Array; contentType: string }>;
  parseTranscript: (bytes: Uint8Array, type: string) => Segment[];
  transcribeAudio: (bytes: Uint8Array) => Promise<Segment[]>;
  indexTranscript: (segments: Segment[]) => IndexEntry[] | Promise<IndexEntry[]>;
  normalizeSearch: (text: string) => string;
};

type Podcast = { id: string; title: string; url: string };
type Status = "queued" | "working" | "ready" | "failed";
type EpisodeRow = {
  id: string; podcastId: string; payload: string; status: Status; segments: string;
  entries: string; error: string | null; transcriptSource: "feed" | "generated" | null;
};
const maxTranscriptBytes = 8 * 1024 * 1024;
const maxAudioBytes = 200 * 1024 * 1024;
const stableId = (value: string) => new Bun.CryptoHasher("sha256").update(value).digest("hex").slice(0, 24);
const errorText = (error: unknown) => error instanceof Error ? error.message : "Unbekannter Fehler.";

export function createApp(deps: Dependencies) {
  const db = new Database(deps.databasePath, { create: true, strict: true });
  db.exec("PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;");
  db.exec("CREATE TABLE IF NOT EXISTS podcasts (id TEXT PRIMARY KEY, title TEXT NOT NULL, url TEXT NOT NULL UNIQUE)");
  db.exec(`CREATE TABLE IF NOT EXISTS episodes (
    id TEXT PRIMARY KEY, podcastId TEXT NOT NULL REFERENCES podcasts(id), payload TEXT NOT NULL,
    publishedAt TEXT, status TEXT NOT NULL DEFAULT 'queued', segments TEXT NOT NULL DEFAULT '[]',
    entries TEXT NOT NULL DEFAULT '[]', error TEXT, transcriptSource TEXT
  )`);
  db.exec("CREATE INDEX IF NOT EXISTS episode_queue ON episodes(status, publishedAt DESC)");
  db.exec("CREATE INDEX IF NOT EXISTS episode_podcast ON episodes(podcastId)");
  db.exec(`CREATE TABLE IF NOT EXISTS relations (
    a TEXT NOT NULL REFERENCES podcasts(id), b TEXT NOT NULL REFERENCES podcasts(id), PRIMARY KEY (a, b)
  )`);
  db.exec("UPDATE episodes SET status = 'queued' WHERE status = 'working'");

  const saveFeed = db.transaction((feed: Feed) => {
    const id = stableId(feed.url);
    db.run("INSERT INTO podcasts VALUES (?, ?, ?) ON CONFLICT(id) DO UPDATE SET title = excluded.title", [id, feed.title, feed.url]);
    for (const episode of feed.episodes) {
      db.run(`INSERT INTO episodes (id, podcastId, payload, publishedAt) VALUES (?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET payload = excluded.payload, publishedAt = excluded.publishedAt`,
      [stableId(id + "\n" + episode.id), id, JSON.stringify(episode), episode.publishedAt]);
    }
    return id;
  });

  async function buildTranscript(episode: FeedEpisode) {
    for (const candidate of episode.transcripts) {
      try {
        const resource = await deps.fetchMedia(candidate.url, maxTranscriptBytes);
        const segments = deps.parseTranscript(resource.bytes, candidate.type || resource.contentType);
        if (segments.some((segment) => segment.text.trim())) return { segments, source: "feed" };
      } catch {
        // Try the other transcript formats before generating from audio.
      }
    }
    if (!episode.audioUrl) throw new Error("Die Folge hat weder ein lesbares Transkript noch eine Audio-URL.");
    const audio = await deps.fetchMedia(episode.audioUrl, maxAudioBytes);
    const segments = await deps.transcribeAudio(audio.bytes);
    if (!segments.some((segment) => segment.text.trim())) throw new Error("In der Audiodatei wurde keine Sprache erkannt.");
    return { segments, source: "generated" };
  }

  let worker: Promise<void> | undefined;

  function startWorker() {
    if (worker) return;
    worker = Promise.resolve().then(async () => {
      while (true) {
        const row = db.query<EpisodeRow, []>("SELECT * FROM episodes WHERE status = 'queued' ORDER BY publishedAt DESC, id LIMIT 1").get();
        if (!row) return;
        db.run("UPDATE episodes SET status = 'working', error = NULL WHERE id = ?", [row.id]);
        try {
          const { segments, source } = await buildTranscript(JSON.parse(row.payload));
          const entries = await deps.indexTranscript(segments);
          db.run("UPDATE episodes SET status = 'ready', segments = ?, entries = ?, transcriptSource = ? WHERE id = ?",
            [JSON.stringify(segments), JSON.stringify(entries), source, row.id]);
        } catch (error) {
          db.run("UPDATE episodes SET status = 'failed', error = ? WHERE id = ?", [errorText(error).slice(0, 400), row.id]);
        }
      }
    }).finally(() => { worker = undefined; });
  }

  function library(url: URL) {
    const podcasts = db.query<Podcast, []>("SELECT * FROM podcasts ORDER BY title COLLATE NOCASE, id").all();
    const selectedId = podcasts.find((podcast) => podcast.id === url.searchParams.get("podcast"))?.id ?? podcasts[0]?.id;
    const relatedIds = selectedId
      ? db.query<{ id: string }, [string, string, string]>("SELECT CASE WHEN a = ? THEN b ELSE a END AS id FROM relations WHERE a = ? OR b = ?")
        .all(selectedId, selectedId, selectedId).map((row) => row.id)
      : [];
    const scope = selectedId ? [selectedId, ...relatedIds] : [];
    const rows = scope.length
      ? db.query<EpisodeRow, string[]>("SELECT * FROM episodes WHERE podcastId IN (" + scope.map(() => "?").join(",") + ") ORDER BY publishedAt DESC, id")
        .all(...scope)
      : [];
    const terms = deps.normalizeSearch((url.searchParams.get("q") ?? "").slice(0, 200)).split(/\s+/u).filter(Boolean);
    const matches = (text: string) => {
      const normalized = deps.normalizeSearch(text);
      return terms.every((term) => normalized.includes(term));
    };
    const progress = { queued: 0, working: 0, failed: 0, ready: 0 };
    const episodes = rows.flatMap((row) => {
      progress[row.status]++;
      const { title, episodeUrl, audioUrl, publishedAt } = JSON.parse(row.payload) as FeedEpisode;
      const entries = JSON.parse(row.entries) as IndexEntry[];
      const periods = entries.filter((entry) => entry.kind === "period" && entry.yearStart !== undefined);
      const people = [...new Set(entries.filter((entry) => entry.kind === "person").map((entry) => entry.label))];
      const topics = [...new Set(entries.filter((entry) => entry.kind === "topic").map((entry) => entry.label))];
      const hits: Segment[] = [];
      if (terms.length) {
        const indexed = entries.filter((entry) => matches(entry.label) || matches(entry.excerpt))
          .map((entry) => ({ start: entry.start, end: entry.end, text: entry.excerpt }));
        const rawSegments = JSON.parse(row.segments) as Segment[];
        const seen = new Set<string>();
        for (const hit of [...indexed, ...rawSegments.filter((segment) => matches(segment.text))]) {
          const key = hit.start + "\n" + hit.text;
          if (!seen.has(key) && hit.text.trim()) {
            seen.add(key);
            hits.push(hit);
            if (hits.length === 5) break;
          }
        }
        if (!matches(title) && !entries.some((entry) => matches(entry.label)) && !hits.length) return [];
      }
      return [{ id: row.id, podcastId: row.podcastId, title, episodeUrl, audioUrl, publishedAt,
        status: row.status, error: row.error, transcriptSource: row.transcriptSource,
        people: people.slice(0, 15), topics: topics.slice(0, 15), periods, hits }];
    });
    return { podcasts, selectedId: selectedId ?? null, relatedIds, progress, episodes };
  }

  async function readBody(request: Request) {
    if (request.headers.get("content-type")?.split(";")[0] !== "application/json") throw new Error("JSON-Anfrage erwartet.");
    const text = await request.text();
    if (text.length > 4096) throw new Error("Die Anfrage ist zu groß.");
    const value: unknown = JSON.parse(text);
    if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Ungültige Anfrage.");
    return value as Record<string, unknown>;
  }

  async function handleApi(request: Request, url: URL): Promise<Response> {
    if (request.method === "GET" && url.pathname === "/api/library") return Response.json(library(url));
    if (request.method !== "POST") return Response.json({ error: "Endpunkt nicht gefunden." }, { status: 404 });
    try {
      const body = await readBody(request);
      if (url.pathname === "/api/import") {
        if (typeof body.url !== "string" || !body.url.trim() || body.url.length > 2048) throw new Error("Gib eine gültige RSS- oder Podcast-URL ein.");
        const id = saveFeed(await deps.importFeed(body.url.trim()));
        startWorker();
        return Response.json({ id }, { status: 202 });
      }
      if (url.pathname === "/api/relations") {
        const { podcast, related, linked } = body;
        if (typeof podcast !== "string" || typeof related !== "string" || podcast === related || typeof linked !== "boolean"
          || db.query<{ count: number }, [string, string]>("SELECT count(*) AS count FROM podcasts WHERE id IN (?, ?)").get(podcast, related)?.count !== 2) {
          throw new Error("Wähle zwei verschiedene importierte Podcasts.");
        }
        const [a, b] = [podcast, related].sort();
        db.run(linked ? "INSERT OR IGNORE INTO relations VALUES (?, ?)" : "DELETE FROM relations WHERE a = ? AND b = ?", [a, b]);
        return Response.json({ linked });
      }
      if (url.pathname === "/api/retry") {
        if (typeof body.id !== "string") throw new Error("Wähle eine Folge.");
        const result = db.run("UPDATE episodes SET status = 'queued', error = NULL WHERE id = ? AND status = 'failed'", [body.id]);
        if (!result.changes) return Response.json({ error: "Die Folge kann gerade nicht erneut verarbeitet werden." }, { status: 409 });
        startWorker();
        return Response.json({ queued: true }, { status: 202 });
      }
      return Response.json({ error: "Endpunkt nicht gefunden." }, { status: 404 });
    } catch (error) {
      return Response.json({ error: errorText(error).slice(0, 400) }, { status: 400 });
    }
  }

  startWorker();
  return {
    fetch: (request: Request) => handleApi(request, new URL(request.url)),
    idle: async () => { while (worker) await worker; },
    close: () => db.close(),
  };
}
