import { fileURLToPath } from "node:url";

export type Segment = { start: number | null; end: number | null; text: string };

const vttHeader = /^WEBVTT(?:[ \t][^\n]*)?(?:\n|$)/;
const cueTiming = /^((?:\d+:)?\d{2}:\d{2}[.,]\d{3})[ \t]+-->[ \t]+((?:\d+:)?\d{2}:\d{2}[.,]\d{3})(?:[ \t]|$)/;
const cueEntities: Record<string, string> = {
  amp: "&", lt: "<", gt: ">", nbsp: "\u00A0", lrm: "\u200E", rlm: "\u200F",
};

function timestamp(value: string): number {
  const parts = value.split(/[:.,]/).map(Number);
  const milliseconds = parts.pop()!;
  const seconds = parts.pop()!;
  const minutes = parts.pop()!;
  const hours = parts.pop() ?? 0;
  if (minutes >= 60 || seconds >= 60) return NaN;
  return ((hours * 3600 + minutes * 60 + seconds) * 1000 + milliseconds) / 1000;
}

function parseCues(text: string): Segment[] {
  const segments: Segment[] = [];
  for (const block of text.split(/\n(?:[ \t]*\n)+/)) {
    if (vttHeader.test(block) || /^(?:NOTE|STYLE|REGION)(?:[ \t\n]|$)/.test(block)) continue;
    const lines = block.trim().split("\n");
    const timingIndex = lines[0].includes("-->") ? 0 : 1;
    const times = lines[timingIndex]?.trim().match(cueTiming);
    if (!times) continue;
    const start = timestamp(times[1]);
    const end = timestamp(times[2]);
    if (!Number.isFinite(start) || !Number.isFinite(end) || end < start) continue;

    const cue = lines.slice(timingIndex + 1).join(" ")
      .replace(/<\/?(?:b|i|u|c|v|lang|ruby|rt|font)(?=[.\s>])[^>]*>|<\d[\d:.,]*>/gi, "")
      .replace(/&(amp|lt|gt|nbsp|lrm|rlm);/g, (_entity, name: string) => cueEntities[name])
      .replace(/\s+/g, " ").trim();
    if (cue) segments.push({ start, end, text: cue });
  }
  return segments;
}

function timestampOrNull(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) && value >= 0 ? value : null;
}

function parsePodcastJson(text: string): Segment[] {
  const value = JSON.parse(text) as { segments?: unknown } | null;
  if (!Array.isArray(value?.segments)) throw new Error("Das JSON enthält keine Transkriptsegmente.");

  const segments: Segment[] = [];
  for (const cue of value.segments) {
    const body = typeof cue?.body === "string" ? cue.body.trim() : "";
    if (!body) continue;
    const start = timestampOrNull(cue.startTime);
    const end = timestampOrNull(cue.endTime);
    segments.push({ start, end: start !== null && end !== null && end < start ? null : end, text: body });
  }
  return segments;
}

function parseHtml(text: string): Segment[] {
  const segments: Segment[] = [];
  let body = "";
  const cleaned = new HTMLRewriter().on("header, footer, nav, aside, script, style", {
    element: (element) => { element.remove(); },
  }).transform(text);
  const entities = { ...cueEntities, quot: '"', apos: "'" };
  const decode = (source: string) => source.replace(/&(#x[\da-f]+|#\d+|amp|lt|gt|nbsp|lrm|rlm|quot|apos);/gi, (_, name: string) => {
    if (!name.startsWith("#")) return entities[name.toLowerCase() as keyof typeof entities] ?? _;
    const hex = name[1].toLowerCase() === "x";
    const code = Number.parseInt(name.slice(hex ? 2 : 1), hex ? 16 : 10);
    return code > 0 && code <= 0x10ffff && !(code >= 0xd800 && code <= 0xdfff) ? String.fromCodePoint(code) : "�";
  });
  const attrTime = (value: string | null) => value?.trim() ? timestampOrNull(Number(value)) : null;
  new HTMLRewriter().on("p", {
    element(element) {
      body = "";
      const start = attrTime(element.getAttribute("data-start"));
      const end = attrTime(element.getAttribute("data-end"));
      element.onEndTag(() => {
        const paragraph = decode(body).replace(/\s+/g, " ").trim();
        if (paragraph) segments.push({ start, end: start !== null && end !== null && end < start ? null : end, text: paragraph });
      });
    },
    text: (chunk) => { body += chunk.text; },
  }).on("p br", { element: () => { body += " "; } }).transform(cleaned);
  return segments;
}

export function parseTranscript(bytes: Uint8Array, type: string): Segment[] {
  const text = new TextDecoder().decode(bytes).replace(/\r\n?/g, "\n").trim();
  if (!text) return [];
  const mediaType = type.split(";", 1)[0].trim().toLowerCase();

  if (vttHeader.test(text) || /(?:^|\/)(?:vtt|srt|x-subrip)$/.test(mediaType)) return parseCues(text);
  if (/(?:^|[+/])json$/.test(mediaType)) return parsePodcastJson(text);
  if (mediaType === "text/html" || /^<(?:!doctype\s+html|html\b)/i.test(text)) return parseHtml(text);
  if (!mediaType || mediaType === "text/plain" || mediaType === "txt") {
    return text.split(/\n(?:[ \t]*\n)+/).map((paragraph) => ({ start: null, end: null, text: paragraph.trim() }));
  }
  throw new Error(`Nicht unterstütztes Transkriptformat (${mediaType}).`);
}

export async function transcribeAudio(bytes: Uint8Array): Promise<Segment[]> {
  if (!bytes.byteLength) throw new Error("Die Folge enthält keine Audiodaten.");

  const python = process.env.STORYTIME_WHISPER_PYTHON || "python3";
  const executable = Bun.which(python);
  if (!executable) {
    throw new Error(`Python wurde nicht gefunden (${python}). Setze STORYTIME_WHISPER_PYTHON auf den Pfad zur Python-Umgebung.`);
  }
  const child = Bun.spawn([executable, fileURLToPath(new URL("./transcribe.py", import.meta.url))], {
    stdin: bytes,
    stdout: "pipe",
    stderr: "pipe",
  });
  const [exitCode, output, errors] = await Promise.all([
    child.exited,
    new Response(child.stdout).text(),
    new Response(child.stderr).text(),
  ]);
  if (exitCode !== 0) {
    const details = errors.trim() || `Python wurde mit Status ${exitCode} beendet.`;
    throw new Error(`Lokale Transkription fehlgeschlagen. ${details}`);
  }
  return JSON.parse(output) as Segment[];
}
