/**
 * What the pages read before, so that one that's opened again is there at once while it's read anew.
 * What Home shows is also kept on the TV, for the next time the app opens.
 */
const PLACE = "boo.home", MOST = 150, SAVE_MS = 2500;
type Kept = { value: unknown; at: number };
const memory = new Map<string, Kept>();
let whose = "", saving = 0;
const lasts = (name: string) => name.startsWith("home.");

/** Brings back what was kept for `who`, and nothing of anyone else's or of another version's. */
export function openKept(who: string) {
  const owner = `${__APP_VERSION__} ${who}`;
  if (owner === whose) return;
  memory.clear();
  whose = owner;
  try {
    const { of, rows } = JSON.parse(localStorage.getItem(PLACE) ?? "{}") as { of?: string; rows?: Record<string, Kept> };
    if (of === owner) for (const [name, one] of Object.entries(rows ?? {})) memory.set(name, one);
  } catch { /* read anew */ }
}

export function forgetKept() {
  window.clearTimeout(saving);
  memory.clear();
  whose = "";
  localStorage.removeItem(PLACE);
}

export const recall = <T>(name: string): T | undefined => memory.get(name)?.value as T | undefined;
/** Whether it was read less than `ms` ago. */
export const isFresh = (name: string, ms: number, now = Date.now()) => { const one = memory.get(name); return one != null && now >= one.at && now - one.at < ms; };

export function keep(name: string, value: unknown) {
  memory.delete(name);
  memory.set(name, { value, at: Date.now() });
  if (memory.size > MOST) for (const old of memory.keys()) if (!lasts(old)) { memory.delete(old); break; }
  if (!lasts(name) || !whose) return;
  window.clearTimeout(saving);
  saving = window.setTimeout(() => {
    const rows = Object.fromEntries([...memory].filter(([one]) => lasts(one)));
    // Without the room for it, the next time opens as it did before.
    try { localStorage.setItem(PLACE, JSON.stringify({ of: whose, rows })); } catch { localStorage.removeItem(PLACE); }
  }, SAVE_MS);
}

const written = (value: unknown) => JSON.stringify(value, (_, one: unknown) => one instanceof Map ? [...one] : one);
/**
 * `next`, as far as possible in the very objects that are shown already: a page isn't drawn again for
 * an answer that says the same, and a row only draws the cards that are new.
 */
export function asBefore<T>(before: T | undefined, next: T): T {
  if (before === undefined || before === next) return next;
  if (!Array.isArray(before) || !Array.isArray(next)) return written(before) === written(next) ? before : next;
  const known = new Map<unknown, unknown>(before.map(one => [idOf(one), one]));
  const all = next.map(one => { const old = known.get(idOf(one)); return old !== undefined && written(old) === written(one) ? old : one; });
  return (all.length === before.length && all.every((one, at) => one === before[at]) ? before : all) as T;
}
const idOf = (one: unknown) => one !== null && typeof one === "object" && "Id" in one ? one.Id : written(one);
