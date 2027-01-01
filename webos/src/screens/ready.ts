/** What's got ready before it's gone to: Home behind the opening, and Explore once the viewer is on Home. */
import type { App } from "../app";
import { backdrop } from "../emby/api";
import { isFresh, keep } from "../keep";
import { allRead } from "../ui/ahead";

export const HOUR = 3600_000;
/** The remote comes first. */
const LATER_MS = 2500, WIDE = 3;

/** What Explore reads, by the name it's kept under. */
export const explore = {
  spotlight: (app: App) => app.library.spotlight(),
  bestMovies: (app: App) => app.library.best("bestMovies"),
  bestSeries: (app: App) => app.library.best("bestSeries"),
  wonMovies: (app: App) => app.library.awarded("movies"),
  wonSeries: (app: App) => app.library.awarded("series")
};
const libraries = (app: App) => app.library.views();

let settled = false;
/** Called once every row of Home has its answer. */
export function homeIsSettled(app: App): () => void {
  settled = true;
  const timer = window.setTimeout(() => void getReady(app), LATER_MS);
  return () => window.clearTimeout(timer);
}
/** Whether Home's rows are there, with the pictures they start with. */
export const homeIsReady = () => settled && allRead();

/** One after another, so a small server isn't asked for everything at once. */
async function getReady(app: App) {
  for (const [name, read] of [["views", libraries], ...Object.entries(explore)] as [string, (app: App) => Promise<unknown>][]) {
    if (isFresh(name, HOUR)) continue;
    try {
      const value = await read(app);
      keep(name, value);
      if (name === "spotlight") for (const item of (value as Awaited<ReturnType<typeof explore.spotlight>>).slice(0, WIDE)) { const src = backdrop(app.emby, item, 1280); if (src) new Image().src = src; }
    } catch { /* it's asked again when it's gone to */ }
  }
}
