/**
 * Notices a TV that can't keep up while rows grow. It's watched over the first few seconds of
 * that, and the viewer is asked once whether to do with less of it. Nothing changes by itself.
 */
import { getSettings, setSettings, type Growing } from "../store";
import { t } from "../words";
import { choose, sheetOpen } from "./Sheet";

/** What a TV shows a frame for. */
const FRAME = 1000 / 60;
/** The first moves are slow on any TV, since everything is drawn for the first time. */
const WARM_UP = 4;
/** Four seconds of rows growing is about a dozen of them. */
const ENOUGH = 240;
/** The remote has come to rest by then. */
const REST_MS = 900;

/** Adds up how many frames there should have been, and how many of them never came. */
export class Meter {
  due = 0;
  lost = 0;
  add(ms: number) {
    const frames = Math.max(1, Math.round(ms / FRAME));
    this.due += frames;
    this.lost += frames - 1;
  }
  get done() { return this.due >= ENOUGH; }
  get heavy() { return this.lost * 4 >= this.due; }
}

let meter = new Meter(), moves = 0, run = 0, asking = 0, heavy = false;

/** Forgets what was measured. */
export function startOver() {
  meter = new Meter(); moves = 0; heavy = false;
  window.cancelAnimationFrame(run); window.clearTimeout(asking);
}

/** A row sets off to grow, which takes [ms]. */
export function watchGrowth(ms: number) {
  window.clearTimeout(asking);
  if (getSettings().growingKnown || getSettings().growing !== "all") return;
  if (heavy) return askSoon(ms);
  if (++moves <= WARM_UP) return;
  window.cancelAnimationFrame(run);
  let before = 0, until = 0;
  const step = (now: number) => {
    if (before) meter.add(now - before); else until = now + ms;
    before = now;
    if (now < until && !meter.done) { run = window.requestAnimationFrame(step); return; }
    if (!meter.done) return;
    if (meter.heavy) { heavy = true; askSoon(0); } else setSettings({ growingKnown: true });
  };
  run = window.requestAnimationFrame(step);
}

function askSoon(ms: number) {
  window.clearTimeout(asking);
  asking = window.setTimeout(() => void ask(), ms + REST_MS);
}

async function ask() {
  const at = document.activeElement;
  // Only while a page of rows is what's in front. The next row that grows asks again.
  if (sheetOpen.current || getSettings().growingKnown || !(at instanceof HTMLElement) || at.offsetParent === null || !at.closest("[data-grow]")) return;
  const growing = await choose<Growing>(t.heavyTitle, [{ value: "top", label: t.growOnlyTop }, { value: "none", label: t.growStop }, { value: "all", label: t.growKeep }], undefined, t.heavyNote);
  heavy = false;
  setSettings({ growing: growing ?? "all", growingKnown: true });
}
