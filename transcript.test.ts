import { expect, test } from "bun:test";
import { parseTranscript, transcribeAudio } from "./transcript";

const encode = (text: string) => new TextEncoder().encode(text);

test("reads HTML transcript paragraphs, including explicit time attributes, without page furniture", () => {
  const html = '<!doctype html><html><head><title>Transcript</title></head><body>'
    + '<nav><p>Navigation</p></nav><cite>Anna:</cite>'
    + '<p data-start="12.5" data-end="18">Anna &amp; George: It&#39;s <em>good</em>.</p>'
    + '<p>Guten Morgen.<br>Schön, dass du da bist.</p><footer><p>Footer</p></footer></body></html>';
  expect(parseTranscript(encode(html), "text/html")).toEqual([
    { start: 12.5, end: 18, text: "Anna & George: It's good." },
    { start: null, end: null, text: "Guten Morgen. Schön, dass du da bist." },
  ]);
});

test("reads VTT cue times and displayed text without metadata blocks", () => {
  const vtt = "\uFEFFWEBVTT\r\n\r\nNOTE A comment\r\nüber zwei Zeilen\r\n\r\n"
    + "cue-1\r\n00:01.250 --> 00:03.500 align:start\r\n<v Anna>Grüß dich &amp; willkommen!\r\n"
    + "<00:02.500><i>Schön, dass du da bist.</i>";
  expect(parseTranscript(encode(vtt), "text/vtt; charset=utf-8")).toEqual([
    { start: 1.25, end: 3.5, text: "Grüß dich & willkommen! Schön, dass du da bist." },
  ]);
});

test("reads SRT hours and comma-separated milliseconds", () => {
  const srt = "1\n01:02:03,040 --> 01:02:05,006\nDas große Finale.\n\n"
    + "2\n01:02:05,006 --> 01:02:06,200\nAuf Wiedersehen!";
  expect(parseTranscript(encode(srt), "application/x-subrip")).toEqual([
    { start: 3723.04, end: 3725.006, text: "Das große Finale." },
    { start: 3725.006, end: 3726.2, text: "Auf Wiedersehen!" },
  ]);
});

test("reads Podcasting 2.0 JSON with an optional end time", () => {
  const json = '{"version":"1.0.0","segments":['
    + '{"startTime":0,"endTime":1.25,"speaker":"Anna","body":" Hallo! "},'
    + '{"startTime":2,"body":"Auf geht’s."}]}';
  expect(parseTranscript(encode(json), "application/json")).toEqual([
    { start: 0, end: 1.25, text: "Hallo!" },
    { start: 2, end: null, text: "Auf geht’s." },
  ]);
});

test("returns untimed plaintext paragraphs", () => {
  expect(parseTranscript(encode(" Öfter zuhören.\r\n \r\nWer spricht?\r\n"), "text/plain")).toEqual([
    { start: null, end: null, text: "Öfter zuhören." },
    { start: null, end: null, text: "Wer spricht?" },
  ]);
});

test("recognizes VTT served as generic text", () => {
  const vtt = "WEBVTT\n\n00:01.000 --> 00:02.500\nGuten Morgen!";
  expect(parseTranscript(encode(vtt), "text/plain")).toEqual([
    { start: 1, end: 2.5, text: "Guten Morgen!" },
  ]);
});

test("rejects an empty audio input before invoking speech recognition", async () => {
  await expect(transcribeAudio(new Uint8Array())).rejects.toThrow("keine Audiodaten");
});

test("identifies the Python configuration when the executable is absent", async () => {
  const previousPython = process.env.STORYTIME_WHISPER_PYTHON;
  try {
    process.env.STORYTIME_WHISPER_PYTHON = "/nonexistent/storytime-python";
    await expect(transcribeAudio(Uint8Array.of(0))).rejects.toThrow("STORYTIME_WHISPER_PYTHON");
  } finally {
    if (previousPython === undefined) delete process.env.STORYTIME_WHISPER_PYTHON;
    else process.env.STORYTIME_WHISPER_PYTHON = previousPython;
  }
});
