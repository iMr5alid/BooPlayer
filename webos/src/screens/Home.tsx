import { useCallback, useEffect, useRef, useState } from "react";
import { useApp, useLoaded, useShown } from "../app";
import { backdrop, logo } from "../emby/api";
import type { Item } from "../emby/types";
import { marksOf } from "../quality";
import { setSaved, useRound } from "../store";
import { useTitle } from "../tmdb";
import { useStart } from "../ui/focus";
import { Button, Empty, Img, Marks, PosterCard, Rating, Row, Spinner, TileCard, WatchingCard, WideCard, Words } from "../ui/parts";
import { inLine } from "../language";
import { becauseOf, genreName, length, t } from "../words";
import { Page } from "./Page";
import { HOUR, homeIsSettled } from "./ready";

const TURN_MS = 9000;
/** As many cards as a row has. */
const ROW = 20;

/** The title that fills the top of Home, and the others that take turns with it. */
function Hero({ items, at, onTurn, still }: { items: Item[]; at: number; onTurn: (to: number) => void; still: boolean }) {
  const app = useApp(), shown = useShown();
  const given = items[at], item = useTitle(given, true);
  const sign = logo(app.emby, item);
  const [noSign, setNoSign] = useState<string | null>(null);
  useEffect(() => {
    if (still || !shown || items.length < 2) return;
    const timer = window.setTimeout(() => onTurn((at + 1) % items.length), TURN_MS);
    return () => window.clearTimeout(timer);
  }, [at, items, onTurn, shown, still]);
  // The marks come with the whole title, which is small enough to read for the one that's up.
  const { value: marks } = useLoaded(async () => ({ id: item.Id, marks: item.Type === "Movie" ? marksOf((await app.emby.item(item.Id)).MediaSources?.[0]) : [] }), [item.Id]);
  return (
    <div className="hero" data-stop="0">
      <img className="brand" src="./boa.png" alt="Boa" />
      {sign && noSign !== sign ? <img className="sign" src={sign} alt={item.Name} onError={() => setNoSign(sign)} /> : <h1 dir="auto">{item.Name}</h1>}
      <p className="line">
        <Rating value={item.CommunityRating} />
        <span>{inLine(item.ProductionYear, item.Type === "Series" ? t.series : length(item.RunTimeTicks), genreName(item.Genres?.[0]))}</span>
        {marks?.id === item.Id && <Marks marks={marks.marks} />}
      </p>
      <Words of={given} className="about">{item.Overview}</Words>
      <div className="buttons" data-row="">
        <Button main first icon="play-fill" onPress={() => app.play({ item: given })}>{t.play}</Button>
        <Button icon="info-duotone" onPress={() => app.open({ name: "title", id: given.Id, item: given })}>{t.details}</Button>
        <Button icon={item.UserData?.IsFavorite ? "bookmark-simple-fill" : "bookmark-simple-duotone"} on={item.UserData?.IsFavorite} label={t.addToList}
          onPress={() => void setSaved(app.emby, item, !item.UserData?.IsFavorite).then(() => app.say(item.UserData?.IsFavorite ? t.goneFromList : t.addedToList), () => app.say(t.loadFailed))} />
      </div>
      {items.length > 1 && <div className="dots">{items.map((one, index) => <i key={one.Id} className={index === at ? "on" : ""} />)}</div>}
    </div>
  );
}

export function Home() {
  const app = useApp(), { library } = app, shown = useShown(), round = useRound();
  const [at, setAt] = useState(0), [art, setArt] = useState<string | null>(null), [down, setDown] = useState(false);
  const freshRound = useRef(round);
  // What's being watched is read again after something was played, and only once Home is back.
  if (shown) freshRound.current = round;
  const watching = useLoaded(() => library.watching(), [library, freshRound.current], "home.watching");
  const hero = useLoaded(() => library.hero(), [library], "home.hero", HOUR);
  // What fills the page goes out before the questions, which would hold it up on a slow server.
  useState(() => { const first = hero.value?.find(item => item.BackdropImageTags?.length), src = first && backdrop(app.emby, first, 1920); if (src) new Image().src = src; });
  const added = useLoaded(() => library.added(), [library], "home.added");
  // Read again with what's being watched: something new may have come in since.
  const newMovies = useLoaded(async () => (await library.newest("movies")(0)).slice(0, ROW), [library, freshRound.current], "home.newMovies");
  const newSeries = useLoaded(async () => (await library.newest("series")(0)).slice(0, ROW), [library, freshRound.current], "home.newSeries");
  const forYou = useLoaded(() => library.forYou(), [library], "home.forYou", HOUR);
  const movies = useLoaded(() => library.top("movies"), [library], "home.topMovies", HOUR);
  const series = useLoaded(() => library.top("series"), [library], "home.topSeries", HOUR);
  const platforms = useLoaded(() => library.platforms(), [library], "home.platforms", HOUR);
  const genres = useLoaded(() => library.genres(), [library], "home.genres", HOUR);
  const list = useLoaded(() => library.ask({ Filters: "IsFavorite", SortBy: "DateCreated,SortName", SortOrder: "Descending", Limit: ROW }), [library, freshRound.current], "home.myList");
  // The opening waits for all of it, and Explore is got ready once it's over.
  const settled = [watching, hero, added, newMovies, newSeries, forYou, movies, series, platforms, genres, list].every(one => one.settled);
  useEffect(() => { if (settled) return homeIsSettled(app); }, [app, settled]);


  // Something has to fill the top: what's new, where nothing that's trending is here.
  const top = hero.value?.length ? hero.value : hero.value || hero.failed ? (added.value ?? []).filter(item => item.BackdropImageTags?.length).slice(0, 6) : [];
  const onReached = useCallback((item: Item) => setArt(backdrop(app.emby, item, 96)), [app.emby]);
  const start = useRef<HTMLDivElement>(null);
  useStart(start, top.length > 0);
  const index = Math.min(at, Math.max(0, top.length - 1));

  if (!top.length && !added.value && !watching.value) {
    return added.failed
      ? <Empty words={t.loadFailed} onAgain={() => { added.again(); watching.again(); hero.again(); forYou.again(); movies.again(); series.again(); newMovies.again(); newSeries.again(); platforms.again(); genres.again(); }} />
      : <Spinner />;
  }
  const newest = (kind: "movies" | "series", title: string, items: Item[] | undefined) => !!items?.length && (
    <Row grow title={title} onAll={() => app.open({ name: "list", title, load: library.newest(kind) })}>
      {items.map(item => <PosterCard key={item.Id} item={item} onReached={onReached} />)}</Row>
  );
  return (
    <Page art={down ? art : null} onMoved={place => setDown(place > 10)} behind={
      <div className={`heroart${down ? " away" : ""}`}>
        {top.map((item, one) => one === index && <Img key={item.Id} src={backdrop(app.emby, item, 1920)} />)}
        <i />
      </div>
    }>
      <div ref={start}>{top.length > 0 && <Hero items={top} at={index} onTurn={setAt} still={down} />}</div>
      {!!watching.value?.length && <Row grow title={t.watching}>{watching.value.map(item => <WatchingCard key={item.Id} item={item} onReached={onReached} />)}</Row>}
      {!!forYou.value?.items.length && <Row grow title={t.forYou} note={t.everyDay}>
        {forYou.value.items.map(item => <WideCard key={item.Id} item={item} onReached={onReached} note={forYou.value!.because[item.Id] && becauseOf(forYou.value!.because[item.Id])} />)}</Row>}
      {newest("movies", t.newMovies, newMovies.value)}
      {!!movies.value?.length && <Row grow="top" title={t.topMovies}>{movies.value.slice(0, 10).map((item, place) => <PosterCard key={item.Id} item={item} numbered rank={place + 1} width={200} onReached={onReached} />)}</Row>}
      {!!series.value?.length && <Row grow="top" title={t.topSeries}>{series.value.slice(0, 10).map((item, place) => <PosterCard key={item.Id} item={item} numbered rank={place + 1} width={200} onReached={onReached} />)}</Row>}
      {newest("series", t.newSeries, newSeries.value)}
      {!!platforms.value?.length && <Row grow title={t.platforms}>{platforms.value.map(tile => <TileCard key={tile.name} tile={tile} onReached={onReached} onPress={() => app.open({ name: "tile", tile })} />)}</Row>}
      {!!list.value?.length && <Row grow title={t.myList}>{list.value.map(item => <PosterCard key={item.Id} item={item} onReached={onReached} />)}</Row>}
      {!!genres.value?.length && <Row grow title={t.genres}>{genres.value.map(tile => <TileCard key={tile.name} tile={tile} onReached={onReached} onPress={() => app.open({ name: "tile", tile })} />)}</Row>}
    </Page>
  );
}
