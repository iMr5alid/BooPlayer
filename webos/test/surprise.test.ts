import { describe, expect, it } from "vitest";
import type { Emby } from "../src/emby/api";
import type { Item } from "../src/emby/types";
import { FEELINGS, genresOf } from "../src/feelings";
import { Library } from "../src/library";

const MINUTE = 600_000_000;
const title = (Id: string, Type: "Movie" | "Series", more: Partial<Item> & { minutes?: number } = {}): Item =>
  ({ Id, Name: Id, Type, Genres: [], CommunityRating: 7, BackdropImageTags: ["x"], RunTimeTicks: (more.minutes ?? 100) * MINUTE, ...more });

function server(all: Item[], watching: string[] = []) {
  const items = async (ask: Record<string, unknown>) => {
    const types = String(ask.IncludeItemTypes).split(","), genres = ask.Genres ? String(ask.Genres).split("|") : null, ids = ask.Ids ? String(ask.Ids).split(",") : null;
    return { Items: all.filter(one => types.includes(one.Type) && (!genres || one.Genres?.some(genre => genres.includes(genre))) && (!ids || ids.includes(one.Id)) && (ask.Filters !== "IsUnplayed" || !one.UserData?.Played)) };
  };
  return new Library({
    items, user: "/Users/me", session: { userId: "me" },
    get: async (path: string) => ({ Items: path.endsWith("Resume") ? watching.map(id => ({ Id: `${id}-1`, Type: "Episode", SeriesId: id })) : [] })
  } as unknown as Emby);
}
const ids = (items: Item[]) => items.map(one => one.Id);

describe("a feeling", () => {
  it("has the genres that go with it, in either language", () => {
    expect(genresOf("laughs", ["Comedy", "Drama", "كوميديا"])).toEqual(["Comedy", "كوميديا"]);
    expect(genresOf("any", ["Comedy"])).toEqual([]);
  });
  it("is there once", () => expect(new Set(FEELINGS.map(one => one.name)).size).toBe(FEELINGS.length));
});

describe("what is picked", () => {
  const films = [
    title("short", "Movie", { minutes: 80, Genres: ["Comedy"] }), title("normal", "Movie", { minutes: 120, Genres: ["Comedy"] }),
    title("long", "Movie", { minutes: 190, Genres: ["Drama"] }), title("seen", "Movie", { minutes: 80, Genres: ["Comedy"], UserData: { Played: true } as Item["UserData"] })
  ];
  it("fits the time and the feeling, and was never seen", async () => {
    expect(await server(films).picks({ type: "movie", time: "short", genres: ["Comedy"] })).toEqual({ items: [films[0]], close: false });
  });
  it("is the closest there is when nothing fits, and says so", async () => {
    const { items, close } = await server(films).picks({ type: "movie", time: "long", genres: ["Comedy"] });
    expect(ids(items)).toEqual(["short", "normal", "seen"]);
    expect(close).toBe(true);
  });
  it("is something seen only when nothing else is left, and that needs no word", async () => {
    expect(await server([films[3]]).picks({ type: "movie", genres: [] })).toEqual({ items: [films[3]], close: false });
  });
  it("has the better ones first", async () => {
    const poor = title("poor", "Movie", { CommunityRating: 4 });
    expect(ids((await server([poor, films[1]]).picks({ type: "either" })).items)).toEqual(["normal", "poor"]);
  });
  it("is there once in 4K and in Full HD", async () => {
    const copies = ["4k", "fhd"].map(id => title(id, "Movie", { ProviderIds: { Tmdb: "5" } }));
    expect(ids((await server(copies).picks({ type: "movie" })).items)).toEqual(["4k"]);
  });
  it("is a new show, or one that was started", async () => {
    const shows = [title("going", "Series"), title("fresh", "Series"), title("over", "Series", { UserData: { Played: true } as Item["UserData"] })];
    expect(ids((await server(shows, ["going"]).picks({ type: "show", started: "new" })).items)).toEqual(["fresh"]);
    expect(ids((await server(shows, ["going"]).picks({ type: "show", started: "started" })).items)).toEqual(["going"]);
    // None was started: any show is closer than nothing.
    const none = await server(shows).picks({ type: "show", started: "started" });
    expect(none.close).toBe(true);
    expect(none.items.length).toBe(3);
  });
  it("is nothing in an empty library", async () => expect(await server([]).picks({ type: "movie", time: "short" })).toEqual({ items: [], close: true }));
});
