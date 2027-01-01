import { afterEach, describe, expect, it, vi } from "vitest";
import { AHEAD, readList, readTracks, readTs, runOf, TrueTime, withoutEdits } from "../src/player/trueTime";

const u32 = (...all: number[]) => all.flatMap(n => [n >>> 24 & 255, n >>> 16 & 255, n >>> 8 & 255, n & 255]);
const box = (name: string, ...inside: number[][]): number[] => { const all = inside.flat(); return [...u32(all.length + 8), ...[...name].map(c => c.charCodeAt(0)), ...all]; };
const track = (id: number, kind: string, scale: number, edits: [number, number][]) => box("trak",
  box("tkhd", u32(0, 0, 0, id, 0, 0)),
  ...(edits.length ? [box("edts", box("elst", u32(0, edits.length, ...edits.flatMap(([length, from]) => [length, from, 0x10000]))))] : []),
  box("mdia", box("mdhd", u32(0, 0, 0, scale, 0, 0)), box("hdlr", u32(0, 0), [...kind].map(c => c.charCodeAt(0)), u32(0, 0, 0))));
const head = (video: [number, number][], sound: [number, number][]) => new Uint8Array([...box("ftyp", u32(0)), ...box("moov", box("mvhd", u32(0, 0, 0, 1000, 0)), track(1, "vide", 12288, video), track(2, "soun", 48000, sound))]);
const piece = (video: number, sound: number) => new Uint8Array(box("moof", box("mfhd", u32(0, 1)), box("traf", box("tfhd", u32(0, 1)), box("tfdt", u32(0x01000000, 0, video))), box("traf", box("tfhd", u32(0, 2)), box("tfdt", u32(0, sound)))));
const view = (bytes: Uint8Array) => new DataView(bytes.buffer);

/** One TS packet with the start of a picture at `seconds`, the way ffmpeg writes it. */
function packet(seconds: number, pid = 0xe0) {
  const time = Math.round((seconds + AHEAD) * 90_000), bytes = new Uint8Array(188);
  bytes.set([0x47, 0x41, 0x00, 0x30, 7, 0x10, 0, 0, 0, 0, 0, 0]);
  bytes.set([0, 0, 1, pid, 0, 0, 0x80, 0x80, 5, 0x21 | Math.floor(time / 2 ** 30) << 1, time >>> 22 & 255, (time >>> 14 & 254) | 1, time >>> 7 & 255, (time << 1 & 254) | 1], 12);
  return bytes;
}

describe("the film's time in a stream", () => {
  it("is read from a TS piece", () => {
    const bytes = new Uint8Array(188 * 3);
    bytes.set([0x47, 0x40, 0x00, 0x10]); bytes.set(packet(20, 0xc0), 188); bytes.set(packet(41.083), 376);
    expect(readTs(view(bytes))).toBeCloseTo(41.083, 3);
    expect(readTs(view(packet(7205.5)))).toBeCloseTo(7205.5, 3);
    expect(readTs(view(new Uint8Array(188)))).toBeNull();
  });

  it("is read from an MP4's head, for each track", () => {
    const tracks = readTracks(view(head([[41_000, -1], [0, 1024]], [[47_978, -1], [0, 0]])));
    expect(tracks.map(one => [one.id, one.picture])).toEqual([[1, true], [2, false]]);
    expect(tracks[0].began).toBeCloseTo(41 - 1024 / 12288, 3);
    expect(tracks[1].began).toBeCloseTo(47.978, 3);
  });

  it("leaves out the edits without moving anything", () => {
    const bytes = head([[41_000, -1], [0, 0]], []), length = bytes.length;
    withoutEdits(bytes.buffer);
    expect(bytes.length).toBe(length);
    expect(readTracks(view(bytes))[0].began).toBe(0);
  });

  it("tells which run a piece came from", () => {
    const tracks = (began: number) => [{ id: 1, scale: 1000, began, picture: true }];
    const runs = [{ from: 3, tracks: tracks(17.5) }, { from: 8, tracks: tracks(46) }];
    expect(runOf(runs, 10, 60, [{ id: 1, time: 12_500 }])?.start).toBe(58.5);
    // The same piece from the run that began earlier and went on past the other.
    expect(runOf(runs, 10, 60, [{ id: 1, time: 42_000 }])?.start).toBe(59.5);
    expect(runOf(runs, 2, 12, [{ id: 1, time: 0 }])).toBeNull();
  });

  it("reads the list", () => {
    const list = readList('#EXTM3U\n#EXT-X-MAP:URI="hls1/main/init.mp4?a=1"\n#EXTINF:6.0,\nhls1/main/0.mp4?a=1\n#EXTINF:4.5,\nhls1/main/1.mp4?a=1\n#EXT-X-ENDLIST', "http://tv/emby/videos/1/main.m3u8?b=2");
    expect(list).toEqual({ pieces: ["http://tv/emby/videos/1/hls1/main/0.mp4?a=1", "http://tv/emby/videos/1/hls1/main/1.mp4?a=1"], starts: [0, 6], head: "http://tv/emby/videos/1/hls1/main/init.mp4?a=1" });
  });
});

describe("following a stream", () => {
  afterEach(() => { vi.unstubAllGlobals(); });
  const serve = (pieces: Record<string, Uint8Array>, kind: string) => vi.stubGlobal("fetch", async (url: string) => {
    if (url.includes(".m3u8")) return new Response(`${kind === "mp4" ? '#EXT-X-MAP:URI="init.mp4"\n' : ""}${Array.from({ length: 20 }, (_, i) => `#EXTINF:6,\n${i}.${kind}`).join("\n")}`);
    const name = url.split("/").pop()!;
    return pieces[name] ? new Response(pieces[name].slice().buffer as ArrayBuffer) : new Response(null, { status: 500 });
  });

  it("tells how far a TS is from its list", async () => {
    const bytes = new Uint8Array(376);
    bytes.set(packet(41)); bytes.set(packet(41.1), 188);
    serve({ "8.ts": bytes }, "ts");
    const time = new TrueTime("http://tv/master.m3u8");
    await time.ask(50);
    expect(time.shift).toBeCloseTo(-7, 3);
  });

  it("writes the real time into MP4 pieces, the picture's and the sound's each", async () => {
    serve({ "init.mp4": head([[41_000, -1], [0, 0]], [[47_978, -1], [0, 0]]) }, "mp4");
    const time = new TrueTime("http://tv/master.m3u8"), first = piece(0, 0), next = piece(12288 * 8, 48_000);
    await time.mend(first.buffer, 8);
    await time.mend(next.buffer, 9);
    const times = (bytes: Uint8Array) => { const at = [...bytes].map((_, i) => i).filter(i => String.fromCharCode(...bytes.slice(i, i + 4)) === "tfdt"); return [view(bytes).getUint32(at[0] + 12) / 12288, view(bytes).getUint32(at[1] + 8) / 48_000]; };
    expect(times(first)[0]).toBeCloseTo(41 + AHEAD, 3);
    expect(times(first)[1]).toBeCloseTo(47.978 + AHEAD, 3);
    expect(times(next)[0]).toBeCloseTo(49 + AHEAD, 3);
    expect(times(next)[1]).toBeCloseTo(48.978 + AHEAD, 3);
  });
});
