/**
 * What people are watching, read from Cinemeta, the public catalog Stremio
 * runs. Only ids and ratings are kept, for two days: names and pictures come
 * from the viewer's own server.
 */
import { request } from "./emby/api";

export type ListName = "movies" | "series" | "bestMovies" | "bestSeries";
const LISTS: Record<ListName, [type: "movie" | "series", catalog: string]> = {
  movies: ["movie", "top"],
  series: ["series", "top"],
  bestMovies: ["movie", "imdbRating"],
  bestSeries: ["series", "imdbRating"]
};
export type OutsideList = { ids: string[]; ratings: Record<string, number> };

const HOST = "https://v3-cinemeta.strem.io";
const MAX_AGE = 2 * 24 * 3600_000;
const PAGES = 3;
const coming = new Map<string, Promise<OutsideList>>();

export const listType = (list: ListName) => LISTS[list][0];

export function outsideList(list: ListName, genre?: string): Promise<OutsideList> {
  const named = genre == null ? undefined : outsideGenre(genre, list);
  if (genre != null && !named) return Promise.resolve({ ids: [], ratings: {} });
  const key = `boo.trend.${list}${named ? `.${named}` : ""}`;
  let wait = coming.get(key);
  if (!wait) {
    wait = load(key, list, named).finally(() => coming.delete(key));
    coming.set(key, wait);
  }
  return wait;
}

async function load(key: string, list: ListName, genre?: string): Promise<OutsideList> {
  let kept: (OutsideList & { at: number }) | null = null;
  try { kept = JSON.parse(localStorage.getItem(key) ?? "null"); } catch { /* read anew */ }
  const age = Date.now() - (kept?.at ?? 0);
  if (kept?.ids.length && age >= 0 && age < MAX_AGE) return kept;
  try {
    const read = await fetchList(list, genre);
    if (!read.ids.length) return kept ?? read;
    try { localStorage.setItem(key, JSON.stringify({ at: Date.now(), ...read })); } catch { /* no room: read again next time */ }
    return read;
  } catch {
    return kept ?? { ids: [], ratings: {} };
  }
}

async function fetchList(list: ListName, genre?: string): Promise<OutsideList> {
  const [type, catalog] = LISTS[list];
  const ids: string[] = [], ratings: Record<string, number> = {};
  const seen = new Set<string>();
  for (let page = 0; page < PAGES; page++) {
    const before = ids.length;
    const wanted = [genre && `genre=${encodeURIComponent(genre)}`, page > 0 && `skip=${before}`].filter(Boolean).join("&");
    try {
      const answer = await request(`${HOST}/catalog/${type}/${catalog}${wanted ? `/${wanted}` : ""}.json`, {}, 12_000);
      if (!answer.ok) throw new Error(`HTTP ${answer.status}`);
      const metas = (await answer.json() as { metas?: { id?: string; imdb_id?: string; imdbRating?: string }[] }).metas ?? [];
      for (const meta of metas) {
        const id = String(meta.imdb_id ?? meta.id ?? "");
        if (!/^tt\d+$/.test(id) || seen.has(id)) continue;
        seen.add(id);
        ids.push(id);
        const rating = Number.parseFloat(meta.imdbRating ?? "");
        if (Number.isFinite(rating)) ratings[id] = rating;
      }
    } catch (error) {
      if (page === 0) throw error;
      break;
    }
    if (ids.length === before) break;
  }
  return { ids, ratings };
}

const SERIES_ONLY = ["Reality-TV", "Talk-Show", "Game-Show"];
const GENRES: [RegExp, string][] = [
  [/sci-?fi|science.?fiction|خيال علمي/, "Sci-Fi"],
  [/reality|واقع/, "Reality-TV"],
  [/talk|حواري/, "Talk-Show"],
  [/game.?show|مسابقات/, "Game-Show"],
  [/animation|anime|أنيم|انيم|أنمي|انمي|رسوم/, "Animation"],
  [/documentary|وثائقي/, "Documentary"],
  [/action|أكشن|اكشن|حركة/, "Action"],
  [/adventure|مغامر/, "Adventure"],
  [/biograph|سيرة/, "Biography"],
  [/comedy|كوميد/, "Comedy"],
  [/crime|جريم|جرائم/, "Crime"],
  [/family|kids|children|عائل|أطفال|اطفال/, "Family"],
  [/fantasy|فانتاز|خيال/, "Fantasy"],
  [/histor|تاريخ/, "History"],
  [/horror|رعب/, "Horror"],
  [/myster|غموض/, "Mystery"],
  [/romance|romantic|رومانس/, "Romance"],
  [/sport|رياض/, "Sport"],
  [/thriller|suspense|إثارة|اثارة|تشويق/, "Thriller"],
  [/\bwar\b|حرب/, "War"],
  [/western|غرب/, "Western"],
  [/drama|دراما/, "Drama"]
];

/** What the outside source calls a genre, in English or in Arabic, or undefined for one it has no list of. */
export function outsideGenre(name: string, list: ListName): string | undefined {
  const genre = GENRES.find(([words]) => words.test(name.toLowerCase()))?.[1];
  return genre && listType(list) === "movie" && SERIES_ONLY.includes(genre) ? undefined : genre;
}
