/** Looks for subtitles at the sources the server has, and has it fetch the one that's picked. */
import type { App } from "../app";
import { type Emby, EmbyError } from "../emby/api";
import type { MediaSource, Stream } from "../emby/types";
import { inLine, rtl } from "../language";
import { getSettings } from "../store";
import { choose, type Option } from "../ui/Sheet";
import { languageName, noneFoundIn, oneLanguage, t } from "../words";
import { sameLanguage, subtitleStreams } from "./tracks";

type Found = {
  Id?: string; Name?: string; Author?: string; ProviderName?: string; Format?: string; DownloadCount?: number;
  IsHashMatch?: boolean; HearingImpaired?: boolean; IsForced?: boolean; Forced?: boolean; AiTranslated?: boolean; MachineTranslated?: boolean;
};

/** In a list of subtitles, in place of one's number: look for more of them. */
export const FIND = -2;

const OTHERS = ["ara", "eng", "tur", "kor", "jpn", "fre", "spa", "hin"];
/** The sources can take their time, and a server that times a subtitle to the sound takes minutes. */
const SEARCH_MS = 90_000, FETCH_MS = 6 * 60_000;
/** How often the server is asked whether the new one is there yet. */
const LOOKS = 15, BETWEEN_MS = 2000;

const first = () => getSettings().subtitleLanguage || (rtl ? "ara" : "eng");

/** What a source says about one, in a line under its name. */
export function aboutFound(one: Found): string {
  return inLine(
    one.IsHashMatch && t.perfectMatch, (one.Forced || one.IsForced) && t.forced, (one.AiTranslated || one.MachineTranslated) && t.byMachine, one.HearingImpaired && "SDH",
    one.ProviderName && oneLanguage(one.ProviderName), one.DownloadCount ? `${one.DownloadCount} ↓` : ""
  );
}

async function sourceOf(emby: Emby, itemId: string, sourceId: string | undefined): Promise<MediaSource | undefined> {
  const { MediaSources: all } = await emby.item(itemId);
  return all?.find(one => one.Id === sourceId) ?? all?.[0];
}

/** The file with a subtitle that wasn't in `before`, once the server has put it there. */
async function awaitNew(emby: Emby, itemId: string, sourceId: string | undefined, before: Set<string>, language: string, live: () => boolean) {
  for (let look = 0; look < LOOKS && live(); look++) {
    const source = await sourceOf(emby, itemId, sourceId).catch(() => undefined);
    const fresh = subtitleStreams(source?.MediaStreams).filter(one => !before.has(markOf(one)));
    const stream = fresh.find(one => sameLanguage(one.Language, language)) ?? fresh[0];
    if (source && stream) return { source, stream };
    await new Promise(resolve => window.setTimeout(resolve, BETWEEN_MS));
  }
  return null;
}
/** A file added beside the others moves their numbers, so they're told apart by what they are. */
const markOf = (one: Stream) => [one.Index, one.Language, one.Title, one.DisplayTitle, one.Codec].join("/");

/** Asks the viewer which one, and gives back the file with it in, or null when there's none to show. */
export async function searchSubtitles(app: App, itemId: string, sourceId: string | undefined, live: () => boolean = () => true): Promise<{ source: MediaSource; stream: Stream } | null> {
  let language = first();
  for (;;) {
    app.say(t.searchingSubtitles);
    let found: Found[];
    try {
      found = await app.emby.get<Found[]>(`/Items/${itemId}/RemoteSearch/Subtitles/${language}`, { MediaSourceId: sourceId }, SEARCH_MS);
    } catch (error) {
      app.say(error instanceof EmbyError && (error.status === 403 || error.status === 401) ? t.noSubtitleRight : t.searchFailed);
      return null;
    }
    if (!live()) return null;
    const options: Option<string>[] = (found ?? []).filter(one => one.Id).slice(0, 60).map(one => ({ value: one.Id!, label: oneLanguage(one.Name ?? one.Author ?? t.subtitles), note: aboutFound(one), tall: true }));
    const other = { value: "", label: t.otherLanguage, icon: "translate-duotone" as const };
    const id = await choose(options.length ? `${t.findSubtitle} · ${languageName(language) ?? language}` : noneFoundIn(languageName(language) ?? language), [...options, other]);
    if (id == null || !live()) return null;
    if (id === "") {
      const next = await choose(t.subtitleLanguage, OTHERS.filter(one => !sameLanguage(one, language)).map(value => ({ value, label: languageName(value) ?? value })));
      if (!next) return null;
      language = next;
      continue;
    }
    app.say(t.fetchingSubtitle);
    try {
      const before = new Set(subtitleStreams((await sourceOf(app.emby, itemId, sourceId))?.MediaStreams).map(markOf));
      await app.emby.post(`/Items/${itemId}/RemoteSearch/Subtitles/${encodeURIComponent(id)}`, undefined, { MediaSourceId: sourceId }, false, FETCH_MS);
      const got = await awaitNew(app.emby, itemId, sourceId, before, language, live);
      if (live()) app.say(got ? t.subtitleReady : t.subtitleOnItsWay);
      return got;
    } catch (error) {
      if (live()) app.say(error instanceof EmbyError && error.status === 403 ? t.noSubtitleRight : t.fetchFailed);
      return null;
    }
  }
}
