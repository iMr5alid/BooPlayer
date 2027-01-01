/** What every screen can reach. */
import { createContext, useContext, useEffect, useRef, useState } from "react";
import type { Emby } from "./emby/api";
import type { Item } from "./emby/types";
import type { Library, Tile } from "./library";
import { asBefore, isFresh, keep, recall } from "./keep";

export type Tab = "home" | "search" | "explore" | "surprise" | "libraries" | "settings";
export type PlayRequest = { item: Item; sourceId?: string; audio?: number; subtitle?: number; fromStart?: boolean };
export type Route =
  | { name: Tab }
  | { name: "me" }
  | { name: "title"; id: string; item?: Item }
  | { name: "library"; view: Item }
  | { name: "tile"; tile: Tile }
  | { name: "list"; title: string; load: (start: number) => Promise<Item[]> }
  | { name: "awards"; kind: "movies" | "series" }
  | { name: "person"; id: string; title: string };

export type App = {
  emby: Emby;
  library: Library;
  /** Goes to a page, or puts it in place of the one that's open. */
  open(route: Route, instead?: boolean): void;
  tab(tab: Tab | "me"): void;
  back(): void;
  play(request: PlayRequest): void;
  menu(item: Item): void;
  say(words: string): void;
  signOut(): void;
};

export const AppContext = createContext<App | null>(null);
export function useApp(): App {
  const app = useContext(AppContext);
  if (!app) throw new Error("No app around this");
  return app;
}

/** Whether the screen it's in is the one shown. */
export const ShownContext = createContext(true);
export const useShown = () => useContext(ShownContext);

/**
 * Reads something once, and again when `on` changes. What was there stays until the new answer is in.
 * With a `name` it's also what was there the last time, which is read again unless that was less than
 * `lasts` ago. `settled` is whether this is the answer, or there's none to be had.
 */
export function useLoaded<T>(read: () => Promise<T>, on: unknown[], name?: string, lasts = 0): { value: T | undefined; failed: boolean; settled: boolean; again: () => void } {
  const [state, setState] = useState<{ value?: T; failed: boolean; settled: boolean }>(() => ({ value: name ? recall<T>(name) : undefined, failed: false, settled: false }));
  const [round, setRound] = useState(0);
  const turn = useRef(0);
  useEffect(() => {
    const mine = ++turn.current, before = name ? recall<T>(name) : undefined, enough = name != null && round === 0 && isFresh(name, lasts);
    if (before !== undefined) setState(old => old.value === before && old.settled === enough ? old : { value: before, failed: false, settled: enough });
    if (!enough) read().then(
      found => {
        const value = asBefore(before, found);
        if (name) keep(name, value);
        if (mine === turn.current) setState(old => ({ value: asBefore(old.value, value), failed: false, settled: true }));
      },
      error => { console.warn("[BooPlayer]", error); if (mine === turn.current) setState(old => ({ ...old, failed: true, settled: true })); }
    );
    return () => { turn.current += 1; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [...on, round]);
  return { ...state, value: state.value, again: () => setRound(value => value + 1) };
}

export function openItem(app: App, item: Item) {
  if (item.Type === "Person") app.open({ name: "person", id: item.Id, title: item.Name });
  else if (item.Type === "BoxSet" || item.Type === "CollectionFolder" || item.Type === "Folder") app.open({ name: "library", view: item });
  else app.open({ name: "title", id: item.Id, item });
}
