/** The winners: the list that comes with the app, and the last two years' as they are now. */
import { request } from "./emby/api";
import { joined, kindOf, question, readWinners, type Award, type Winner } from "./winners";
import shipped from "./winners.json";

const KEY = "boo.winners";
const MAX_AGE = 7 * 24 * 3600_000;

const base = (shipped as [string, number, number, string][]).map(([id, year, score, awards]): Winner => ({ id, year, score, awards: awards.split(" ") as Award[] }));

async function lately(): Promise<Winner[]> {
  let kept: { at: number; list: Winner[] } | null = null;
  try { kept = JSON.parse(localStorage.getItem(KEY) ?? "null"); } catch { /* read anew */ }
  const age = Date.now() - (kept?.at ?? 0);
  if (kept?.list.length && age >= 0 && age < MAX_AGE) return kept.list;
  try {
    const answer = await request(`https://query.wikidata.org/sparql?format=json&query=${encodeURIComponent(question(new Date().getFullYear() - 1))}`, {}, 15_000);
    if (!answer.ok) throw new Error(`HTTP ${answer.status}`);
    const list = readWinners((await answer.json() as { results: { bindings: Parameters<typeof readWinners>[0] } }).results.bindings);
    try { localStorage.setItem(KEY, JSON.stringify({ at: Date.now(), list })); } catch { /* no room: read again next time */ }
    return list;
  } catch {
    return kept?.list ?? [];
  }
}

let all: Promise<Winner[]> | undefined;

export async function winners(kind: "movies" | "series"): Promise<Winner[]> {
  all ??= lately().then(newer => joined(base, newer));
  return (await all).filter(one => kindOf(one) === kind);
}
