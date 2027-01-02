import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { useApp, type PlayRequest } from "../app";
import { backdrop, wide } from "../emby/api";
import { TICKS, type Chapter, type Item } from "../emby/types";
import { marksOf, videoOf } from "../quality";
import { inLine, locale, rtl } from "../language";
import { getSettings, patched, patchUserData, setSettings, useSettings } from "../store";
import { titled } from "../tmdb";
import { focusIn, focusOn, focused, KEY, move, useKeys, useScope } from "../ui/focus";
import { Icon, type IconName } from "../ui/Icon";
import { Button, Marks, Spinner } from "../ui/parts";
import { choose, chooseQuality, sheetOpen } from "../ui/Sheet";
import { clock, endsAt, episodeLabel, sceneName, shifted, t } from "../words";
import { Engine } from "./engine";
import { OtherCopy } from "./OtherCopy";
import { review, type Review } from "./otherCopy";
import { loadPreviews, type Previews } from "./previews";
import { thisTv } from "./profile";
import { FIND, searchSubtitles } from "./search";
import { linesAt, loadSubtitles, type Cue } from "./subtitles";
import { streamName } from "./tracks";

const HIDE_MS = 5000, SEEK_WAIT_MS = 550, NEXT_SECONDS = 15;
type Stretch = { kind: "intro" | "recap" | "credits"; start: number; end: number };

/** What the server marked in an episode: where its intro begins and ends, and where the credits start. */
export function stretches(chapters: Chapter[] | undefined, length: number): Stretch[] {
  const at = (type: string) => { const one = chapters?.find(chapter => chapter.MarkerType === type); return one && one.StartPositionTicks / TICKS; };
  const from = at("IntroStart"), to = at("IntroEnd"), credits = at("CreditsStart");
  return [
    ...(from != null && to != null && to - from > 3 ? [{ kind: "intro" as const, start: from, end: to }] : []),
    ...(credits != null && credits > length / 2 ? [{ kind: "credits" as const, start: credits, end: length }] : [])
  ];
}

export function Player({ request, onClose }: { request: PlayRequest; onClose: () => void }) {
  const app = useApp();
  const [current, setCurrent] = useState(request);
  // What plays, once there's nothing in it the TV lacks or the viewer has settled that.
  const [ready, setReady] = useState<PlayRequest | null>(null), [asking, setAsking] = useState<Review | null>(null);
  const settle = useCallback((settled: PlayRequest) => { setAsking(null); setReady(settled); }, []);
  useEffect(() => {
    let live = true;
    void thisTv().then(tv => review(current, { emby: app.emby, library: app.library, tv, settings: getSettings() })).then(
      found => { if (live) { if (found.missing.length) { setReady(null); setAsking(found); } else settle(found.request); } },
      // The player says what went wrong, and offers to try again.
      error => { console.warn("[BooPlayer]", error); if (live) settle(current); });
    return () => { live = false; };
  }, [app, current, settle]);
  const done = useCallback((left: ReturnType<Engine["close"]>) => {
    if (left) patchUserData(left.item.Id, left.finished ? { Played: true, PlaybackPositionTicks: 0 } : { PlaybackPositionTicks: Math.round(left.at * TICKS) });
  }, []);
  if (asking) return <OtherCopy emby={app.emby} review={asking} onPlay={settle} onClose={onClose} />;
  if (!ready) return <Opening onClose={onClose} />;
  return <Screen key={`${ready.item.Id}:${ready.sourceId ?? ""}`} app={app} request={ready} onDone={done} onClose={onClose}
    onNext={item => setCurrent({ item, fromStart: true })} />;
}

/** The moment before it's known how a file plays. */
function Opening({ onClose }: { onClose: () => void }) {
  useKeys(key => { if (key === KEY.back) onClose(); return true; });
  return <div className="player bare"><Spinner /></div>;
}

function Screen({ app, request, onDone, onClose, onNext }: {
  app: ReturnType<typeof useApp>; request: PlayRequest; onDone: (left: ReturnType<Engine["close"]>) => void; onClose: () => void; onNext: (item: Item) => void;
}) {
  const { emby } = app, settings = useSettings();
  const root = useRef<HTMLDivElement>(null), video = useRef<HTMLVideoElement>(null), engine = useRef<Engine | null>(null);
  const [, setTick] = useState(0);
  const [shown, setShown] = useState(true), [more, setMore] = useState(false), [timing, setTiming] = useState(false);
  const [aim, setAim] = useState<number | null>(null), [nextUp, setNextUp] = useState<Item | null>(null), [nextGone, setNextGone] = useState(false);
  const [cues, setCues] = useState<Cue[]>([]), [offset, setOffset] = useState(0), [previews, setPreviews] = useState<Previews | null>(null);
  const [skipped, setSkipped] = useState<string[]>([]), [chapters, setChapters] = useState<Chapter[]>([]);
  useScope(root);

  useEffect(() => {
    const item = patched(request.item);
    const one = new Engine(emby, video.current!, {
      item, sourceId: request.sourceId, audio: request.audio, subtitle: request.subtitle, tried: [], failed: [], maxBitrate: getSettings().maxBitrate,
      at: request.fromStart ? 0 : (item.UserData?.PlaybackPositionTicks ?? 0) / TICKS
    }, () => setTick(value => value + 1));
    engine.current = one;
    const leaving = () => onDone(one.close());
    const turned = () => { if (document.hidden) one.pause(); else one.cameBack(); };
    window.addEventListener("pagehide", leaving);
    document.addEventListener("visibilitychange", turned);
    return () => { window.removeEventListener("pagehide", leaving); document.removeEventListener("visibilitychange", turned); leaving(); };
  }, [emby, onDone, request]);

  const now = engine.current, plan = now?.plan ?? null, state = now?.state ?? "loading", length = now?.duration ?? 0, at = now?.position ?? 0;
  const item = plan?.item ?? request.item, episode = item.Type === "Episode", show = request.item.show, called = titled({ ...item, show });

  // --- What goes with the title ---
  useEffect(() => {
    if (!plan) return;
    setChapters(plan.item.Chapters ?? []);
    if (plan.item.Chapters == null) void emby.item(plan.item.Id).then(full => setChapters(full.Chapters ?? []), () => undefined);
  }, [emby, plan?.item.Id]); // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (!episode || !item.SeriesId) return;
    let live = true;
    void emby.get<{ Items: Item[] }>(`/Shows/${item.SeriesId}/Episodes`, { UserId: emby.session.userId, AdjacentTo: item.Id, Fields: "Overview,MediaSources" }).then(({ Items }) => {
      const place = Items.findIndex(one => one.Id === item.Id);
      if (live) setNextUp(Items[place + 1] ?? null);
    }, () => undefined);
    return () => { live = false; };
  }, [emby, episode, item.Id, item.SeriesId]);
  const subtitle = plan?.subtitle;
  useEffect(() => {
    setCues([]);
    if (!plan || !subtitle) return;
    let live = true;
    loadSubtitles(emby, plan.item.Id, plan.source.Id, subtitle).then(found => { if (live) setCues(found); }, error => { console.warn("[BooPlayer]", error); if (live) app.say(t.subtitleFailed); });
    return () => { live = false; };
  }, [emby, plan?.item.Id, plan?.source.Id, subtitle?.Index]); // eslint-disable-line react-hooks/exhaustive-deps
  const lowered = plan?.lowered;
  useEffect(() => { if (lowered) app.say(t.lowered); }, [lowered]); // eslint-disable-line react-hooks/exhaustive-deps
  const slow = (now?.stalls.length ?? 0) >= 3;
  useEffect(() => { if (slow) app.say(t.slow); }, [slow]); // eslint-disable-line react-hooks/exhaustive-deps

  // --- The controls come and go ---
  const hide = useRef(0);
  const stay = state !== "playing" || aim != null || timing, staying = useRef(stay);
  staying.current = stay;
  const wake = useCallback(() => {
    window.clearTimeout(hide.current);
    setShown(true);
    hide.current = window.setTimeout(() => { if (!sheetOpen.current && !staying.current) { setShown(false); setMore(false); } }, HIDE_MS);
  }, []);
  useEffect(() => { if (stay) { window.clearTimeout(hide.current); setShown(true); } else wake(); }, [stay, wake]);
  useEffect(() => () => window.clearTimeout(hide.current), []);

  // --- Going along the timeline ---
  const aimed = useRef<{ to: number; steps: number; timer: number } | null>(null);
  const go = useCallback((way: number) => {
    const one = engine.current;
    if (!one || !one.duration) return;
    const before = aimed.current, steps = (before?.steps ?? 0) + 1;
    window.clearTimeout(before?.timer);
    // Held down, it goes faster.
    const size = steps > 30 ? 120 : steps > 14 ? 60 : steps > 6 ? 30 : 10;
    const to = Math.max(0, Math.min(one.duration - 2, (before?.to ?? one.position) + way * size));
    aimed.current = { to, steps, timer: window.setTimeout(() => { aimed.current = null; setAim(null); engine.current?.seek(to); }, SEEK_WAIT_MS) };
    setAim(to);
  }, []);
  const loadedPreviews = useRef(false);
  useEffect(() => {
    if (aim == null || !plan || loadedPreviews.current) return;
    loadedPreviews.current = true;
    void loadPreviews(emby, plan.item.Id, plan.source.Id).then(setPreviews);
  }, [aim, emby, plan]);
  useEffect(() => () => previews?.close(), [previews]);

  // --- What can be skipped, and what's next ---
  const marked = useMemo(() => stretches(chapters, length), [chapters, length]);
  const inside = marked.find(one => one.kind !== "credits" && at >= one.start && at < one.end - 1 && !skipped.includes(one.kind));
  const credits = marked.find(one => one.kind === "credits");
  const ending = length > 0 && state !== "loading" && at >= (credits?.start ?? length - (length > 1200 ? 40 : 20)) && at > length * 0.5;
  const offer = nextUp != null && !nextGone && (ending || state === "ended");
  const skip = useCallback((to: Stretch) => { setSkipped(old => [...old, to.kind]); engine.current?.seek(to.end); }, []);
  useEffect(() => { if (inside && settings.autoSkip && state === "playing") skip(inside); }, [inside, settings.autoSkip, skip, state]);
  const finished = state === "ended";
  useEffect(() => { if (finished && !offer) onClose(); }, [finished, offer, onClose]);

  const skipButton = useRef<HTMLDivElement>(null);
  const skippable = inside != null && !settings.autoSkip;
  useEffect(() => { if (skippable && !shown) focusIn(skipButton.current); }, [skippable, shown]);

  // --- The remote ---
  useKeys(key => {
    const one = engine.current;
    if (sheetOpen.current || timing || !one) return;
    const media = key === KEY.play || key === KEY.pause || key === KEY.playPause || key === KEY.stop || key === KEY.rewind || key === KEY.forward;
    if (media) {
      if (key === KEY.play) one.play();
      else if (key === KEY.pause) one.pause();
      else if (key === KEY.playPause) one.toggle();
      else if (key === KEY.stop) onClose();
      else go(key === KEY.rewind ? -1 : 1);
      wake();
      return true;
    }
    const card = focused()?.closest("[data-over]") != null;
    if (key === KEY.back) {
      if (aimed.current) { window.clearTimeout(aimed.current.timer); aimed.current = null; setAim(null); return true; }
      if (more) { setMore(false); focusOn(root.current?.querySelector<HTMLElement>("[data-more]")); return true; }
      if (offer && !finished) { setNextGone(true); return true; }
      if (shown && state === "playing") { setShown(false); return true; }
      onClose();
      return true;
    }
    if (state === "failed" || state === "stopped") return;
    if (!shown) {
      if (card && (key === KEY.ok || offer)) return;
      if (key === KEY.left || key === KEY.right) { wake(); focusOn(root.current?.querySelector<HTMLElement>("[data-line]")); go(key === KEY.left ? -1 : 1); return true; }
      if (key === KEY.ok) { one.pause(); wake(); focusOn(root.current?.querySelector<HTMLElement>('[data-main]')); return true; }
      if (key === KEY.up || key === KEY.down) { wake(); focusOn(root.current?.querySelector<HTMLElement>('[data-main]')); return true; }
      return;
    }
    if (state === "playing") wake();
    if (focused()?.dataset.line != null) {
      if (key === KEY.left || key === KEY.right) { go(key === KEY.left ? -1 : 1); return true; }
      if (key === KEY.ok) {
        if (aimed.current) { const { to, timer } = aimed.current; window.clearTimeout(timer); aimed.current = null; setAim(null); one.seek(to); } else one.toggle();
        return true;
      }
    }
  });
  useEffect(() => {
    const moved = () => { if (state === "playing") wake(); };
    document.addEventListener("mousemove", moved);
    return () => document.removeEventListener("mousemove", moved);
  }, [state, wake]);

  // --- Choices ---
  const pickSubtitle = async () => {
    const value = await choose(t.subtitles, [
      // What can be done with the ones that are on stands before the list, which can be long.
      ...(subtitle ? [
        { value: TIMING, label: t.timing, note: offset ? signed(offset) : undefined, icon: "timer-duotone" as const },
        { value: LOOK, label: t.look, icon: "sliders-horizontal-duotone" as const }
      ] : []),
      { value: -1, label: t.off }, ...(plan?.subtitles ?? []).map(one => ({ value: one.Index, label: streamName(one), note: one.IsExternal ? t.outsideFile : undefined })),
      { value: FIND, label: t.findSubtitle, icon: "magnifying-glass-duotone" as const }
    ], subtitle?.Index ?? -1);
    if (value === TIMING) setTiming(true);
    else if (value === LOOK) await pickLook();
    else if (value === FIND && plan) {
      const got = await searchSubtitles(app, plan.item.Id, plan.source.Id, () => engine.current === now);
      if (got) now?.addSubtitle(got.source, got.stream.Index);
    } else if (value != null) now?.setSubtitle(value);
  };
  const pickSound = async () => {
    const value = await choose(t.audio, (plan?.sounds ?? []).map(one => ({ value: one.Index, label: streamName(one) })), plan?.sound?.Index);
    if (value != null && value !== plan?.sound?.Index) now?.setSound(value);
  };
  const pickQuality = async () => {
    const value = await chooseQuality(t.quality, qualities(plan?.source.Bitrate, videoOf(plan?.source.MediaStreams)?.Width), now?.maxBitrate ?? 0);
    if (value != null && value !== now?.maxBitrate) now?.setQuality(value);
  };
  const pickSpeed = async () => {
    const value = await choose(t.speed, [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2].map(one => ({ value: one, label: one === 1 ? t.usual : `${one}×` })), video.current?.playbackRate ?? 1);
    if (value != null) now?.setSpeed(value);
  };
  const scenes = chapters.filter(one => !one.MarkerType || one.MarkerType === "Chapter");
  const pickScene = async () => {
    const value = await choose(t.chapters, scenes.map((one, index) => ({ value: one.StartPositionTicks / TICKS, label: one.Name && !/^chapter \d+$/i.test(one.Name) ? one.Name : sceneName(index + 1), note: clock(one.StartPositionTicks / TICKS) })), undefined);
    if (value != null) now?.seek(value);
  };
  const change = (act: () => Promise<void>) => () => { wake(); void act().finally(wake); };

  const place = aim ?? at, lines = linesAt(cues, (video.current?.currentTime ?? 0) + (now?.shift ?? 0) - offset / 1000);
  const ends = length > 0 && state === "playing" ? new Date(Date.now() + (length - at) * 1000 / (video.current?.playbackRate || 1)).toLocaleTimeString(locale, { hour: "numeric", minute: "2-digit" }) : "";
  const broken = state === "failed" || state === "stopped";
  const paused = now?.paused ?? false;
  return (
    <div className={`player${shown ? "" : " bare"}`} ref={root} data-scope="">
      <video ref={video} playsInline preload="auto" onClick={() => { if (shown) now?.toggle(); wake(); }} />
      {(state === "loading" || state === "waiting") && <>
        {state === "loading" && !(video.current?.currentTime) && <div className="opening" style={{ backgroundImage: `url("${backdrop(emby, item, 1280) ?? ""}")` }} />}
        <Spinner />
      </>}
      <Words lines={lines} lifted={shown || offer} />

      {!broken && <div className={`osd${shown ? " in" : ""}`}>
        <i className="top" /><i className="bottom" />
        <header>
          <div className="what"><h1 dir="auto">{episode ? called.SeriesName : called.Name}</h1>{episode && <p dir="auto">{inLine(episodeLabel(item), request.item.Name)}</p>}{!episode && item.ProductionYear && <p>{item.ProductionYear}</p>}</div>
          <div className="how">
            <Marks marks={marksOf(plan ? { MediaStreams: plan.source.MediaStreams, DefaultAudioStreamIndex: plan.sound?.Index } : undefined)} />
            {plan && <span className={`way ${plan.way}`}>{plan.way === "direct" ? t.direct : plan.way === "remux" ? t.remux : t.converted}</span>}
          </div>
        </header>
        <footer>
          <div className="line" data-row="" data-edge="stay">
            <span>{clock(place)}</span>
            <div className="bar" data-f="" data-line="" tabIndex={-1} role="slider" aria-label={t.time} aria-valuemin={0} aria-valuemax={Math.round(length)} aria-valuenow={Math.round(place)}
              onClick={event => { const box = event.currentTarget.getBoundingClientRect(); now?.seek((event.clientX - box.left) / box.width * length); }}>
              <i className="loaded" style={{ width: `${length ? Math.min(100, buffered(video.current) / length * 100) : 0}%` }} />
              <i className="gone" style={{ width: `${length ? place / length * 100 : 0}%` }} />
              {marked.map(one => <i key={one.kind} className="stretch" style={{ left: `${one.start / length * 100}%`, width: `${(one.end - one.start) / length * 100}%` }} />)}
              <b style={{ left: `${length ? place / length * 100 : 0}%` }}>
                {aim != null && <span className={`peek${previews ? "" : " plain"}`} style={previews ? { backgroundImage: `url("${previews.at(aim)}")` } : undefined}><em>{clock(aim)}</em></span>}
              </b>
            </div>
            <span>{clock(length)}</span>
          </div>
          <div className="keys" data-row="" data-edge="stay">
            <Key first main icon={paused ? "play-fill" : "pause-fill"} label={paused ? t.play : t.pause} onPress={() => { now?.toggle(); }} />
            {nextUp && <Key icon="skip-forward-fill" label={t.nextEpisode} onPress={() => onNext({ ...nextUp, show })} />}
            <Key icon="subtitles-duotone" label={t.subtitles} on={subtitle != null} onPress={change(pickSubtitle)} />
            <Key icon="monitor-duotone" label={t.quality} onPress={change(pickQuality)} />
            {more && <>
              {(plan?.sounds.length ?? 0) > 1 && <Key icon="speaker-high-duotone" label={t.audio} onPress={change(pickSound)} />}
              <Key icon="play-circle-duotone" label={t.speed} onPress={change(pickSpeed)} />
              {scenes.length > 1 && <Key icon="list-duotone" label={t.chapters} onPress={change(pickScene)} />}
            </>}
            <Key more icon={more === rtl ? "caret-right" : "caret-left"} label={more ? t.less : t.more} onPress={() => { setMore(!more); wake(); }} />
            {ends && <span className="ends">{endsAt(ends)}</span>}
          </div>
        </footer>
      </div>}

      {skippable && !offer && <div className="skip" data-over="" data-row="" ref={skipButton}><Button main first icon="skip-forward-fill" onPress={() => skip(inside)}>{t.skipIntro}</Button></div>}
      {offer && !broken && <NextCard item={nextUp} art={wide(emby, nextUp)} counts={settings.autoNext && (!paused || finished)} onPlay={() => onNext({ ...nextUp, show })} onClose={() => { setNextGone(true); }} bare={!shown} />}
      {timing && <Timing value={offset} onChange={setOffset} onClose={() => { setTiming(false); wake(); }} />}
      {broken && <Broken stopped={state === "stopped"} onAgain={() => now?.again()} onClose={onClose} />}
    </div>
  );
}

const buffered = (video: HTMLVideoElement | null) => { if (!video) return 0; for (let i = 0; i < video.buffered.length; i++) if (video.buffered.start(i) <= video.currentTime && video.buffered.end(i) >= video.currentTime) return video.buffered.end(i); return 0; };

const STEPS: [bitrate: number, label: string, width: number][] = [
  [80_000_000, "4K · 80 Mbps", 3800], [40_000_000, "4K · 40 Mbps", 3800], [20_000_000, "FHD · 20 Mbps", 1800], [10_000_000, "FHD · 10 Mbps", 1800], [6_000_000, "FHD · 6 Mbps", 1800], [4_000_000, "HD · 4 Mbps", 1200], [2_000_000, "HD · 2 Mbps", 1200]
];
export const qualities = (bitrate: number | undefined, width: number | undefined) => [
  { value: 0, label: t.original, note: bitrate ? `${Math.round(bitrate / 1e6)} Mbps` : undefined },
  ...STEPS.filter(([step, , from]) => (!bitrate || step < bitrate) && (!width || width >= from)).map(([value, label]) => ({ value, label, note: undefined }))
];

/** Every look of the words, one thing at a time. */
export async function pickLook(): Promise<void> {
  const what = await choose(t.look, [{ value: "size", label: t.size }, { value: "color", label: t.color }, { value: "back", label: t.background }, { value: "place", label: t.position }, { value: "bold", label: t.bold, note: getSettings().subtitleBold ? t.on : t.off }] as const as { value: string; label: string; note?: string }[]);
  const now = getSettings();
  if (what === "size") { const value = await choose(t.size, [[40, t.small], [48, t.medium], [54, t.large], [64, t.larger], [76, t.huge]].map(([value, label]) => ({ value: value as number, label: label as string })), now.subtitleSize); if (value) setSettings({ subtitleSize: value }); }
  if (what === "color") { const value = await choose(t.color, [["#FFFFFF", t.white], ["#FFE45C", t.yellow], ["#E0B25C", t.gold], ["#BFE3FF", t.blue], ["#BDBDBD", t.grey]].map(([value, label]) => ({ value, label })), now.subtitleColor); if (value) setSettings({ subtitleColor: value }); }
  if (what === "back") { const value = await choose(t.background, [[0, t.none], [0.35, t.light], [0.6, t.middle], [0.9, t.black]].map(([value, label]) => ({ value: value as number, label: label as string })), now.subtitleBack); if (value != null) setSettings({ subtitleBack: value }); }
  if (what === "place") { const value = await choose(t.position, [[24, t.atFoot], [72, t.normal], [130, t.bitHigher], [200, t.higher]].map(([value, label]) => ({ value: value as number, label: label as string })), now.subtitlePlace); if (value != null) setSettings({ subtitlePlace: value }); }
  if (what === "bold") setSettings({ subtitleBold: !now.subtitleBold });
}

function Key({ icon, label, onPress, first, main, on, more }: { icon: IconName; label: string; onPress: () => void; first?: boolean; main?: boolean; on?: boolean; more?: boolean }) {
  return (
    <button type="button" tabIndex={-1} data-f={first ? "first" : ""} data-main={main ? "" : undefined} data-more={more ? "" : undefined} className={`key${main ? " main" : ""}${on ? " on" : ""}`} aria-label={label} onClick={onPress}>
      <Icon name={icon} size={main ? 46 : 38} /><span>{label}</span>
    </button>
  );
}

/** The subtitles, drawn here so nothing is burned into the picture. */
export function Words({ lines, lifted }: { lines: Pick<Cue, "text" | "top">[]; lifted?: boolean }) {
  const look = useSettings();
  const style = { fontSize: look.subtitleSize, color: look.subtitleColor, fontWeight: look.subtitleBold ? 700 : 500 };
  const draw = (some: typeof lines, where: string): ReactNode => some.length > 0 && (
    <div className={`words ${where}`} style={where === "low" ? { ...style, bottom: lifted ? Math.max(290, look.subtitlePlace) : look.subtitlePlace } : style}>
      {some.map((line, at) => <p key={at} dir="auto"><span style={look.subtitleBack ? { background: `rgba(0,0,0,${look.subtitleBack})`, padding: "0 .35em" } : undefined}>
        {line.text.split(/(<\/?i>)/i).reduce<{ nodes: ReactNode[]; slant: boolean }>((all, part) => /^<\/?i>$/i.test(part) ? { ...all, slant: part[1] !== "/" } : { nodes: [...all.nodes, all.slant ? <i key={all.nodes.length}>{part}</i> : part], slant: all.slant }, { nodes: [], slant: false }).nodes}
      </span></p>)}
    </div>
  );
  return <>{draw(lines.filter(line => line.top), "high")}{draw(lines.filter(line => !line.top), "low")}</>;
}

/** The card for what comes next: a small picture beside its name, and how long until it starts. */
function NextCard({ item, art, counts, onPlay, onClose, bare }: { item: Item; art: string | null; counts: boolean; onPlay: () => void; onClose: () => void; bare: boolean }) {
  const ref = useRef<HTMLDivElement>(null), [left, setLeft] = useState(NEXT_SECONDS), play = useRef(onPlay);
  play.current = onPlay;
  useEffect(() => { focusIn(ref.current); }, []);
  useEffect(() => {
    if (!counts) return;
    const timer = window.setInterval(() => setLeft(value => value - 1), 1000);
    return () => window.clearInterval(timer);
  }, [counts]);
  useEffect(() => { if (left <= 0) play.current(); }, [left]);
  return (
    <div className={`nextcard${bare ? "" : " lifted"}`} data-over="" ref={ref}>
      <div className="about">
        {art && <img src={art} alt="" />}
        <div><small>{t.nextEpisode}</small><b dir="auto">{item.Name}</b><span>{episodeLabel(item)}</span></div>
      </div>
      <div className="buttons" data-row="" data-edge="stay">
        <button type="button" tabIndex={-1} data-f="first" className="button main count" onClick={onPlay}>
          {counts && <i style={{ width: `${(1 - left / NEXT_SECONDS) * 100}%` }} />}<Icon name="play-fill" size={30} /><span>{t.watchNow}</span>{counts && <em>{Math.max(0, left)}</em>}
        </button>
        <Button icon="x" label={t.close} onPress={onClose} />
      </div>
    </div>
  );
}

/** In the list of subtitles, beside FIND. */
const TIMING = -3, LOOK = -4;

/** How far the subtitles are moved, as +0.5s. */
const signed = (by: number) => `\u200E${by > 0 ? "+" : by < 0 ? "−" : ""}${(Math.abs(by) / 1000).toFixed(1)}s`;

/** Moves the subtitles in time: half a second to the sides, a tenth up and down. */
function Timing({ value, onChange, onClose }: { value: number; onChange: (value: number) => void; onClose: () => void }) {
  const ref = useRef<HTMLDivElement>(null);
  useScope(ref);
  useKeys(key => {
    const by = key === KEY.right ? 500 : key === KEY.left ? -500 : key === KEY.up ? 100 : key === KEY.down ? -100 : 0;
    if (by) { onChange(Math.max(-60_000, Math.min(60_000, value + by))); return true; }
    if (key === KEY.back) { onClose(); return true; }
  });
  const seconds = (Math.abs(value) / 1000).toFixed(1);
  return (
    <div className="timing" ref={ref} data-scope="" role="dialog" aria-label={t.timing}>
      <small>{t.timing}</small>
      <b dir="ltr">{signed(value)}</b>
      <p>{shifted(value, seconds)}</p>
      <div className="cross" dir="ltr">
        <span className="u">+100</span><span className="l">−500</span>
        <button type="button" tabIndex={-1} data-f="first" aria-label={t.close} onClick={onClose}><Icon name="check" size={34} /></button>
        <span className="r">+500</span><span className="d">−100</span>
      </div>
    </div>
  );
}

function Broken({ stopped, onAgain, onClose }: { stopped: boolean; onAgain: () => void; onClose: () => void }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => { focusIn(ref.current); }, []);
  return (
    <div className="broken" ref={ref}>
      <Icon name="monitor-duotone" size={110} />
      <h1>{stopped ? t.stopped : t.cantPlay}</h1>
      {!stopped && <p>{t.cantPlayHelp}</p>}
      <div className="buttons" data-row="" data-edge="stay"><Button main first onPress={onAgain}>{t.tryAgain}</Button><Button onPress={onClose}>{t.back}</Button></div>
    </div>
  );
}

export { move };
