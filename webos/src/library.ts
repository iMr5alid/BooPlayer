/** The questions the screens ask a server about its films and shows. */
import { winners } from "./awards";
import type { Emby, Query } from "./emby/api";
import type { Item, MediaSource } from "./emby/types";
import { rangeOf, resolutionOf, videoOf, withMarks } from "./quality";
import { hasTmdb, numbersFor } from "./tmdb";
import { listType, outsideList, type ListName } from "./trends";
import type { Award } from "./winners";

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

const imdbOf = (item: Item) => Object.entries(item.ProviderIds ?? {}).find(([name]) => name.toLowerCase() === "imdb")?.[1]?.toLowerCase();
/** The numbers a title goes by everywhere. Two titles that share one are the same. */
export const numbersOf = (item: Item): string[] => Object.entries(item.ProviderIds ?? {}).flatMap(([name, value]) => {
  const source = name.toLowerCase(), id = (value ?? "").trim().toLowerCase();
  return /^(tmdb|tvdb)$/.test(source) && /^0*[1-9]\d*$/.test(id) || source === "imdb" && /^tt0*[1-9]\d*$/.test(id) ? [`${source}.${id}`] : [];
});

/** A name without what one library writes and another leaves out. */
const plain = (name: string) => name.toLowerCase().replace(/[([](4k|uhd|hdr|1080p|2160p|\d{4})[)\]]/g, "").replace(/\b(4k|uhd|1080p|2160p)\b/g, "").replace(/[\s!-/:-@[-`{-~\u2010-\u2027\u00b7\u060c\u061b\u061f]+/g, "");
/** Goes by what a title is called. Two that are numbered by the same place as different titles are different. */
export function isNamedSame(one: Item, other: Item): boolean {
  const places = (item: Item) => numbersOf(item).map(number => number.split(".")[0]);
  if (places(one).some(place => places(other).includes(place)) || one.ProductionYear !== other.ProductionYear) return false;
  const names = (item: Item) => [item.Name, item.OriginalTitle].flatMap(name => name && plain(name) || []);
  return names(one).some(name => names(other).includes(name));
}

/** A file, and the title it's of. A show has none of its own, so no `sourceId`. */
export type Copy = { item: Item; source: MediaSource; sourceId?: string };
/** One of the files a title can be watched in. A show has no one file. */
export type Version = { item: Item; sourceId?: string; /** What tells it from the others: 4K, FHD, or 4K HDR10 beside another 4K. */ name: string };

/** How long ago something may have come out and still be new. */
const NEW_DAYS = 540;

/** What was answered in Surprise Me. */
export type Wish = { type?: string; time?: string; started?: string; genres?: string[] };
/** Those that fit it, or the closest to it when none do. */
export type Picks = { items: Item[]; close: boolean };
const MINUTE = 600_000_000;
const fitsTime = (item: Item, time: string | undefined) => {
  if (!time || time === "any" || item.Type !== "Movie") return true;
  const minutes = Math.round((item.RunTimeTicks ?? 0) / MINUTE);
  return minutes > 0 && (time === "short" ? minutes <= 90 : time === "normal" ? minutes > 90 && minutes <= 140 : minutes > 140);
};
const typesOf = (type: string | undefined) => type === "movie" ? "Movie" : type === "show" ? "Series" : TITLES;

export type Awarded = { items: Item[]; won: Record<string, Award[]> };
export const hasBackdrop = (item: Item) => (item.BackdropImageTags?.length ?? 0) > 0;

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
    return withMarks(await this.withShows([...resume.Items, ...next.Items.filter(item => !ids.has(item.Id) && !started.has(item.SeriesId))]));
  }

  private shows = new Map<string, Item>();
  /** Episodes with the show they're of, which is what has a number elsewhere. */
  async withShows(items: Item[]): Promise<Item[]> {
    if (!hasTmdb) return items;
    const wanted = [...new Set(items.flatMap(item => item.Type === "Episode" && item.SeriesId && !this.shows.has(item.SeriesId) ? item.SeriesId : []))];
    if (wanted.length) {
      const found = await this.ask({ Ids: wanted.join(","), IncludeItemTypes: "Series", Fields: "ProviderIds" }).catch(() => []);
      for (const show of found) this.shows.set(show.Id, show);
    }
    return items.map(item => { const show = item.SeriesId && this.shows.get(item.SeriesId); return show ? { ...item, show } : item; });
  }

  async added(): Promise<Item[]> {
    return this.ask({ SortBy: "DateCreated,SortName", SortOrder: "Descending", Limit: SIZE });
  }

  /**
   * Reads the films or the shows that came out lately, the last ones added first, a page at a time,
   * and then everything else by when it was added. A title that's in two libraries, such as in 4K and
   * in Full HD, is there once. An empty page is the end.
   */
  newest(kind: "movies" | "series", now = Date.now()): (start: number) => Promise<Item[]> {
    const since = new Date(now - NEW_DAYS * 86_400_000).toISOString();
    let seen = new Set<string>(), read = 0, old = false, ended = false;
    const once = (items: Item[]) => items.filter(item => {
      const keys = [item.Id, ...numbersOf(item)], first = !keys.some(key => seen.has(key));
      // The numbers a second copy has beside the one they share lead on to a third.
      keys.forEach(key => seen.add(key));
      return first;
    });
    return async start => {
      if (start === 0) { seen = new Set(); read = 0; old = ended = false; }
      const page: Item[] = [];
      while (!ended && page.length < 20) {
        if (!old && kind === "series") { page.push(...once(await this.goingOn(since))); old = true; continue; }
        const more = await this.ask({
          IncludeItemTypes: kind === "movies" ? "Movie" : "Series", SortBy: kind === "movies" ? "DateCreated,SortName" : "DateLastContentAdded,SortName", SortOrder: "Descending",
          MinPremiereDate: old ? undefined : since, StartIndex: read, Limit: 60
        });
        read += 60;
        page.push(...once(more));
        if (more.length >= 60) continue;
        ended = old; old = true; read = 0;
      }
      return page;
    };
  }

  /** The shows with episodes that came out since, the last one added first: a show is as new as its last episode. */
  private async goingOn(since: string): Promise<Item[]> {
    const episodes = await this.ask({ IncludeItemTypes: "Episode", MinPremiereDate: since, SortBy: "DateCreated,SortName", SortOrder: "Descending", Fields: "", Limit: 300, EnableUserData: false });
    const ids = [...new Set(episodes.flatMap(item => item.SeriesId ?? []))].slice(0, 60);
    if (!ids.length) return [];
    const shows = new Map((await this.ask({ IncludeItemTypes: "Series", Ids: ids.join(",") })).map(show => [show.Id, show]));
    return ids.flatMap(id => shows.get(id) ?? []);
  }

  /** Every file of a title: its own, and then the ones another library has of it. */
  async copies(item: Item): Promise<Copy[]> {
    const fields = "ProviderIds,MediaSources";
    const same = async (of: Item, type: string) => {
      const numbers = numbersOf(of);
      if (numbers.length) {
        const found = await this.ask({ IncludeItemTypes: type, AnyProviderIdEquals: numbers.join(","), Fields: fields, Limit: 12 });
        // A server that doesn't know the question answers with anything.
        const shared = found.filter(one => one.Id !== of.Id && numbersOf(one).some(number => numbers.includes(number)));
        if (shared.length) return shared;
      }
      // Libraries often fill in different numbers for a title, or none. An episode's name says little by itself.
      if (type === "Episode" || !of.Name || !of.ProductionYear) return [];
      const named = await this.ask({ IncludeItemTypes: type, SearchTerm: of.Name, Years: of.ProductionYear, Fields: `${fields},OriginalTitle,ProductionYear`, Limit: 12 });
      return named.filter(one => one.Id !== of.Id && isNamedSame(of, one));
    };
    const files: Copy[] = [];
    const take = (one: Item) => { for (const source of one.MediaSources ?? []) if (videoOf(source.MediaStreams)) files.push({ item: one, source, sourceId: source.Id }); };
    if (item.Type === "Movie" || item.Type === "Episode") {
      take(item);
      const copies = await same(item, item.Type);
      copies.forEach(take);
      // Episodes often have no numbers of their own, but their shows do.
      if (!copies.length && item.Type === "Episode" && item.SeriesId && item.IndexNumber != null && item.ParentIndexNumber != null) {
        const show = item.show ?? await this.emby.item(item.SeriesId);
        for (const other of await same(show, "Series")) {
          const { Items } = await this.emby.get<{ Items: Item[] }>(`/Shows/${other.Id}/Episodes`, { UserId: this.emby.session.userId, Season: item.ParentIndexNumber, Fields: fields });
          const episode = Items.find(one => one.IndexNumber === item.IndexNumber && one.ParentIndexNumber === item.ParentIndexNumber);
          if (episode) take(episode);
        }
      }
    } else if (item.Type === "Series") {
      const others = await same(item, "Series");
      if (!others.length) return [];
      // A show is in what its first episode is in.
      await Promise.all([item, ...others].map(async (show, at) => {
        const [first] = await this.ask({ ParentId: show.Id, IncludeItemTypes: "Episode", Fields: fields, Limit: 1 });
        const source = first?.MediaSources?.[0];
        if (source && videoOf(source.MediaStreams)) files[at] = { item: show, source };
      }));
    }
    return files.filter(Boolean);
  }

  /**
   * Every quality a title is there in, the best first: its own files, and the ones another library has
   * of it. One of each is enough, and a file that's `current` goes before others as good as it. Empty
   * for a title that's only there in one.
   */
  async versions(item: Item, current?: string): Promise<Version[]> {
    const files = await this.copies(item);
    const isCurrent = (file: Copy) => file.item.Id === item.Id && (!current || !file.sourceId || file.sourceId === current);
    const looks = new Map<string, Copy & { size: string }>();
    for (const file of [...files.filter(isCurrent), ...files.filter(one => !isCurrent(one))]) {
      const video = videoOf(file.source.MediaStreams), size = resolutionOf(video);
      if (size && !looks.has(`${size} ${rangeOf(video)}`)) looks.set(`${size} ${rangeOf(video)}`, { ...file, size });
    }
    if (looks.size < 2) return [];
    const worth = ({ source }: { source: MediaSource }) => (videoOf(source.MediaStreams)?.Height ?? 0) * 1e6 + (source.Bitrate ?? 0) / 1e3;
    const sizes = [...looks.values()].map(one => one.size);
    return [...looks].sort(([, a], [, b]) => worth(b) - worth(a)).map(([look, one]) => ({ item: one.item, sourceId: one.sourceId, name: sizes.filter(size => size === one.size).length === 1 ? one.size : look }));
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
        const id = imdbOf(item);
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

  /** The newest award winners this server has, and what each of them won. */
  async awarded(kind: "movies" | "series", most = 50): Promise<Awarded> {
    const list = await winners(kind), won: Record<string, Award[]> = {};
    const items = (await this.here(kind, list.map(one => one.id), most)).slice(0, most);
    const byId = new Map(list.map(one => [one.id, one.awards]));
    for (const item of items) won[item.Id] = byId.get(imdbOf(item) ?? "") ?? [];
    return { items, won };
  }

  // --- Explore ---------------------------------------------------------------

  /** A few of what people are watching that the viewer hasn't seen, other ones every day. */
  async spotlight(most = 8): Promise<Item[]> {
    const lists = await Promise.all([this.trending("movies", undefined, 30), this.trending("series", undefined, 30)]);
    const items = takingTurns(lists.map((list, at) => shuffledToday(list.filter(item => hasBackdrop(item) && !item.UserData?.Played), 3 + at)));
    return items.length < FEWEST ? [] : items.slice(0, most);
  }

  /** The genres of the day, each with the five titles that stand for it. */
  async genresOfTheDay(tiles: Tile[], most = 2): Promise<{ tile: Tile; items: Item[] }[]> {
    const found: { tile: Tile; items: Item[] }[] = [], taken = new Set<string>();
    for (const tile of shuffledToday(tiles, 7).slice(0, 8)) {
      if (found.length === most) break;
      const lists = await Promise.all([this.trending("movies", tile.genre, 30), this.trending("series", tile.genre, 30)]).catch(() => []);
      const more = await this.ask({ Genres: tile.genre, SortBy: "CommunityRating,SortName", SortOrder: "Descending", Limit: 24 });
      const items: Item[] = [], seen = new Set<string>();
      for (const item of [...takingTurns(lists), ...more]) {
        if (!hasBackdrop(item) || seen.has(item.Id) || taken.has(item.Id)) continue;
        seen.add(item.Id);
        if (items.push(item) === 5) break;
      }
      if (items.length < 5) continue;
      items.forEach(item => taken.add(item.Id));
      found.push({ tile, items });
    }
    return found;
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

  // --- Surprise Me -----------------------------------------------------------

  /** Titles by chance, whose pictures stand for the answers. */
  async faces(): Promise<Item[]> {
    return (await this.ask({ SortBy: "Random", Fields: "Genres", Limit: 100 })).filter(hasBackdrop);
  }

  async genreNames(type: string | undefined): Promise<string[]> {
    const { Items } = await this.emby.get<{ Items: Item[] }>("/Genres", { UserId: this.emby.session.userId, IncludeItemTypes: typesOf(type), Recursive: true, SortBy: "SortName" });
    return [...new Set((Items ?? []).map(one => one.Name).filter(Boolean))];
  }

  /** Titles by chance that fit, the better ones first. An answer nothing fits is let go of, one after another. */
  async picks(wish: Wish): Promise<Picks> {
    const shows = wish.type === "show";
    // Something that was seen is no surprise, and a show is new or started as was asked.
    const going = shows && (wish.started === "new" || wish.started === "started") ? [...new Set((await this.watching().catch(() => [])).flatMap(item => item.SeriesId ?? []))] : [];
    const from = async (left: Set<string>) => {
      const genres = left.has("genres") ? undefined : wish.genres?.join("|") || undefined, progress = left.has("started") ? undefined : wish.started;
      if (progress === "started" && !going.length) return [];
      const found = await this.ask({
        IncludeItemTypes: typesOf(wish.type), SortBy: "Random", Genres: genres, Limit: 100,
        Filters: shows || left.has("seen") ? undefined : "IsUnplayed", Ids: progress === "started" ? going.join(",") : undefined
      });
      return found.filter(item => (left.has("time") || fitsTime(item, wish.time))
        && (!progress || progress === "either" || !item.UserData?.Played && going.includes(item.Id) === (progress === "started")));
    };
    const left = new Set<string>();
    let items = await from(left);
    for (const [name, asked] of [["seen", !shows], ["started", shows], ["time", wish.time], ["genres", wish.genres?.length]] as const) {
      if (items.length) break;
      if (!asked) continue;
      left.add(name);
      items = await from(left);
    }
    // One of each, where a title is there in 4K and in Full HD.
    const known = new Set<string>();
    items = items.filter(item => { const keys = [item.Id, ...numbersOf(item)], first = !keys.some(key => known.has(key)); keys.forEach(key => known.add(key)); return first; });
    const good = (item: Item) => (item.CommunityRating ?? 0) >= 6.5 && hasBackdrop(item);
    left.delete("seen");
    return { items: [...items.filter(good), ...items.filter(item => !good(item))], close: left.size > 0 };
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
    const of = (type: string, numbers: string[]) => numbers.length ? this.ask({ IncludeItemTypes: type, AnyProviderIdEquals: numbers.map(number => `tmdb.${number}`).join(",") }) : [];
    const [here, elsewhere] = await Promise.all([
      this.ask({ SearchTerm: words, IncludeItemTypes: "Movie,Series,Episode,Person", Limit: 60 }),
      numbersFor(words).then(async ({ movies, series }) => (await Promise.all([of("Movie", movies), of("Series", series)])).reduce<Item[]>((all, some) => all.concat(some), []), () => [])
    ]);
    const known = new Set(here.map(item => item.Id));
    return [...elsewhere.filter(item => !known.has(item.Id)), ...here];
  }
}
