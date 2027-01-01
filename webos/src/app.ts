/** What every screen can reach. */
import { createContext, useContext, useEffect, useRef, useState } from "react";
import type { Emby } from "./emby/api";
import type { Item } from "./emby/types";
import type { Library, Tile } from "./library";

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

/** Reads something once, and again when `on` changes. What was there stays until the new answer is in. */
export function useLoaded<T>(read: () => Promise<T>, on: unknown[]): { value: T | undefined; failed: boolean; again: () => void } {
  const [state, setState] = useState<{ value?: T; failed: boolean }>({ failed: false });
  const [round, setRound] = useState(0);
  const turn = useRef(0);
  useEffect(() => {
    const mine = ++turn.current;
    read().then(
      value => { if (mine === turn.current) setState({ value, failed: false }); },
      error => { console.warn("[BooPlayer]", error); if (mine === turn.current) setState(old => ({ ...old, failed: true })); }
    );
    return () => { turn.current += 1; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [...on, round]);
  return { value: state.value, failed: state.failed, again: () => setRound(value => value + 1) };
}

export function openItem(app: App, item: Item) {
  if (item.Type === "Person") app.open({ name: "person", id: item.Id, title: item.Name });
  else if (item.Type === "BoxSet" || item.Type === "CollectionFolder" || item.Type === "Folder") app.open({ name: "library", view: item });
  else app.open({ name: "title", id: item.Id, item });
}
