/**
 * Surprise Me: a few questions in large cards, one at a time, and then posters run past and stop on
 * the title to watch.
 */
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useApp, useLoaded, useShown } from "../app";
import { backdrop, logo, poster } from "../emby/api";
import type { Item } from "../emby/types";
import { FEELINGS, genresOf } from "../feelings";
import { inLine, rtl } from "../language";
import type { Picks } from "../library";
import { marksOf } from "../quality";
import { useTitle } from "../tmdb";
import { focused, focusIn, KEY, useKeys } from "../ui/focus";
import { Icon } from "../ui/Icon";
import type { IconName } from "../ui/icons";
import { Ambient, Button, Card, Empty, GoldPrint, Img, Marks, Rating, share, Spinner, Words } from "../ui/parts";
import { sheetOpen } from "../ui/Sheet";
import { genreName, length, t } from "../words";

type Ask = "type" | "time" | "started" | "feeling";
type Answers = Partial<Record<Ask, string>>;
type Answer = { value: string; label: string; note?: string; icon: IconName; face?: Item };

const QUESTION: Record<Ask, string> = { type: t.surpriseWhat, time: t.surpriseTime, started: t.surpriseStarted, feeling: t.surpriseFeel };
/** What's asked depends on what was answered first. */
const asksAfter = (type: string | undefined): Ask[] => ["type", ...(type === "movie" ? ["time" as const] : type === "show" ? ["started" as const] : []), "feeling"];
/** How many cards stand beside each other, for rows that come out even. */
const acrossOf = (count: number) => [1, 2, 3, 5, 6, 9].includes(count) ? 3 : 4;
const WIDE = 1636, TALL = 720, GAP = 28;

/** The answers to a question, each with a title for its picture, and none twice while there are others. */
function answersTo(ask: Ask, faces: Item[], genres: string[]): Answer[] {
  const used = new Set<string>();
  const one = (value: string, label: string, icon: IconName, note?: string, fits: (item: Item) => boolean = () => true): Answer => {
    const face = faces.find(item => !used.has(item.Id) && fits(item));
    if (face) used.add(face.Id);
    return { value, label, icon, note, face };
  };
  const film = (item: Item) => item.Type === "Movie", show = (item: Item) => item.Type === "Series";
  switch (ask) {
    case "type": return [one("movie", t.movie, "film-slate-duotone", undefined, film), one("show", t.series, "television-duotone", undefined, show), one("either", t.either, "shuffle-duotone")];
    case "time": return [
      one("short", t.shortFilm, "lightning-duotone", t.shortNote, film), one("normal", t.normalFilm, "timer-duotone", t.normalNote, film),
      one("long", t.longFilm, "moon-duotone", t.longNote, film), one("any", t.noMatter, "infinity-duotone", t.anyLength, film)
    ];
    case "started": return [
      one("new", t.startNew, "sparkle-duotone", undefined, show), one("started", t.keepWatching, "play-circle-duotone", undefined, show), one("either", t.either, "shuffle-duotone", undefined, show)
    ];
    case "feeling": return [
      ...FEELINGS.flatMap(({ name, label, icon }) => {
        const own = genresOf(name, genres);
        return own.length ? [one(name, label, icon, undefined, item => item.Genres?.some(genre => own.includes(genre)) ?? false)] : [];
      }),
      one("any", t.anyFeeling, "shuffle-duotone")
    ];
  }
}

function Question({ ask, asks, said, answers, before, onTake }: { ask: Ask; asks: Ask[]; said: string; answers: Answer[]; before?: string; onTake: (value: string) => void }) {
  const app = useApp(), across = acrossOf(answers.length), down = Math.ceil(answers.length / across);
  const [art, setArt] = useState<string | null>(null);
  const width = Math.floor(Math.min((WIDE - GAP * (across - 1)) / across, (TALL - GAP * (down - 1)) / down * 16 / 9));
  const first = Math.max(0, answers.findIndex(one => one.value === before));
  return (
    <>
      <Ambient src={art} />
      <div className="view">
        <div className="asking-it">
          <p className="steps">{asks.map((one, at) => <i key={one} className={one === ask ? "now" : at < asks.indexOf(ask) ? "on" : ""} />)}<span>{said || t.surprise}</span></p>
          <h1>{QUESTION[ask]}</h1>
          {Array.from({ length: down }, (_, row) => (
            <div key={row} className={`answers${down === 1 ? " lone" : ""}`} data-row="near">
              {answers.slice(row * across, (row + 1) * across).map((one, at) => (
                <Card key={one.value} className="wide tile" width={width} label={one.label} first={row * across + at === first} onPress={() => onTake(one.value)}
                  onReached={() => one.face && setArt(backdrop(app.emby, one.face, 96))}>
                  <GoldPrint src={one.face ? backdrop(app.emby, one.face, 640) : null} width={500} />
                  <div className="over">
                    <i className="shade brown" />
                    <span className="sort"><Icon name={one.icon} size={44} /></span>
                    <div className="foot"><b dir="auto">{one.label}</b>{one.note && <small>{one.note}</small>}</div>
                  </div>
                </Card>
              ))}
            </div>
          ))}
        </div>
      </div>
    </>
  );
}

const PASSING = 9, STEP = 436, BEFORE_MS = 450, RUN_MS = 2100, AFTER_MS = 480;

/** Posters running past a place in the middle, slower and slower, until the last of them stands there. */
function Reel({ items, onDone }: { items: Item[]; onDone: () => void }) {
  const app = useApp(), strip = useRef<HTMLDivElement>(null), side = rtl ? -1 : 1;
  useEffect(() => {
    const go = window.setTimeout(() => {
      if (!strip.current) return;
      strip.current.style.transition = `transform ${RUN_MS}ms cubic-bezier(.16, .72, .16, 1)`;
      strip.current.style.transform = `translateX(${-side * STEP * (items.length - 1)}px)`;
    }, BEFORE_MS);
    const done = window.setTimeout(onDone, BEFORE_MS + RUN_MS + AFTER_MS);
    return () => { window.clearTimeout(go); window.clearTimeout(done); };
  }, [items, onDone, side]);
  return (
    <div className="reel">
      <div ref={strip} className="strip">{items.map((item, at) => (
        <div key={at} className={at === items.length - 1 ? "last" : ""} style={{ left: side * STEP * at, animationDelay: `${BEFORE_MS + RUN_MS - 250}ms` }}><Img src={poster(app.emby, item, 500)}><b dir="auto">{item.Name}</b></Img></div>
      ))}</div>
      <i />
    </div>
  );
}

function Picked({ item: given, close, onAnother, onAgain }: { item: Item; close: boolean; onAnother?: () => void; onAgain: () => void }) {
  const app = useApp(), item = useTitle(given, true), sign = logo(app.emby, item);
  const [noSign, setNoSign] = useState<string | null>(null);
  const { value: marks } = useLoaded(async () => item.Type === "Movie" ? marksOf((await app.emby.item(item.Id)).MediaSources?.[0]) : [], [item.Id]);
  return (
    <>
      <div className="heroart"><Img src={backdrop(app.emby, item, 1920)} /><i /></div>
      <div className="view">
        <div className="hero picked">
          <p className="why">{close ? t.closest : t.pickedForYou}</p>
          {sign && noSign !== sign ? <img className="sign" src={sign} alt={item.Name} onError={() => setNoSign(sign)} /> : <h1 dir="auto">{item.Name}</h1>}
          <p className="line">
            <Rating value={item.CommunityRating} />
            <span>{inLine(item.ProductionYear, item.Type === "Series" ? t.series : length(item.RunTimeTicks), genreName(item.Genres?.[0]))}</span>
            <Marks marks={marks} />
          </p>
          <Words of={given} className="about long">{item.Overview}</Words>
          <div className="buttons" data-row="">
            <Button main first icon="play-fill" onPress={() => app.play({ item: given })}>{share(item) != null ? t.resume : t.play}</Button>
            <Button icon="info-duotone" onPress={() => app.open({ name: "title", id: given.Id, item: given })}>{t.details}</Button>
            {onAnother && <Button icon="shuffle-duotone" onPress={onAnother}>{t.another}</Button>}
            <Button icon="arrow-counter-clockwise" onPress={onAgain}>{t.startOver}</Button>
          </div>
        </div>
      </div>
    </>
  );
}

export function Surprise() {
  const app = useApp(), { library } = app, shown = useShown(), root = useRef<HTMLDivElement>(null);
  const [answers, setAnswers] = useState<Answers>({}), [ask, setAsk] = useState<Ask | null>("type");
  const [picks, setPicks] = useState<Picks | null>(null), [failed, setFailed] = useState(false);
  const [at, setAt] = useState(0), [turn, setTurn] = useState(0), [running, setRunning] = useState(false);
  /** Bumped with every question and pick, so an old answer can't land. */
  const round = useRef(0);
  const faces = useLoaded(() => library.faces(), [library]);
  const type = answers.type, asks = asksAfter(type);
  const names = useLoaded(async () => type ? { type, genres: await library.genreNames(type).catch(() => []) } : undefined, [library, type]);
  const genres = names.value?.type === type ? names.value?.genres : undefined;
  const ready = ask != null && (faces.value != null || faces.failed) && (ask !== "feeling" || genres != null);
  const choices = useMemo(() => ready ? answersTo(ask, faces.value ?? [], genres ?? []) : [], [ask, faces.value, genres, ready]);

  const choose = useCallback(async (answers: Answers, genres: string[]) => {
    const mine = ++round.current;
    setAsk(null); setPicks(null); setFailed(false); setAt(0); setRunning(false);
    try {
      const own = answers.feeling ? genresOf(answers.feeling, genres) : [];
      const found = await library.picks({ type: answers.type, time: answers.time, started: answers.started, genres: own });
      if (mine !== round.current) return;
      setPicks(found); setTurn(value => value + 1); setRunning(found.items.length > 2);
    } catch (error) {
      console.warn("[BooPlayer]", error);
      if (mine === round.current) setFailed(true);
    }
  }, [library]);
  const goTo = (to: Ask) => { round.current += 1; setAsk(to); setPicks(null); setFailed(false); setRunning(false); };
  const again = () => { setAnswers({}); goTo("type"); };
  const take = (value: string) => {
    const now: Answers = ask === "type" && type !== value ? { type: value } : { ...answers, [ask!]: value };
    setAnswers(now);
    const order = asksAfter(now.type), next = order[order.indexOf(ask!) + 1];
    if (next) goTo(next); else void choose(now, genres ?? []);
  };
  const another = () => {
    if (!picks) return;
    if (at + 1 >= picks.items.length) { void choose(answers, genres ?? []); return; }
    setAt(at + 1); setTurn(turn + 1); setRunning(picks.items.length > 2);
  };
  const land = useCallback(() => setRunning(false), []);

  const item = picks?.items[at];
  const reel = useMemo(() => {
    if (!picks || !item) return [];
    const others = picks.items.filter(one => one !== item);
    return others.length ? [...Array.from({ length: PASSING }, (_, one) => others[(at + one) % others.length]), item] : [item];
  }, [at, item, picks]);
  // The picture behind the title comes in while the posters run.
  useEffect(() => { const src = item && backdrop(app.emby, item, 1920); if (src) new Image().src = src; }, [app.emby, item]);

  // What was pressed is gone with its question: the remote goes to what came after it. Coming back
  // from another page isn't for here, as it goes to where it was then.
  const seen = useRef(shown);
  seen.current = shown;
  useEffect(() => { if (seen.current && !running && !focused()?.closest("[data-rail]")) focusIn(root.current); }, [ask, failed, picks, ready, running, turn]);

  useKeys(key => {
    if (sheetOpen.current) return;
    if (running && key === KEY.ok && !focused()) { land(); return true; }
    // Back goes to the question before, unless the remote is on the menu.
    if (key !== KEY.back || ask === "type" || focused()?.closest("[data-rail]")) return;
    goTo(ask == null ? asks[asks.length - 1] : asks[asks.indexOf(ask) - 1]);
    return true;
  }, shown);

  const said = asks.slice(0, ask ? asks.indexOf(ask) : 0).flatMap(one => answersTo(one, [], []).find(({ value }) => value === answers[one])?.label ?? []).join(" · ");
  return (
    <div ref={root}>
      {ask ? ready ? <Question key={ask} ask={ask} asks={asks} said={said} answers={choices} before={answers[ask]} onTake={take} /> : <Spinner />
        : item && running ? <Reel key={turn} items={reel} onDone={land} />
        : item ? <Picked key={turn} item={item} close={picks!.close} onAnother={picks!.items.length > 1 ? another : undefined} onAgain={again} />
        : failed ? <Empty words={t.loadFailed} onAgain={() => void choose(answers, genres ?? [])} />
        : picks ? <Empty words={t.nothingToPick} onAgain={again} again={t.startOver} /> : <Spinner />}
    </div>
  );
}
