import { mkdirSync } from "node:fs";
import { dirname } from "node:path";
import { createApp } from "./app";
import { importFeed, fetchMedia } from "./rss";
import { parseTranscript, transcribeAudio } from "./transcript";
import { indexTranscript, normalizeSearch } from "./indexing";

const databasePath = process.env.STORYTIME_DB ?? ".storytime/library.sqlite";
if (databasePath !== ":memory:") mkdirSync(dirname(databasePath), { recursive: true });
const app = createApp({ databasePath, importFeed, fetchMedia, parseTranscript, transcribeAudio, indexTranscript, normalizeSearch });
const assets = new Map([
  ["/", Bun.file(new URL("./public/index.html", import.meta.url))],
  ["/app.js", Bun.file(new URL("./public/app.js", import.meta.url))],
  ["/style.css", Bun.file(new URL("./public/style.css", import.meta.url))],
]);

const server = Bun.serve({
  hostname: "127.0.0.1",
  port: Number(process.env.PORT ?? 4310),
  maxRequestBodySize: 8192,
  idleTimeout: 120,
  fetch(request) {
    const { pathname } = new URL(request.url);
    if (pathname.startsWith("/api/")) return app.fetch(request);
    const asset = assets.get(pathname);
    if (request.method !== "GET" || !asset) return new Response("Nicht gefunden", { status: 404 });
    return new Response(asset, {
      headers: {
        "Content-Security-Policy": "default-src 'self'; media-src https: http:; object-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
        "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "no-referrer",
      },
    });
  },
});

console.log("StoryTime läuft auf " + server.url.href);
