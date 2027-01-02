import { useEffect, useMemo, useRef, useState } from "react";
import { useApp, useLoaded, useShown, type App } from "../app";
import { backdrop, logo } from "../emby/api";
import type { Item, MediaSource, Stream } from "../emby/types";
import type { Version } from "../library";
import { marksOf } from "../quality";
import { patched, setSaved, setWatched, useRound, useSettings } from "../store";
import { episodesOf, peopleOf, useTitle } from "../tmdb";
import { useStart } from "../ui/focus";
import { Button, Empty, EpisodeCard, Img, Marks, PersonCard, PosterCard, Rating, Row, share, Spinner, Words } from "../ui/parts";
import { choose } from "../ui/Sheet";
import { inLine } from "../language";
import { episodeLabel, genreName, length, seasonName, seasonsIn, shortEpisode, t } from "../words";
import { FIND, searchSubtitles } from "../player/search";
import { preferredAudio, preferredSubtitle, streamName, subtitleStreams } from "../player/tracks";
import { Page } from "./Page";
import { HOUR } from "./ready";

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
    if (next.Items[0]) return (await app.library.withShows(next.Items))[0];
    const all = await app.emby.get<{ Items: Item[] }>(`/Shows/${item.SeriesId ?? item.Id}/Episodes`, { UserId: app.emby.session.userId, Limit: 1, Fields: "MediaSources,Overview" });
    return (await app.library.withShows(all.Items))[0] ?? null;
  }, [item?.Id, round], item && `playable.${item.Id}.${round}`).value;
}

export function TitlePage({ id, known }: { id: string; known?: Item }) {
  const app = useApp(), shown = useShown(), round = useRound(), settings = useSettings();
  const seen = useRef(round);
  if (shown) seen.current = round;
  const { value: full, failed, again } = useLoaded(async () => (await app.library.withShows([await app.emby.item(id)]))[0], [id], `title.${id}`);
  const item = useTitle(full ?? known, true);
  const playable = usePlayable(app, full, seen.current);
  const series = item?.Type === "Series" ? item.Id : undefined;

  const seasons = useLoaded(async () => series ? (await app.emby.get<{ Items: Item[] }>(`/Shows/${series}/Seasons`, { UserId: app.emby.session.userId, Fields: "UserData" })).Items : [], [series], series && `seasons.${series}`);
  const [season, setSeason] = useState<string | null>(null);
  const openSeason = season ?? playable?.SeasonId ?? seasons.value?.find(one => one.IndexNumber !== 0)?.Id ?? seasons.value?.[0]?.Id;
  const episodes = useLoaded(async () => series && openSeason ? (await app.emby.get<{ Items: Item[] }>(`/Shows/${series}/Episodes`, { UserId: app.emby.session.userId, SeasonId: openSeason, Fields: "Overview,PrimaryImageAspectRatio" })).Items : [], [series, openSeason], series && openSeason && `episodes.${openSeason}`);
  // What each episode is about and who's in it, as TMDB tells it in the viewer's language.
  const number = item?.Type === "Episode" ? item.ParentIndexNumber : episodes.value?.[0]?.ParentIndexNumber, told = full?.show ?? (series ? full : undefined);
  const parts = useLoaded(async () => told && number != null ? { number, of: await episodesOf(told, number) } : null, [told?.Id, number, settings.arabicTitles], told && number != null ? `parts.${told.Id}.${number}.${settings.arabicTitles}` : undefined, HOUR).value;
  const people = useLoaded(async () => full ? peopleOf(full.show ?? full) : null, [full?.Id, settings.arabicTitles], full && `people.${full.Id}.${settings.arabicTitles}`, HOUR).value;
  const partOf = (one: Item) => parts?.number === one.ParentIndexNumber && one.IndexNumber != null ? parts?.of.get(one.IndexNumber) : undefined;
  const list = useMemo(() => (episodes.value ?? []).map(one => { const part = partOf(one); return { ...one, show: told, Name: part?.name || one.Name, Overview: part?.about || one.Overview }; }), [episodes.value, parts, told]); // eslint-disable-line react-hooks/exhaustive-deps
  const similar = useLoaded(() => full ? app.library.similar(full.Type === "Episode" && full.SeriesId ? full.SeriesId : full.Id) : Promise.resolve([]), [full?.Id], full && `similar.${full.Id}`, HOUR);

  const [sourceId, setSource] = useState<string>(), [audio, setAudio] = useState<number>(), [subtitle, setSubtitle] = useState<number>();
  // A file the server just got a subtitle for is the newer one.
  const [fresh, setFresh] = useState<MediaSource | null>(null);
  const sources = (playable?.MediaSources ?? []).map(one => one.Id === fresh?.Id ? fresh : one);
  const source = sources.find(one => one.Id === sourceId) ?? sources[0];
  const tracks = source?.MediaStreams;
  const sounds = useMemo(() => tracks?.filter(one => one.Type === "Audio") ?? [], [tracks]);
  const words = useMemo(() => subtitleStreams(tracks), [tracks]);
  const sound = sounds.find(one => one.Index === audio) ?? preferredAudio(sounds, source?.DefaultAudioStreamIndex, settings);
  // The other qualities it's there in, in this library or another one.
  const versions = useLoaded(async () => full ? { id: full.Id, all: await app.library.versions(full, full.MediaSources?.[0]?.Id) } : null, [full?.Id], full && `versions.${full.Id}`, HOUR).value;
  const qualities = versions?.id === id && versions.all.length > 1 ? versions.all : [];
  // One that's as good as another was left out, and is known by what it's in.
  const openOne = qualities.find(one => one.item.Id === id && (one.sourceId == null || one.sourceId === source?.Id)) ?? qualities.find(one => one.name === marksOf(source)[0]);
  const goTo = (one: Version) => {
    if (one.item.Id !== id) return app.open({ name: "title", id: one.item.Id, item: one.item }, true);
    setSource(one.sourceId); setAudio(undefined); setSubtitle(undefined);
  };
  const word = subtitle === -1 ? undefined : words.find(one => one.Index === subtitle) ?? (subtitle == null ? preferredSubtitle(words, sound, settings) : undefined);

  const playing = useRef<string | undefined>(undefined);
  playing.current = playable?.Id;
  useEffect(() => () => { playing.current = undefined; }, []);
  const [noSign, setNoSign] = useState(false), body = useRef<HTMLDivElement>(null);
  // The page opens on Play, once there is something to play.
  useStart(body, playable != null);

  if (!item) return failed ? <Empty words={t.loadFailed} onAgain={again} /> : <Spinner />;
  const sign = logo(app.emby, item), part = playable ? share(patched(playable)) : null;
  const play = (fromStart = false) => playable && app.play({ item: { ...playable, MediaSources: sources }, sourceId: source?.Id, audio: audio != null ? sound?.Index : undefined, subtitle: subtitle, fromStart });
  const pickSeason = (one: Item) => setSeason(one.Id);
  const own = item.Type === "Episode" ? partOf(item) : undefined;
  const pickSubtitle = async () => {
    const value = await choose(t.subtitles, [
      ...(words.length ? [{ value: -1, label: t.off }] : []), ...words.map(one => ({ value: one.Index, label: streamName(one) })),
      { value: FIND, label: t.findSubtitle, icon: "magnifying-glass-duotone" as const }
    ], word?.Index ?? -1);
    if (value === FIND && playable) {
      const got = await searchSubtitles(app, playable.Id, source?.Id, () => playing.current === playable.Id);
      if (got) { setFresh(got.source); setSubtitle(got.stream.Index); }
    } else if (value != null) setSubtitle(value);
  };

  return (
    <Page className="titlepage" behind={<div className="heroart"><Img src={backdrop(app.emby, item, 1920)} /><i /></div>}>
      <div ref={body}>
        <div className="hero on-title" data-stop="0">
          {sign && !noSign ? <img className="sign" src={sign} alt={item.Name} onError={() => setNoSign(true)} /> : <h1 dir="auto">{item.Type === "Episode" ? item.SeriesName : item.Name}</h1>}
          {item.Type === "Episode" && <p className="line strong" dir="auto">{inLine(episodeLabel(item), own?.name || item.Name)}</p>}
          <p className="line">
            <Rating value={item.CommunityRating} />
            <span>{inLine(item.ProductionYear, item.OfficialRating, item.Type === "Series" ? seasons.value?.length ? seasonsIn(seasons.value.filter(one => one.IndexNumber !== 0).length || 1) : t.series : length(item.RunTimeTicks), ...(item.Genres ?? []).slice(0, 2).map(genreName))}</span>
            <Marks marks={marksOf(source)} />
          </p>
          <Words of={full ?? known} className="about long">{own?.about || item.Overview}</Words>
          <div className="buttons" data-row="">
            <Button main first icon="play-fill" disabled={!playable} onPress={() => play()}>
              {part != null ? t.resume : t.play}{item.Type === "Series" && playable?.IndexNumber != null ? ` · ${shortEpisode(playable)}` : ""}
            </Button>
            {part != null && <Button icon="arrow-counter-clockwise" label={t.fromStart} onPress={() => play(true)} />}
            <SaveButton item={item} /><WatchedButton item={item} />
          </div>
          {qualities.length > 0 && (
            <div className="buttons versions" data-row="">
              <span>{t.versionsHere}</span>
              {qualities.map(one => <Button key={one.name} on={one === openOne} icon={one === openOne ? "check" : undefined} onPress={() => { if (one !== openOne) goTo(one); }}><bdi dir="ltr">{one.name}</bdi></Button>)}
            </div>
          )}
          {playable && (
            <div className="buttons picks" data-row="">
              {sources.length > Math.max(1, qualities.filter(one => one.item.Id === id).length) && <Button icon="monitor-duotone" onPress={() => void choose(t.version, sources.map(one => ({ value: one.Id, label: versionName(one) })), source?.Id).then(value => { if (value) { setSource(value); setAudio(undefined); setSubtitle(undefined); } })}>{versionName(source!)}</Button>}
              {sounds.length > 0 && <Button icon="speaker-high-duotone" onPress={() => void choose(t.audio, sounds.map(one => ({ value: one.Index, label: streamName(one) })), sound?.Index).then(value => { if (value != null) setAudio(value); })}>{sound ? streamName(sound) : t.audio}</Button>}
              <Button icon="subtitles-duotone" onPress={() => void pickSubtitle()}>{word ? streamName(word) : words.length ? t.off : t.noSubtitles}</Button>
            </div>
          )}
          {part != null && playable && <div className="howfar"><i style={{ width: `${part * 100}%` }} /></div>}
        </div>
        {series && !!seasons.value?.length && (
          <section className="row" data-stop="24">
            <div className="buttons choices" data-row="">
              {seasons.value.map(one => <Button key={one.Id} on={one.Id === openSeason} first={one.Id === openSeason} onPress={() => pickSeason(one)}>{seasonName(one)}</Button>)}
            </div>
          </section>
        )}
        {series && list.length > 0 && <Episodes key={openSeason} items={list} at={playable?.SeasonId === openSeason ? playable?.Id : undefined} />}
        {item.Type === "Episode" && item.SeriesId && <div className="buttons alone" data-row="" data-stop="300"><Button icon="television-duotone" onPress={() => app.open({ name: "title", id: item.SeriesId! })}>{t.openSeries}</Button></div>}
        {!!item.People?.length && <Row title={t.cast}>{item.People.filter(one => one.Type !== "Writer" && one.Type !== "Producer").slice(0, 20).map((one, at) => <PersonCard key={`${one.Id}${at}`} person={{ ...one, Name: people?.get(one.Name.toLowerCase()) ?? one.Name }} />)}</Row>}
        {!!similar.value?.length && <Row title={t.similar}>{similar.value.map(one => <PosterCard key={one.Id} item={one} />)}</Row>}
      </div>
    </Page>
  );
}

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
  const app = useApp(), item = useTitle(given), on = item.UserData?.IsFavorite ?? false;
  return <Button icon={on ? "bookmark-simple-fill" : "bookmark-simple-duotone"} on={on} label={on ? t.removeFromList : t.addToList}
    onPress={() => void setSaved(app.emby, item, !on).then(() => app.say(on ? t.goneFromList : t.addedToList), () => app.say(t.loadFailed))} />;
}

function WatchedButton({ item: given }: { item: Item }) {
  const app = useApp(), item = useTitle(given), on = item.UserData?.Played ?? false;
  return <Button icon={on ? "eye-fill" : "eye-duotone"} on={on} label={on ? t.markUnwatched : t.markWatched}
    onPress={() => void setWatched(app.emby, item, !on).then(() => app.say(on ? t.notWatched : t.watched), () => app.say(t.loadFailed))} />;
}

export type { Stream };
