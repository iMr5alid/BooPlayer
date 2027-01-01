/**
 * Where a picture really is, in a stream the server only wraps anew.
 *
 * Emby lists such a film in even pieces of six seconds. A picture that isn't made anew can only be cut
 * where a whole picture stands, so what comes as "second 48" may begin at 41. A player puts it at 48,
 * and the subtitles would then run seconds ahead.
 *
 * TS pieces carry the film's own time. The MP4 ones that Dolby Vision needs only say how far into the
 * server's run they are, and the head made for each run says when that run began, for the picture and
 * for the sound. A player reads the head once, so after a skip it knows neither.
 */

/** What Emby's converter adds to every time in a TS, as twice the delay it's told to allow. */
export const AHEAD = 10;
/** Further off than this, the pieces count in some way that isn't known here. */
const TOO_FAR = 40;

const name = (bytes: DataView, at: number) => String.fromCharCode(bytes.getUint8(at), bytes.getUint8(at + 1), bytes.getUint8(at + 2), bytes.getUint8(at + 3));
const long = (bytes: DataView, at: number) => bytes.getUint32(at) * 2 ** 32 + bytes.getUint32(at + 4);

/** The boxes called `wanted` between two places, in order, as where their insides start. */
function boxes(bytes: DataView, from: number, to: number, wanted: string): { at: number; end: number }[] {
  const found: { at: number; end: number }[] = [];
  for (let at = from; at + 8 <= to;) {
    let size = bytes.getUint32(at), head = 8;
    if (size === 1 && at + 16 <= to) { size = long(bytes, at + 8); head = 16; }
    if (size < head) break;
    if (name(bytes, at + 4) === wanted) found.push({ at: at + head, end: Math.min(to, at + size) });
    at += size;
  }
  return found;
}

/** Each track in an MP4's head: how it counts, and when it began in the film. */
export type Track = { id: number; scale: number; began: number; picture: boolean };

export function readTracks(bytes: DataView): Track[] {
  const moov = boxes(bytes, 0, bytes.byteLength, "moov")[0];
  if (!moov) return [];
  const inside = (box: { at: number; end: number } | undefined, kind: string) => box && boxes(bytes, box.at, box.end, kind)[0];
  const clock = (box: { at: number } | undefined) => box ? bytes.getUint32(box.at + (bytes.getUint8(box.at) === 1 ? 20 : 12)) : 0;
  const whole = clock(inside(moov, "mvhd"));
  return boxes(bytes, moov.at, moov.end, "trak").flatMap(trak => {
    const head = inside(trak, "tkhd"), media = inside(trak, "mdia"), handler = inside(media, "hdlr"), scale = clock(inside(media, "mdhd"));
    if (!head || !scale || !whole) return [];
    const edits = inside(inside(trak, "edts"), "elst");
    let began = 0;
    if (edits) {
      const wide = bytes.getUint8(edits.at) === 1, step = wide ? 20 : 12;
      for (let i = 0, at = edits.at + 8; i < bytes.getUint32(edits.at + 4) && at + step <= edits.end; i++, at += step) {
        const length = wide ? long(bytes, at) : bytes.getUint32(at), high = bytes.getInt32(at + (wide ? 8 : 4));
        // An edit without media says how long to wait, and the one after it where in the media to begin.
        if (high === -1) began += length / whole;
        else { began -= (wide ? long(bytes, at + 8) : high) / scale; break; }
      }
    }
    return [{ id: bytes.getUint32(head.at + (bytes.getUint8(head.at) === 1 ? 20 : 12)), scale, began, picture: !!handler && name(bytes, handler.at + 8) === "vide" }];
  });
}

type Part = { id: number; at: number; time: number; wide: boolean };

/** Each track's part of a piece: where its time stands, and what it says. */
function readParts(bytes: DataView): Part[] {
  return boxes(bytes, 0, bytes.byteLength, "moof").flatMap(moof => boxes(bytes, moof.at, moof.end, "traf").flatMap(traf => {
    const head = boxes(bytes, traf.at, traf.end, "tfhd")[0], time = boxes(bytes, traf.at, traf.end, "tfdt")[0];
    if (!head || !time || time.at + 8 > bytes.byteLength) return [];
    const wide = bytes.getUint8(time.at) === 1;
    return [{ id: bytes.getUint32(head.at + 4), at: time.at + 4, time: wide ? long(bytes, time.at + 4) : bytes.getUint32(time.at + 4), wide }];
  }));
}

/** An MP4's head without its edits, for one whose pieces are told the whole time themselves. */
export function withoutEdits(head: ArrayBuffer): ArrayBuffer {
  const bytes = new DataView(head);
  for (const moov of boxes(bytes, 0, head.byteLength, "moov")) for (const trak of boxes(bytes, moov.at, moov.end, "trak"))
    for (const edits of boxes(bytes, trak.at, trak.end, "edts")) bytes.setUint32(edits.at - 4, 0x66726565); // "free"
  return head;
}

/** The film's time at the start of a TS piece. */
export function readTs(bytes: DataView): number | null {
  for (let at = 0; at + 188 <= bytes.byteLength && bytes.getUint8(at) === 0x47; at += 188) {
    if (!(bytes.getUint8(at + 1) & 0x40)) continue;
    const from = at + 4 + (bytes.getUint8(at + 3) & 0x20 ? bytes.getUint8(at + 4) + 1 : 0);
    if (from + 14 > at + 188 || bytes.getUint32(from) >>> 4 !== 0x1e || !(bytes.getUint8(from + 7) & 0x80)) continue;
    const high = bytes.getUint8(from + 9) >> 1 & 7, mid = bytes.getUint16(from + 10) >> 1, low = bytes.getUint16(from + 12) >> 1;
    return (high * 2 ** 30 + mid * 2 ** 15 + low) / 90_000 - AHEAD;
  }
  return null;
}

type Run = { from: number; tracks: Track[] };

/** The run a piece came from: of those that began by then, the one that puts it nearest its place in the list. */
export function runOf(runs: Run[], at: number, listed: number, parts: Pick<Part, "id" | "time">[]): { run: Run; start: number } | null {
  const each = runs.filter(run => run.from <= at).flatMap(run => {
    const track = run.tracks.find(one => one.picture) ?? run.tracks[0], part = parts.find(one => one.id === track?.id);
    return track && part ? [{ run, start: track.began + part.time / track.scale }] : [];
  });
  each.sort((a, b) => Math.abs(a.start - listed) - Math.abs(b.start - listed));
  return each[0] && Math.abs(each[0].start - listed) < TOO_FAR ? each[0] : null;
}

async function bytesOf(url: string, length = Infinity): Promise<DataView> {
  const stop = new AbortController();
  const answer = await fetch(url, { headers: length < Infinity ? { Range: `bytes=0-${length - 1}` } : {}, signal: stop.signal });
  if (!answer.ok) { stop.abort(); throw new Error(`HTTP ${answer.status}`); }
  if (answer.status === 206 || length === Infinity || !answer.body) return new DataView(await answer.arrayBuffer());
  // A server that sends it all is stopped once there's enough.
  const reader = answer.body.getReader(), parts: Uint8Array[] = [];
  let had = 0;
  while (had < length) { const { done, value } = await reader.read(); if (done || !value) break; parts.push(value); had += value.length; }
  stop.abort();
  const all = new Uint8Array(had);
  parts.reduce((at, part) => { all.set(part, at); return at + part.length; }, 0);
  return new DataView(all.buffer);
}

type List = { pieces: string[]; starts: number[]; head: string };

export function readList(text: string, url: string): List {
  const pieces: string[] = [], starts: number[] = [];
  let at = 0, head = "";
  for (const line of text.split(/\r?\n/)) {
    if (line.startsWith("#EXT-X-MAP")) head = /URI="([^"]+)"/.exec(line)?.[1] ?? "";
    else if (line.startsWith("#EXTINF:")) { starts.push(at); at += parseFloat(line.slice(8)); }
    else if (line && line[0] !== "#") pieces.push(new URL(line, url).href);
  }
  return { pieces, starts, head: head && new URL(head, url).href };
}

/** Follows one stream, and tells the real time from the player's clock. */
export class TrueTime {
  /** What to add to the clock. */
  shift = 0;
  private readonly list: Promise<List>;
  private runs: Run[] = [];

  constructor(master: string) {
    const url = master.replace("master.m3u8", "main.m3u8");
    this.list = fetch(url).then(answer => answer.text()).then(text => readList(text, url));
    this.list.catch(() => undefined);
  }

  /**
   * Sees what the server gave for `clock`, for the TV's own player, which doesn't tell and keeps to the
   * list. It also sets the server to work at that place.
   */
  async ask(clock: number) {
    const list = await this.list, after = list.starts.findIndex(start => start > clock), at = (after < 0 ? list.starts.length : Math.max(1, after)) - 1;
    const bytes = await bytesOf(list.pieces[at], 4096);
    if (bytes.byteLength >= 188 && bytes.getUint8(0) === 0x47) {
      const start = readTs(bytes);
      this.shift = start != null && Math.abs(start - list.starts[at]) < TOO_FAR ? start - list.starts[at] : 0;
      return;
    }
    const found = await this.find(list, at, readParts(bytes));
    if (!found) { this.shift = 0; return; }
    // Later pieces of a run follow on from its first.
    const track = found.run.tracks.find(one => one.picture) ?? found.run.tracks[0];
    this.shift = track.began - list.starts[found.run.from];
  }

  /** Writes the film's own time into an MP4 piece, ahead by as much as a TS has it. */
  async mend(body: ArrayBuffer, at: number) {
    const list = await this.list, bytes = new DataView(body), parts = readParts(bytes), found = await this.find(list, at, parts);
    if (!found) return;
    for (const part of parts) {
      const track = found.run.tracks.find(one => one.id === part.id);
      if (!track) continue;
      const time = Math.round(part.time + (track.began + AHEAD) * track.scale);
      if (part.wide) { bytes.setUint32(part.at, Math.floor(time / 2 ** 32)); bytes.setUint32(part.at + 4, time >>> 0); }
      else bytes.setUint32(part.at, time);
    }
  }

  private async find(list: List, at: number, parts: Part[]) {
    // A piece that counts from nothing is the first of a run, whose head is then the one on the server.
    if (parts.length && parts.every(part => part.time === 0)) {
      const run = { from: at, tracks: readTracks(await bytesOf(list.head)) };
      this.runs = [run, ...this.runs.filter(one => one.from !== at)];
      return { run };
    }
    return runOf(this.runs, at, list.starts[at], parts);
  }
}
