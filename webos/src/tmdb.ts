/**
 * What films and shows are about, in the language of the app, and their Arabic names, posters and
 * logos for who asked for them, all from TMDB. The server isn't asked and nothing is changed on it,
 * so it's the same on any server, and what TMDB has nothing for stays as its server has it.
 *
 * Each title takes one question, asked once it's on a page and kept on the TV for a month.
 */
import { useEffect, useMemo, useState, useSyncExternalStore } from "react";
import { request } from "./emby/api";
import type { Item } from "./emby/types";
import { language as spoken } from "./language";
import { changeOf, getSettings, type Language, patched, subscribe, tell } from "./store";

const KEY = __TMDB_KEY__;
const HOST = "https://api.themoviedb.org/3", PICTURES = "https://image.tmdb.org/t/p";
/** Without a key, which the build is given, titles stay as the server has them. */
export const hasTmdb = KEY !== "";

type Kind = "movie" | "tv";
/** One title in one language. Empty where TMDB has nothing in it. */
export type About = { name: string; about: string; poster: string; logo: string; at: number };

const MONTH = 30 * 24 * 3600_000, MOST = 1500, TOGETHER = 5, REST = 5 * 60_000, PATIENCE = 1500;
const ARABIC = /[\u0621-\u064A]/, LATIN = /[A-Za-z]/;
const tongue = (language: Language) => language === "ar" ? "ar-SA" : "en-US";
const inLanguage = (words: string | undefined, language: Language) => words && (language === "ar" ? ARABIC : LATIN).test(words) ? words.trim() : "";

async function ask<T>(path: string, values: Record<string, string> = {}): Promise<T> {
  const answer = await request(`${HOST}${path}?${new URLSearchParams({ api_key: KEY, ...values }).toString()}`, {}, 12_000);
  if (!answer.ok) throw new Error(`TMDB ${path}: HTTP ${answer.status}`);
  return await answer.json() as T;
}

// --- What's kept --------------------------------------------------------------

const place = (language: Language) => `boo.tmdb.${language}`;
const kept = new Map<Language, Map<string, About>>();
function shelf(language: Language): Map<string, About> {
  let all = kept.get(language);
  if (!all) {
    all = new Map();
    try { for (const [key, [name, about, poster, logo, at]] of Object.entries(JSON.parse(localStorage.getItem(place(language)) ?? "{}") as Record<string, [string, string, string, string, number]>)) all.set(key, { name, about, poster, logo, at }); } catch { /* read anew */ }
    kept.set(language, all);
  }
  return all;
}

let saving = 0;
function saveSoon(language: Language) {
  window.clearTimeout(saving);
  saving = window.setTimeout(() => {
    const all = [...shelf(language)].sort(([, one], [, other]) => other.at - one.at);
    const keep = (most: number) => localStorage.setItem(place(language), JSON.stringify(Object.fromEntries(all.slice(0, most).map(([key, { name, about, poster, logo, at }]) => [key, [name, about, poster, logo, at]]))));
    try { keep(MOST); } catch { try { keep(MOST / 4); } catch { /* no room: asked again next time */ } }
  }, 1500);
}

// --- Asking --------------------------------------------------------------------

const idOf = (item: Pick<Item, "ProviderIds">, name: string) => Object.entries(item.ProviderIds ?? {}).find(([key]) => key.toLowerCase() === name)?.[1];
const kindOf = (item: Item): Kind | null => item.Type === "Movie" ? "movie" : item.Type === "Series" ? "tv" : null;
/** What a title is kept under, or null for one TMDB can't be asked about. */
function keyOf(item: Item): string | null {
  const kind = kindOf(item), tmdb = idOf(item, "tmdb"), imdb = idOf(item, "imdb");
  return kind && (/^\d+$/.test(tmdb ?? "") ? `${kind}/${tmdb}` : /^tt\d+$/.test(imdb ?? "") ? `${kind}/${imdb}` : null);
}

type Picture = { file_path: string; iso_639_1: string | null };
type Title = { title?: string; name?: string; overview?: string; images?: { posters?: Picture[]; logos?: Picture[] } };

const numbers = new Map<string, string>();
/** TMDB's own number for what's kept under `key`, which an IMDb id has to be turned into. */
async function numberOf(key: string): Promise<string | null> {
  const [kind, id] = key.split("/");
  if (!id.startsWith("tt")) return id;
  const known = numbers.get(key);
  if (known) return known;
  const found = (await ask<Record<string, { id: number }[]>>(`/find/${id}`, { external_source: "imdb_id" }))[kind === "movie" ? "movie_results" : "tv_results"]?.[0]?.id;
  if (found) numbers.set(key, String(found));
  return found ? String(found) : null;
}

async function look(key: string, language: Language): Promise<About> {
  const nothing = { name: "", about: "", poster: "", logo: "", at: Date.now() };
  const number = await numberOf(key);
  if (!number) return nothing;
  const title = await ask<Title>(`/${key.split("/")[0]}/${number}`, { language: tongue(language), append_to_response: "images", include_image_language: language });
  const first = (pictures: Picture[] | undefined) => pictures?.find(one => one.iso_639_1 === language && !one.file_path.endsWith(".svg"))?.file_path ?? "";
  return { ...nothing, name: inLanguage(title.title ?? title.name, language), about: inLanguage(title.overview, language), poster: first(title.images?.posters), logo: first(title.images?.logos) };
}

type Question = { key: string; language: Language };
let waiting: Question[] = [], failures = 0, restUntil = 0, telling = 0;
const asking = new Set<string>(), missed = new Set<string>();
const nameOf = ({ key, language }: Question) => `${language}/${key}`;

function want(question: Question) {
  const name = nameOf(question);
  if (asking.has(name) || waiting.some(one => nameOf(one) === name) || Date.now() < restUntil) return;
  waiting.push(question);
  next();
}
function next() {
  while (asking.size < TOGETHER && waiting.length) {
    // The last one drawn is the likeliest to still be on the screen.
    const question = waiting.pop()!, { key, language } = question;
    asking.add(nameOf(question));
    look(key, language).then(about => {
      failures = 0;
      shelf(language).set(key, about);
      saveSoon(language);
      // Several that come together are drawn together.
      if (!telling) telling = window.setTimeout(() => { telling = 0; tell(); }, 200);
    }, error => {
      console.warn("[BooPlayer]", error);
      missed.add(nameOf(question));
      if (++failures >= TOGETHER) { failures = 0; waiting = []; restUntil = Date.now() + REST; }
      tell();
    }).finally(() => { asking.delete(nameOf(question)); next(); });
  }
}

/** What's known of a title in `language`. Asks for it when that hasn't been done. */
function aboutOf(item: Item | undefined, language: Language): About | undefined {
  const key = hasTmdb && item && keyOf(item);
  if (!key) return undefined;
  const known = shelf(language).get(key);
  // Not while the page is being drawn.
  if (!known || Date.now() - known.at > MONTH) void Promise.resolve().then(() => want({ key, language }));
  return known;
}

// --- For the pages ------------------------------------------------------------------

const picture = (path: string, size: string) => path && `${PICTURES}/${size}${path}`;

type Told = { about?: string; arabic?: About };
/** Only what something shows is asked for: an episode's row has its show's name, and nothing about it. */
const arabicOf = (item: Item | undefined) => getSettings().arabicTitles ? aboutOf(item, "ar") : undefined;

function dressed<T extends Item>(item: T, { about, arabic }: Told, show: About | undefined): T {
  if (!about && !arabic && !show) return item;
  const art = show ?? arabic;
  return {
    ...item,
    Name: arabic?.name || item.Name,
    Overview: about || item.Overview,
    SeriesName: show?.name || item.SeriesName,
    art: art && { poster: picture(art.poster, "w342"), logo: picture(art.logo, "w500") }
  };
}

/**
 * A title as it's shown now: watched or not since its row was read, and as the viewer wants it called.
 * With [told], also what it's about, which is only asked for where there's room to read it.
 */
export function useTitle<T extends Item | undefined>(given: T, told = false): T {
  // Each of these is the same object until something about it changes.
  const about = useSyncExternalStore(subscribe, () => told ? aboutOf(given, spoken)?.about : undefined);
  const arabic = useSyncExternalStore(subscribe, () => arabicOf(given)), show = useSyncExternalStore(subscribe, () => arabicOf(given?.show));
  const change = useSyncExternalStore(subscribe, () => given && changeOf(given.Id));
  return useMemo(() => given && dressed(change ? { ...given, UserData: { ...given.UserData, ...change } } : given, { about, arabic }, show), [about, arabic, change, given, show]);
}

/**
 * Whether what a title is about is still on its way, and what the server has isn't in the app's
 * language, so one isn't seen turning into the other. Not for long: then the server's will do.
 */
export function useAsking(item: Item | undefined): boolean {
  const key = hasTmdb && item && !inLanguage(item.Overview, spoken) ? keyOf(item) : null;
  const open = useSyncExternalStore(subscribe, () => key != null && !shelf(spoken).has(key) && !missed.has(nameOf({ key, language: spoken })) && Date.now() >= restUntil);
  const [late, setLate] = useState<string | null>(null);
  useEffect(() => {
    if (!open) return;
    const timer = window.setTimeout(() => setLate(key), PATIENCE);
    return () => window.clearTimeout(timer);
  }, [key, open]);
  return open && late !== key;
}

/** Whether titles are still being asked about whose Arabic posters would take the place of the server's. */
export const waitsForNames = () => getSettings().arabicTitles && asking.size + waiting.length > 0;

/** Asks what a title is about before it's to be read. */
export const askSoon = (item: Item) => void aboutOf(item, spoken);

/** The same, once, for what isn't drawn. */
export const titled = <T extends Item>(item: T): T => dressed(patched(item), { arabic: arabicOf(item) }, arabicOf(item.show));

/** The episodes of a season by their number: what each is about, and its name for who asked for Arabic ones. */
export async function episodesOf(series: Item, season: number): Promise<Map<number, { name: string; about: string }>> {
  const key = hasTmdb && keyOf(series), number = key && await numberOf(key), found = new Map<number, { name: string; about: string }>();
  if (!number) return found;
  const all = await ask<{ episodes?: { episode_number: number; name?: string; overview?: string }[] }>(`/tv/${number}/season/${season}`, { language: tongue(spoken) });
  for (const one of all.episodes ?? []) {
    const name = getSettings().arabicTitles ? inLanguage(one.name, "ar") : "";
    // An episode nobody named is called "Episode 3", which its card says already.
    found.set(one.episode_number, { name: /^الحلقة\s*\d+$/.test(name) ? "" : name, about: inLanguage(one.overview, spoken) });
  }
  return found;
}

/** The Arabic names of a title's people, by their own names in small letters. */
export async function peopleOf(item: Item): Promise<Map<string, string>> {
  const key = hasTmdb && getSettings().arabicTitles && keyOf(item), number = key && await numberOf(key), found = new Map<string, string>();
  if (!key || !number) return found;
  type Someone = { name?: string; original_name?: string };
  const all = await ask<{ cast?: Someone[]; crew?: Someone[] }>(`/${key.split("/")[0]}/${number}/credits`, { language: tongue("ar") });
  for (const one of [...all.cast ?? [], ...all.crew ?? []]) {
    const name = inLanguage(one.name, "ar");
    if (name && one.original_name) found.set(one.original_name.toLowerCase(), name);
  }
  return found;
}

/** The TMDB numbers of what Arabic words find there, since most servers only know titles by their English names. */
export async function numbersFor(words: string): Promise<{ movies: string[]; series: string[] }> {
  if (!hasTmdb || !ARABIC.test(words)) return { movies: [], series: [] };
  const all = (await ask<{ results?: { id: number; media_type: string }[] }>("/search/multi", { query: words, language: tongue("ar") })).results ?? [];
  const of = (type: string) => all.filter(one => one.media_type === type).map(one => String(one.id));
  return { movies: of("movie"), series: of("tv") };
}
