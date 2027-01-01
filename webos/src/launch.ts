/**
 * The ghostly logo the app opens with. It's in `index.html`, so it's there before anything of the
 * app is, and it hovers until there's a page to show behind it.
 */
const LOOK_MS = 90, MOST_MS = 9000;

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
    const there = document.querySelector(".heroart img.in, .login, .empty") != null, whole = getComputedStyle(ghost.querySelector("u")!).opacity === "1";
    if (there && (whole || hurried) || performance.now() - since > MOST_MS) go();
  }, LOOK_MS);
  window.addEventListener("keydown", hurry, true);
  window.addEventListener("keyup", swallow, true);
}
