/**
 * Reads the pictures of a page's rows before the remote gets to them, a few at a time and from the top,
 * so that no row comes up empty. What's near the screen doesn't wait for its turn.
 */
import { waitsForNames } from "../tmdb";

/** As many as leave the server's other answers a way through, and as many cards as a row shows. */
const TOGETHER = 4, ACROSS = 8;
/** Nothing is read ahead while the remote is being used. */
const REST_MS = 450;
/** A picture that's taken this long doesn't hold up the others. */
const PATIENCE = 10_000;

const waiting = new Map<Element, (ahead: boolean) => void>(), flying = new Map<Element, number>();
let eye: IntersectionObserver | null = null, timer = 0, pressed = 0;
if (typeof document !== "undefined") document.addEventListener("keydown", () => { pressed = Date.now(); }, true);

function start(node: Element, ahead: boolean) {
  const begin = waiting.get(node);
  if (!begin) return;
  waiting.delete(node);
  eye?.unobserve(node);
  flying.set(node, Date.now());
  begin(ahead);
}

/** Calls `begin` once the picture in `node` is to be read: it's near the screen, or its turn has come. */
export function lookOut(node: Element, begin: (ahead: boolean) => void): () => void {
  eye ??= new IntersectionObserver(entries => { for (const entry of entries) if (entry.isIntersecting) start(entry.target, false); }, { rootMargin: "500px 700px" });
  waiting.set(node, begin);
  eye.observe(node);
  wake();
  return () => { waiting.delete(node); flying.delete(node); eye?.unobserve(node); wake(); };
}
/** The picture in `node` is there, or isn't coming. */
export function arrived(node: Element | null) {
  if (node && flying.delete(node)) wake();
}

/** The ones at the start of a row of the page that's shown, from the top. */
function next(): Element[] {
  const all: Element[] = [];
  for (const node of waiting.keys()) {
    const card = node.closest<HTMLElement>("[data-track] > *");
    if (!card || card.offsetParent === null) continue;
    const at = Array.prototype.indexOf.call(card.parentElement!.children, card);
    if (at >= 0 && at < ACROSS) all.push(node);
  }
  return all.sort((one, other) => one.compareDocumentPosition(other) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1);
}

function wake(ms = 60) {
  if (!timer) timer = window.setTimeout(() => { timer = 0; go(); }, ms);
}
function go() {
  for (const [node, since] of flying) if (Date.now() - since > PATIENCE) flying.delete(node);
  const room = TOGETHER - flying.size, all = next();
  if (!all.length) return;
  // An Arabic poster takes the place of the server's, so there's no use in reading that one first.
  if (room <= 0 || waitsForNames() || Date.now() - pressed < REST_MS) return wake(150);
  for (const node of all.slice(0, room)) start(node, true);
  wake(150);
}

/** Whether every picture that's to be there is. */
export const allRead = () => flying.size === 0 && !waitsForNames() && next().length === 0;
