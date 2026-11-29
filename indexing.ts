import nlp from "compromise";
import { deu, eng } from "stopword";

type Segment = { start: number | null; end: number | null; text: string };

export type IndexEntry = {
  kind: "person" | "topic" | "period";
  label: string;
  start: number | null;
  end: number | null;
  excerpt: string;
  yearStart?: number;
  yearEnd?: number;
};

type Mention = Pick<IndexEntry, "kind" | "label" | "yearStart" | "yearEnd"> & {
  offset: number;
  length: number;
};

type Topic = Mention & { key: string; quality: number };
type LocatedEntry = { entry: IndexEntry; segment: number; offset: number };
type NlpMatch = { offset: { start: number; length: number }; terms: { tags: string[] }[] };

const englishStopwords = new Set(eng.map(normalizeSearch));
const germanStopwords = new Set(deu.map(normalizeSearch));
const fillerWords = new Set([
  "discuss", "discussion", "episode", "episodes", "guest", "hello", "podcast", "show", "talk", "today", "welcome",
  "folge", "fragen", "gast", "hallo", "heute", "reden", "sprechen", "willkommen",
]);
const maxExcerptLength = 240;
const maxTopicLabels = 45;
const maxTopicsPerSegment = 4;
const maxEvidencePerLabel = 24;
const entryLimits = { person: 350, period: 450, topic: 500 };

export function normalizeSearch(text: string): string {
  return text.normalize("NFKD").toLowerCase().replace(/\p{M}/gu, "").replace(/ß/g, "ss")
    .replace(/[^\p{L}\p{N}]+/gu, " ").trim();
}

function peopleIn(text: string, document: ReturnType<typeof nlp>, tags: Map<number, string[]>): Mention[] {
  const matches: NlpMatch[] = document.people().json({ offset: true });
  return matches.flatMap(({ offset: span }) => {
    const source = text.slice(span.start, span.start + span.length);
    let label = source.replace(/^(?:(?:dr|prof|mr|mrs|ms|sir|dame|president|präsident(?:in)?|general|king|queen|kaiser(?:in)?)\.?\s+)+/iu, "")
      .replace(/[^\p{L}\p{M}]+$/u, "").replace(/[’']s$/iu, "");
    if (!label || !/^\p{Lu}/u.test(label)) return [];
    const words = normalizeSearch(label).split(" ");
    if (words.length === 1 && (englishStopwords.has(words[0]!) || germanStopwords.has(words[0]!) || fillerWords.has(words[0]!))) return [];
    const offset = span.start + source.indexOf(label);
    if (words.length === 1) {
      const nextWord = /^(\s+)(\p{Lu}[\p{L}\p{M}]+(?:[-’'][\p{L}\p{M}]+)*)/u.exec(text.slice(offset + label.length));
      if (nextWord) {
        const followingTags = tags.get(offset + label.length + nextWord[1]!.length) ?? [];
        if (followingTags.includes("ProperNoun") && !followingTags.some((tag) => ["Actor", "Organization", "Person", "Place"].includes(tag))) {
          label += nextWord[0];
        }
      }
    }
    return [{ kind: "person", label, offset, length: label.length }];
  });
}

const era = String.raw`(?:BCE|BC|AD|CE|B\.\s*C\.\s*E\.|B\.\s*C\.|A\.\s*D\.|C\.\s*E\.|v\.\s*Chr\.?|n\.\s*Chr\.?)`;
const rangeSource = String.raw`(?<rangeStart>\d{1,4})(?:\s*(?<startEra>${era}))?\s*(?<separator>[–—-]|to|bis)\s*(?<rangeEnd>\d{1,4})(?:\s*(?<endEra>${era}))?`;
const decadeSource = String.raw`(?<decade>[12]\d{2}0)(?:s|er(?:[-–\s]*Jahre(?:n)?)?)`;
const yearSource = String.raw`(?<year>\d{1,4})(?:\s*(?<yearEra>${era}))?`;
const prefixedYearSource = String.raw`(?<prefixEra>${era})\s+(?<prefixedYear>\d{1,4})`;
const centurySource = String.raw`(?<century>[1-9]\d?)(?:\.\s*(?:Jahrhunderts?|Jh\.)|(?:st|nd|rd|th)\s+century)(?:\s+(?<centuryEra>${era}))?`;
const namedPeriod = String.raw`Mittelalter|Middle Ages|Renaissance|Bronzezeit|Bronze Age|Eisenzeit|Iron Age|Steinzeit|Stone Age|Frühe Neuzeit|Early Modern Period|Antike|Classical Antiquity`;
const dates = new RegExp(String.raw`(?<![\p{L}\p{N}])(?:(?<named>${namedPeriod})|${centurySource}|${rangeSource}|${decadeSource}|${yearSource}|${prefixedYearSource})(?![\p{L}\p{N}])`, "giu");
const numericUnit = /^\s*(?:[€$£¥%]|dollars?\b|euros?\b|pounds?\b|meters?\b|metres?\b|kilomet(?:er|re)s?\b|miles?\b|kilograms?\b|seconds?\b|minutes?\b|stunden?\b|kilometer\b|personen\b|people\b|[\p{L}]{0,2}²)/iu;
const yearContext = /(?:^|[^\p{L}\p{N}])(?:in|im jahre?|in the year|around|um|seit|since|anno|from|von)\s+$/iu;

function signedYear(year: string, notation?: string): number {
  return /^(?:b|v)/i.test(notation ?? "") ? -Number(year) : Number(year);
}

function plausibleYear(year: string, notation?: string, explicitContext = false): boolean {
  const value = Number(year);
  return value > 0 && (notation !== undefined || (value <= 2099 && value >= (explicitContext ? 100 : 1000)));
}

function periodsIn(text: string): Mention[] {
  return [...text.matchAll(dates)].flatMap((match) => {
    const label = match[0];
    const offset = match.index;
    const { rangeStart, rangeEnd, startEra, endEra, separator, century, centuryEra, decade, year, yearEra, prefixEra, prefixedYear, named } = match.groups!;
    const mention = { kind: "period" as const, label, offset, length: label.length };
    if (named) return [mention];
    // Currency, dimensions, decimal fragments and similar numeric values are common in transcripts.
    const before = text.slice(Math.max(0, offset - 22), offset);
    const after = text.slice(offset + label.length, offset + label.length + 28);
    if (/[€$£¥]\s*$|\d[.,:/-]$/u.test(before) || /^[.,:/]\d/u.test(after) || numericUnit.test(after)) return [];
    if (century) {
      const lastYear = Number(century) * 100;
      const firstYear = lastYear - 99;
      const [yearStart, yearEnd] = signedYear(century, centuryEra) < 0 ? [-lastYear, -firstYear] : [firstYear, lastYear];
      return [{ ...mention, yearStart, yearEnd }];
    }
    if (decade) return [{ ...mention, yearStart: Number(decade), yearEnd: Number(decade) + 9 }];
    const explicitContext = yearContext.test(before);
    if (rangeStart && rangeEnd) {
      const sharedEra = endEra ?? startEra;
      let finalYear = rangeEnd;
      if (!sharedEra && rangeStart.length === 4 && rangeEnd.length === 2 && /^[–—-]$/.test(separator ?? "")) {
        const sameCentury = Number(rangeStart.slice(0, 2) + rangeEnd);
        finalYear = String(sameCentury < Number(rangeStart) ? sameCentury + 100 : sameCentury);
      }
      if (!plausibleYear(rangeStart, startEra ?? sharedEra, explicitContext) || !plausibleYear(finalYear, endEra ?? sharedEra, explicitContext)) return [];
      const first = signedYear(rangeStart, startEra ?? sharedEra);
      const last = signedYear(finalYear, endEra ?? sharedEra);
      return [{ ...mention, label: startEra || endEra ? label : `${first}–${last}`, yearStart: Math.min(first, last), yearEnd: Math.max(first, last) }];
    }
    const valueText = year ?? prefixedYear;
    const notation = yearEra ?? prefixEra;
    if (!valueText || !plausibleYear(valueText, notation, explicitContext)) return [];
    const value = signedYear(valueText, notation);
    return [{ ...mention, yearStart: value, yearEnd: value }];
  });
}

function topicsIn(text: string, tags: Map<number, string[]>, exclusions: Mention[]): Topic[] {
  let exclusionIndex = 0;
  const tokens = [...text.matchAll(/\p{L}[\p{L}\p{M}]*(?:[-’'][\p{L}\p{M}]+)*/gu)].map((match) => {
    const label = match[0];
    const key = normalizeSearch(label);
    const offset = match.index;
    const termTags = tags.get(offset) ?? [];
    while (exclusions[exclusionIndex] && exclusions[exclusionIndex]!.offset + exclusions[exclusionIndex]!.length <= offset) exclusionIndex++;
    const exclusion = exclusions[exclusionIndex];
    return {
      key, offset, length: label.length,
      nameCase: /^\p{Lu}/u.test(label),
      common: fillerWords.has(key) || englishStopwords.has(key) || germanStopwords.has(key),
      usable: key.length >= 3 && (!exclusion || offset < exclusion.offset),
      noun: termTags.includes("Noun") && !termTags.includes("Pronoun"),
      adjective: termTags.includes("Adjective"),
    };
  });
  const german = tokens.filter(({ key }) => germanStopwords.has(key)).length > tokens.filter(({ key }) => englishStopwords.has(key)).length;
  const candidates = new Map<string, Topic>();
  function add(start: number, end: number, quality: number) {
    const label = text.slice(start, end);
    const key = normalizeSearch(label);
    const previous = candidates.get(key);
    if (!previous || previous.quality < quality) {
      candidates.set(key, { kind: "topic", label, offset: start, length: end - start, key, quality });
    }
  }

  for (const [position, token] of tokens.entries()) {
    if (token.common || !token.usable) continue;
    if (token.key.length >= 4 && (german ? token.nameCase : token.noun || token.nameCase)) {
      add(token.offset, token.offset + token.length, token.nameCase ? 2 : 1);
    }
    let previous = token;
    for (const next of tokens.slice(position + 1, position + 3)) {
      if (next.common || !next.usable || !/^\s+$/u.test(text.slice(previous.offset + previous.length, next.offset))) break;
      const phraseModifier = german ? previous.nameCase || /(?:e|er|en|es|em)$/.test(previous.key) : previous.noun || previous.adjective || previous.nameCase;
      if (!phraseModifier) break;
      if (german ? next.nameCase : next.noun || next.nameCase) {
        add(token.offset, next.offset + next.length, token.nameCase && next.nameCase ? 4 : 3);
      }
      previous = next;
    }
  }
  return [...candidates.values()];
}

function evidence(text: string, { offset, length }: Mention): string {
  if (text.length <= maxExcerptLength) return text;
  const start = Math.max(0, Math.min(text.length - maxExcerptLength, offset - Math.max(0, (maxExcerptLength - length) >> 1)));
  const end = Math.max(start + maxExcerptLength, offset + length);
  return `${start ? "…" : ""}${text.slice(start, end).trim()}${end < text.length ? "…" : ""}`;
}

function entryFor(mention: Mention, segment: Segment, position: number): LocatedEntry {
  const { offset, length: _length, ...fields } = mention;
  return {
    entry: { ...fields, start: segment.start, end: segment.end, excerpt: evidence(segment.text, mention) },
    segment: position,
    offset,
  };
}

function spread<T>(items: T[], limit: number): T[] {
  if (items.length <= limit) return items;
  return Array.from({ length: limit }, (_, index) => items[Math.round(index * (items.length - 1) / (limit - 1))]!);
}

export function indexTranscript(segments: Segment[]): IndexEntry[] {
  const entries = { person: [] as LocatedEntry[], period: [] as LocatedEntry[], topic: [] as LocatedEntry[] };
  const topicFrequency = new Map<string, number>();
  const indexed = segments.map((source, position) => {
    const segment = { ...source, text: source.text.trim() };
    const doc = nlp(segment.text);
    const terms: NlpMatch[] = doc.terms().json({ offset: true });
    const tags = new Map(terms.map(({ offset, terms }) => [offset.start, terms[0]?.tags ?? []]));
    const people = peopleIn(segment.text, doc, tags);
    const periods = periodsIn(segment.text);
    const mentions = [...people, ...periods].sort((a, b) => a.offset - b.offset);
    const seen = new Set<string>();
    for (const mention of mentions) {
      const duplicateKey = `${mention.kind}:${normalizeSearch(mention.label)}`;
      if (seen.has(duplicateKey)) continue;
      seen.add(duplicateKey);
      entries[mention.kind].push(entryFor(mention, segment, position));
    }
    const topics = topicsIn(segment.text, tags, mentions);
    for (const { key, quality } of topics) topicFrequency.set(key, (topicFrequency.get(key) ?? 0) + quality);
    return { segment, topics, position };
  });

  const rankedLabels = [...topicFrequency.keys()].sort((a, b) => topicFrequency.get(b)! - topicFrequency.get(a)!);
  const labels = new Set(rankedLabels.slice(0, maxTopicLabels));
  const groupedTopics = new Map<string, LocatedEntry[]>();
  for (const { segment, topics, position } of indexed) {
    const bestTopics = topics.filter(({ key }) => labels.has(key))
      .sort((a, b) => (topicFrequency.get(b.key)! + b.quality) - (topicFrequency.get(a.key)! + a.quality));
    const selected: Topic[] = [];
    for (const topic of bestTopics) {
      if (selected.length >= maxTopicsPerSegment) break;
      if (selected.some((other) => topic.offset < other.offset + other.length && other.offset < topic.offset + topic.length)) continue;
      const { key, quality: _quality, ...mention } = topic;
      const group = groupedTopics.get(key) ?? [];
      group.push(entryFor(mention, segment, position));
      groupedTopics.set(key, group);
      selected.push(topic);
    }
  }
  entries.topic = [...groupedTopics.values()].flatMap((group) => spread(group, maxEvidencePerLabel));

  return Object.entries(entries)
    .flatMap(([kind, results]) => spread(results, entryLimits[kind as IndexEntry["kind"]]))
    .sort((a, b) => a.segment - b.segment || a.offset - b.offset)
    .map(({ entry }) => entry);
}
