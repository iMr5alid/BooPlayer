/** Reads subtitle files into lines with a time, and finds the ones to show. */
import { type Emby, request } from "../emby/api";
import type { Stream } from "../emby/types";

export type Cue = { start: number; end: number; text: string; top: boolean };

const time = (words: string) => {
  const parts = words.trim().replace(",", ".").split(":").map(Number);
  return parts.reduce((all, part) => all * 60 + part, 0);
};

/** Leaves only italics and the lines themselves. */
function clean(text: string): string {
  return text
    .replace(/\{[^}]*\}/g, "")
    .replace(/\\N|\\n/g, "\n").replace(/\\h/g, " ")
    .replace(/<(?!\/?i>)[^>]*>/gi, "")
    .replace(/&nbsp;/g, " ").replace(/&lt;/g, "‹").replace(/&gt;/g, "›").replace(/&lrm;|&rlm;/g, "").replace(/&amp;/g, "&")
    .split("\n").map(line => line.trim()).filter(Boolean).join("\n");
}

/** WebVTT and SubRip, which differ in little that matters here. */
export function readLines(text: string): Cue[] {
  const cues: Cue[] = [];
  for (const block of text.replace(/^\uFEFF/, "").replace(/\r\n?/g, "\n").split(/\n{2,}/)) {
    const lines = block.split("\n");
    const at = lines.findIndex(line => line.includes("-->"));
    if (at < 0) continue;
    const [, from, to, place = ""] = /([\d:.,]+)\s*-->\s*([\d:.,]+)(.*)/.exec(lines[at]) ?? [];
    if (!from) continue;
    const start = time(from), end = time(to), raw = lines.slice(at + 1).join("\n"), words = clean(raw);
    if (!words || !(end > start)) continue;
    const line = /line:\s*(-?[\d.]+)(%?)/.exec(place);
    const top = /\{\\an?[789]\}/.test(raw) || line != null && Number(line[1]) >= 0 && Number(line[1]) < (line[2] ? 40 : 6);
    cues.push({ start, end, text: words, top });
  }
  return cues.sort((a, b) => a.start - b.start);
}

/** ASS, without its looks. */
export function readAss(text: string): Cue[] {
  let order: string[] = [], events = false;
  const cues: Cue[] = [];
  for (const line of text.replace(/\r\n?/g, "\n").split("\n")) {
    if (/^\[/.test(line)) { events = /^\[events\]/i.test(line); continue; }
    if (!events) continue;
    if (/^format:/i.test(line)) order = line.slice(7).split(",").map(one => one.trim().toLowerCase());
    else if (/^dialogue:/i.test(line) && order.length) {
      const fields = line.slice(9).split(",");
      const raw = fields.slice(order.length - 1).join(",");
      if (/\\p[1-9]/.test(raw)) continue;
      const start = time(fields[order.indexOf("start")] ?? ""), end = time(fields[order.indexOf("end")] ?? ""), words = clean(raw);
      if (words && end > start) cues.push({ start, end, text: words, top: /\\an?[789](?!\d)/.test(raw) });
    }
  }
  return cues.sort((a, b) => a.start - b.start);
}

export const readSubtitles = (text: string) => /^\s*\[script info\]/i.test(text.slice(0, 400)) ? readAss(text) : readLines(text);

export async function loadSubtitles(emby: Emby, itemId: string, sourceId: string, stream: Stream): Promise<Cue[]> {
  // The server reads them out of the file, which takes it a while the first time with a large one.
  const answer = await request(emby.url(`/Videos/${itemId}/${sourceId}/Subtitles/${stream.Index}/0/Stream.vtt`, { api_key: emby.session.token }), {}, 120_000);
  if (!answer.ok) throw new Error(`Subtitles: HTTP ${answer.status}`);
  return readSubtitles(await answer.text());
}

/** The lines to show at [at], without the same words twice. */
export function linesAt(cues: Cue[], at: number): Cue[] {
  // The last one that started by now; none before the longest line there is can still be up.
  let low = 0, high = cues.length;
  while (low < high) { const middle = (low + high) >> 1; if (cues[middle].start <= at) low = middle + 1; else high = middle; }
  const found: Cue[] = [];
  for (let i = low - 1; i >= 0 && i >= low - 60; i--) if (cues[i].end > at && !found.some(one => one.text === cues[i].text)) found.unshift(cues[i]);
  return found;
}
