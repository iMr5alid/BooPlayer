import { useEffect, useMemo, useRef, useState } from "react";
import { useApp, useLoaded, useShown, type App } from "../app";
import { backdrop, logo } from "../emby/api";
import type { Item, MediaSource, Stream } from "../emby/types";
import { marksOf } from "../quality";
import { patched, setSaved, setWatched, usePatched, useRound, useSettings } from "../store";
import { useStart } from "../ui/focus";
import { Button, Empty, EpisodeCard, Img, Marks, PersonCard, PosterCard, Rating, Row, share, Spinner } from "../ui/parts";
import { choose } from "../ui/Sheet";
import { episodeLabel, length, seasonsIn, t } from "../words";
import { preferredAudio, preferredSubtitle, streamName, subtitleStreams } from "../player/tracks";
import { Page } from "./Page";

export const versionName = (source: MediaSource) => {
  const marks = marksOf(source).join(" · ");
  const size = source.Size ? `${(source.Size / 1e9).toFixed(1)} GB` : "";
  return [marks || source.Name || source.Container, size].filter(Boolean).join(" — ");
};

/** The film, or the episode a show goes on with. */
function usePlayable(app: App, item: Item | undefined, round: number) {
  return useLoaded(async () => {
    if (!item) return null;
    if (item.Type !== "Series" && item.Type !== "Season") return item;
    const next = await app.emby.get<{ Items: Item[] }>("/Shows/NextUp", { UserId: app.emby.session.userId, SeriesId: item.SeriesId ?? item.Id, Limit: 1, Fields: "MediaSources,Overview" });
    if (next.Items[0]) return next.Items[0];
    const all = await app.emby.get<{ Items: Item[] }>(`/Shows/${item.SeriesId ?? item.Id}/Episodes`, { UserId: app.emby.session.userId, Limit: 1, Fields: "MediaSources,Overview" });
    return all.Items[0] ?? null;
  }, [item?.Id, round]).value;
}

export function TitlePage({ id, known }: { id: string; known?: Item }) {
  const app = useApp(), shown = useShown(), round = useRound(), settings = useSettings();
  const seen = useRef(round);
  if (shown) seen.current = round;
  const { value: full, failed, again } = useLoaded(() => app.emby.item(id), [id]);
  const given = full ?? known;
  const item = given ? patched(given) : undefined;
  const playable = usePlayable(app, full, seen.current);
  const series = item?.Type === "Series" ? item.Id : undefined;

  const seasons = useLoaded(async () => series ? (await app.emby.get<{ Items: Item[] }>(`/Shows/${series}/Seasons`, { UserId: app.emby.session.userId, Fields: "UserData" })).Items : [], [series]);
  const [season, setSeason] = useState<string | null>(null);
  const openSeason = season ?? playable?.SeasonId ?? seasons.value?.find(one => one.IndexNumber !== 0)?.Id ?? seasons.value?.[0]?.Id;
  const episodes = useLoaded(async () => series && openSeason ? (await app.emby.get<{ Items: Item[] }>(`/Shows/${series}/Episodes`, { UserId: app.emby.session.userId, SeasonId: openSeason, Fields: "Overview,PrimaryImageAspectRatio" })).Items : [], [series, openSeason]);
  const similar = useLoaded(() => full ? app.library.similar(full.Type === "Episode" && full.SeriesId ? full.SeriesId : full.Id) : Promise.resolve([]), [full?.Id]);

  const [sourceId, setSource] = useState<string>(), [audio, setAudio] = useState<number>(), [subtitle, setSubtitle] = useState<number>();
  const sources = playable?.MediaSources ?? [];
  const source = sources.find(one => one.Id === sourceId) ?? sources[0];
  const tracks = source?.MediaStreams;
  const sounds = useMemo(() => tracks?.filter(one => one.Type === "Audio") ?? [], [tracks]);
  const words = useMemo(() => subtitleStreams(tracks), [tracks]);
  const sound = sounds.find(one => one.Index === audio) ?? preferredAudio(sounds, source?.DefaultAudioStreamIndex, settings);
  const word = subtitle === -1 ? undefined : words.find(one => one.Index === subtitle) ?? (subtitle == null ? preferredSubtitle(words, sound, settings) : undefined);

  const [noSign, setNoSign] = useState(false), body = useRef<HTMLDivElement>(null);
  // The page opens on Play, once there is something to play.
  useStart(body, playable != null);

  if (!item) return failed ? <Empty words={t.loadFailed} onAgain={again} /> : <Spinner />;
  const sign = logo(app.emby, item), part = playable ? share(patched(playable)) : null;
  const play = (fromStart = false) => playable && app.play({ item: playable, sourceId: source?.Id, audio: audio != null ? sound?.Index : undefined, subtitle: subtitle, fromStart });
  const pickSeason = (one: Item) => setSeason(one.Id);

  return (
    <Page className="titlepage" behind={<div className="heroart"><Img src={backdrop(app.emby, item, 1920)} /><i /></div>}>
      <div ref={body}>
        <div className="hero on-title" data-stop="0">
          {sign && !noSign ? <img className="sign" src={sign} alt={item.Name} onError={() => setNoSign(true)} /> : <h1 dir="auto">{item.Type === "Episode" ? item.SeriesName : item.Name}</h1>}
          {item.Type === "Episode" && <p className="line strong" dir="auto">{episodeLabel(item)} · {item.Name}</p>}
          <p className="line">
            <Rating value={item.CommunityRating} />
            <span>{[item.ProductionYear, item.OfficialRating, item.Type === "Series" ? seasons.value?.length ? seasonsIn(seasons.value.filter(one => one.IndexNumber !== 0).length || 1) : t.series : length(item.RunTimeTicks), ...(item.Genres ?? []).slice(0, 2)].filter(Boolean).join(" · ")}</span>
            <Marks marks={marksOf(source)} />
          </p>
          <p className="about long" dir="auto">{item.Overview}</p>
          <div className="buttons" data-row="">
            <Button main first icon="play-fill" disabled={!playable} onPress={() => play()}>
              {part != null ? t.resume : t.play}{item.Type === "Series" && playable?.IndexNumber != null ? ` · ${shortEpisode(playable)}` : ""}
            </Button>
            {part != null && <Button icon="arrow-counter-clockwise" label={t.fromStart} onPress={() => play(true)} />}
            <SaveButton item={item} /><WatchedButton item={item} />
          </div>
          {playable && (
            <div className="buttons picks" data-row="">
              {sources.length > 1 && <Button icon="monitor-duotone" onPress={() => void choose(t.version, sources.map(one => ({ value: one.Id, label: versionName(one) })), source?.Id).then(value => { if (value) { setSource(value); setAudio(undefined); setSubtitle(undefined); } })}>{versionName(source!)}</Button>}
              {sounds.length > 0 && <Button icon="speaker-high-duotone" onPress={() => void choose(t.audio, sounds.map(one => ({ value: one.Index, label: streamName(one) })), sound?.Index).then(value => { if (value != null) setAudio(value); })}>{sound ? streamName(sound) : t.audio}</Button>}
              <Button icon="subtitles-duotone" disabled={!words.length} onPress={() => void choose(t.subtitles, [{ value: -1, label: t.off }, ...words.map(one => ({ value: one.Index, label: streamName(one) }))], word?.Index ?? -1).then(value => { if (value != null) setSubtitle(value); })}>{word ? streamName(word) : words.length ? t.off : "بدون ترجمة"}</Button>
            </div>
          )}
          {part != null && playable && <div className="howfar"><i style={{ width: `${part * 100}%` }} /></div>}
        </div>
        {series && !!seasons.value?.length && (
          <section className="row" data-stop="24">
            <div className="buttons choices" data-row="">
              {seasons.value.map(one => <Button key={one.Id} on={one.Id === openSeason} first={one.Id === openSeason} onPress={() => pickSeason(one)}>{one.Name}</Button>)}
            </div>
          </section>
        )}
        {series && !!episodes.value?.length && <Episodes key={openSeason} items={episodes.value} at={playable?.SeasonId === openSeason ? playable?.Id : undefined} />}
        {item.Type === "Episode" && item.SeriesId && <div className="buttons alone" data-row="" data-stop="300"><Button icon="television-duotone" onPress={() => app.open({ name: "title", id: item.SeriesId! })}>{t.openSeries}</Button></div>}
        {!!item.People?.length && <Row title={t.cast}>{item.People.filter(one => one.Type !== "Writer" && one.Type !== "Producer").slice(0, 20).map((one, at) => <PersonCard key={`${one.Id}${at}`} person={one} />)}</Row>}
        {!!similar.value?.length && <Row title={t.similar}>{similar.value.map(one => <PosterCard key={one.Id} item={one} />)}</Row>}
      </div>
    </Page>
  );
}

const shortEpisode = (item: Item) => `م${item.ParentIndexNumber ?? 1} ح${item.IndexNumber}`;

function Episodes({ items, at }: { items: Item[]; at?: string }) {
  const [about, setAbout] = useState<Item | null>(null);
  const reached = useRef((item: Item) => setAbout(item)).current;
  const ref = useRef<HTMLDivElement>(null);
  // The row waits on the episode to go on with.
  useEffect(() => {
    const index = items.findIndex(one => one.Id === at), track = ref.current?.querySelector<HTMLElement>("[data-track]");
    if (index > 0 && track) track.children[index]?.setAttribute("data-f", "first");
  }, [at, items]);
  return (
    <div ref={ref}>
      <Row title={t.episodes}>{items.map(one => <EpisodeCard key={one.Id} item={one} onReached={reached} />)}</Row>
      <p className="about episode" dir="auto">{about?.Overview}</p>
    </div>
  );
}

function SaveButton({ item: given }: { item: Item }) {
  const app = useApp(), item = usePatched(given), on = item.UserData?.IsFavorite ?? false;
  return <Button icon={on ? "bookmark-simple-fill" : "bookmark-simple-duotone"} on={on} label={on ? t.removeFromList : t.addToList}
    onPress={() => void setSaved(app.emby, item, !on).then(() => app.say(on ? "أُزيل من قائمتك" : "أُضيف لقائمتك"), () => app.say(t.loadFailed))} />;
}

function WatchedButton({ item: given }: { item: Item }) {
  const app = useApp(), item = usePatched(given), on = item.UserData?.Played ?? false;
  return <Button icon={on ? "eye-fill" : "eye-duotone"} on={on} label={on ? t.markUnwatched : t.markWatched}
    onPress={() => void setWatched(app.emby, item, !on).then(() => app.say(on ? "غير مُشاهَد" : t.watched), () => app.say(t.loadFailed))} />;
}

export type { Stream };
