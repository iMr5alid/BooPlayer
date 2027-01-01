/** The pages that are lists: a library, a tile, a person, Explore, Libraries and Search. */
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useApp, useLoaded, useShown, type Route } from "../app";
import { backdrop } from "../emby/api";
import type { Item } from "../emby/types";
import { FIELDS, hasBackdrop, type Tile } from "../library";
import { focusIn, KEY, useKeys } from "../ui/focus";
import { Icon, type IconName } from "../ui/Icon";
import { Button, Empty, EpisodeCard, Img, LeadCard, PersonCard, PosterCard, Row, SmallCard, Spinner, TileCard, WideCard } from "../ui/parts";
import { AWARDS_OF, awardNames, AwardsCard, AwardShapes, awardsTitle } from "../ui/awards";
import { genreName, t } from "../words";
import { Grid } from "./Grid";
import { Page } from "./Page";
import { explore, HOUR } from "./ready";

const SORTS: [string, string, string][] = [
  ["DateCreated,SortName", "Descending", t.sortAdded],
  ["SortName", "Ascending", t.sortName],
  ["PremiereDate,SortName", "Descending", t.sortYear],
  ["CommunityRating,SortName", "Descending", t.sortRating],
  ["Random", "Ascending", t.sortRandom]
];

export function LibraryPage({ view }: { view: Item }) {
  const { library } = useApp();
  const [sort, setSort] = useState(0), [unwatched, setUnwatched] = useState(false);
  const inSet = view.Type === "BoxSet";
  const load = useCallback((start: number) => {
    const [by, order] = SORTS[sort];
    return library.ask({
      ParentId: view.Id, StartIndex: start, Limit: 80, SortBy: inSet ? "PremiereDate,SortName" : by, SortOrder: inSet ? "Ascending" : order, Filters: unwatched ? "IsUnplayed" : undefined,
      IncludeItemTypes: view.CollectionType === "movies" ? "Movie" : view.CollectionType === "tvshows" ? "Series" : view.CollectionType === "boxsets" ? "BoxSet" : "Movie,Series,Video"
    });
  }, [inSet, library, sort, unwatched, view]);
  return <Grid title={view.Name} load={load} head={inSet || view.CollectionType === "boxsets" ? undefined : (
    <div className="buttons choices" data-row="" data-stop="200">
      {SORTS.map(([by, , name], at) => <Button key={by} on={at === sort} onPress={() => setSort(at)}>{name}</Button>)}
      <Button icon="eye-duotone" on={unwatched} onPress={() => setUnwatched(!unwatched)}>{t.onlyUnwatched}</Button>
    </div>
  )} />;
}

export function TilePage({ tile }: { tile: Tile }) {
  const { library } = useApp();
  const load = useMemo(() => library.reader(tile), [library, tile]);
  return <Grid title={tile.genre ? genreName(tile.name)! : tile.name} load={load} />;
}

export function ListPage({ route }: { route: Extract<Route, { name: "list" }> }) {
  return <Grid title={route.title} load={route.load} />;
}

export function PersonPage({ id, title }: { id: string; title: string }) {
  const { library } = useApp();
  const load = useCallback((start: number) => library.ask({ PersonIds: id, SortBy: "PremiereDate,SortName", SortOrder: "Descending", StartIndex: start, Limit: 80 }), [id, library]);
  return <Grid title={title} load={load} />;
}

/** The winners of the big awards: the newest in large pictures, and all of them under those. */
export function AwardsPage({ kind }: { kind: "movies" | "series" }) {
  const { library } = useApp();
  const { value: awarded, failed, again } = useLoaded(() => library.awarded(kind), [kind, library], kind === "movies" ? "wonMovies" : "wonSeries", HOUR);
  const load = useCallback(async (start: number) => start ? [] : awarded?.items ?? [], [awarded]);
  const won = (item: Item) => awarded?.won[item.Id] ?? [];
  if (!awarded) return failed ? <Empty words={t.loadFailed} onAgain={again} /> : <Spinner />;
  const large = awarded.items.filter(hasBackdrop).slice(0, 8);
  return <Grid title={awardsTitle(kind, " ")} load={load} note={item => <AwardShapes awards={won(item)} size={30} />} start="head" head={
    <>
      <AwardShapes awards={AWARDS_OF[kind]} size={56} />
      {large.length > 2 && <Row stop={290}>{large.map((item, at) => <WideCard key={item.Id} big first={at === 0} item={item} width={760} note={awardNames(won(item))} />)}</Row>}
    </>
  } />;
}

const VIEW_ICON: Record<string, IconName> = { movies: "film-slate-duotone", tvshows: "television-duotone", boxsets: "squares-four-duotone" };

export function LibrariesPage() {
  const app = useApp();
  const { value: views, failed, again } = useLoaded(() => app.library.views(), [app.library], "views");
  if (!views) return failed ? <Empty words={t.loadFailed} onAgain={again} /> : <Spinner />;
  const lines = Array.from({ length: Math.ceil(views.length / 4) }, (_, at) => views.slice(at * 4, at * 4 + 4));
  return (
    <Page title={t.libraries}>
      {lines.map((line, at) => (
        <div key={at} className="tiles" data-row="near" data-stop="200">
          {line.map(view => (
            <button key={view.Id} type="button" tabIndex={-1} data-f="" className="card wide library" onClick={() => app.open({ name: "library", view })}>
              <Img className="art" src={view.ImageTags?.Primary ? app.emby.image(view.Id, "Primary", view.ImageTags.Primary, 640) : null}>
                <Icon name={VIEW_ICON[view.CollectionType ?? ""] ?? "list-duotone"} size={90} />
              </Img>
              <b className="name" dir="auto">{view.Name}</b>
            </button>
          ))}
        </div>
      ))}
    </Page>
  );
}

/** A genre of the day over two rows: one title to read about, and four beside it. */
function Spotlight({ tile, items, turned, onReached }: { tile: Tile; items: Item[]; turned?: boolean; onReached: (item: Item) => void }) {
  const [lead, ...rest] = items;
  return (
    <section className="row" data-stop="24">
      <h2><span dir="auto">{genreName(tile.name)}</span></h2>
      <div className={`spot ${turned ? "turned" : "plain"}`} data-row="block">
        <LeadCard item={lead} onReached={onReached} />
        <div className="four">{rest.slice(0, 4).map(item => <SmallCard key={item.Id} item={item} onReached={onReached} />)}</div>
      </div>
    </section>
  );
}

export function ExplorePage() {
  const app = useApp(), { library } = app;
  const [art, setArt] = useState<string | null>(null);
  const onReached = useCallback((item: Item) => setArt(backdrop(app.emby, item, 96)), [app.emby]);
  const spotlight = useLoaded(() => explore.spotlight(app), [library], "spotlight", HOUR);
  const movies = useLoaded(() => library.top("movies"), [library], "home.topMovies", HOUR);
  const series = useLoaded(() => library.top("series"), [library], "home.topSeries", HOUR);
  const bestMovies = useLoaded(() => explore.bestMovies(app), [library], "bestMovies", HOUR);
  const bestSeries = useLoaded(() => explore.bestSeries(app), [library], "bestSeries", HOUR);
  const wonMovies = useLoaded(() => explore.wonMovies(app), [library], "wonMovies", HOUR);
  const wonSeries = useLoaded(() => explore.wonSeries(app), [library], "wonSeries", HOUR);
  const genres = useLoaded(() => library.genres(), [library], "home.genres", HOUR);
  const tiles = genres.value;
  const days = useLoaded(async () => tiles ? library.genresOfTheDay(tiles) : undefined, [library, tiles], tiles && "genresOfTheDay", HOUR), ofTheDay = days.value ?? [];
  // What loads late would push what the remote is on out of sight, so nothing under it comes before it.
  const awards = (["movies", "series"] as const).map(kind => ({ kind, awarded: (kind === "movies" ? wonMovies : wonSeries).value })).filter(one => (one.awarded?.items.length ?? 0) > 2);
  const settled = (days.value != null || days.failed || genres.failed) && [wonMovies, wonSeries].every(one => one.value || one.failed);
  const all = [spotlight, movies, series, bestMovies, bestSeries, genres];
  if (!spotlight.value && !spotlight.failed || !all.some(one => one.value)) return all.some(one => one.failed) ? <Empty words={t.loadFailed} onAgain={() => all.forEach(one => one.again())} /> : <Spinner />;
  const some = (items: Item[] | undefined) => (items?.length ?? 0) > 2 ? items! : [];
  const top = (title: string, items: Item[] | undefined) => some(items).length > 0 && (
    <Row grow="top" title={title}>{items!.slice(0, 10).map((item, at) => <PosterCard key={item.Id} opens item={item} numbered rank={at + 1} width={200} onReached={onReached} />)}</Row>
  );
  const genre = (at: number) => ofTheDay[at] && <Spotlight {...ofTheDay[at]} turned={at % 2 > 0} onReached={onReached} />;
  return (
    <Page title={t.explore} art={art}>
      {some(spotlight.value).length > 0 && <Row title={t.popularNow} note={t.everyDay}>{spotlight.value!.map(item => <WideCard key={item.Id} big opens item={item} width={760} onReached={onReached} />)}</Row>}
      {top(t.topMovies, movies.value)}
      {!!genres.value?.length && <Row grow title={t.genres}>{genres.value.map(tile => <TileCard key={tile.name} tile={tile} onReached={onReached} onPress={() => app.open({ name: "tile", tile })} />)}</Row>}
      {genre(0)}
      {settled && top(t.topSeries, series.value)}
      {settled && awards.length > 0 && <div className="awardcards" data-row="" data-stop="120">{awards.map(one => <AwardsCard key={one.kind} kind={one.kind} awarded={one.awarded!} onPress={() => app.open({ name: "awards", kind: one.kind })} />)}</div>}
      {settled && some(bestMovies.value).length > 0 && <Row grow title={t.bestMovies}>{bestMovies.value!.slice(0, 40).map((item, at) => <PosterCard key={item.Id} opens item={item} rank={at + 1} onReached={onReached} />)}</Row>}
      {genre(1)}
      {settled && some(bestSeries.value).length > 0 && <Row grow title={t.bestSeries}>{bestSeries.value!.slice(0, 40).map((item, at) => <PosterCard key={item.Id} opens item={item} rank={at + 1} onReached={onReached} />)}</Row>}
    </Page>
  );
}

export function SearchPage() {
  const app = useApp(), shown = useShown(), input = useRef<HTMLInputElement>(null);
  const [words, setWords] = useState(""), [found, setFound] = useState<{ for: string; items: Item[] } | null>(null), [failed, setFailed] = useState(false);
  useEffect(() => {
    const wanted = words.trim();
    setFailed(false);
    if (wanted.length < 2) { setFound(null); return; }
    let live = true;
    const timer = window.setTimeout(() => {
      app.library.search(wanted).then(items => { if (live) setFound({ for: wanted, items }); }, () => { if (live) setFailed(true); });
    }, 350);
    return () => { live = false; window.clearTimeout(timer); };
  }, [app.library, words]);
  // Done on the TV's keyboard goes to what was found.
  useKeys(key => {
    if (key === KEY.ok && document.activeElement === input.current && found?.items.length) {
      input.current?.blur();
      const first = input.current?.closest("[data-page]")?.querySelector<HTMLElement>(".row [data-f]");
      if (first) { focusIn(first.closest<HTMLElement>(".row")); return true; }
    }
  }, shown);
  const suggestions = useLoaded(() => app.library.trending("movies"), [app.library]);
  const of = (type: string) => found?.items.filter(item => item.Type === type) ?? [];
  return (
    <Page title={t.search}>
      <div className="searchbox" data-row="" data-stop="200">
        <Icon name="magnifying-glass-duotone" size={40} />
        <input ref={input} tabIndex={-1} data-f="first" type="text" dir="auto" placeholder={t.searchHint} value={words} onChange={event => setWords(event.target.value)} autoComplete="off" spellCheck={false} />
      </div>
      {failed && <p className="hint">{t.loadFailed}</p>}
      {found && !found.items.length && <p className="hint">{t.noResults}</p>}
      {of("Movie").length > 0 && <Row title={t.movies}>{of("Movie").map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
      {of("Series").length > 0 && <Row title={t.seriesMany}>{of("Series").map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
      {of("Person").length > 0 && <Row title={t.people}>{of("Person").map(item => <PersonCard key={item.Id} person={{ Id: item.Id, Name: item.Name, PrimaryImageTag: item.ImageTags?.Primary }} />)}</Row>}
      {of("Episode").length > 0 && <Row title={t.episodes}>{of("Episode").map(item => <EpisodeCard key={item.Id} item={item} />)}</Row>}
      {!found && !!suggestions.value?.length && <Row title={t.topMovies}>{suggestions.value.map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
    </Page>
  );
}

export { FIELDS };
