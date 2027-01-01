/** Which films and shows won the big awards, as Wikidata has it. Only what's needed to ask it and to read its answer. */
export type Award = "oscar" | "bafta" | "globe" | "critics" | "palm" | "emmy" | "globeTv";
export type Winner = { id: string; year: number; score: number; awards: Award[] };

/** The numbers Wikidata gives an award's prizes. The first `best` of them are for the year's best title. */
export const AWARDS: Record<Award, { kind: "movies" | "series"; best: number; prizes: string[] }> = {
  oscar: { kind: "movies", best: 1, prizes: ["Q102427", "Q106800", "Q105304", "Q111332", "Q103618", "Q103916", "Q106291", "Q106301", "Q103360", "Q41417", "Q107258", "Q131520", "Q281939", "Q393686", "Q277751", "Q277536", "Q487136", "Q488651", "Q112243", "Q830079"] },
  bafta: { kind: "movies", best: 1, prizes: ["Q139184", "Q2663714", "Q240201", "Q2925687", "Q511553", "Q400007", "Q687123", "Q548389", "Q787123", "Q787131", "Q41375", "Q739694"] },
  globe: { kind: "movies", best: 2, prizes: ["Q1011509", "Q670282", "Q878902", "Q387380", "Q124316689", "Q593098", "Q463085", "Q181883", "Q1011564", "Q586356"] },
  critics: { kind: "movies", best: 1, prizes: ["Q922299", "Q922357", "Q828289", "Q922322", "Q922263"] },
  palm: { kind: "movies", best: 1, prizes: ["Q179808"] },
  emmy: { kind: "series", best: 4, prizes: ["Q989438", "Q2110156", "Q13423511", "Q20714679", "Q337926", "Q989439", "Q989445", "Q989442", "Q1287335", "Q989447", "Q989453", "Q1286639", "Q1285504", "Q1285970", "Q989450", "Q583972", "Q3123491", "Q3045762", "Q1277961"] },
  globeTv: { kind: "series", best: 3, prizes: ["Q1255198", "Q596294", "Q265435", "Q1257493", "Q1257501", "Q138996", "Q1255210", "Q251542", "Q673229"] }
};
const ORDER = Object.keys(AWARDS) as Award[];

/** Asks for every title that won since a year, itself or through someone's work in it. */
export const question = (since: number) =>
  `SELECT ?i ?d ?a (MIN(?x) AS ?r) WHERE { VALUES ?a { ${ORDER.flatMap(award => AWARDS[award].prizes).map(one => `wd:${one}`).join(" ")} } ?s ps:P166 ?a; pq:P585 ?d. ` +
  `FILTER(?d >= "${since}-01-01T00:00:00Z"^^xsd:dateTime) { ?f p:P166 ?s } UNION { ?s pq:P1686 ?f } ?f wdt:P345 ?i. OPTIONAL { ?f wdt:P577 ?x } } GROUP BY ?i ?d ?a`;

type Cell = { value: string } | undefined;
export type Row = { i?: Cell; d?: Cell; r?: Cell; a?: Cell };
const yearOf = (cell: Cell) => Number(cell?.value.slice(0, 4)) || 0;

/** The titles in an answer: the newest winners first, and of a year's those that won the most. */
export function readWinners(rows: Row[]): Winner[] {
  const found = new Map<string, { released: number; dated: number; won: Map<Award, Set<string>> }>();
  for (const row of rows) {
    const id = row.i?.value ?? "", prize = row.a?.value.split("/").pop() ?? "", award = ORDER.find(one => AWARDS[one].prizes.includes(prize));
    if (!/^tt\d+$/.test(id) || !award) continue;
    let one = found.get(id);
    if (!one) found.set(id, one = { released: 0, dated: 0, won: new Map() });
    const released = yearOf(row.r);
    if (released) one.released = one.released ? Math.min(one.released, released) : released;
    one.dated = Math.max(one.dated, yearOf(row.d));
    one.won.set(award, (one.won.get(award) ?? new Set()).add(prize));
  }
  return inOrder([...found].map(([id, { released, dated, won }]) => {
    const awards = ORDER.filter(award => won.has(award));
    // Some are dated by the year the film is from. All but Cannes are given the year after.
    const later = AWARDS[awards[0]].kind === "movies" && awards.some(award => award !== "palm");
    const score = awards.reduce((sum, award) => sum + [...won.get(award)!].reduce((all, prize) => all + (AWARDS[award].prizes.indexOf(prize) < AWARDS[award].best ? 4 : 1), 0), 0);
    return { id, awards, score, year: later ? Math.max(dated, released + 1) : dated };
  }));
}

export const inOrder = (list: Winner[]) => list.sort((a, b) => b.year - a.year || b.score - a.score || (a.id < b.id ? -1 : 1));

/** Two lists in one. What the newer one says of a title goes, and no award is lost. */
export function joined(older: Winner[], newer: Winner[]): Winner[] {
  const all = new Map(older.map(one => [one.id, one]));
  for (const one of newer) {
    const known = all.get(one.id);
    all.set(one.id, known ? { id: one.id, year: Math.max(known.year, one.year), score: Math.max(known.score, one.score), awards: ORDER.filter(award => known.awards.includes(award) || one.awards.includes(award)) } : one);
  }
  return inOrder([...all.values()]);
}

export const kindOf = (winner: Winner) => AWARDS[winner.awards[0]].kind;
