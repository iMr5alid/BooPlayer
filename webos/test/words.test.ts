import { describe, expect, it } from "vitest";
import type { Stream } from "../src/emby/types";
import { linesAt, readSubtitles } from "../src/player/subtitles";
import { preferredSubtitle, streamName, subtitleStreams } from "../src/player/tracks";
import { readBif } from "../src/player/previews";

const words = (Language: string, more: Partial<Stream> = {}) => ({ Type: "Subtitle", Codec: "subrip", Index: 1, Language, ...more }) as Stream;
const wants = { subtitleLanguage: "ara", subtitlesOff: false };

describe("subtitles", () => {
  it("are read from SubRip and WebVTT", () => {
    const [one, two] = readSubtitles("1\r\n00:00:01,500 --> 00:00:03,000\r\nمرحبا <b>بك</b>\r\nهنا\r\n\r\n2\r\n01:00:00,000 --> 01:00:02,000\r\n{\\an8}فوق");
    expect(one).toEqual({ start: 1.5, end: 3, text: "مرحبا بك\nهنا", top: false });
    expect(two).toMatchObject({ start: 3600, text: "فوق", top: true });
    expect(readSubtitles("WEBVTT\n\n00:01.000 --> 00:02.000 line:10%\nhi")[0]).toMatchObject({ start: 1, top: true });
  });
  it("are read from ASS, without what it draws", () => {
    const cues = readSubtitles("[Script Info]\n[Events]\nFormat: Layer, Start, End, Style, Text\nDialogue: 0,0:00:02.50,0:00:04.00,D,{\\i1}one{\\i0}\\Ntwo, three\nDialogue: 0,0:00:02.50,0:00:04.00,D,{\\p1}m 0 0");
    expect(cues).toHaveLength(1);
    expect(cues[0]).toMatchObject({ start: 2.5, end: 4, text: "one\ntwo, three" });
  });
  it("show what's due, and nothing twice", () => {
    const cues = [{ start: 0, end: 9, text: "a", top: false }, { start: 1, end: 3, text: "b", top: false }, { start: 1, end: 3, text: "b", top: false }];
    expect(linesAt(cues, 2).map(one => one.text)).toEqual(["a", "b"]);
    expect(linesAt(cues, 4).map(one => one.text)).toEqual(["a"]);
    expect(linesAt(cues, 9)).toEqual([]);
  });
  it("come in the viewer's language, and not over a sound they understand", () => {
    const all = [words("eng", { Index: 2, IsDefault: true }), words("ar", { Index: 3 }), words("ara", { Index: 4, IsForced: true })];
    expect(preferredSubtitle(all, { Language: "eng" } as Stream, wants)?.Index).toBe(3);
    expect(preferredSubtitle(all, { Language: "ara" } as Stream, wants)?.Index).toBe(4);
    expect(preferredSubtitle(all, undefined, { ...wants, subtitlesOff: true })).toBeUndefined();
  });
  it("are left out when they're pictures", () => {
    expect(subtitleStreams([words("ara"), words("ara", { Codec: "pgssub" })])).toHaveLength(1);
  });
  it("and sounds are named for a viewer", () => {
    expect(streamName({ Type: "Audio", Codec: "eac3", Language: "eng", Channels: 6, DisplayTitle: "English Dolby Digital+ Atmos 5.1", Index: 1 } as Stream).replace(/[\u2068\u2069]/g, "")).toBe("الإنجليزية · Dolby Atmos · 5.1");
  });
});

it("previews are found in Emby's file", () => {
  const data = new DataView(new ArrayBuffer(100));
  data.setUint32(0, 0x46494289, true); data.setUint32(4, 0x0a1a0a0d, true); data.setUint32(12, 2, true); data.setUint32(16, 10_000, true);
  [[0, 88], [1, 92], [0xffffffff, 100]].forEach(([time, at], i) => { data.setUint32(64 + i * 8, time, true); data.setUint32(68 + i * 8, at, true); });
  const found = readBif(data.buffer);
  expect(found.slice(0, 2)).toEqual([{ start: 0, from: 88, to: 92 }, { start: 10, from: 92, to: 100 }]);
});
