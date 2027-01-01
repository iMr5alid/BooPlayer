/** The questions the screens ask a server about its films and shows. */
import type { Emby, Query } from "./emby/api";
import type { Item } from "./emby/types";
import { withMarks } from "./quality";
import { listType, outsideList, type ListName } from "./trends";

export const FIELDS = "Genres,ProductionYear,ProviderIds,OfficialRating,RecursiveItemCount,Overview,OriginalTitle,CommunityRating,PrimaryImageAspectRatio";
const TITLES = "Movie,Series";
const BATCH = 100;
const FEWEST = 3;
const SIZE = 15;

export type Platform = { name: string; studios: string[] };
export const PLATFORMS: Platform[] = [
  { name: "Netflix", studios: ["Netflix", "Netflix Animation"] },
  { name: "HBO Max", studios: ["HBO", "HBO Max", "Max", "HBO Films"] },
  { name: "Apple TV+", studios: ["Apple TV+", "Apple TV", "Apple Studios"] },
  { name: "Prime Video", studios: ["Prime Video", "Amazon Prime Video", "Amazon Studios", "Amazon MGM Studios", "Amazon"] },
  { name: "Disney+", studios: ["Disney+", "Walt Disney Pictures"] },
  { name: "Shahid", studios: ["Shahid", "Shahid VIP", "شاهد"] },
  { name: "Hulu", studios: ["Hulu"] },
  { name: "Paramount+", studios: ["Paramount+", "Paramount+ with Showtime"] },
  { name: "Peacock", studios: ["Peacock"] },
  { name: "Showtime", studios: ["Showtime"] },
  { name: "AMC", studios: ["AMC", "AMC+"] },
  { name: "FX", studios: ["FX", "FXX"] },
  { name: "BBC", studios: ["BBC One", "BBC Two", "BBC Three", "BBC"] }
];

/** A wide card that stands for many titles. */
export type Tile = { name: string; count?: number; face?: Item; studios?: string[]; genre?: string };

export function takingTurns<T>(lists: T[][]): T[] {
  const longest = Math.max(0, ...lists.map(list => list.length));
  const all: T[] = [];
  for (let i = 0; i < longest; i++) for (const list of lists) if (i < list.length) all.push(list[i]);
  return all;
}

export const today = () => {
  const now = new Date();
  return Math.floor(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) / 86_400_000);
};

/** The same order all day, and another one tomorrow. */
export function shuffledToday<T>(list: T[], salt: number, day = today()): T[] {
  let seed = (day * 31 + salt) >>> 0;
  const random = () => {
    seed = (seed + 0x6D2B79F5) >>> 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const all = [...list];
  for (let i = all.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [all[i], all[j]] = [all[j], all[i]];
  }
  return all;
}

const hasBackdrop = (item: Item) => (item.BackdropImageTags?.length ?? 0) > 0;

export class Library {
  constructor(readonly emby: Emby) {}

  async ask(values: Query): Promise<Item[]> {
    return (await this.emby.items({ IncludeItemTypes: TITLES, GroupItemsIntoCollections: false, Fields: FIELDS, ...values })).Items ?? [];
  }

  async views(): Promise<Item[]> {
    const all = (await this.emby.get<{ Items: Item[] }>(`${this.emby.user}/Views`)).Items ?? [];
    return all.filter(view => !["livetv", "books", "games", "playlists", "music", "audiobooks"].includes(view.CollectionType ?? ""));
  }

  /** What was left in the middle, and then the next episodes of the shows being watched. */
  async watching(): Promise<Item[]> {
    const fields = `${FIELDS},MediaStreams`;
    const [resume, next] = await Promise.all([
      this.emby.get<{ Items: Item[] }>(`${this.emby.user}/Items/Resume`, { Recursive: true, MediaTypes: "Video", Limit: 20, Fields: fields }),
      this.emby.get<{ Items: Item[] }>("/Shows/NextUp", { UserId: this.emby.session.userId, Limit: 20, Fields: fields }).catch(() => ({ Items: [] }))
    ]);
    const started = new Set(resume.Items.map(item => item.SeriesId).filter(Boolean));
    const ids = new Set(resume.Items.map(item => item.Id));
    return withMarks([...resume.Items, ...next.Items.filter(item => !ids.has(item.Id) && !started.has(item.SeriesId))]);
  }

  async added(): Promise<Item[]> {
    return this.ask({ SortBy: "DateCreated,SortName", SortOrder: "Descending", Limit: SIZE });
  }

  async addedTo(view: Item): Promise<Item[]> {
    return await this.emby.get<Item[]>(`${this.emby.user}/Items/Latest`, { ParentId: view.Id, Limit: SIZE, Fields: FIELDS, GroupItems: true });
  }

  async similar(id: string, limit = 16): Promise<Item[]> {
    return (await this.emby.get<{ Items: Item[] }>(`/Items/${id}/Similar`, { UserId: this.emby.session.userId, Limit: limit, Fields: FIELDS })).Items ?? [];
  }

  // --- Lists people elsewhere keep -----------------------------------------

  private popular = new Map<string, Promise<Item[]>>();

  /** The titles of an outside list this server has, still in its order. */
  trending(list: ListName, genre?: string, enough = SIZE): Promise<Item[]> {
    const key = `${list}/${genre ?? ""}/${enough}`;
    let found = this.popular.get(key);
    if (!found) {
      found = outsideList(list, genre).then(({ ids }) => this.here(list, ids, enough));
      found.catch(() => this.popular.delete(key));
      this.popular.set(key, found);
    }
    return found;
  }

  async best(list: ListName, least = 8): Promise<Item[]> {
    const { ids, ratings } = await outsideList(list);
    const good = ids.filter(id => (ratings[id] ?? 0) >= least).sort((a, b) => ratings[b] - ratings[a]);
    return this.here(list, good, good.length);
  }

  private async here(list: ListName, ids: string[], enough: number): Promise<Item[]> {
    const type = listType(list) === "movie" ? "Movie" : "Series";
    const found = new Map<string, Item>();
    for (let start = 0; start < ids.length && found.size < enough; start += BATCH) {
      const some = ids.slice(start, start + BATCH);
      const wanted = new Set(some);
      for (const item of await this.ask({ IncludeItemTypes: type, AnyProviderIdEquals: some.map(id => `imdb.${id}`).join(","), Limit: some.length * 2 })) {
        const id = Object.entries(item.ProviderIds ?? {}).find(([name]) => name.toLowerCase() === "imdb")?.[1]?.toLowerCase();
        if (id && wanted.has(id) && !found.has(id)) found.set(id, item);
      }
    }
    return ids.flatMap(id => found.get(id) ?? []);
  }

  /** The titles at the top of Home: films and shows people are watching now, in turn. */
  async hero(): Promise<Item[]> {
    const lists = await Promise.all([this.trending("movies"), this.trending("series")]);
    return takingTurns(lists).filter(hasBackdrop).slice(0, 6);
  }

  async top(list: "movies" | "series"): Promise<Item[]> {
    const items = await this.trending(list);
    return items.length < FEWEST ? [] : items.slice(0, SIZE);
  }

  /** Titles close to what was watched and saved, a few of each, and what each was picked for. */
  async forYou(): Promise<{ items: Item[]; because: Record<string, string> }> {
    const suits = (item: Item) => (item.Type === "Movie" || item.Type === "Series") && !item.UserData?.Played && hasBackdrop(item);
    const seeds = new Map<string, string>();
    const [saved, watched] = await Promise.all([
      this.ask({ Filters: "IsFavorite", SortBy: "DateCreated", SortOrder: "Descending", Limit: 12 }),
      this.ask({ IncludeItemTypes: "Movie,Episode", Filters: "IsPlayed", SortBy: "DatePlayed", SortOrder: "Descending", Limit: 40 })
    ]);
    for (const item of saved) seeds.set(item.Id, item.Name);
    for (const item of watched) {
      const [id, name] = item.Type === "Episode" ? [item.SeriesId, item.SeriesName] : [item.Id, item.Name];
      if (id && name && !seeds.has(id)) seeds.set(id, name);
      if (seeds.size >= 20) break;
    }
    const some = shuffledToday([...seeds], 1).slice(0, 5);
    const skip = new Set(some.map(([id]) => id));
    const found = await Promise.all(some.map(async ([id, name]) => {
      try { return (await this.similar(id)).filter(item => suits(item) && !skip.has(item.Id)).map(item => ({ item, name })); } catch { return []; }
    }));
    const because: Record<string, string> = {};
    const items: Item[] = [];
    for (const { item, name } of takingTurns(found)) {
      if (because[item.Id] != null) continue;
      because[item.Id] = name;
      items.push(item);
      if (items.length === SIZE) break;
    }
    if (items.length < 6) {
      const more = [
        ...shuffledToday(takingTurns(await Promise.all([this.trending("movies"), this.trending("series")]).catch(() => [])), 2),
        ...await this.ask({ SortBy: "DateCreated,SortName", SortOrder: "Descending", Filters: "IsUnplayed", Limit: 40 })
      ];
      const taken = new Set(items.map(item => item.Id));
      for (const item of more) {
        if (items.length >= SIZE) break;
        if (!suits(item) || taken.has(item.Id)) continue;
        taken.add(item.Id);
        items.push(item);
      }
    }
    return { items: items.length < FEWEST ? [] : items, because };
  }

  // --- Tiles ----------------------------------------------------------------

  /** One title of a kind to stand for all of them, and how many there are. */
  private async glance(values: Query, start = 0): Promise<{ face?: Item; count: number }> {
    const page = await this.emby.items({ IncludeItemTypes: TITLES, GroupItemsIntoCollections: false, SortBy: "CommunityRating,SortName", SortOrder: "Descending", ...values, StartIndex: start, Limit: 6, EnableTotalRecordCount: true });
    return { face: page.Items.find(hasBackdrop) ?? page.Items[0], count: page.TotalRecordCount ?? page.Items.length };
  }

  async platforms(): Promise<Tile[]> {
    const tiles = await Promise.all(PLATFORMS.map(async ({ name, studios }): Promise<Tile | null> => {
      const { face, count } = await this.glance({ Studios: studios.join("|") });
      return count < FEWEST || !face ? null : { name, studios, count, face };
    }));
    return tiles.filter((tile): tile is Tile => tile != null);
  }

  async genres(): Promise<Tile[]> {
    const { Items } = await this.emby.get<{ Items: Item[] }>("/Genres", { UserId: this.emby.session.userId, IncludeItemTypes: TITLES, Recursive: true, SortBy: "SortName" });
    const worn = new Set<string>();
    const tiles: Tile[] = [];
    for (const { Name } of (Items ?? []).slice(0, 24)) {
      const { Items: faces } = await this.emby.items({ IncludeItemTypes: TITLES, SortBy: "CommunityRating,SortName", SortOrder: "Descending", Genres: Name, Limit: 8 });
      const face = faces.find(item => hasBackdrop(item) && !worn.has(item.Id)) ?? faces.find(hasBackdrop);
      if (!face) continue;
      worn.add(face.Id);
      tiles.push({ name: Name, genre: Name, face });
    }
    return tiles;
  }

  /** Every title behind a tile, a page at a time: for a genre, what people are watching of it first. */
  reader(tile: Tile): (start: number) => Promise<Item[]> {
    const seen = new Set<string>();
    let read = 0;
    const fresh = (items: Item[]) => items.filter(item => !seen.has(item.Id) && seen.add(item.Id));
    return async start => {
      if (start === 0) { seen.clear(); read = 0; }
      const page: Item[] = [];
      if (start === 0 && tile.genre) {
        page.push(...fresh(takingTurns(await Promise.all([this.trending("movies", tile.genre, 60), this.trending("series", tile.genre, 60)]).catch(() => []))));
      }
      while (page.length < 20) {
        const more = await this.ask({ SortBy: "PremiereDate,SortName", SortOrder: "Descending", Genres: tile.genre, Studios: tile.studios?.join("|"), StartIndex: read, Limit: 60 });
        if (!more.length) break;
        read += 60;
        page.push(...fresh(more));
      }
      return page;
    };
  }

  async search(words: string): Promise<Item[]> {
    return this.ask({ SearchTerm: words, IncludeItemTypes: "Movie,Series,Episode,Person", Limit: 60 });
  }
}
