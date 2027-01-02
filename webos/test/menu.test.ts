import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { focused, focusOn, installRemote, KEY, leaveMenu, move, useScope } from "../src/ui/focus";
import { act, createElement, useRef } from "react";
import { createRoot, type Root } from "react-dom/client";

const here = Object.getOwnPropertyDescriptor(HTMLElement.prototype, "offsetParent");

/** Home with a title open over it, and the menu beside them, as the app has them. */
function Pages({ over }: { over: boolean }) {
  const ref = useRef<HTMLDivElement>(null);
  useScope(ref);
  const button = (id: string, first = false) => createElement("button", { id, key: id, "data-f": first ? "first" : "" });
  const page = (id: string, shown: boolean, ...buttons: ReturnType<typeof button>[]) =>
    createElement("main", { id, key: id, "data-body": "", style: shown ? undefined : { display: "none" } }, createElement("div", { "data-row": "", style: { direction: "rtl" } }, buttons));
  return createElement("div", { ref, "data-scope": "" },
    page("home", !over, button("card", true)),
    over ? page("title", true, button("play", true), button("save")) : null,
    createElement("main", { id: "search", "data-body": "", style: { display: "none" } }, createElement("div", { "data-row": "", style: { direction: "rtl" } }, createElement("input", { id: "words", "data-f": "", style: { direction: "rtl" } }))),
    createElement("nav", { "data-rail": "" }, createElement("div", { "data-row": "" }, button("menu", true))));
}

describe("the menu beside a page", () => {
  let root: Root, stop: () => void;
  const on = () => focused()?.id, go = (id: string) => focusOn(document.getElementById(id));
  const show = (over: boolean) => act(() => root.render(createElement(Pages, { over })));
  beforeEach(() => {
    (globalThis as { IS_REACT_ACT_ENVIRONMENT?: boolean }).IS_REACT_ACT_ENVIRONMENT = true;
    // Nothing is laid out here, so what's hidden has to be told by its style.
    Object.defineProperty(HTMLElement.prototype, "offsetParent", { configurable: true, get(this: HTMLElement) {
      for (let at: HTMLElement | null = this; at; at = at.parentElement) if (at.style.display === "none") return null;
      return this.isConnected ? document.body : null;
    } });
    root = createRoot(document.body.appendChild(document.createElement("div")));
    stop = installRemote();
  });
  afterEach(() => { act(() => root.unmount()); stop(); document.body.innerHTML = ""; if (here) Object.defineProperty(HTMLElement.prototype, "offsetParent", here); });

  // The app is in Arabic unless told otherwise, with the menu on the right.
  it("lets go to the title that was open, to the button it was left from", () => {
    show(false); go("card");
    show(true); go("save"); move(KEY.right);
    expect(on()).toBe("play");
    move(KEY.right);
    expect(on()).toBe("menu");
    move(KEY.left);
    expect(on()).toBe("play");
  });
  it("lets go to Home when that's what's open", () => {
    show(false); go("card"); document.getElementById("menu")!.focus();
    move(KEY.left);
    expect(on()).toBe("card");
  });
  it("is there from the search box, once the letters end", () => {
    show(false); document.getElementById("home")!.style.display = "none"; document.getElementById("search")!.style.display = "";
    const input = document.getElementById("words") as HTMLInputElement;
    const right = () => input.dispatchEvent(new KeyboardEvent("keydown", { keyCode: KEY.right, bubbles: true }));
    input.value = "قافلة"; go("words"); input.setSelectionRange(2, 2); right();
    expect(on()).toBe("words");
    input.setSelectionRange(0, 0); right();
    expect(on()).toBe("menu");
    move(KEY.left);
    expect(on()).toBe("words");
  });
  it("is left with Back too, and only when the remote is on it", () => {
    show(true); go("save");
    expect(leaveMenu()).toBe(false);
    document.getElementById("menu")!.focus();
    expect(leaveMenu()).toBe(true);
    expect(on()).toBe("save");
  });
});
