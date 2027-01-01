/** The small pictures along the timeline, which Emby keeps in one file (BIF). */
import { type Emby, request } from "../emby/api";

export type Previews = { at(seconds: number): string | null; close(): void };

const MAGIC = [0x89, 0x42, 0x49, 0x46, 0x0d, 0x0a, 0x1a, 0x0a];

export function readBif(data: ArrayBuffer): { start: number; from: number; to: number }[] {
  const view = new DataView(data);
  if (data.byteLength < 72 || MAGIC.some((byte, at) => view.getUint8(at) !== byte)) return [];
  const count = view.getUint32(12, true), step = view.getUint32(16, true) || 1000;
  if (64 + (count + 1) * 8 > data.byteLength) return [];
  return Array.from({ length: count }, (_, at) => ({
    start: view.getUint32(64 + at * 8, true) * step / 1000, from: view.getUint32(68 + at * 8, true), to: view.getUint32(76 + at * 8, true)
  })).filter(one => one.to > one.from && one.to <= data.byteLength);
}

export async function loadPreviews(emby: Emby, itemId: string, sourceId: string): Promise<Previews | null> {
  try {
    const answer = await request(emby.url(`/Videos/${itemId}/index.bif`, { Width: 320, MediaSourceId: sourceId, api_key: emby.session.token }), {}, 60_000);
    if (!answer.ok) return null;
    const data = await answer.arrayBuffer(), pictures = readBif(data);
    if (!pictures.length) return null;
    let shown = -1, url = "";
    return {
      at(seconds) {
        let at = 0;
        for (let low = 0, high = pictures.length - 1; low <= high;) { const middle = (low + high) >> 1; if (pictures[middle].start <= seconds) { at = middle; low = middle + 1; } else high = middle - 1; }
        if (at !== shown) {
          if (url) URL.revokeObjectURL(url);
          shown = at;
          url = URL.createObjectURL(new Blob([new Uint8Array(data, pictures[at].from, pictures[at].to - pictures[at].from)], { type: "image/jpeg" }));
        }
        return url;
      },
      close() { if (url) URL.revokeObjectURL(url); }
    };
  } catch { return null; }
}
