import { expect, it } from "vitest";
import { inLine } from "../src/language";
import { AWARDS, joined, kindOf, question, readWinners, type Row } from "../src/winners";
import list from "../src/winners.json";

const row = (i: string, a: string, d: string, r?: string): Row => ({ i: { value: i }, a: { value: `http://www.wikidata.org/entity/${a}` }, d: { value: `${d}-01-01T00:00:00Z` }, r: r ? { value: `${r}-05-01T00:00:00Z` } : undefined });

it("winners are read from Wikidata's answer, the newest first and then who won the most", () => {
  const found = readWinners([row("tt1", "Q102427", "2025", "2024"), row("tt1", "Q139184", "2025", "2024"), row("tt2", "Q103360", "2025", "2024"), row("tt3", "Q102427", "2026", "2025"), row("tt4", "Q989438", "2025"), row("nm5", "Q102427", "2026"), row("tt6", "Q1", "2026")]);
  expect(found.map(one => one.id)).toEqual(["tt3", "tt1", "tt4", "tt2"]);
  expect(found[1]).toMatchObject({ year: 2025, awards: ["oscar", "bafta"], score: 8 });
  expect(found.map(kindOf)).toEqual(["movies", "movies", "series", "movies"]);
});

it("an award dated by the film's own year counts for the year it was given", () => {
  expect(readWinners([row("tt1", "Q102427", "2024", "2024")])[0].year).toBe(2025);
  expect(readWinners([row("tt1", "Q179808", "2024", "2024")])[0].year).toBe(2024);
});

it("a newer list adds to the one that came with the app", () => {
  const all = joined([{ id: "tt1", year: 2024, score: 4, awards: ["globe"] }], [{ id: "tt1", year: 2025, score: 2, awards: ["oscar"] }, { id: "tt2", year: 2026, score: 1, awards: ["bafta"] }]);
  expect(all).toEqual([{ id: "tt2", year: 2026, score: 1, awards: ["bafta"] }, { id: "tt1", year: 2025, score: 4, awards: ["oscar", "globe"] }]);
});

it("the list that came with the app is whole, and every prize is asked for", () => {
  expect(list.length).toBeGreaterThan(500);
  for (const [id, year, score, awards] of list as [string, number, number, string][]) {
    expect(id).toMatch(/^tt\d+$/);
    expect(year).toBeGreaterThan(1900);
    expect(score).toBeGreaterThan(0);
    for (const award of awards.split(" ")) expect(AWARDS).toHaveProperty(award);
  }
  const asked = question(2025);
  for (const { prizes } of Object.values(AWARDS)) for (const prize of prizes) expect(asked).toContain(`wd:${prize} `.trim());
});

it("facts stand in one line, each kept whole", () => {
  expect(inLine("TV-14", null, "", 2024)).toBe("\u2068TV-14\u2069 · \u20682024\u2069");
});
