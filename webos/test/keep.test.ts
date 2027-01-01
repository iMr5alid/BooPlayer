import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { asBefore, forgetKept, isFresh, keep, openKept, recall } from "../src/keep";

beforeEach(() => { vi.useFakeTimers(); forgetKept(); localStorage.clear(); });
afterEach(() => vi.useRealTimers());

/** As if the app was closed and opened again. */
const reopen = (who: string) => { openKept("someone else"); openKept(who); };

describe("what was read before", () => {
  it("is there when a page is opened again", () => {
    openKept("me");
    keep("title.1", { Name: "One" });
    expect(recall("title.1")).toEqual({ Name: "One" });
    expect(recall("title.2")).toBeUndefined();
  });

  it("is there the next time the app opens, for Home alone", () => {
    openKept("me");
    keep("home.added", [{ Id: "1" }]);
    keep("title.1", { Name: "One" });
    vi.advanceTimersByTime(3000);
    reopen("me");
    expect(recall("home.added")).toEqual([{ Id: "1" }]);
    expect(recall("title.1")).toBeUndefined();
  });

  it("is nobody else's, and goes with the sign-in", () => {
    openKept("me");
    keep("home.added", [{ Id: "1" }]);
    vi.advanceTimersByTime(3000);
    openKept("you");
    expect(recall("home.added")).toBeUndefined();
    openKept("me");
    expect(recall("home.added")).toBeDefined();
    forgetKept();
    openKept("me");
    expect(recall("home.added")).toBeUndefined();
  });

  it("doesn't stop the app when the TV has no room for it", () => {
    openKept("me");
    const full = vi.spyOn(Storage.prototype, "setItem").mockImplementation(() => { throw new Error("full"); });
    keep("home.added", [{ Id: "1" }]);
    expect(() => vi.advanceTimersByTime(3000)).not.toThrow();
    full.mockRestore();
    expect(recall("home.added")).toBeDefined();
  });

  it("isn't asked for again before its time", () => {
    openKept("me");
    keep("spotlight", []);
    expect(isFresh("spotlight", 1000)).toBe(true);
    vi.advanceTimersByTime(1000);
    expect(isFresh("spotlight", 1000)).toBe(false);
    expect(isFresh("never read", 1000)).toBe(false);
  });

  it("lets go of old pages and never of Home", () => {
    openKept("me");
    keep("home.added", []);
    for (let at = 0; at < 400; at++) keep(`title.${at}`, at);
    expect(recall("home.added")).toEqual([]);
    expect(recall("title.0")).toBeUndefined();
    expect(recall("title.399")).toBe(399);
  });
});

describe("a new answer", () => {
  it("is the old one when it says the same", () => {
    const before = [{ Id: "1", Name: "One" }, { Id: "2", Name: "Two" }];
    expect(asBefore(before, JSON.parse(JSON.stringify(before)))).toBe(before);
    const names = new Map([["a", "b"]]);
    expect(asBefore(names, new Map([["a", "b"]]))).toBe(names);
    expect(asBefore(names, new Map([["a", "c"]])).get("a")).toBe("c");
  });

  it("keeps the cards that stay, in their new order", () => {
    const before = [{ Id: "1", Name: "One" }, { Id: "2", Name: "Two" }], next = asBefore(before, [{ Id: "3", Name: "Three" }, { Id: "1", Name: "One" }, { Id: "2", Name: "Second" }]);
    expect(next.map(one => one.Name)).toEqual(["Three", "One", "Second"]);
    expect(next[1]).toBe(before[0]);
  });
});
