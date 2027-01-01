import type { Stream } from "../emby/types";
import type { Settings } from "../store";
import { languageName } from "../words";

/** Subtitles that are pictures rather than words. */
const PICTURES = /pgs|sup|dvd|vobsub|dvb|xsub/i;
export const isText = (stream: Stream) => stream.IsTextSubtitleStream ?? !PICTURES.test(stream.Codec ?? "");

/** The subtitles this player can draw, which are the ones made of words. */
export const subtitleStreams = (streams: Stream[] | undefined) =>
  (streams ?? []).filter(stream => stream.Type === "Subtitle" && isText(stream));

const LANGUAGE: Record<string, string> = { ar: "ara", en: "eng", fr: "fre", fra: "fre", de: "ger", deu: "ger", es: "spa", tr: "tur", ja: "jpn", ko: "kor", hi: "hin" };
const code = (language: string | undefined) => { const short = (language ?? "").toLowerCase().split("-")[0]; return LANGUAGE[short] ?? short; };
export const sameLanguage = (one: string | undefined, other: string | undefined) => code(one) !== "" && code(one) === code(other);

const CODEC: Record<string, string> = { eac3: "Dolby Digital+", ac3: "Dolby Digital", truehd: "Dolby TrueHD", dts: "DTS", dca: "DTS", aac: "AAC", flac: "FLAC", opus: "Opus", mp3: "MP3", vorbis: "Vorbis" };
const channels = (count: number | undefined) => count == null ? "" : count >= 8 ? "7.1" : count >= 6 ? "5.1" : count === 2 ? "ستيريو" : count === 1 ? "مونو" : `${count}.0`;

export function streamName(stream: Stream): string {
  const language = languageName(stream.Language) ?? stream.DisplayLanguage ?? stream.Language;
  if (stream.Type === "Audio") {
    const words = `${stream.DisplayTitle ?? ""} ${stream.Title ?? ""} ${stream.Profile ?? ""}`;
    const codec = /atmos/i.test(words) ? "Dolby Atmos" : /dts[-: ]?hd/i.test(words) ? "DTS-HD" : CODEC[(stream.Codec ?? "").toLowerCase()] ?? stream.Codec?.toUpperCase();
    const own = stream.Title && !/^(surround|stereo|mono|[\d.]+)$/i.test(stream.Title) && stream.Title.length < 26 ? stream.Title : "";
    return [language ?? own ?? "", codec, channels(stream.Channels)].filter(Boolean).join(" · ") || stream.DisplayTitle || "—";
  }
  const own = stream.Title && !sameLanguage(stream.Title, stream.Language) ? stream.Title : "";
  return [language, own.length < 40 ? own : "", stream.IsForced ? "إجبارية" : ""].filter(Boolean).join(" · ") || stream.DisplayTitle || `#${stream.Index}`;
}

export function preferredAudio(sounds: Stream[], given: number | undefined, settings: Pick<Settings, "audioLanguage">): Stream | undefined {
  const liked = settings.audioLanguage ? sounds.filter(stream => sameLanguage(stream.Language, settings.audioLanguage)) : [];
  return liked.find(stream => stream.IsDefault) ?? liked[0] ?? sounds.find(stream => stream.Index === given) ?? sounds.find(stream => stream.IsDefault) ?? sounds[0];
}

/** The viewer's language first, and then what the file itself turns on. */
export function preferredSubtitle(words: Stream[], sound: Stream | undefined, settings: Pick<Settings, "subtitleLanguage" | "subtitlesOff">): Stream | undefined {
  if (settings.subtitlesOff) return undefined;
  const wanted = settings.subtitleLanguage;
  if (wanted) {
    // Someone who hears their own language only needs what's forced on the picture.
    const own = words.filter(stream => sameLanguage(stream.Language, wanted));
    if (sameLanguage(sound?.Language, wanted)) return own.find(stream => stream.IsForced);
    const whole = own.filter(stream => !stream.IsForced);
    if (whole.length) return whole.find(stream => stream.IsDefault) ?? whole.find(stream => !stream.IsExternal) ?? whole[0];
  }
  return words.find(stream => stream.IsDefault) ?? words.find(stream => stream.IsForced && sameLanguage(stream.Language, sound?.Language));
}
