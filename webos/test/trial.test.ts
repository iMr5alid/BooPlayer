import { expect, test } from "vitest";
import { cleanCode, onTrial, sameHost, timeNow, trialOver } from "../src/trial";

test("an ordinary build isn't on trial", () => {
  expect(onTrial).toBe(false);
  expect(trialOver()).toBe(false);
});

test("the server's clock counts over the TV's", () => {
  expect(timeNow(100, 0, null)).toBe(100);
  // A TV whose clock was turned back, without a connection.
  expect(timeNow(100, 500, null)).toBe(500);
  expect(timeNow(900, 500, { server: 200, tv: 850 })).toBe(250);
  expect(timeNow(10, 500, { server: 200, tv: 850 })).toBe(200);
});

test("a code is the same however it's typed", () => {
  expect(cleanCode(" k7m4-q2xp ")).toBe("K7M4Q2XP");
  expect(cleanCode("--")).toBe("");
});

test("knows the testers' server by its host", () => {
  expect(sameHost("https://Tv.Example.com:443/emby", "tv.example.com")).toBe(true);
  expect(sameHost("http://tv.example.com:8096", "https://tv.example.com")).toBe(true);
  expect(sameHost("https://other.example.com", "tv.example.com")).toBe(false);
  expect(sameHost("", "")).toBe(false);
});
