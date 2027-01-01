/** The pages that are lists: a library, a tile, a person, Explore, Libraries and Search. */
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useApp, useLoaded, useShown, type Route } from "../app";
import { backdrop } from "../emby/api";
import type { Item } from "../emby/types";
import { FIELDS, type Tile } from "../library";
import { focusIn, KEY, useKeys } from "../ui/focus";
import { Icon, type IconName } from "../ui/Icon";
import { Button, Empty, Img, PersonCard, PosterCard, Row, Spinner, TileCard, WideCard, EpisodeCard } from "../ui/parts";
import { t } from "../words";
import { Grid } from "./Grid";
import { Page } from "./Page";

const SORTS: [string, string, string][] = [
  ["DateCreated,SortName", "Descending", "الأحدث إضافة"],
  ["SortName", "Ascending", "الاسم"],
  ["PremiereDate,SortName", "Descending", "سنة الإصدار"],
  ["CommunityRating,SortName", "Descending", "التقييم"],
  ["Random", "Ascending", "عشوائي"]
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
      <Button icon="eye-duotone" on={unwatched} onPress={() => setUnwatched(!unwatched)}>غير المُشاهَد</Button>
    </div>
  )} />;
}

export function TilePage({ tile }: { tile: Tile }) {
  const { library } = useApp();
  const load = useMemo(() => library.reader(tile), [library, tile]);
  return <Grid title={tile.name} load={load} />;
}

export function ListPage({ route }: { route: Extract<Route, { name: "list" }> }) {
  return <Grid title={route.title} load={route.load} />;
}

export function PersonPage({ id, title }: { id: string; title: string }) {
  const { library } = useApp();
  const load = useCallback((start: number) => library.ask({ PersonIds: id, SortBy: "PremiereDate,SortName", SortOrder: "Descending", StartIndex: start, Limit: 80 }), [id, library]);
  return <Grid title={title} load={load} />;
}

const VIEW_ICON: Record<string, IconName> = { movies: "film-slate-duotone", tvshows: "television-duotone", boxsets: "squares-four-duotone" };

export function LibrariesPage() {
  const app = useApp();
  const { value: views, failed, again } = useLoaded(() => app.library.views(), [app.library]);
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

export function ExplorePage() {
  const app = useApp(), { library } = app;
  const [art, setArt] = useState<string | null>(null);
  const onReached = useCallback((item: Item) => setArt(backdrop(app.emby, item, 96)), [app.emby]);
  const movies = useLoaded(() => library.trending("movies", undefined, 30), [library]);
  const series = useLoaded(() => library.trending("series", undefined, 30), [library]);
  const bestMovies = useLoaded(() => library.best("bestMovies"), [library]);
  const bestSeries = useLoaded(() => library.best("bestSeries"), [library]);
  const genres = useLoaded(() => library.genres(), [library]);
  const all = [movies, series, bestMovies, bestSeries, genres];
  if (!all.some(one => one.value)) return all.some(one => one.failed) ? <Empty words={t.loadFailed} onAgain={() => all.forEach(one => one.again())} /> : <Spinner />;
  const some = (items: Item[] | undefined) => (items?.length ?? 0) > 2 ? items! : [];
  return (
    <Page title={t.explore} art={art}>
      {some(movies.value).length > 0 && <Row title={t.topMovies}>{movies.value!.map(item => <WideCard key={item.Id} item={item} onReached={onReached} />)}</Row>}
      {!!genres.value?.length && <Row title={t.genres}>{genres.value.map(tile => <TileCard key={tile.name} tile={tile} width={300} onReached={onReached} onPress={() => app.open({ name: "tile", tile })} />)}</Row>}
      {some(series.value).length > 0 && <Row title={t.topSeries}>{series.value!.map(item => <WideCard key={item.Id} item={item} onReached={onReached} />)}</Row>}
      {some(bestMovies.value).length > 0 && <Row title={t.bestMovies}>{bestMovies.value!.slice(0, 40).map((item, at) => <PosterCard key={item.Id} item={item} rank={at + 1} onReached={onReached} />)}</Row>}
      {some(bestSeries.value).length > 0 && <Row title={t.bestSeries}>{bestSeries.value!.slice(0, 40).map((item, at) => <PosterCard key={item.Id} item={item} rank={at + 1} onReached={onReached} />)}</Row>}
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
      {of("Movie").length > 0 && <Row title="أفلام">{of("Movie").map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
      {of("Series").length > 0 && <Row title="مسلسلات">{of("Series").map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
      {of("Person").length > 0 && <Row title="أشخاص">{of("Person").map(item => <PersonCard key={item.Id} person={{ Id: item.Id, Name: item.Name, PrimaryImageTag: item.ImageTags?.Primary }} />)}</Row>}
      {of("Episode").length > 0 && <Row title={t.episodes}>{of("Episode").map(item => <EpisodeCard key={item.Id} item={item} />)}</Row>}
      {!found && !!suggestions.value?.length && <Row title={t.topMovies}>{suggestions.value.map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
    </Page>
  );
}

export { FIELDS };
