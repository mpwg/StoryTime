import { expect, test } from "bun:test";
import { indexTranscript, normalizeSearch } from "./indexing";

test("indexes English and German person mentions with their transcript evidence", () => {
  const english = "Steve Jobs introduced the iPhone in 2007. Napoleon led the French army.";
  const german = "Heute sprechen wir über Napoleon und Dr. Özlem Türeci.";
  const people = indexTranscript([
    { start: 0, end: 17, text: english },
    { start: 95, end: 112, text: german },
  ]).filter(({ kind }) => kind === "person");

  expect(people.map(({ label, start, end, excerpt }) => [label, start, end, excerpt])).toEqual([
    ["Steve Jobs", 0, 17, english],
    ["Napoleon", 0, 17, english],
    ["Napoleon", 95, 112, german],
    ["Özlem Türeci", 95, 112, german],
  ]);
});

test("indexes bilingual topic wording without misclassifying capitalized nouns as people", () => {
  const entries = indexTranscript([
    { start: null, end: null, text: "Die Französische Revolution änderte Europa." },
    { start: 15, end: 31, text: "Today we discuss artificial intelligence and healthcare." },
    { start: 47, end: 62, text: "In this episode we return to artificial intelligence in medicine." },
  ]);
  const topics = entries.filter(({ kind }) => kind === "topic");

  expect(entries.filter(({ kind }) => kind === "person")).toEqual([]);
  expect(topics).toContainEqual({
    kind: "topic", label: "Französische Revolution", start: null, end: null,
    excerpt: "Die Französische Revolution änderte Europa.",
  });
  expect(topics.filter(({ label }) => label === "artificial intelligence").map(({ start }) => start)).toEqual([15, 47]);
});

test("builds a timeline from years, year ranges and decades stated in the text", () => {
  const english = "The war lasted from 1939 to 1945. They built it in 1200 and spent 1500 dollars.";
  const german = "Von 1789 bis 1799 dauerte die Revolution. In den 1990er-Jahren wurde sie neu erforscht.";
  const entries = indexTranscript([
    { start: 5, end: 19, text: english },
    { start: 19, end: 37, text: german },
  ]).filter(({ kind }) => kind === "period");

  expect(entries.map(({ label, yearStart, yearEnd, start, excerpt }) => [label, yearStart, yearEnd, start, excerpt])).toEqual([
    ["1939–1945", 1939, 1945, 5, english],
    ["1200", 1200, 1200, 5, english],
    ["1789–1799", 1789, 1799, 19, german],
    ["1990er-Jahren", 1990, 1999, 19, german],
  ]);
});

test("preserves BCE years and named periods with source evidence", () => {
  const source = "Im Mittelalter erzählte man noch von den Ereignissen um 44 v. Chr. und 300 BC.";
  const entries = indexTranscript([{ start: null, end: null, text: source }]).filter(({ kind }) => kind === "period");

  expect(entries).toEqual([
    { kind: "period", label: "Mittelalter", start: null, end: null, excerpt: source },
    { kind: "period", label: "44 v. Chr.", yearStart: -44, yearEnd: -44, start: null, end: null, excerpt: source },
    { kind: "period", label: "300 BC", yearStart: -300, yearEnd: -300, start: null, end: null, excerpt: source },
  ]);
});

test("normalizes accent marks, German ß and separator variants for search", () => {
  expect(normalizeSearch("  Özlem Türeci · Straße — 1789–1799  ")).toBe("ozlem tureci strasse 1789 1799");
});

test("keeps early historical years with explicit context and German centuries", () => {
  const segment = { start: 0, end: 19, text: "Charlemagne was crowned in 800. The Western Roman Empire fell in AD 476. Im 19. Jahrhundert waren es 800 Personen." };
  const entries = indexTranscript([segment]).filter(({ kind }) => kind === "period");

  expect(entries.map(({ label, yearStart, yearEnd }) => [label, yearStart, yearEnd])).toEqual([
    ["800", 800, 800],
    ["AD 476", 476, 476],
    ["19. Jahrhundert", 1801, 1900],
  ]);
});

test("keeps a late mention in the excerpt when an untimed transcript chunk is long", () => {
  const text = `${"We will be right back. ".repeat(40)}Napoleon returned in 1815.`;
  const entry = indexTranscript([{ start: null, end: null, text }]).find(({ label }) => label === "Napoleon");

  expect(entry?.excerpt).toContain("Napoleon returned in 1815.");
  expect(entry?.excerpt.length).toBeLessThan(260);
  expect(entry?.start).toBeNull();
});

test("keeps a detected person's neighboring surname with the person", () => {
  const text = "Napoleon Bonaparte wurde 1804 Kaiser. Napoleon regierte Frankreich.";
  const entries = indexTranscript([{ start: 0, end: 21, text }]);

  expect(entries.filter(({ kind }) => kind === "person").map(({ label }) => label)).toEqual(["Napoleon Bonaparte", "Napoleon"]);
  expect(entries.find(({ label }) => label === "Bonaparte")).toBeUndefined();
});

test("expands abbreviated year ranges while skipping nearby ordinary small numbers", () => {
  const text = "The war spanned 1914–18. The archives are in 2 buildings.";
  const entries = indexTranscript([{ start: 0, end: 15, text }]).filter(({ kind }) => kind === "period");

  expect(entries.map(({ label, yearStart, yearEnd }) => [label, yearStart, yearEnd])).toEqual([["1914–1918", 1914, 1918]]);
});

test("sorts numbered BCE centuries using their explicit era", () => {
  const text = "This began in the 2nd century BCE and spread from there.";
  const entries = indexTranscript([{ start: null, end: null, text }]).filter(({ kind }) => kind === "period");

  expect(entries.map(({ label, yearStart, yearEnd }) => [label, yearStart, yearEnd])).toEqual([["2nd century BCE", -200, -101]]);
});
