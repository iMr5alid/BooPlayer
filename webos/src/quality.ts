import type { Item, MediaSource, Stream } from "./emby/types";

export const videoOf = (streams: Stream[] | undefined) => streams?.find(stream => stream.Type === "Video");

/** What the picture is as people call it, or null when the server didn't say. */
export function resolutionOf(video: Stream | undefined): string | null {
  const width = video?.Width ?? 0, height = video?.Height ?? 0;
  if (width <= 0 || height <= 0) return null;
  if (width >= 7600 || height >= 4300) return "8K";
  if (width >= 3800 || height >= 2000) return "4K";
  if (width >= 2500 || height >= 1400) return "1440p";
  if (width >= 1800 || height >= 1000) return "FHD";
  if (width >= 1200 || height >= 700) return "HD";
  return height >= 400 || width >= 600 ? "480p" : "SD";
}

export type Range = "Dolby Vision" | "HDR10+" | "HDR10" | "HLG" | "HDR" | "SDR";

export function rangeOf(video: Stream | undefined): Range {
  const said = [video?.VideoRangeType, video?.ExtendedVideoType, video?.VideoRange]
    .find(value => value && value.trim() && !/^none$/i.test(value.trim())) ?? "";
  const word = said.toUpperCase().replace(/[\s_-]/g, "");
  if (word.includes("DOVI") || word.includes("DOLBYVISION") || /^DV/.test(word)) return "Dolby Vision";
  if (word.includes("HDR10+") || word.includes("HDR10PLUS")) return "HDR10+";
  if (word.includes("HDR10")) return "HDR10";
  if (word.includes("HLG") || word.includes("HYPERLOG")) return "HLG";
  return word.includes("HDR") ? "HDR" : "SDR";
}

/** The sound worth a mark: Dolby Atmos, DTS:X, or more than two speakers. */
export function soundOf(audio: Stream | undefined): string | null {
  if (!audio) return null;
  const words = `${audio.DisplayTitle ?? ""} ${audio.Title ?? ""} ${audio.Profile ?? ""}`;
  if (/atmos/i.test(words)) return "Dolby Atmos";
  if (/dts[:\s-]?x\b/i.test(words)) return "DTS:X";
  const channels = audio.Channels ?? 0;
  return channels >= 8 ? "7.1" : channels >= 6 ? "5.1" : null;
}

/** The marks of a file: how large its picture is, its range, and its sound. */
export function marksOf(source: Pick<MediaSource, "MediaStreams" | "DefaultAudioStreamIndex"> | undefined, withSound = true): string[] {
  const video = videoOf(source?.MediaStreams);
  const range = rangeOf(video);
  const sounds = source?.MediaStreams?.filter(stream => stream.Type === "Audio") ?? [];
  const sound = withSound ? soundOf(sounds.find(stream => stream.Index === source?.DefaultAudioStreamIndex) ?? sounds[0]) : null;
  return [resolutionOf(video), range === "SDR" ? null : range, sound].filter((mark): mark is string => mark != null);
}

/** Leaves only the marks of each title's picture, since a title can carry dozens of subtitles. */
export function withMarks(items: Item[]): Item[] {
  return items.map(({ MediaStreams, ...item }) => ({ ...item, quality: marksOf({ MediaStreams }, false) }));
}
