/**
 * This Source Code Form is subject to the terms of the Mozilla Public License,
 * v. 2.0. If a copy of the MPL was not distributed with this file, You can
 * obtain one at https://mozilla.org/MPL/2.0/.
 *
 * What an LG TV plays, and how to tell an Emby server. Started as
 * `src/platform/webos/deviceProfile.js` and `webosVersion.js` of Moonfin for
 * Smart TVs (https://github.com/Moonfin-Client/Smart-TV); rewritten in
 * TypeScript for Emby, with the choice of how to play made here.
 */
import type { MediaSource, Stream } from "../emby/types";
import { displayHdrReady, displaySupportsHdr } from "../hopper/platform/displayHdr";
import { lunaAvailable, lunaCall } from "../hopper/platform/luna";
import { rangeOf, resolutionOf, videoOf } from "../quality";

export type Tv = {
  /** As LG names it: 5, 6, 22, 23 and on. */
  webos: number;
  model: string;
  uhd: boolean;
  hdr: boolean;
  dolbyVision: boolean;
  hevc: boolean;
  av1: boolean;
  vp9: boolean;
  /** The containers it takes DTS from. */
  dts: string[];
  /** A receiver takes what comes as it is. */
  receiver: boolean;
  flac: boolean;
  opus: boolean;
  /** Its own player opens an HLS list. */
  hls: boolean;
};

const ENGINES: [chrome: number, webos: number][] = [[120, 25], [108, 24], [94, 23], [87, 22], [79, 6], [68, 5], [53, 4], [38, 3]];

export function versionFrom(userAgent: string, sdk?: string, firmware?: string): number {
  // A set that leaves the SDK version out puts the firmware's in its place.
  const major = sdk && sdk !== firmware ? Number.parseInt(sdk, 10) : Number.NaN;
  // From webOS 7 LG names versions by year, while the SDK still counts.
  if (major >= 1) return major >= 7 ? major + 15 : major;
  const chrome = Number(/chrome\/(\d+)/i.exec(userAgent)?.[1]);
  return ENGINES.find(([from]) => chrome >= from)?.[1] ?? 5;
}

const plays = (mime: string) => document.createElement("video").canPlayType(mime) !== "";
const yes = (value: unknown) => value === true || value === 1 || value === "true" || value === "Y";

/**
 * LG says DTS plays from MKV up to webOS 22, but its 2020 and 2021 sets dropped it, so there the
 * set's own engine is asked. From 23 the model's `edidType` names it on sets that have it.
 */
export function dtsFrom(webos: number, edid: string | null, engine: boolean): string[] {
  if (webos >= 23) return edid == null ? engine ? ["mkv"] : [] : /dts/i.test(edid) ? ["mkv", "mp4", "ts"] : [];
  return webos === 22 || engine ? ["mkv"] : [];
}

let known: Promise<Tv> | null = null;
export const thisTv = () => known ??= read();

async function read(): Promise<Tv> {
  const agent = navigator.userAgent;
  if (!lunaAvailable()) {
    // A browser on a desk. It says for itself what it opens.
    return {
      webos: versionFrom(agent), model: "", uhd: true, hdr: displaySupportsHdr(), dolbyVision: plays('video/mp4; codecs="dvh1.08.06"'), hevc: plays('video/mp4; codecs="hvc1.2.4.L153"'), av1: plays('video/mp4; codecs="av01.0.08M.10"'),
      vp9: plays('video/webm; codecs="vp9"'), dts: [], receiver: false, flac: true, opus: true, hls: plays("application/vnd.apple.mpegurl")
    };
  }
  const [info, config, property] = await Promise.all([
    lunaCall("luna://com.webos.service.tv.systemproperty/getSystemInfo", { keys: ["modelName", "sdkVersion", "firmwareVersion", "UHD", "OLED"] }),
    lunaCall("luna://com.webos.service.config/getConfigs", { configNames: ["tv.model.*", "tv.hw.*"] }, 3000),
    lunaCall("luna://com.webos.service.tv.systemproperty/getSystemInfo", { keys: ["UHD", "OLED"] }),
    displayHdrReady()
  ]);
  const said = (config?.configs ?? {}) as Record<string, unknown>;
  const webos = versionFrom(agent, info?.sdkVersion as string | undefined, info?.firmwareVersion as string | undefined);
  const oled = said["tv.hw.displayType"] === "OLED" || yes(property?.OLED);
  // Any one yes settles it: a 4K set taken for a smaller one would have all its 4K converted.
  const uhd = oled || yes(property?.UHD) || ["UD", "8K"].includes(String(said["tv.hw.panelResolution"])) || window.screen.width >= 3840
    || plays('video/mp4; codecs="hvc1.2.4.L153"') && webos >= 22;
  const hdr = yes(said["tv.model.supportHDR"]) || displaySupportsHdr() || uhd;
  const edid = said["tv.model.edidType"];
  return {
    webos, model: String(info?.modelName ?? said["tv.model.modelname"] ?? ""), uhd, hdr,
    dolbyVision: uhd && hdr || yes(said["tv.model.supportDolbyVisionHDR"]) || yes(said["tv.model.supportDolbyVision"]),
    hevc: true, av1: true, vp9: true,
    dts: dtsFrom(webos, edid == null ? null : String(edid), plays('video/mp4; codecs="dts-"') || plays('video/mp4; codecs="dts+"')),
    receiver: false, flac: true, opus: webos >= 6, hls: plays("application/vnd.apple.mpegurl") || plays("application/x-mpegURL")
  };
}

// --- What opens as it is -----------------------------------------------------

const MP4 = ["mp4", "m4v", "mov"], MKV = ["mkv", "matroska"], TS = ["ts", "mpegts", "m2ts", "mts"];
const named = (container: string | undefined) => (container ?? "").toLowerCase().split(",").map(one => one.trim()).filter(Boolean);
const kindOf = (container: string | undefined): "mp4" | "mkv" | "ts" | "webm" | "avi" | "mpg" | "wmv" | null => {
  const all = named(container);
  if (all.some(one => MP4.includes(one))) return "mp4";
  if (all.some(one => MKV.includes(one))) return "mkv";
  if (all.some(one => TS.includes(one))) return "ts";
  if (all.includes("webm")) return "webm";
  if (all.includes("avi")) return "avi";
  if (all.some(one => ["mpg", "mpeg", "vob"].includes(one))) return "mpg";
  return all.some(one => ["asf", "wmv"].includes(one)) ? "wmv" : null;
};

export function soundsFrom(tv: Tv, container: string | undefined): string[] {
  const kind = kindOf(container), dts = kind && tv.dts.includes(kind) ? ["dca", "dts"] : [];
  const more = [...(tv.opus ? ["opus"] : []), ...(tv.flac ? ["flac"] : [])];
  switch (kind) {
    case "mp4": return ["aac", "mp3", "ac3", "eac3", ...dts, ...more];
    case "mkv": return ["aac", "mp2", "mp3", "pcm_s16le", "pcm_s24le", "ac3", "eac3", ...dts, ...more];
    case "ts": return ["aac", "mp2", "mp3", "pcm_s16le", "pcm_s24le", "ac3", "eac3", ...dts];
    case "webm": return ["vorbis", ...(tv.opus ? ["opus"] : [])];
    case "avi": return ["mp2", "mp3", "pcm_s16le", "ac3"];
    case "mpg": return ["mp2", "mp3", "ac3"];
    case "wmv": return ["wmav2", "wmapro"];
    default: return [];
  }
}

function picturesFrom(tv: Tv, container: string | undefined): string[] {
  const hevc = tv.hevc ? ["hevc", "h265"] : [], av1 = tv.av1 ? ["av1"] : [], vp9 = tv.vp9 ? ["vp9"] : [];
  switch (kindOf(container)) {
    case "mp4": return ["h264", "mpeg4", ...hevc, ...av1];
    case "mkv": return ["h264", "mpeg4", "mpeg2video", "vp8", ...hevc, ...vp9, ...av1];
    case "ts": return ["h264", "mpeg2video", "vc1", ...hevc];
    case "webm": return ["vp8", ...vp9, ...av1];
    case "avi": return ["h264", "mpeg4", "mjpeg"];
    case "mpg": return ["mpeg1video", "mpeg2video"];
    case "wmv": return ["vc1", "wmv3"];
    default: return [];
  }
}

/** webOS 25 plays Dolby Digital+ with more than six channels in stereo. */
const folds = (tv: Tv, sound: Stream) => tv.webos >= 25 && /^eac3$/i.test(sound.Codec ?? "") && (sound.Channels ?? 0) > 6;

export const hears = (tv: Tv, container: string | undefined, sound: Stream) =>
  !sound.Codec || soundsFrom(tv, container).includes(sound.Codec.toLowerCase()) && !folds(tv, sound);

/**
 * How to play a file. `direct`: as it is. `remux`: the picture untouched in another wrapping, and
 * the sound converted if it has to be. `convert`: a picture this TV can show made from it.
 */
export type Way = "direct" | "remux" | "convert";

export const wayFor = (tv: Tv, source: MediaSource, sound: Stream | undefined): Way => waysFor(tv, source, sound)[0];

const CODECS: Record<string, string> = { h264: "H.264", hevc: "HEVC", h265: "HEVC", av1: "AV1", vp8: "VP8", vp9: "VP9", vc1: "VC-1", wmv3: "WMV", mpeg1video: "MPEG-1", mpeg2video: "MPEG-2", mpeg4: "MPEG-4" };

/** What there is in the picture of a file that this TV can't show, by name. */
export function lacks(tv: Tv, source: MediaSource): string[] {
  const video = videoOf(source.MediaStreams);
  if (!video) return [];
  const codec = (video.Codec ?? "").toLowerCase(), range = rangeOf(video), name = CODECS[codec] ?? codec.toUpperCase();
  const known = [source.Container, "mp4", "ts"].some(one => picturesFrom(tv, one).includes(codec));
  const tall = (video.Width ?? 0) > 1920 || (video.Height ?? 0) > 1088;
  return [
    ...(tall && !tv.uhd ? [resolutionOf(video) ?? "4K"] : []),
    ...(range !== "SDR" && !tv.hdr || range === "Dolby Vision" && !tv.dolbyVision && !hasBase(video) ? [range] : []),
    ...(!known ? [name || "?"] : codec === "h264" && /10/.test(video.Profile ?? "") ? [`${name} 10-bit`] : [])
  ];
}

/** The ways to play it, the best first. `findsSound`: whether the TV can turn on the one that was picked. */
export function waysFor(tv: Tv, source: MediaSource, sound: Stream | undefined, findsSound = true): Way[] {
  const video = videoOf(source.MediaStreams);
  if (!video) return ["direct", "convert"];
  const codec = (video.Codec ?? "").toLowerCase(), range = rangeOf(video);
  if (lacks(tv, source).length) return ["convert"];
  const wrapped = picturesFrom(tv, source.Container).includes(codec);
  // Dolby Vision doesn't come through an MKV before webOS 25. In another wrapping it does, save for the
  // two layers of a disc's, of which an LG only ever shows the ordinary one.
  const lostInMkv = range === "Dolby Vision" && !layered(video) && tv.dolbyVision && tv.webos < 25 && kindOf(source.Container) === "mkv";
  if (!wrapped || !findsSound || sound && !hears(tv, source.Container, sound)) return ["remux", "convert"];
  // Without the server it's still the ordinary HDR picture under it.
  return !lostInMkv ? ["direct", "remux", "convert"] : hasBase(video) ? ["remux", "direct", "convert"] : ["remux", "convert"];
}

const layered = (video: Stream | undefined) => /profile\s*7|dvhe\.07/i.test(`${video?.ExtendedVideoSubType ?? ""} ${video?.DisplayTitle ?? ""}`);

/** Whether there's an ordinary HDR picture under the Dolby Vision. Profile 5 has none. */
function hasBase(video: Stream): boolean {
  const said = `${video.VideoRangeType ?? ""} ${video.ExtendedVideoSubType ?? ""}`;
  if (/^DOVI\s*$/i.test(video.VideoRangeType?.trim() ?? "") || /profile\s*5|5\.\d|dvp5/i.test(said)) return false;
  return true;
}

// --- What the server is told --------------------------------------------------

/** Dolby Vision's own data stays in MP4 pieces, and is lost in TS ones. Those keep the film's time. */
export const piecesFor = (way: Way, source: MediaSource): "mp4" | "ts" => {
  const video = videoOf(source.MediaStreams);
  return way === "remux" && rangeOf(video) === "Dolby Vision" && !layered(video) ? "mp4" : "ts";
};

export function profileFor(tv: Tv, way: Way, maxBitrate: number, { pieces = "ts", channels = 2, inPage = false }: { pieces?: "mp4" | "ts"; channels?: number; inPage?: boolean } = {}) {
  const containers = ["mp4,m4v,mov", "mkv", "ts,mpegts,m2ts", "webm", "avi", "mpg,mpeg,vob", "asf,wmv"];
  // The server converts to the first of these. A TV passes surround on to a receiver in Dolby Digital,
  // and not in AAC. hls.js doesn't find Dolby Digital+ in TS pieces.
  const sounds = [...(channels > 2 ? ["ac3", "aac"] : ["aac", "ac3"]), ...(inPage && pieces === "ts" ? [] : ["eac3"]), "mp3"].join(",");
  return {
    Name: "BooPlayer webOS",
    MaxStreamingBitrate: maxBitrate,
    MaxStaticBitrate: maxBitrate,
    MusicStreamingTranscodingBitrate: 320_000,
    DirectPlayProfiles: way !== "direct" ? [] : containers.map(container => ({ Container: container, Type: "Video", VideoCodec: picturesFrom(tv, container).join(","), AudioCodec: soundsFrom(tv, container).join(",") })),
    TranscodingProfiles: [{
      Container: pieces, Type: "Video", Context: "Streaming", Protocol: "hls",
      VideoCodec: way === "convert" ? "h264" : tv.hevc ? "hevc,h264" : "h264", AudioCodec: sounds,
      MaxAudioChannels: "6", MinSegments: "1", BreakOnNonKeyFrames: false
    }],
    ContainerProfiles: [],
    CodecProfiles: way !== "convert" ? [] : [{ Type: "Video", Codec: "h264", Conditions: [
      { Condition: "LessThanEqual", Property: "VideoBitDepth", Value: "8", IsRequired: false },
      { Condition: "LessThanEqual", Property: "VideoLevel", Value: tv.uhd ? "51" : "42", IsRequired: false },
      ...(tv.uhd ? [] : [{ Condition: "LessThanEqual", Property: "Width", Value: "1920", IsRequired: false }])
    ] }],
    // The words are drawn here, so nothing is burned into the picture.
    SubtitleProfiles: ["vtt", "srt", "subrip", "ass", "ssa", "pgssub", "dvdsub", "dvbsub"].map(format => ({ Format: format, Method: "External" }))
  };
}
