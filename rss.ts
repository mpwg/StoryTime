import { lookup } from "node:dns/promises";
import type { LookupAddress } from "node:dns";
import { createHash } from "node:crypto";
import { get as httpGet, type IncomingMessage } from "node:http";
import { get as httpsGet } from "node:https";
import { BlockList, isIP } from "node:net";

export type FeedEpisode = {
  id: string;
  title: string;
  description: string;
  publishedAt: string | null;
  audioUrl: string | null;
  episodeUrl: string | null;
  transcripts: { url: string; type: string; language?: string }[];
};

export type Feed = { url: string; title: string; episodes: FeedEpisode[] };

type XmlNode = {
  name: string;
  attributes: Record<string, string>;
  children: (XmlNode | string | { comment: string } | { target: string; data: string })[];
};

type Download = { url: URL; bytes: Uint8Array; contentType: string };

const feedBytes = 24 * 1024 * 1024;
const redirectStatuses = new Set([301, 302, 303, 307, 308]);
const feedMime = new Set(["application/rss+xml", "application/atom+xml", "application/rdf+xml"]);
const acceptFeed = "application/rss+xml, application/atom+xml, application/xml, text/xml, text/html, */*";
const podcastNamespace = "https://podcastindex.org/namespace/1.0";

const privateAddresses = new BlockList();
for (const [address, prefix] of [
  ["0.0.0.0", 8], ["10.0.0.0", 8], ["100.64.0.0", 10], ["127.0.0.0", 8],
  ["169.254.0.0", 16], ["172.16.0.0", 12], ["192.0.0.0", 24], ["192.0.2.0", 24],
  ["192.88.99.0", 24], ["192.168.0.0", 16], ["198.18.0.0", 15], ["198.51.100.0", 24],
  ["203.0.113.0", 24], ["224.0.0.0", 4], ["240.0.0.0", 4],
] as const) {
  privateAddresses.addSubnet(address, prefix, "ipv4");
}
for (const [address, prefix] of [
  ["2001::", 23], ["2001:db8::", 32], ["2002::", 16], ["3ffe::", 16], ["3fff::", 20],
] as const) {
  privateAddresses.addSubnet(address, prefix, "ipv6");
}
const globalIPv6 = new BlockList();
globalIPv6.addSubnet("2000::", 3, "ipv6");

function publicAddress(address: string): boolean {
  const family = isIP(address);
  if (family === 4) return !privateAddresses.check(address, "ipv4");
  return family === 6 && globalIPv6.check(address, "ipv6") && !privateAddresses.check(address, "ipv6");
}

function hostname(url: URL): string {
  return url.hostname.replace(/^\[|\]$/g, "").replace(/\.$/, "");
}

function publicUrl(input: string, base?: URL): URL {
  const url = URL.parse(input.trim(), base);
  if (url && (url.protocol === "https:" || url.protocol === "http:") && !url.username && !url.password) {
    const host = hostname(url);
    if (isIP(host) ? publicAddress(host) : host.includes(".") && !/(?:^|\.)(?:localhost|local|internal|home\.arpa)$/.test(host)) {
      url.hash = "";
      return url;
    }
  }
  throw new Error("Bitte gib eine öffentliche HTTP- oder HTTPS-Adresse ohne Zugangsdaten an.");
}

function optionalUrl(input: string | undefined, base: URL): URL | null {
  if (!input?.trim()) return null;
  try {
    return publicUrl(input, base);
  } catch {
    return null;
  }
}

async function resolveAddress(url: URL, signal: AbortSignal): Promise<string> {
  const host = hostname(url);
  if (isIP(host)) return host;
  signal.throwIfAborted();
  const records = await new Promise<LookupAddress[]>((resolve, reject) => {
    const abort = () => reject(signal.reason);
    signal.addEventListener("abort", abort, { once: true });
    lookup(host, { all: true }).then(resolve, reject).finally(() => signal.removeEventListener("abort", abort));
  });
  if (!records.length || records.some(({ address }) => !publicAddress(address))) {
    throw new Error("Die Adresse verweist auf ein nicht öffentliches Netzwerk.");
  }
  return (records.find(({ family }) => family === 4) ?? records[0]!).address;
}

async function openResponse(url: URL, signal: AbortSignal, accept: string): Promise<IncomingMessage> {
  const address = await resolveAddress(url, signal);
  const host = hostname(url);
  const secure = url.protocol === "https:";

  // Connect to the checked address directly, with the original HTTP host and TLS server name.
  return new Promise((resolve, reject) => {
    const get = secure ? httpsGet : httpGet;
    const request = get({
      hostname: address,
      port: url.port || (secure ? 443 : 80),
      path: url.pathname + url.search,
      agent: false,
      ...(secure ? { rejectUnauthorized: true, servername: isIP(host) ? "" : host } : {}),
      signal,
      maxHeaderSize: 32 * 1024,
      headers: { host: url.host, accept, "accept-encoding": "identity", "user-agent": "StoryTime/1.0" },
    }, resolve);
    request.once("error", reject);
    request.once("upgrade", (_response, socket) => {
      socket.destroy();
      reject(new Error("Der Server hat das HTTP-Protokoll gewechselt."));
    });
  });
}

async function readResponse(response: IncomingMessage, limit: number): Promise<Uint8Array> {
  const length = Number(response.headers["content-length"]);
  if (length > limit) {
    response.destroy();
    throw new Error("Der Download überschreitet das Größenlimit.");
  }
  const encoding = response.headers["content-encoding"]?.toLowerCase();
  if (encoding && encoding !== "identity") {
    response.destroy();
    throw new Error("Der Server hat eine unerwartete HTTP-Komprimierung verwendet.");
  }
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of response) {
    size += chunk.length;
    if (size > limit) throw new Error("Der Download überschreitet das Größenlimit.");
    chunks.push(chunk);
  }
  return Buffer.concat(chunks, size);
}

async function download(input: URL, maxBytes: number, signal: AbortSignal, accept = "*/*"): Promise<Download> {
  let url = input;
  const visited = new Set<string>();
  for (let redirects = 0; redirects <= 5; redirects += 1) {
    if (visited.has(url.href)) break;
    visited.add(url.href);
    const response = await openResponse(url, signal, accept);
    const status = response.statusCode ?? 0;
    const location = response.headers.location;
    if (redirectStatuses.has(status) && location) {
      response.destroy();
      url = publicUrl(location, url);
      continue;
    }
    if (status < 200 || status >= 300 || status === 206) {
      response.destroy();
      throw new Error(`Der Server hat HTTP ${status} zurückgegeben.`);
    }
    const bytes = await readResponse(response, maxBytes);
    return { url, bytes, contentType: response.headers["content-type"] ?? "application/octet-stream" };
  }
  throw new Error("Der Download wurde zu oft weitergeleitet.");
}

export async function fetchMedia(url: string, maxBytes: number): Promise<{ bytes: Uint8Array; contentType: string }> {
  if (!Number.isSafeInteger(maxBytes) || maxBytes <= 0) throw new Error("Ungültiges Größenlimit für den Download.");
  const { bytes, contentType } = await download(publicUrl(url), maxBytes, AbortSignal.timeout(60_000));
  return { bytes, contentType };
}

function children(node: XmlNode): XmlNode[] {
  return node.children.filter((child): child is XmlNode => typeof child === "object" && "name" in child);
}

function nodeText(node: XmlNode): string {
  return node.children.map((child) => {
    if (typeof child === "string") return child;
    return "name" in child ? nodeText(child) : "";
  }).join("");
}

function field(nodes: XmlNode[], ...names: string[]): string {
  for (const name of names) {
    const node = nodes.find((candidate) => candidate.name === name);
    const value = node && nodeText(node).trim();
    if (value) return value;
  }
  return "";
}

function nodeBase(node: XmlNode, inherited: URL): URL {
  const base = node.attributes["xml:base"]?.trim();
  return (base && URL.parse(base, inherited)) || inherited;
}

function urlOf(node: XmlNode, base: URL, value: string | undefined): URL | null {
  return optionalUrl(value, nodeBase(node, base));
}

function audioLink(node: XmlNode, base: URL, atom: boolean): URL | null {
  const { type, rel, href, url } = node.attributes;
  if (atom ? node.name !== "link" || rel !== "enclosure" : node.name !== "enclosure") return null;
  const destination = urlOf(node, base, atom ? href : url);
  if (!destination) return null;
  const mediaType = mimeType(type ?? "");
  const unknownType = !mediaType || mediaType === "application/octet-stream";
  if (mediaType.startsWith("audio/") || mediaType === "application/ogg" ||
      (unknownType && /\.(mp3|m4a|aac|ogg|oga|opus|flac|wav|m4b)$/i.test(destination.pathname))) {
    return destination;
  }
  return null;
}

function episodeLink(node: XmlNode, base: URL, atom: boolean): URL | null {
  if (node.name !== "link" || (atom && node.attributes.rel && node.attributes.rel !== "alternate")) return null;
  return urlOf(node, base, atom ? node.attributes.href : nodeText(node));
}

function transcriptLinks(nodes: XmlNode[], ancestry: XmlNode[], base: URL): FeedEpisode["transcripts"] {
  return nodes.flatMap((node) => {
    const [prefix, local] = node.name.includes(":") ? node.name.split(":", 2) : ["", node.name];
    if (local !== "transcript") return [];
    const namespace = prefix ? `xmlns:${prefix}` : "xmlns";
    const declared = node.attributes[namespace] ?? ancestry.find((ancestor) =>
      Object.hasOwn(ancestor.attributes, namespace))?.attributes[namespace];
    if (declared !== podcastNamespace && prefix !== "podcast") return [];
    const url = urlOf(node, base, node.attributes.url);
    if (!url) return [];
    const { type, language } = node.attributes;
    return [{ url: url.href, type: mimeType(type ?? "") || "application/octet-stream", ...(language?.trim() ? { language: language.trim() } : {}) }];
  });
}

export function parseFeed(xml: string | Uint8Array, source: string): Feed {
  const url = publicUrl(source);
  let root: XmlNode;
  try {
    root = Bun.XML.parse(xml, { compact: false }) as XmlNode;
  } catch (error) {
    throw new Error("Die Antwort enthält kein gültiges Feed-XML.", { cause: error });
  }
  const atom = root.name === "feed";
  const channel = atom ? root : root.name === "rss" ? children(root).find(({ name }) => name === "channel") : undefined;
  if (!channel) throw new Error("Die Antwort enthält keinen unterstützten RSS- oder Atom-Feed.");
  const channelBase = atom ? nodeBase(root, url) : nodeBase(channel, nodeBase(root, url));
  const channelChildren = children(channel);
  const episodes = channelChildren.filter(({ name }) => name === (atom ? "entry" : "item")).map((item) => {
    const nodes = children(item);
    const base = nodeBase(item, channelBase);
    const title = field(nodes, "title") || "Unbenannte Folge";
    const description = atom ? field(nodes, "summary", "content") : field(nodes, "description", "content:encoded", "itunes:summary");
    const date = field(nodes, ...(atom ? ["published", "updated"] : ["pubDate", "dc:date"]));
    const dateValue = Date.parse(date);
    const publishedAt = Number.isNaN(dateValue) ? null : new Date(dateValue).toISOString();
    const audioUrl = nodes.map((node) => audioLink(node, base, atom)).find(Boolean)?.href ?? null;
    const episodeUrl = nodes.map((node) => episodeLink(node, base, atom)).find(Boolean)?.href ?? null;
    const transcripts = transcriptLinks(nodes, [item, channel, root], base);
    const id = field(nodes, atom ? "id" : "guid") || audioUrl || episodeUrl ||
      createHash("sha256").update(JSON.stringify([title, publishedAt, description])).digest("hex");
    return { id, title, description, publishedAt, audioUrl, episodeUrl, transcripts };
  });
  return { url: url.href, title: field(channelChildren, "title") || hostname(url), episodes };
}

function mimeType(value: string): string {
  return value.split(";", 1)[0]!.trim().toLowerCase();
}

function decodeAttribute(value: string): string {
  const entities: Record<string, string> = { amp: "&", quot: '"', apos: "'", lt: "<", gt: ">" };
  return value.replace(/&(amp|quot|apos|lt|gt|#x[0-9a-f]+|#\d+);/gi, (raw, match: string) => {
    const entity = match.toLowerCase();
    if (!entity.startsWith("#")) return entities[entity] ?? raw;
    const code = entity.startsWith("#x") ? Number.parseInt(entity.slice(2), 16) : Number(entity.slice(1));
    return code > 0 && code <= 0x10ffff && !(code >= 0xd800 && code <= 0xdfff) ? String.fromCodePoint(code) : "�";
  });
}

function applePodcast(url: URL): { id: string; country: string | undefined } | null {
  if (url.port || !["podcasts.apple.com", "itunes.apple.com"].includes(hostname(url))) return null;
  const match = /^\/(?:([a-z]{2})\/)?podcast\/(?:[^/]+\/)?id([1-9][0-9]{0,18})\/?$/i.exec(url.pathname);
  return match ? { id: match[2]!, country: match[1] } : null;
}

function isFeedLabel(label: string): boolean {
  const normalized = decodeAttribute(label).trim().replace(/\s+/g, " ");
  return /^(?:(?:subscribe\s+(?:via|with|by|to|per)|abonnieren\s+(?:per|via|über))\s+)?(?:rss|atom)(?:[ -]feed)?(?:\s+abonnieren)?$/i.test(normalized);
}

export function discoverFeedUrl(html: string, source: string): string | null {
  const page = publicUrl(source);
  let base = page;
  let hasBase = false;
  const explicitFeeds: string[] = [];
  const headFeeds: string[] = [];
  const anchors: string[] = [];
  let activeAnchor: { text: string } | undefined;
  new HTMLRewriter()
    .on("head base[href]", {
      element(element) {
        if (hasBase) return;
        hasBase = true;
        base = optionalUrl(decodeAttribute(element.getAttribute("href") ?? ""), page) ?? page;
      },
    })
    .on("head link[href][type][rel]", {
      element(element) {
        const rel = element.getAttribute("rel")?.toLowerCase().split(/\s+/);
        const type = mimeType(element.getAttribute("type") ?? "");
        const href = element.getAttribute("href");
        if (href && rel?.includes("alternate") && feedMime.has(type)) headFeeds.push(decodeAttribute(href));
      },
    })
    .on("a[href]", {
      element(element) {
        activeAnchor = undefined;
        const href = decodeAttribute(element.getAttribute("href") ?? "").trim();
        if (!href || href.startsWith("#")) return;
        anchors.push(href);
        const title = element.getAttribute("title") ?? "";
        const label = element.getAttribute("aria-label") ?? "";
        const type = mimeType(element.getAttribute("type") ?? "");
        if (feedMime.has(type) || isFeedLabel(title) || isFeedLabel(label)) {
          explicitFeeds.push(href);
          return;
        }
        const anchor = { text: "" };
        activeAnchor = anchor;
        element.onEndTag(() => {
          if (isFeedLabel(anchor.text)) explicitFeeds.push(href);
          if (activeAnchor === anchor) activeAnchor = undefined;
        });
      },
      text(chunk) {
        if (activeAnchor && activeAnchor.text.length < 120) {
          activeAnchor.text += chunk.text.slice(0, 120 - activeAnchor.text.length);
        }
      },
    })
    .transform(html);
  for (const href of [...explicitFeeds, ...headFeeds]) {
    const url = optionalUrl(href, base);
    if (url) return url.href;
  }
  for (const href of anchors) {
    const url = optionalUrl(href, base);
    if (url && applePodcast(url)) return url.href;
  }
  return null;
}

async function downloadFeed(source: URL, signal: AbortSignal): Promise<Feed> {
  const podcast = applePodcast(source);
  let target = source;
  if (podcast) {
    const lookupUrl = new URL("https://itunes.apple.com/lookup");
    lookupUrl.searchParams.set("id", podcast.id);
    if (podcast.country) lookupUrl.searchParams.set("country", podcast.country.toUpperCase());
    lookupUrl.searchParams.set("entity", "podcast");
    const response = await download(lookupUrl, 256 * 1024, signal, "application/json");
    type AppleResult = { kind?: string; trackId?: number; feedUrl?: string };
    const data = JSON.parse(new TextDecoder().decode(response.bytes)) as { results?: (AppleResult | null)[] } | null;
    const results = Array.isArray(data?.results) ? data.results : [];
    const result = results.find((entry) =>
      entry?.kind === "podcast" && String(entry.trackId) === podcast.id && typeof entry.feedUrl === "string");
    if (!result?.feedUrl) throw new Error("Apple Podcasts gibt für diese Sendung keine öffentliche Feed-Adresse an.");
    target = publicUrl(result.feedUrl);
  }
  const feed = await download(target, feedBytes, signal, acceptFeed);
  return parseFeed(feed.bytes, feed.url.href);
}

export async function importFeed(input: string): Promise<Feed> {
  const signal = AbortSignal.timeout(20_000);
  const source = publicUrl(input);
  if (applePodcast(source)) return downloadFeed(source, signal);

  const page = await download(source, feedBytes, signal, acceptFeed);
  if (applePodcast(page.url)) return downloadFeed(page.url, signal);
  const text = new TextDecoder().decode(page.bytes);
  const isHtml = mimeType(page.contentType) === "text/html" || /^\s*(?:<!doctype\s+html\b|<html\b)/i.test(text);

  if (!isHtml) return parseFeed(page.bytes, page.url.href);
  const discoveredUrl = discoverFeedUrl(text, page.url.href);
  if (!discoveredUrl) {
    // Some web servers label their XML feeds as HTML.
    if (/^\s*(?:<\?xml\b[^>]*>\s*)?<(?:rss|feed)\b/i.test(text)) return parseFeed(page.bytes, page.url.href);
    throw new Error("Die Webseite gibt keinen RSS- oder Atom-Feed an. Verwende die direkte Feed-Adresse.");
  }
  return downloadFeed(publicUrl(discoveredUrl), signal);
}
