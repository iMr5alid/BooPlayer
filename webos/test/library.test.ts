import { describe, expect, it } from "vitest";
import type { Emby } from "../src/emby/api";
import type { Item, MediaSource } from "../src/emby/types";
import { Library } from "../src/library";

const NOW = Date.UTC(2027, 0, 1), ago = (days: number) => new Date(NOW - days * 86_400_000).toISOString();
type Held = Item & { DateCreated?: string };

/** A server that sorts by when something was added, as Emby does. */
function server(all: Held[], deaf = false) {
  const items = async (ask: Record<string, unknown>) => {
    const types = String(ask.IncludeItemTypes).split(","), ids = ask.Ids ? String(ask.Ids).split(",") : null;
    const numbers = ask.AnyProviderIdEquals && !deaf ? String(ask.AnyProviderIdEquals).split(",") : null;
    const found = all.filter(one => types.includes(one.Type) && (!ids || ids.includes(one.Id)) && (!ask.ParentId || one.SeriesId === ask.ParentId)
      && (!ask.MinPremiereDate || (one.PremiereDate ?? "") > String(ask.MinPremiereDate))
      && (!ask.SearchTerm || one.Name.startsWith(String(ask.SearchTerm)) && one.ProductionYear === ask.Years)
      && (!numbers || Object.entries(one.ProviderIds ?? {}).some(([name, id]) => numbers.includes(`${name}.${id}`.toLowerCase()))))
      .sort((a, b) => (b.DateCreated ?? "").localeCompare(a.DateCreated ?? ""));
    const start = Number(ask.StartIndex ?? 0);
    return { Items: found.slice(start, start + Number(ask.Limit ?? 1000)) };
  };
  return new Library({
    items, session: { userId: "me" }, item: async (id: string) => all.find(one => one.Id === id)!,
    get: async (path: string) => ({ Items: all.filter(one => one.Type === "Episode" && one.SeriesId === path.split("/")[2]) })
  } as unknown as Emby);
}

const film = (Id: string, out: number, added: number, tmdb?: string): Held =>
  ({ Id, Name: Id, Type: "Movie", PremiereDate: ago(out), DateCreated: ago(added), ProviderIds: tmdb ? { Tmdb: tmdb } : {} });
const ids = (items: Item[]) => items.map(one => one.Id);

describe("the newest titles", () => {
  it("are not lost among old ones that were just added", async () => {
    const old = Array.from({ length: 50 }, (_, at) => film(`old${at}`, 9000, 1));
    const found = ids(await server([...old, film("new", 30, 20), film("newer", 10, 5)]).newest("movies", NOW)(0));
    expect(found.slice(0, 2)).toEqual(["newer", "new"]);
  });

  it("are there once in 4K and in Full HD", async () => {
    expect(ids(await server([film("4k", 9, 1, "5"), film("fhd", 9, 2, "5"), film("other", 9, 3, "6")]).newest("movies", NOW)(0))).toEqual(["4k", "other"]);
  });

  it("go on to the end, with nothing twice", async () => {
    const load = server(Array.from({ length: 130 }, (_, at) => film(`m${at}`, at * 10, at))).newest("movies", NOW), all: string[] = [];
    for (let page = await load(0); page.length; page = await load(all.length)) all.push(...ids(page));
    expect(all).toHaveLength(130);
    expect(new Set(all).size).toBe(130);
  });

  it("count a show as new as its last episode", async () => {
    const show = (Id: string, out: number, added: number): Held => ({ ...film(Id, out, added, Id.length.toString()), Type: "Series" });
    const episode = (Id: string, SeriesId: string, out: number, added: number): Held => ({ ...film(Id, out, added), Type: "Episode", SeriesId });
    const found = await server([show("long", 4000, 900), show("fresh", 20, 19), show("ended!", 6000, 0), episode("e1", "long", 2, 1), episode("e2", "fresh", 20, 19), episode("e3", "ended!", 5900, 0)]).newest("series", NOW)(0);
    expect(ids(found)).toEqual(["long", "fresh", "ended!"]);
  });
});

const file = (Id: string, height: number, range = "SDR"): MediaSource =>
  ({ Id, Bitrate: height * 1000, MediaStreams: [{ Type: "Video", Index: 0, Codec: "hevc", Width: Math.round(height * 16 / 9), Height: height, VideoRange: range }] }) as MediaSource;
const held = (Id: string, files: MediaSource[], tmdb = "10"): Held => ({ Id, Name: Id, Type: "Movie", ProviderIds: { Tmdb: tmdb }, MediaSources: files });

describe("the versions of a title", () => {
  const versions = async (all: Held[], current?: string, deaf = false) => (await server(all, deaf).versions(all[0], current)).map(one => [one.item.Id, one.sourceId, one.name]);

  it("are its files and the ones in another library", async () => {
    expect(await versions([held("it", [file("fhd", 1080)]), held("there", [file("4k", 2160, "HDR10")])])).toEqual([["there", "4k", "4K"], ["it", "fhd", "FHD"]]);
    expect(await versions([held("it", [file("fhd", 1080), file("4k", 2160)])])).toEqual([["it", "4k", "4K"], ["it", "fhd", "FHD"]]);
  });

  it("are none for a title that's there in one, or for another title", async () => {
    expect(await versions([held("it", [file("a", 1080), file("b", 1080)]), held("there", [file("c", 1080)]), held("other", [file("4k", 2160)], "99")], undefined, true)).toEqual([]);
  });

  it("keep the file that's open over one as good", async () => {
    expect(await versions([held("it", [file("a", 1080), file("b", 1080)]), held("there", [file("4k", 2160)])], "b")).toEqual([["there", "4k", "4K"], ["it", "b", "FHD"]]);
  });

  it("are known by name and year where the numbers don't help", async () => {
    const it_ = { ...held("it", [file("fhd", 1080)]), Name: "The Film", ProductionYear: 2019, ProviderIds: { Imdb: "tt0000001" } };
    const there = (Name: string, ProviderIds: Record<string, string> = {}, ProductionYear = 2019): Held => ({ ...held("there", [file("4k", 2160)]), Name, ProviderIds, ProductionYear });
    const both = [["there", "4k", "4K"], ["it", "fhd", "FHD"]];
    expect(await versions([it_, there("The Film")])).toEqual(both);
    expect(await versions([it_, there("The Film (4K)", { Tmdb: "5" })])).toEqual(both);
    expect(await versions([it_, there("The Film", { Imdb: "tt0000002" })])).toEqual([]);
    expect(await versions([it_, there("The Film", {}, 1981)])).toEqual([]);
    expect(await versions([it_, there("The Film Returns")])).toEqual([]);
  });

  it("say how two in 4K differ", async () => {
    const names = (await versions([held("it", [file("dv", 2160, "DolbyVision"), file("hdr", 2160, "HDR10"), file("fhd", 1080)])])).map(one => one[2]);
    expect(names).toEqual(["4K Dolby Vision", "4K HDR10", "FHD"]);
  });

  it("find the same episode of the show in another library", async () => {
    const show = (Id: string): Held => ({ Id, Name: Id, Type: "Series", ProviderIds: { Tvdb: "7" } });
    const episode = (Id: string, SeriesId: string, at: number, height: number): Held => ({ Id, Name: Id, Type: "Episode", SeriesId, ParentIndexNumber: 2, IndexNumber: at, MediaSources: [file(`f${Id}`, height)] });
    expect(await versions([episode("it", "a", 5, 2160), show("a"), show("b"), episode("b4", "b", 4, 1080), episode("b5", "b", 5, 1080)])).toEqual([["it", "fit", "4K"], ["b5", "fb5", "FHD"]]);
  });
});
