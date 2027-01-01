import { describe, expect, it } from "vitest";
import type { MediaSource, Stream } from "../src/emby/types";
import { playersFor, soundFor } from "../src/player/plan";
import { dtsFrom, piecesFor, profileFor, type Tv, versionFrom, waysFor } from "../src/player/profile";

const tv = (more: Partial<Tv> = {}): Tv => ({ webos: 22, model: "", uhd: true, hdr: true, dolbyVision: true, hevc: true, av1: true, vp9: true, dts: ["mkv"], receiver: false, flac: true, opus: true, hls: true, ...more });
const sound = (Codec: string, more: Partial<Stream> = {}): Stream => ({ Type: "Audio", Codec, Index: 1, Channels: 6, Language: "eng", ...more }) as Stream;
const film = (video: Partial<Stream>, sounds: Stream[] = [sound("eac3")], Container = "mkv") => ({ Id: "1", Container, MediaStreams: [{ Type: "Video", Index: 0, Width: 3840, Height: 2160, ...video }, ...sounds] }) as MediaSource;
const vision = (ExtendedVideoSubType: string) => ({ Codec: "hevc", Profile: "Main 10", ExtendedVideoType: "DolbyVision", ExtendedVideoSubType });
const ways = (set: Tv, source: MediaSource) => waysFor(set, source, source.MediaStreams!.find(one => one.Type === "Audio"));

describe("how a film is played", () => {
  it("as it is, wherever the TV takes it", () => {
    expect(ways(tv(), film({ Codec: "hevc", Profile: "Main 10", VideoRange: "HDR 10" }))[0]).toBe("direct");
    expect(ways(tv(), film({ Codec: "h264", Width: 1920, Height: 1080 }, [sound("dts")]))[0]).toBe("direct");
    expect(ways(tv(), film(vision("DoviProfile81"), undefined, "mp4"))[0]).toBe("direct");
  });
  it("in another wrapping where an MKV would lose its Dolby Vision, and as it is after that", () => {
    expect(ways(tv(), film(vision("DoviProfile81")))).toEqual(["remux", "direct", "convert"]);
    expect(ways(tv(), film(vision("DoviProfile50")))).toEqual(["remux", "convert"]);
    expect(ways(tv({ webos: 25 }), film(vision("DoviProfile81")))[0]).toBe("direct");
    // A disc's two layers play as ordinary HDR on any LG.
    expect(ways(tv(), film(vision("DoviProfile76")))[0]).toBe("direct");
  });
  it("with only the sound converted when that's all the TV lacks", () => {
    expect(ways(tv(), film({ Codec: "hevc" }, [sound("truehd", { Channels: 8 })]))).toEqual(["remux", "convert"]);
    expect(ways(tv({ dts: [] }), film({ Codec: "hevc" }, [sound("dts")]))[0]).toBe("remux");
  });
  it("converted when the TV can't show the picture", () => {
    expect(ways(tv({ uhd: false }), film({ Codec: "hevc" }))).toEqual(["convert"]);
    expect(ways(tv({ hdr: false }), film({ Codec: "hevc", VideoRange: "HDR 10" }))).toEqual(["convert"]);
    expect(ways(tv(), film({ Codec: "h264", Profile: "High 10" }))).toEqual(["convert"]);
  });
  it("with the Dolby Digital beside a TrueHD", () => {
    const beside = film({ Codec: "hevc" }, [sound("truehd", { Index: 1, Channels: 8, IsDefault: true }), sound("ac3", { Index: 2 }), sound("ac3", { Index: 3, Language: "fre" })]);
    expect(soundFor(tv(), beside, undefined, { audioLanguage: "" })?.Index).toBe(2);
    expect(soundFor(tv(), beside, 1, { audioLanguage: "" })?.Index).toBe(1);
  });
});

describe("what the server is asked for", () => {
  it("is MP4 pieces for Dolby Vision, and TS for the rest", () => {
    expect(piecesFor("remux", film(vision("DoviProfile81")))).toBe("mp4");
    expect(piecesFor("remux", film(vision("DoviProfile76")))).toBe("ts");
    expect(piecesFor("remux", film({ Codec: "hevc" }))).toBe("ts");
    expect(piecesFor("convert", film(vision("DoviProfile50")))).toBe("ts");
  });
  it("keeps surround in Dolby Digital", () => {
    const first = (channels: number, inPage = false) => profileFor(tv(), "remux", 1, { channels, inPage }).TranscodingProfiles[0].AudioCodec.split(",");
    expect(first(8)[0]).toBe("ac3");
    expect(first(2)[0]).toBe("aac");
    expect(first(6)).toContain("eac3");
    expect(first(6, true)).not.toContain("eac3");
  });
  it("is played by the TV, but for Dolby Vision that the page can carry", () => {
    expect(playersFor(tv(), "ts", 20e6, true, true)).toEqual(["tv", "page"]);
    expect(playersFor(tv(), "mp4", 20e6, true, true)).toEqual(["page", "tv"]);
    expect(playersFor(tv(), "mp4", 80e6, true, true)).toEqual(["tv", "page"]);
    expect(playersFor(tv(), "mp4", 20e6, true, false)).toEqual(["tv", "page"]);
    expect(playersFor(tv(), "ts", 20e6, false, false)).toEqual(["page"]);
  });
});

describe("the TV", () => {
  it("is known by its version", () => {
    expect(versionFrom("Chrome/87.0", "7.2.0", "3.1")).toBe(22);
    expect(versionFrom("Chrome/68.0", "5.3.0", "4.1")).toBe(5);
    expect(versionFrom("Chrome/120.0")).toBe(25);
  });
  it("takes DTS where LG left it in", () => {
    expect(dtsFrom(22, null, false)).toEqual(["mkv"]);
    expect(dtsFrom(5, null, false)).toEqual([]);
    expect(dtsFrom(23, "dts,truehd", false)).toEqual(["mkv", "mp4", "ts"]);
  });
});
