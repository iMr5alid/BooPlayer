/** Before a file plays: what in it the TV lacks, and the version of the title it can play instead. */
import type { PlayRequest } from "../app";
import type { Emby } from "../emby/api";
import type { Item, MediaSource } from "../emby/types";
import type { Copy, Library } from "../library";
import { resolutionOf, videoOf } from "../quality";
import { patched, type Settings } from "../store";
import { lacks, type Tv, waysFor } from "./profile";

export type Review = {
  /** What to play, or to go on with in lower quality. */
  request: PlayRequest;
  /** What the TV can't show. Empty for what plays as it is. */
  missing: string[];
  other?: { request: PlayRequest; quality: string };
};

const SEARCH_MS = 5000;
const NAMES: Record<string, string> = { FHD: "Full HD", "1440p": "2K" };

const worth = (source: MediaSource) => (videoOf(source.MediaStreams)?.Height ?? 0) * 1e6 + (source.Bitrate ?? 0) / 1e3;

/** The best file the TV can show without the server making another picture of it. */
export const playableOf = (tv: Tv, copies: Copy[], refused: string): Copy | undefined =>
  copies.filter(one => one.source.Id !== refused && waysFor(tv, one.source, undefined)[0] !== "convert").sort((a, b) => worth(b.source) - worth(a.source))[0];

/** Looks a request over before it plays. What the viewer chose to lower is left to them. */
export async function review(request: PlayRequest, { emby, library, tv, settings }: { emby: Emby; library: Library; tv: Tv; settings: Pick<Settings, "maxBitrate"> }): Promise<Review> {
  const whole: Item = request.item.MediaSources?.length ? request.item : { ...request.item, ...await emby.item(request.item.Id), show: request.item.show };
  const source = whole.MediaSources?.find(one => one.Id === request.sourceId) ?? whole.MediaSources?.[0];
  const known = { ...request, item: whole };
  const lowered = source != null && settings.maxBitrate > 0 && (source.Bitrate ?? 0) > settings.maxBitrate;
  const missing = source && !lowered ? lacks(tv, source) : [];
  if (!source || !missing.length) return { request: known, missing };
  const copies = await Promise.race([
    library.copies(whole).catch(error => { console.warn("[BooPlayer]", error); return [] as Copy[]; }),
    new Promise<Copy[]>(resolve => setTimeout(() => resolve([]), SEARCH_MS))
  ]);
  const found = playableOf(tv, copies, source.Id);
  if (!found) return { request: known, missing };
  const size = resolutionOf(videoOf(found.source.MediaStreams)) ?? "";
  const was = patched(whole).UserData?.PlaybackPositionTicks, now = found.item.UserData;
  return {
    request: known, missing,
    other: {
      quality: NAMES[size] ?? size,
      // It goes on from where the other one was left. The tracks of one file aren't those of another.
      request: { item: { ...found.item, show: whole.show, UserData: now?.PlaybackPositionTicks || !was ? now : { ...now, PlaybackPositionTicks: was } }, sourceId: found.source.Id, fromStart: request.fromStart, subtitle: request.subtitle === -1 ? -1 : undefined }
    }
  };
}
