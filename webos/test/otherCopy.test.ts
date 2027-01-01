import { describe, expect, it } from "vitest";
import type { Emby } from "../src/emby/api";
import type { Item, MediaSource, Stream } from "../src/emby/types";
import type { Copy, Library } from "../src/library";
import { review } from "../src/player/otherCopy";
import { lacks, type Tv } from "../src/player/profile";

const tv = (more: Partial<Tv> = {}): Tv => ({ webos: 22, model: "", uhd: true, hdr: true, dolbyVision: true, hevc: true, av1: true, vp9: true, dts: [], receiver: false, flac: true, opus: true, hls: true, ...more });
const file = (Id: string, video: Partial<Stream>, Bitrate = 20e6) => ({ Id, Container: "mkv", Bitrate, MediaStreams: [{ Type: "Video", Index: 0, Width: 3840, Height: 2160, Codec: "hevc", ...video }, { Type: "Audio", Index: 1, Codec: "truehd" }] }) as MediaSource;
const small = { Width: 1920, Height: 1080, Codec: "h264", Profile: "High" }, hdr = { VideoRange: "HDR 10" };
const film = (Id: string, ...MediaSources: MediaSource[]): Item => ({ Id, Name: Id, Type: "Movie", MediaSources });
const look = (item: Item, copies: Copy[], set: Tv, more: { maxBitrate?: number; sourceId?: string; fromStart?: boolean } = {}) => {
  let searched = 0;
  const library = { copies: async () => { searched++; return copies; } } as unknown as Library;
  const emby = { item: async () => item } as unknown as Emby;
  return review({ item, sourceId: more.sourceId, fromStart: more.fromStart }, { emby, library, tv: set, settings: { maxBitrate: more.maxBitrate ?? 0 } }).then(found => ({ ...found, searched }));
};
const of = (item: Item): Copy[] => item.MediaSources!.map(source => ({ item, source, sourceId: source.Id }));

describe("what a TV lacks", () => {
  it("is named", () => {
    expect(lacks(tv(), file("a", hdr))).toEqual([]);
    expect(lacks(tv({ uhd: false, hdr: false }), file("a", hdr))).toEqual(["4K", "HDR10"]);
    expect(lacks(tv({ hevc: false }), file("a", {}))).toEqual(["HEVC"]);
    expect(lacks(tv(), file("a", { ...small, Profile: "High 10" }))).toEqual(["H.264 10-bit"]);
    expect(lacks(tv({ dolbyVision: false }), file("a", { VideoRangeType: "DOVI" }))).toEqual(["Dolby Vision"]);
  });
  it("isn't the sound", () => expect(lacks(tv(), file("a", small))).toEqual([]));
});

describe("a film the TV can't show", () => {
  const large = film("large", file("4k", hdr)), other = film("other", file("fhd", small, 8e6));
  const plain = tv({ uhd: false, hdr: false });

  it("plays at once where nothing is missing, without a search", async () => {
    const found = await look(large, of(other), tv());
    expect(found).toMatchObject({ missing: [], searched: 0 });
    expect(found.request.item.Id).toBe("large");
  });
  it("leads to the version in another library, where it was left", async () => {
    const left = { ...large, UserData: { PlaybackPositionTicks: 7e9 } } as Item;
    const { missing, other: to } = await look(left, [...of(left), ...of(other)], plain);
    expect(missing).toEqual(["4K", "HDR10"]);
    expect(to).toMatchObject({ quality: "Full HD", request: { sourceId: "fhd", item: { Id: "other", UserData: { PlaybackPositionTicks: 7e9 } } } });
  });
  it("leads to another file of its own, the best of those the TV shows", async () => {
    const both = film("both", file("4k", hdr), file("hd", { ...small, Width: 1280, Height: 720 }), file("fhd", small), file("10", { ...small, Profile: "High 10" }));
    expect((await look(both, of(both), plain)).other).toMatchObject({ quality: "Full HD", request: { sourceId: "fhd", item: { Id: "both" } } });
    expect(await look(both, of(both), plain, { sourceId: "hd" })).toMatchObject({ missing: [], searched: 0 });
  });
  it("has nowhere to lead where every version has the same", async () => {
    const same = film("same", file("4k2", hdr));
    const found = await look(large, [...of(large), ...of(same)], plain);
    expect(found.missing).toHaveLength(2);
    expect(found.other).toBeUndefined();
  });
  it("says nothing of a quality the viewer lowered", async () => {
    expect(await look(large, of(other), plain, { maxBitrate: 10e6 })).toMatchObject({ missing: [], searched: 0 });
  });
});
