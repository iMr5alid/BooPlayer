import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { AppContext, openItem, ShownContext, type App, type PlayRequest, type Route, type Tab } from "./app";
import { Emby, whenSignedOut } from "./emby/api";
import { keepSession, keptSession } from "./emby/connect";
import type { Item, Session } from "./emby/types";
import { platformBack } from "./hopper/platform/back";
import { virtualKeyboardVisible } from "./hopper/platform/keyboard";
import { forgetKept, openKept } from "./keep";
import { Library } from "./library";
import { listen } from "./messages";
import { Player } from "./player/Player";
import { AwardGold } from "./ui/awards";
import { AwardsPage, ExplorePage, LibrariesPage, LibraryPage, ListPage, PersonPage, SearchPage, TilePage } from "./screens/lists";
import { Home } from "./screens/Home";
import { Login, TrialLogin, TrialOver, Welcome } from "./screens/Login";
import { MePage, SettingsPage } from "./screens/Settings";
import { Surprise } from "./screens/Surprise";
import { TitlePage } from "./screens/Title";
import { forgetViewer, patched, setSaved, setWatched, useSettings } from "./store";
import { focusIn, focused, focusOn, KEY, leaveMenu, useKeys, useScope } from "./ui/focus";
import { Avatar, share, Toast } from "./ui/parts";
import { Icon, type IconName } from "./ui/Icon";
import { choose, SheetHost, sheetOpen, type Option } from "./ui/Sheet";
import { titled } from "./tmdb";
import { askTheTime, onTrial, sameHost, TRIAL_SERVER, trialOver } from "./trial";
import { t } from "./words";

const TABS: [Tab, string, IconName, IconName][] = [
  ["home", t.home, "house-duotone", "house-fill"],
  ["search", t.search, "magnifying-glass-duotone", "magnifying-glass-fill"],
  ["explore", t.explore, "compass-duotone", "compass-fill"],
  ["surprise", t.surprise, "shuffle-duotone", "shuffle-duotone"],
  ["libraries", t.libraries, "squares-four-duotone", "squares-four-fill"],
  ["settings", t.settings, "gear-six-duotone", "gear-six-fill"]
];
/** How many pages stay behind the one shown, for a TV's little memory. */
const DEPTH = 8;

export function Root() {
  const [session, setSession] = useState<Session | null>(() => {
    const kept = keptSession();
    return kept && onTrial && !sameHost(kept.server, TRIAL_SERVER) ? null : kept;
  });
  const [over, setOver] = useState(trialOver), server = session?.server;
  useEffect(() => {
    if (!onTrial || !server) return;
    const look = () => void askTheTime(server).then(() => setOver(trialOver()));
    look();
    const timer = window.setInterval(look, 600_000);
    return () => window.clearInterval(timer);
  }, [server]);
  const { greeted } = useSettings();
  const [words, setWords] = useState<string | null>(null), timer = useRef(0);
  const say = useCallback((said: string) => {
    window.clearTimeout(timer.current);
    setWords(said);
    timer.current = window.setTimeout(() => setWords(null), Math.min(9000, 2600 + said.length * 45));
  }, []);
  const leave = useCallback(() => { keepSession(null); forgetKept(); forgetViewer(); setSession(null); }, []);
  useEffect(() => whenSignedOut(gone => { if (keptSession()?.token === gone.token) { leave(); say(t.signedOut); } }), [leave, say]);
  if (over) return <TrialOver />;
  const Way = onTrial ? TrialLogin : Login;
  return (
    <>
      {!session ? <Way onDone={done => { keepSession(done); setSession(done); }} />
        : !greeted ? <Welcome session={session} /> : <Signed key={session.token} session={session} say={say} onSignOut={leave} />}
      <SheetHost />
      <Toast words={words} />
    </>
  );
}

type Place = { key: number; route: Route };

function Signed({ session, say, onSignOut }: { session: Session; say: (words: string) => void; onSignOut: () => void }) {
  const emby = useMemo(() => { openKept(`${session.server} ${session.userId}`); return new Emby(session); }, [session]), library = useMemo(() => new Library(emby), [emby]);
  const [places, setPlaces] = useState<Place[]>([{ key: 0, route: { name: "home" } }]);
  const [playing, setPlaying] = useState<PlayRequest | null>(null);
  const keys = useRef(1), root = useRef<HTMLDivElement>(null);
  useScope(root, playing == null);
  useEffect(() => listen(emby, say), [emby, say]);

  const open = useCallback((route: Route, instead = false) => setPlaces(old => [...(instead && old.length > 1 ? old.slice(0, -1) : old), { key: keys.current++, route }].slice(-DEPTH)), []);
  const back = useCallback(() => setPlaces(old => old.length > 1 ? old.slice(0, -1) : old), []);
  const tab = useCallback((name: Tab | "me") => {
    // The page takes the remote from the menu once it's there.
    focused()?.blur();
    setPlaces(old => {
    const home = old[0].route.name === "home" ? old[0] : { key: keys.current++, route: { name: "home" } as Route };
    return name === "home" ? [home] : [home, { key: keys.current++, route: { name } }];
    });
  }, []);
  const signOut = useCallback(() => {
    void choose(t.signOutAsk, [{ value: true, label: t.signOut, icon: "sign-out-duotone" }, { value: false, label: t.back }], false).then(yes => {
      if (!yes) return;
      void emby.post("/Sessions/Logout").catch(() => undefined);
      onSignOut();
    });
  }, [emby, onSignOut]);

  const app = useMemo<App>(() => {
    const self: App = { emby, library, open, back, tab, play: setPlaying, say, signOut, menu: item => void quick(self, item) };
    return self;
  }, [back, emby, library, open, say, signOut, tab]);

  const top = places[places.length - 1], under = places.length > 1;
  // A page that comes up takes the remote, where it was before or at its start.
  useEffect(() => {
    if (playing) return;
    const page = root.current?.querySelector<HTMLElement>(`[data-key="${top.key}"]`);
    if (!page || page.contains(document.activeElement)) return;
    if (focusIn(page)) return;
    // Nothing on it yet: it's given the remote once there is.
    const eye = new MutationObserver(() => { const at = focused(); if (at && at.offsetParent !== null) eye.disconnect(); else if (focusIn(page)) eye.disconnect(); });
    eye.observe(page, { childList: true, subtree: true });
    return () => eye.disconnect();
  }, [playing, top.key]);

  useKeys(key => {
    if (playing || sheetOpen.current) return;
    if (key !== KEY.back) return;
    if (virtualKeyboardVisible()) { (document.activeElement as HTMLElement | null)?.blur(); focusIn(root.current?.querySelector<HTMLElement>(`[data-key="${top.key}"]`)); return true; }
    // Out of the menu first, to the page it was opened from.
    if (leaveMenu()) return true;
    if (under) { back(); return true; }
    // On Home: to its top first, and then out.
    const page = root.current?.querySelector<HTMLElement>(`[data-key="${top.key}"]`);
    const first = page?.querySelector<HTMLElement>('[data-f="first"]');
    const at = focused();
    if (first && at !== first && page?.contains(at) && !at?.closest(".hero")) { focusOn(first); return true; }
    if (!platformBack()) say(t.exit);
    return true;
  });

  return (
    <AppContext.Provider value={app}>
      <AwardGold />
      <div className="app" ref={root} data-scope="" style={playing ? { display: "none" } : undefined}>
        {places.map((place, at) => (
          <ShownContext.Provider key={place.key} value={place === top && !playing}>
            <main data-body="" data-key={place.key} style={at === places.length - 1 ? undefined : { display: "none" }}><Shown route={place.route} /></main>
          </ShownContext.Provider>
        ))}
        <RailView at={top.route.name} tab={tab} name={session.userName} />
      </div>
      {playing && <Player request={playing} onClose={() => setPlaying(null)} />}
    </AppContext.Provider>
  );
}

function RailView({ at, tab, name }: { at: Route["name"]; tab: App["tab"]; name: string }) {
  const settings = useSettings(), who = settings.name || name;
  const [open, setOpen] = useState(false);
  const entry = (key: Tab | "me", label: string, icon: ReactNode) => (
    <div key={key} data-row="">
      <button type="button" tabIndex={-1} className={`entry${at === key ? " at" : ""}`} data-f={at === key ? "first" : ""} aria-label={label} onClick={() => tab(key)}>
        <span className="box">{icon}</span><span className="label" dir="auto">{label}</span>
      </button>
    </div>
  );
  return (
    <nav className={`rail${open ? " open" : ""}`} data-rail="" onFocus={() => setOpen(true)} onBlur={event => { if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setOpen(false); }}>
      {entry("me", who, <Avatar name={who} avatar={settings.avatar} size={66} />)}
      <div className="tabs">{TABS.map(([key, label, icon, full]) => entry(key, label, <Icon name={at === key ? full : icon} size={34} />))}</div>
    </nav>
  );
}

function Shown({ route }: { route: Route }) {
  switch (route.name) {
    case "home": return <Home />;
    case "search": return <SearchPage />;
    case "explore": return <ExplorePage />;
    case "surprise": return <Surprise />;
    case "libraries": return <LibrariesPage />;
    case "settings": return <SettingsPage />;
    case "me": return <MePage />;
    case "title": return <TitlePage id={route.id} known={route.item} />;
    case "library": return <LibraryPage view={route.view} />;
    case "tile": return <TilePage tile={route.tile} />;
    case "list": return <ListPage route={route} />;
    case "awards": return <AwardsPage kind={route.kind} />;
    case "person": return <PersonPage id={route.id} title={route.title} />;
  }
}

/** What a long press on a card offers. */
async function quick(app: App, given: Item) {
  const item = patched(given), saved = item.UserData?.IsFavorite, seen = item.UserData?.Played, plays = item.Type === "Movie" || item.Type === "Episode" || item.Type === "Video";
  const options: Option<string>[] = [
    ...(plays ? [{ value: "play", label: share(item) != null ? t.resume : t.play, icon: "play-fill" as const }] : []),
    ...(plays && share(item) != null ? [{ value: "start", label: t.fromStart, icon: "arrow-counter-clockwise" as const }] : []),
    { value: "open", label: t.details, icon: "info-duotone" },
    ...(item.Type === "Episode" && item.SeriesId ? [{ value: "series", label: t.openSeries, icon: "television-duotone" as const }] : []),
    { value: "save", label: saved ? t.removeFromList : t.addToList, icon: saved ? "bookmark-simple-fill" : "bookmark-simple-duotone" },
    { value: "seen", label: seen ? t.markUnwatched : t.markWatched, icon: seen ? "eye-fill" : "eye-duotone" }
  ];
  const called = titled(given);
  const what = await choose(item.Type === "Episode" ? `${called.SeriesName ?? ""} · ${called.Name}` : called.Name, options);
  if (what === "play") app.play({ item });
  if (what === "start") app.play({ item, fromStart: true });
  if (what === "open") openItem(app, item);
  if (what === "series") app.open({ name: "title", id: item.SeriesId! });
  try {
    if (what === "save") { await setSaved(app.emby, item, !saved); app.say(saved ? t.goneFromList : t.addedToList); }
    if (what === "seen") { await setWatched(app.emby, item, !seen); app.say(seen ? t.notWatched : t.watched); }
  } catch { app.say(t.loadFailed); }
}
