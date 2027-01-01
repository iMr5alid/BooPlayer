import { type Emby, EmbyError } from "../emby/api";
import type { Item, MediaSource, Stream } from "../emby/types";
import { TICKS } from "../emby/types";
import type { Settings } from "../store";
import { mediaAudioTracksSupported } from "../hopper/platform/capabilities";
import { hears, piecesFor, profileFor, thisTv, type Tv, type Way, waysFor } from "./profile";
import { preferredAudio, preferredSubtitle, sameLanguage, subtitleStreams } from "./tracks";

export const UNLIMITED = 200_000_000;

export type Plan = {
  item: Item;
  source: MediaSource;
  way: Way;
  /** What was asked for, where the server chose another. */
  asked: Way;
  url: string;
  hls: boolean;
  /** What a converted stream comes in, and what opens it. */
  pieces: "mp4" | "ts";
  player: Player;
  session: string;
  sounds: Stream[];
  subtitles: Stream[];
  sound?: Stream;
  subtitle?: Stream;
  /** The picture is made anew, and has less in it than the file. */
  lowered: boolean;
};

export type Wanted = {
  item: Item;
  sourceId?: string;
  /** What the viewer picked. Undefined leaves it to what they prefer. */
  audio?: number;
  subtitle?: number;
  maxBitrate: number;
  /** In seconds. */
  at: number;
  /** The ways that were tried and didn't play. */
  tried: Way[];
  /** The players that couldn't open this way's stream. */
  failed: Player[];
};

/** What opens a stream from the server: the TV's own player, or hls.js in the page. */
export type Player = "tv" | "page";

const onTv = () => /Web0S|webOS/i.test(navigator.userAgent);
const visionInPage = () => typeof MediaSource !== "undefined" && MediaSource.isTypeSupported('video/mp4; codecs="dvh1.08.06"');

/**
 * The TV's own player is lighter on the TV. MP4 pieces from the middle of a film need their times
 * mended, which only the page can do, unless there's so much in them that the page would choke.
 */
export function playersFor(tv: Pick<Tv, "hls">, pieces: "mp4" | "ts", bitrate: number, set = onTv(), vision = visionInPage()): Player[] {
  if (!set || !tv.hls) return ["page"];
  return pieces === "mp4" && vision && bitrate < 45_000_000 ? ["page", "tv"] : ["tv", "page"];
}

/** What went wrong while getting a stream ready, and for which way. None is left when it's missing. */
export class NoStream extends Error {
  constructor(readonly way: Way | undefined, readonly cause?: unknown) { super(`No stream: ${way ?? "nothing left to try"}`); }
}

/**
 * The sound to play. Beside a Dolby TrueHD or a DTS there is often the same in Dolby Digital, and
 * with that the file plays as it is.
 */
export function soundFor(tv: Tv, source: MediaSource, picked: number | undefined, settings: Pick<Settings, "audioLanguage">): Stream | undefined {
  const sounds = (source.MediaStreams ?? []).filter(stream => stream.Type === "Audio");
  const given = sounds.find(stream => stream.Index === picked);
  if (given) return given;
  const liked = preferredAudio(sounds, source.DefaultAudioStreamIndex, settings);
  if (!liked || hears(tv, source.Container, liked)) return liked;
  return sounds.find(stream => hears(tv, source.Container, stream) && sameLanguage(stream.Language, liked.Language) && (stream.Channels ?? 0) >= Math.min(6, liked.Channels ?? 0) && !/comment|تعليق/i.test(`${stream.Title ?? ""} ${stream.DisplayTitle ?? ""}`)) ?? liked;
}

export async function makePlan(emby: Emby, wanted: Wanted, settings: Settings): Promise<Plan> {
  const tv = await thisTv();
  const item = wanted.item.MediaSources?.length ? wanted.item : await emby.item(wanted.item.Id);
  const given = item.MediaSources?.find(source => source.Id === wanted.sourceId) ?? item.MediaSources?.[0];
  if (!given) throw new EmbyError(404, "Nothing to play");
  const sound = soundFor(tv, given, wanted.audio, settings);
  // Without a list of its sounds the TV plays the file's first one, so another comes by way of the server.
  const sounds = given.MediaStreams?.filter(stream => stream.Type === "Audio") ?? [];
  const limited = wanted.maxBitrate > 0 && (given.Bitrate ?? 0) > wanted.maxBitrate;
  const ways: Way[] = limited ? ["convert"] : waysFor(tv, given, sound, !sound || sound === sounds[0] || mediaAudioTracksSupported());
  const way = ways.find(one => !wanted.tried.includes(one));
  if (!way) throw new NoStream(undefined);
  const maxBitrate = wanted.maxBitrate || UNLIMITED, pieces = piecesFor(way, given);
  const player = playersFor(tv, pieces, given.Bitrate ?? 0).find(one => !wanted.failed.includes(one));
  if (!player) throw new NoStream(way);

  const answer = await emby.post<{ MediaSources?: MediaSource[]; PlaySessionId?: string; ErrorCode?: string }>(`/Items/${item.Id}/PlaybackInfo`, { DeviceProfile: profileFor(tv, way, maxBitrate, { pieces, channels: sound?.Channels, inPage: player === "page" }) }, {
    UserId: emby.session.userId, MediaSourceId: given.Id, StartTimeTicks: Math.round(wanted.at * TICKS), AudioStreamIndex: sound?.Index, MaxStreamingBitrate: maxBitrate,
    IsPlayback: true, AutoOpenLiveStream: true, EnableDirectPlay: way === "direct", EnableDirectStream: way === "direct", EnableTranscoding: true, ...(way === "convert" ? { AllowVideoStreamCopy: false } : {})
  }).catch(error => { throw new NoStream(way, error); });
  const source = answer?.MediaSources?.find(one => one.Id === given.Id) ?? answer?.MediaSources?.[0];
  if (!answer || !source || answer.ErrorCode) throw new NoStream(way, answer?.ErrorCode);
  const streams = source.MediaStreams?.length ? source.MediaStreams : given.MediaStreams ?? [];
  const session = answer.PlaySessionId ?? "";
  const subtitles = subtitleStreams(streams);
  const words = wanted.subtitle === -1 ? undefined : subtitles.find(stream => stream.Index === wanted.subtitle) ?? (wanted.subtitle == null ? preferredSubtitle(subtitles, sound, settings) : undefined);
  const file = emby.url(`/Videos/${item.Id}/stream.${(source.Container ?? "mkv").split(",")[0]}`, { Static: true, MediaSourceId: source.Id, PlaySessionId: session, api_key: emby.session.token });
  const plan = { item, source: { ...source, MediaStreams: streams }, asked: way, pieces, player, session, sounds: streams.filter(stream => stream.Type === "Audio"), subtitles, sound, subtitle: words };

  const whole = (path: string) => /^https?:/i.test(path) ? path : `${emby.session.server.replace(/\/emby$/i, path.startsWith("/emby/") ? "" : "/emby")}${path}`;
  if (way === "direct" && !source.TranscodingUrl) {
    return { ...plan, way, url: source.DirectStreamUrl ? whole(source.DirectStreamUrl) : file, hls: false, lowered: false };
  }
  if (!source.TranscodingUrl) throw new NoStream(way);
  return { ...plan, way: way === "direct" ? "remux" : way, url: whole(source.TranscodingUrl), hls: true, lowered: way === "convert" && !limited };
}
