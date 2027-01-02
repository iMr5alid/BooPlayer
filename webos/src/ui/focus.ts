/**
 * Moves the remote's focus. A page is a stack of rows, `data-row`, and a row is
 * a line of things marked `data-f`. Up and down go to the row over or under,
 * left and right along the row, and before its first thing to the menu.
 *
 * `data-row="near"` takes the thing closest to where the remote came from, for
 * grids. Any other row takes the one it was last on. `data-row="block"` has
 * things over each other, which all four keys go between.
 */
import { useEffect, useRef, type RefObject } from "react";
import { rtl } from "../language";
import { getSettings } from "../store";
import { watchGrowth } from "./smooth";

export const KEY = { left: 37, up: 38, right: 39, down: 40, ok: 13, back: 461, play: 415, pause: 19, playPause: 10252, stop: 413, rewind: 412, forward: 417, red: 403, green: 404, yellow: 405, blue: 406, info: 457 } as const;

/** The menu stands on the side reading starts from. */
const TO_MENU = rtl ? KEY.right : KEY.left, TO_PAGE = rtl ? KEY.left : KEY.right;
const HOLD_MS = 550;
const MOVE_MS = 260, GROW_MS = 340, EASE = "cubic-bezier(.2,.7,.2,1)";
const last = new WeakMap<Element, HTMLElement>();
let scopes: HTMLElement[] = [];

const scope = (): HTMLElement | undefined => {
  scopes = scopes.filter(one => one.isConnected);
  return scopes[scopes.length - 1];
};

const canTake = (node: HTMLElement) => !node.hasAttribute("disabled") && node.offsetParent !== null;
const inRow = (row: Element) => Array.from(row.querySelectorAll<HTMLElement>("[data-f]")).filter(canTake);
const rowsOf = (root: Element) => Array.from(root.querySelectorAll<HTMLElement>("[data-row]")).filter(row => row.offsetParent !== null && inRow(row).length > 0);

export const focused = () => document.activeElement instanceof HTMLElement && document.activeElement.hasAttribute("data-f") ? document.activeElement : null;

export function focusOn(node: HTMLElement | null | undefined, quick = false) {
  if (!node) return;
  const row = node.closest("[data-row]");
  if (row) last.set(row, node);
  for (const around of [node.closest("[data-scope]"), node.closest("[data-body]")]) if (around) last.set(around, node);
  node.focus({ preventScroll: true });
  const page = node.closest<HTMLElement>("[data-page]");
  window.clearTimeout(resting);
  if (!page || !changes(node, page)) return reveal(node, quick);
  // A key kept down goes through the rows as they are, and the one it stops at grows.
  if (rushing) { reveal(node, quick); resting = window.setTimeout(() => { if (focused() === node) rearrange(node, page, false); }, REST_MS); return; }
  rearrange(node, page, quick);
}

function takeRow(row: HTMLElement, from?: HTMLElement) {
  const all = inRow(row);
  const before = last.get(row);
  if (row.dataset.row === "near" && from) {
    const was = from.getBoundingClientRect(), middle = was.left + was.width / 2;
    const away = (node: HTMLElement) => { const box = node.getBoundingClientRect(); return Math.abs(box.left + box.width / 2 - middle); };
    return focusOn(all.reduce((best, node) => away(node) < away(best) ? node : best));
  }
  focusOn(before && all.includes(before) ? before : all.find(node => node.dataset.f === "first") ?? all[0]);
}

/** Puts the remote where it was in `root`, or on what asks for it first. */
export function focusIn(root: HTMLElement | null | undefined, quick = true): boolean {
  if (!root) return false;
  const before = last.get(root);
  if (before && before.isConnected && root.contains(before) && canTake(before) && before.closest("[data-rail]") == null) { focusOn(before, quick); return true; }
  // The menu beside a page is only gone to, never started on.
  const starts = (node: HTMLElement) => canTake(node) && node.closest("[data-rail]") == null;
  const first = Array.from(root.querySelectorAll<HTMLElement>('[data-f="first"]')).find(starts) ?? Array.from(root.querySelectorAll<HTMLElement>("[data-row] [data-f]")).find(starts);
  if (!first) return false;
  focusOn(first, quick);
  return true;
}

// --- Keeping what the remote is on in sight ---------------------------------

const places = new WeakMap<HTMLElement, number>();
function slide(node: HTMLElement, axis: "X" | "Y", to: number, quick: boolean) {
  const at = Math.round(to);
  if (places.get(node) === at) return;
  places.set(node, at);
  node.style.transition = quick ? "none" : `transform ${MOVE_MS}ms ${EASE}`;
  node.style.transform = `translate${axis}(${at}px)`;
}

function offsetIn(node: HTMLElement, root: HTMLElement) {
  let x = 0, y = 0;
  for (let at: HTMLElement | null = node; at && at !== root; at = at.offsetParent as HTMLElement | null) { x += at.offsetLeft; y += at.offsetTop; }
  return { x, y };
}

/** Moves the row (`data-track`) and the page (`data-page`) the thing is in. */
export function reveal(node: HTMLElement, quick = false) {
  along(node, quick);
  down(node, quick);
}

const fromStart = (node: HTMLElement, track: HTMLElement) => { const { x } = offsetIn(node, track); return rtl ? track.offsetWidth - x - node.offsetWidth : x; };

function along(node: HTMLElement, quick: boolean) {
  const track = node.closest<HTMLElement>("[data-track]");
  const frame = track?.parentElement;
  if (track && frame) {
    // The first card stands at the edge reading starts from.
    const edge = Number(track.dataset.track) || 0;
    const before = fromStart(node, track);
    const room = Math.max(0, track.scrollWidth + edge - frame.clientWidth);
    const to = Math.min(Math.max(0, before - edge), room);
    slide(track, "X", rtl ? to : -to, quick);
  }
}

function down(node: HTMLElement, quick: boolean) {
  const page = node.closest<HTMLElement>("[data-page]");
  const view = page?.parentElement;
  if (page && view) {
    const stop = node.closest<HTMLElement>("[data-stop]") ?? node;
    const { y } = offsetIn(stop, page);
    const room = Math.max(0, page.scrollHeight - view.clientHeight);
    const at = -(places.get(page) ?? 0);
    const over = Number(stop.dataset.stop ?? 120);
    let to = y - over;
    if (!node.closest("[data-stop]")) {
      // Something without a row of its own only has to be in sight.
      to = y < at + 120 ? y - 120 : y + stop.offsetHeight > at + view.clientHeight - 120 ? y + stop.offsetHeight - view.clientHeight + 120 : at;
    }
    slide(page, "Y", -Math.min(Math.max(0, to), room), quick);
    page.dispatchEvent(new CustomEvent("moved", { detail: Math.min(Math.max(0, to), room) }));
  }
}

// --- The large row, and the card that opens -------------------------------------

/**
 * A row marked `data-grow` is the large one while the remote is on it, and a card can open beside its
 * poster. The stylesheet has both, under `data-grown` and `data-open`, so the page is laid out anew
 * once. What's on the screen is then put back where it was and let go from there, which only moves
 * and scales things: that's what a TV does smoothly.
 *
 * Not every TV, so the viewer can keep this to the numbered rows, `data-grow="top"`, or do without.
 * A card that opens still makes its row large, as there's no room to read beside a small one.
 */
const REST_MS = 170;
let rushing = false, resting = 0, settling = 0;
let moving: HTMLElement[] = [];

const openIn = (page: HTMLElement) => page.querySelector<HTMLElement>("[data-open]");
const grownIn = (page: HTMLElement) => page.querySelector<HTMLElement>("[data-grown]");
/** The row that's to be large with the remote on [node]. */
const largeWith = (node: HTMLElement, open: HTMLElement | null) => {
  const row = node.closest<HTMLElement>("[data-grow]"), { growing } = getSettings();
  return row && (node === open || growing === "all" || growing === "top" && row.dataset.grow === "top") ? row : null;
};
const changes = (node: HTMLElement, page: HTMLElement) => largeWith(node, openIn(page)) !== grownIn(page) || (openIn(page) ?? node) !== node;

/** How far something's starting side is from the starting side of [frame], on the screen. */
const startOf = (box: DOMRect, frame: DOMRect) => rtl ? frame.right - box.right : box.left - frame.left;
const widthIn = (card: HTMLElement) => card.querySelector<HTMLElement>(".art")?.offsetWidth || card.offsetWidth;

function rearrange(node: HTMLElement, page: HTMLElement, quick: boolean, opening = false) {
  const grown = grownIn(page), open = openIn(page), next = largeWith(node, opening ? node : null);
  const rows = Array.from(page.querySelectorAll<HTMLElement>("[data-stop]"));
  const tops = rows.map(row => row.getBoundingClientRect().top);
  const tracks = Array.from(new Set([grown, next, node, open].map(one => one?.querySelector<HTMLElement>("[data-track]") ?? one?.closest<HTMLElement>("[data-track]")))).filter((one): one is HTMLElement => one != null).map(track => {
    const before = last.get(track), anchor = before && track.contains(before) ? before : track.querySelector<HTMLElement>("[data-f]")!;
    const frame = track.parentElement!.getBoundingClientRect(), box = track.getBoundingClientRect(), scale = box.width / track.offsetWidth || 1;
    const kids = Array.from(track.children).filter((one): one is HTMLElement => one instanceof HTMLElement);
    return { track, anchor, scale, kids, width: widthIn(anchor), at: startOf(box, frame) + scale * fromStart(anchor, track), starts: kids.map(one => startOf(one.getBoundingClientRect(), frame)) };
  });

  window.clearTimeout(settling);
  still();
  if (grown !== next) { grown?.removeAttribute("data-grown"); next?.setAttribute("data-grown", ""); }
  if (open && (open !== node || !opening)) { open.removeAttribute("data-open"); open.setAttribute("data-closing", ""); moving.push(open); }
  if (opening) { node.removeAttribute("data-closing"); node.setAttribute("data-open", ""); }
  for (const { track, anchor } of tracks) { places.delete(track); along(anchor, true); }
  down(node, true);
  const telling = opening ? node.closest("[data-track]") : null;
  const aside = () => {
    for (const one of Array.from(page.querySelectorAll("[data-telling]"))) if (one !== telling) one.removeAttribute("data-telling");
    telling?.setAttribute("data-telling", "");
  };
  if (quick) { aside(); return still(); }

  const go: [HTMLElement, string][] = [];
  const tall = window.innerHeight;
  rows.forEach((row, at) => {
    const box = row.getBoundingClientRect(), by = tops[at] - box.top;
    if (Math.abs(by) < 1 || (box.top > tall && tops[at] > tall) || (box.bottom < 0 && tops[at] + box.height < 0)) return;
    row.style.transform = `translateY(${by}px)`;
    go.push([row, "translateY(0px)"]);
  });
  for (const { track, anchor, scale, kids, width, at, starts } of tracks) {
    const from = scale * width / widthIn(anchor), start = at - from * fromStart(anchor, track), side = rtl ? -1 : 1;
    const end = `translateX(${places.get(track) ?? 0}px) scale(1)`;
    track.style.transformOrigin = rtl ? "100% 0" : "0 0";
    track.style.transform = `translateX(${side * start}px) scale(${from})`;
    go.push([track, end]);
    kids.forEach((kid, one) => {
      const by = (starts[one] - start) / from - fromStart(kid, track);
      // What's far off goes unseen, and the little that the gaps differ by isn't worth a layer each.
      if (kid === anchor || Math.abs(by) < 40 || starts[one] > 2600 || starts[one] < -1600) return;
      kid.style.transform = `translateX(${side * by}px)`;
      go.push([kid, "translateX(0px)"]);
    });
  }
  for (const [one] of go) one.style.transition = "none";
  void page.offsetHeight;
  // The cards beside one that opens step back while they move, so only once they can.
  for (const [one, to] of go) { one.style.transition = `transform ${GROW_MS}ms ${EASE}, opacity ${GROW_MS}ms`; one.style.transform = to; }
  aside();
  moving.push(...go.map(([one]) => one));
  settling = window.setTimeout(still, GROW_MS + 40);
  if (grown !== next) watchGrowth(GROW_MS);
}

/** Lets go of what was moved, all of it being where it belongs. */
function still() {
  for (const one of moving) {
    one.removeAttribute("data-closing");
    const track = one.hasAttribute("data-track");
    one.style.transition = track ? "none" : "";
    one.style.transform = track ? `translateX(${places.get(one) ?? 0}px)` : "";
    if (!track) continue;
    one.style.transformOrigin = "";
  }
  moving = [];
}

/** Opens the card the remote is on beside its poster. */
export function unfold(node: HTMLElement) {
  const page = node.closest<HTMLElement>("[data-page]");
  if (page) rearrange(node, page, false, true);
}

/** Closes the card that's open where the remote is. */
function fold(): boolean {
  const at = focused(), page = at?.closest<HTMLElement>("[data-page]");
  if (!at || !page || !openIn(page)) return false;
  rearrange(at, page, false);
  return true;
}

// --- The remote --------------------------------------------------------------

type Handler = (key: number, event: KeyboardEvent) => boolean | void;
const handlers: { current: Handler }[] = [];

/** Sees every key before focus moves, the latest first. Returning true keeps it. */
export function useKeys(handler: Handler, on = true) {
  const latest = useRef(handler);
  latest.current = handler;
  useEffect(() => {
    if (!on) return;
    handlers.push(latest);
    return () => { handlers.splice(handlers.indexOf(latest), 1); };
  }, [on]);
}

/** Takes the remote for as long as it's there, and gives it back to where it was. */
export function useScope(ref: RefObject<HTMLElement | null>, on = true) {
  useEffect(() => {
    const root = ref.current;
    if (!root || !on) return;
    const before = focused();
    scopes.push(root);
    if (!root.contains(document.activeElement)) focusIn(root);
    return () => {
      scopes = scopes.filter(one => one !== root);
      window.setTimeout(() => {
        const now = scope();
        if (!now || now.contains(document.activeElement)) return;
        if (before && before.isConnected && now.contains(before) && canTake(before)) focusOn(before, true);
        else focusIn(now);
      });
    };
  }, [ref, on]);
}

/** What's next to [at] on the side of [key], in a row of things that stand over each other. */
function beside(all: HTMLElement[], at: HTMLElement, key: number): HTMLElement | null {
  const from = at.getBoundingClientRect(), sideways = key === KEY.left || key === KEY.right;
  let best: HTMLElement | null = null, least = Infinity;
  for (const node of all) {
    if (node === at) continue;
    const to = node.getBoundingClientRect();
    const x = to.left + to.width / 2 - from.left - from.width / 2, y = to.top + to.height / 2 - from.top - from.height / 2;
    const ahead = key === KEY.left ? -x : key === KEY.right ? x : key === KEY.up ? -y : y, aside = Math.abs(sideways ? y : x);
    // Only what it's level with: otherwise the key leads out of the block.
    if (ahead < 20 || aside >= (sideways ? from.height + to.height : from.width + to.width) / 2 - 20) continue;
    // Of two that are as far, the upper one.
    const away = ahead * 4 + aside + (y > 0 ? 30 : 0);
    if (away < least) { least = away; best = node; }
  }
  return best;
}

/** From the menu back to where the remote was on the page beside it. The pages under that one are still there, unseen. */
export function leaveMenu(): boolean {
  const root = scope();
  if (!root || !focused()?.closest("[data-rail]")) return false;
  return focusIn(Array.from(root.querySelectorAll<HTMLElement>("[data-body]")).find(page => page.offsetParent !== null));
}

/** [held] is for a key that's kept down, which stops at a row's end rather than going on to the menu. */
export function move(key: number, held = false): boolean {
  const root = scope();
  if (!root) return false;
  const at = focused();
  if (!at || !root.contains(at)) return focusIn(root);
  const row = at.closest<HTMLElement>("[data-row]");
  const rail = root.querySelector<HTMLElement>("[data-rail]");
  const inRail = rail?.contains(at) ?? false;
  const block = row?.dataset.row === "block" ? row : null, near = block && beside(inRow(block), at, key);
  if (near) { focusOn(near); return true; }
  if (key === KEY.up || key === KEY.down) {
    const rows = rowsOf(inRail ? rail! : root).filter(one => inRail || !rail?.contains(one));
    const next = rows[rows.indexOf(row!) + (key === KEY.up ? -1 : 1)];
    rushing = held;
    if (next) takeRow(next, at);
    rushing = false;
    return true;
  }
  if (inRail) {
    if (key === TO_PAGE) leaveMenu();
    return true;
  }
  if (!row) return true;
  const all = inRow(row), flip = getComputedStyle(row).direction === "rtl" ? -1 : 1;
  const next = block ? null : all[all.indexOf(at) + (key === KEY.right ? flip : -flip)];
  if (next) { focusOn(next); return true; }
  if (key === TO_MENU && !held && rail && row.dataset.edge !== "stay") {
    const body = at.closest("[data-body]");
    if (body) last.set(body, at);
    focusOn(rail.querySelector<HTMLElement>('[data-f="first"]') ?? rail.querySelector<HTMLElement>("[data-f]"));
  }
  return true;
}

let lastPress = 0;
/** Puts the remote on a page's first thing once it's there, unless the viewer went somewhere already. */
export function useStart(ref: RefObject<HTMLElement | null>, ready: boolean) {
  const since = useRef(performance.now());
  useEffect(() => {
    const first = ready && lastPress < since.current ? ref.current?.querySelector<HTMLElement>('[data-f="first"]') : null;
    if (first && canTake(first)) focusOn(first, true);
  }, [ready, ref]);
}

let pressed: { node: HTMLElement; timer: number; held: boolean } | null = null;
let pointer = false;

const typing = () => document.activeElement instanceof HTMLInputElement;

/** Whether what's typed has no more letters on the menu's side, so that key can go to the menu. */
function typedUp(): boolean {
  const input = document.activeElement as HTMLInputElement, { selectionStart: from, selectionEnd: to, value } = input;
  const edge = (getComputedStyle(input).direction === "rtl") === rtl ? 0 : value.length;
  return !value || from === edge && to === edge;
}

function onKeyDown(event: KeyboardEvent) {
  const key = event.keyCode === 27 || (event.keyCode === 8 && !typing()) ? KEY.back : event.keyCode;
  document.documentElement.classList.remove("pointer");
  pointer = false;
  if (!event.repeat) lastPress = performance.now();
  if (key === KEY.back && fold()) { event.preventDefault(); return; }
  for (let i = handlers.length - 1; i >= 0; i--) {
    if (handlers[i].current(key, event)) { event.preventDefault(); return; }
  }
  if (key === KEY.ok) {
    const node = focused();
    if (!node || typing()) return;
    event.preventDefault();
    if (event.repeat || pressed) return;
    const press = { node, held: false, timer: 0 };
    press.timer = window.setTimeout(() => {
      press.held = true;
      if (node.dataset.hold != null) node.dispatchEvent(new CustomEvent("hold", { bubbles: false }));
    }, HOLD_MS);
    pressed = press;
    return;
  }
  if (key === KEY.left || key === KEY.right || key === KEY.up || key === KEY.down) {
    if (typing() && (key === KEY.left || key === KEY.right) && !(key === TO_MENU && typedUp())) return;
    event.preventDefault();
    move(key, event.repeat);
  }
}

function onKeyUp(event: KeyboardEvent) {
  if (event.keyCode !== KEY.ok || !pressed) return;
  const press = pressed;
  pressed = null;
  window.clearTimeout(press.timer);
  if (press.held && press.node.dataset.hold != null) return;
  if (press.node.isConnected) press.node.click();
}

/** The pointer of the Magic Remote lights what it's over. */
function onPointer(event: MouseEvent) {
  if (!pointer && Math.abs(event.movementX) + Math.abs(event.movementY) < 2) return;
  pointer = true;
  document.documentElement.classList.add("pointer");
  const node = (event.target as Element | null)?.closest?.<HTMLElement>("[data-f]");
  if (!node || node === document.activeElement || !scope()?.contains(node) || !canTake(node)) return;
  for (const around of [node.closest("[data-row]"), node.closest("[data-scope]"), node.closest("[data-body]")]) if (around) last.set(around, node);
  node.focus({ preventScroll: true });
}

function onWheel(event: WheelEvent) {
  if (Math.abs(event.deltaY) < 4) return;
  move(event.deltaY > 0 ? KEY.down : KEY.up);
}

export function installRemote(): () => void {
  let wheel = 0;
  const turned = (event: WheelEvent) => {
    if (event.timeStamp - wheel < 220) return;
    wheel = event.timeStamp;
    onWheel(event);
  };
  document.addEventListener("keydown", onKeyDown);
  document.addEventListener("keyup", onKeyUp);
  document.addEventListener("mousemove", onPointer);
  document.addEventListener("wheel", turned, { passive: true });
  return () => {
    document.removeEventListener("keydown", onKeyDown);
    document.removeEventListener("keyup", onKeyUp);
    document.removeEventListener("mousemove", onPointer);
    document.removeEventListener("wheel", turned);
  };
}

/** What a button or a card needs: a press, and a longer one where there is something for it. */
export function useHold(ref: RefObject<HTMLElement | null>, onHold?: () => void) {
  const latest = useRef(onHold);
  latest.current = onHold;
  const has = onHold != null;
  useEffect(() => {
    const node = ref.current;
    if (!node || !has) return;
    const held = () => latest.current?.();
    const menu = (event: Event) => { event.preventDefault(); held(); };
    node.addEventListener("hold", held);
    node.addEventListener("contextmenu", menu);
    return () => { node.removeEventListener("hold", held); node.removeEventListener("contextmenu", menu); };
  }, [ref, has]);
}
