/**
 * The ghostly logo the app opens with. It's in `index.html`, so it's there before anything of the
 * app is, and it hovers until there's a page to show behind it. That time goes into reading the rows
 * and their pictures, so that the page doesn't have to once the remote is on it.
 */
import { homeIsReady } from "./screens/ready";

const LOOK_MS = 90, MOST_MS = 9000;
/** A slow server has this long for all of Home. After that what's at its top will do. */
const ENOUGH_MS = 6500;

export function goneWhenReady() {
  const ghost = document.getElementById("boo");
  if (!ghost) return;
  const since = performance.now();
  const go = () => {
    window.clearInterval(timer);
    window.removeEventListener("keydown", hurry, true);
    window.removeEventListener("keyup", swallow, true);
    ghost.classList.add("gone");
    window.setTimeout(() => ghost.remove(), 900);
  };
  const swallow = (event: Event) => { event.preventDefault(); event.stopImmediatePropagation(); };
  // Any key is enough of it, once there is something to go to.
  let hurried = false;
  const hurry = (event: KeyboardEvent) => { swallow(event); hurried = true; };
  const timer = window.setInterval(() => {
    const home = document.querySelector(".heroart img.in") != null, there = home || document.querySelector(".login, .empty") != null, past = performance.now() - since, whole = getComputedStyle(ghost.querySelector("u")!).opacity === "1";
    const ready = there && (!home || homeIsReady() || past > ENOUGH_MS);
    if (ready && whole || there && hurried || past > MOST_MS) go();
  }, LOOK_MS);
  window.addEventListener("keydown", hurry, true);
  window.addEventListener("keyup", swallow, true);
}
