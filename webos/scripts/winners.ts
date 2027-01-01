/**
 * Writes src/winners.json, the winners the app starts from. Run it now and then: npx vite-node scripts/winners.ts
 * The app itself asks for the last two years, so a list that's a year old still shows the new ones.
 */
import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { joined, kindOf, question, readWinners, type Winner } from "../src/winners";

/** Shows Wikidata is missing an award on, or has it under a film's. */
const MISSING: Winner[] = ([
  ["tt13649112", 2025, 12, "emmy globeTv"], // Baby Reindeer
  ["tt2788316", 2025, 12, "emmy globeTv"], // Shōgun
  ["tt31806037", 2026, 12, "emmy globeTv"], // Adolescence
  ["tt2356777", 2025, 2, "emmy globeTv"], // True Detective
  ["tt11126994", 2025, 4, "emmy"], // Arcane
  ["tt2802850", 2024, 4, "emmy globeTv"], // Fargo
  ["tt13309742", 2024, 4, "emmy"], // Blue Eye Samurai
  ["tt10986410", 2022, 10, "emmy globeTv"], // Ted Lasso
  ["tt10155688", 2022, 6, "emmy globeTv"], // Mare of Easttown
  ["tt10919420", 2022, 3, "emmy globeTv"], // Squid Game
  ["tt11691774", 2022, 1, "emmy"], // Only Murders in the Building
  ["tt10048342", 2021, 9, "emmy globeTv"] // The Queen's Gambit
] as const).map(([id, year, score, awards]) => ({ id, year, score, awards: awards.split(" ") as Winner["awards"] }));
const MISPLACED = ["tt2802850"];

const answer = execFileSync("curl", ["-sS", "--fail", "-m", "55", "-G", "https://query.wikidata.org/sparql", "--data-urlencode", `query=${question(1990)}`, "-H", "Accept: application/sparql-results+json", "-H", "User-Agent: awards-list/1.0"], { maxBuffer: 1 << 28 }).toString();
const all = joined(readWinners(JSON.parse(answer).results.bindings).filter(one => !MISPLACED.includes(one.id)), MISSING);
const kept = [...all.filter(one => kindOf(one) === "movies").slice(0, 600), ...all.filter(one => kindOf(one) === "series").slice(0, 300)];
writeFileSync(new URL("../src/winners.json", import.meta.url), `[\n${kept.map(one => JSON.stringify([one.id, one.year, one.score, one.awards.join(" ")])).join(",\n")}\n]\n`);
console.log(all.length, "titles,", kept.length, "kept");
