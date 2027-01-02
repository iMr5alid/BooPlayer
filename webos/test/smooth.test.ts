import { beforeEach, describe, expect, it } from "vitest";
import { getSettings, setSettings } from "../src/store";
import { Meter, startOver, watchGrowth } from "../src/ui/smooth";

const shown = (every: number[], times: number) => { const meter = new Meter(); for (let at = 0; at < times; at++) for (const ms of every) meter.add(ms); return meter; };

describe("a TV", () => {
  it("that shows every frame keeps up", () => {
    const meter = shown([16.7], 240);
    expect(meter.done).toBe(true);
    expect(meter.heavy).toBe(false);
  });
  it("that misses one now and then does too", () => expect(shown([16.7, 16.7, 16.7, 16.7, 16.7, 33.4], 40).heavy).toBe(false));
  it("that misses many doesn't", () => expect(shown([16.7, 50], 60).heavy).toBe(true));
  it("that shows twice as many frames isn't a slow one", () => expect(shown([8.3], 480).heavy).toBe(false));
  it("isn't judged by a few of them", () => expect(shown([50], 20).done).toBe(false));
});

describe("a TV that falls behind", () => {
  /** Rows grow [times], with a frame every [ms]. */
  const grow = (times: number, ms: number) => {
    const before = window.requestAnimationFrame;
    let now = 1000, steps: FrameRequestCallback[] = [];
    window.requestAnimationFrame = step => steps.push(step);
    for (let at = 0; at < times; at++) {
      watchGrowth(340);
      for (let step = steps.shift(); step; step = steps.shift()) { now += ms; step(now); }
    }
    window.requestAnimationFrame = before;
  };
  beforeEach(() => { startOver(); setSettings({ growing: "all", growingKnown: false, light: false }); });

  it("is drawn with less, and then left alone if that was enough", () => {
    grow(16, 50);
    expect(getSettings()).toMatchObject({ light: true, growingKnown: false, growing: "all" });
    grow(30, 16.7);
    expect(getSettings()).toMatchObject({ light: true, growingKnown: true, growing: "all" });
  });

  it("is asked about only once that wasn't enough", () => {
    grow(60, 50);
    expect(getSettings()).toMatchObject({ light: true, growingKnown: false });
  });

  it("isn't one that keeps up", () => {
    grow(30, 16.7);
    expect(getSettings()).toMatchObject({ light: false, growingKnown: true });
  });
});

describe("who chose how rows grow", () => {
  beforeEach(() => { startOver(); setSettings({ growing: "all", growingKnown: false }); });
  it("isn't asked about it, nor measured", () => {
    setSettings({ growing: "none", growingKnown: true });
    let asked = 0;
    const before = window.requestAnimationFrame;
    window.requestAnimationFrame = () => { asked += 1; return 0; };
    for (let at = 0; at < 20; at++) watchGrowth(340);
    window.requestAnimationFrame = before;
    expect(asked).toBe(0);
    expect(getSettings().growing).toBe("none");
  });
});
