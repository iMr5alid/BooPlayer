/** The shape of Hopper's markers: a stretch of a title in seconds. */
export type MarkerKind = "intro" | "recap" | "credits" | "preview";
export type MarkerRange = { kind: MarkerKind; start: number; end: number };
