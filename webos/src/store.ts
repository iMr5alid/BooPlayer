/** What is set on this TV, and what changed about a title since its row was read. */
import { useSyncExternalStore } from "react";
import type { Emby } from "./emby/api";
import type { Item } from "./emby/types";

export type Settings = {
  autoNext: boolean;
  autoSkip: boolean;
  /** Bits a second, or 0 for the file as it is. */
  maxBitrate: number;
  audioLanguage: string;
  subtitleLanguage: string;
  subtitlesOff: boolean;
  subtitleSize: number;
  subtitleColor: string;
  subtitleBack: number;
  subtitlePlace: number;
  subtitleBold: boolean;
  name: string;
  avatar: string;
  greeted: boolean;
};

const DEFAULTS: Settings = {
  autoNext: true, autoSkip: false, maxBitrate: 0, audioLanguage: "", subtitleLanguage: "ara", subtitlesOff: false,
  subtitleSize: 54, subtitleColor: "#FFFFFF", subtitleBack: 0, subtitlePlace: 72, subtitleBold: false,
  name: "", avatar: "", greeted: false
};
const KEY = "boo.settings";

const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => { listeners.add(listener); return () => { listeners.delete(listener); }; };
const tell = () => listeners.forEach(listener => listener());

let settings: Settings = (() => {
  try { return { ...DEFAULTS, ...JSON.parse(localStorage.getItem(KEY) ?? "{}") }; } catch { return DEFAULTS; }
})();
export const getSettings = () => settings;
export const useSettings = () => useSyncExternalStore(subscribe, getSettings);
export function setSettings(change: Partial<Settings>) {
  settings = { ...settings, ...change };
  localStorage.setItem(KEY, JSON.stringify(settings));
  tell();
}
/** Who sits before the TV goes with the sign-in. How they like their subtitles stays. */
export const forgetViewer = () => setSettings({ name: "", avatar: "", greeted: false });

// --- Watched, saved and how far in -------------------------------------------

const changed = new Map<string, NonNullable<Item["UserData"]>>();
let round = 0;
/** Goes up with every change, for lists that depend on it. */
export const useRound = () => useSyncExternalStore(subscribe, () => round);

export function patchUserData(id: string, change: NonNullable<Item["UserData"]>) {
  changed.set(id, { ...changed.get(id), ...change });
  round += 1;
  tell();
}
export function patched<T extends Item>(item: T): T {
  const change = changed.get(item.Id);
  return change ? { ...item, UserData: { ...item.UserData, ...change } } : item;
}
export function usePatched<T extends Item>(item: T): T {
  const change = useSyncExternalStore(subscribe, () => changed.get(item.Id));
  return change ? { ...item, UserData: { ...item.UserData, ...change } } : item;
}

export async function setWatched(emby: Emby, item: Item, on: boolean) {
  await emby.setPlayed(item.Id, on);
  patchUserData(item.Id, { Played: on, PlaybackPositionTicks: 0, PlayedPercentage: 0, ...(item.Type === "Series" && on ? { UnplayedItemCount: 0 } : {}) });
}
export async function setSaved(emby: Emby, item: Item, on: boolean) {
  await emby.setFavorite(item.Id, on);
  patchUserData(item.Id, { IsFavorite: on });
}
