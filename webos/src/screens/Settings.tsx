import { useEffect, useRef, useState } from "react";
import { useApp, useLoaded } from "../app";
import type { Item } from "../emby/types";
import { tvNotes } from "../hopper/core/playbackSummary";
import { pickLook, qualities, Words } from "../player/Player";
import { thisTv, type Tv } from "../player/profile";
import { language, locale, rtl, setLanguage } from "../language";
import { setSettings, type Growing, type Language, useSettings } from "../store";
import { hasTmdb } from "../tmdb";
import { focusIn, KEY, useKeys } from "../ui/focus";
import { Avatar, Button, PosterCard, Row, WatchingCard } from "../ui/parts";
import { choose, chooseQuality } from "../ui/Sheet";
import { Icon, type IconName } from "../ui/Icon";
import { languageName, t } from "../words";
import { ViewerForm } from "./Login";
import { Page } from "./Page";

function Line({ icon, label, value, onPress, first }: { icon: IconName; label: string; value?: string; onPress?: () => void; first?: boolean }) {
  return (
    <div data-row="" className="setting">
      <button type="button" tabIndex={-1} data-f={first ? "first" : ""} onClick={onPress}>
        <Icon name={icon} size={36} /><span>{label}</span><em dir="auto">{value}</em>{onPress && <Icon name={rtl ? "caret-left" : "caret-right"} size={24} className="go" />}
      </button>
    </div>
  );
}

const OWN: { value: Language; label: string }[] = [{ value: "ar", label: "العربية" }, { value: "en", label: "English" }];
const growing: { value: Growing; label: string }[] = [{ value: "all", label: t.growAll }, { value: "top", label: t.growTop }, { value: "none", label: t.growNone }];
const LANGUAGES = ["ara", "eng", "tur", "kor", "jpn", "fre", "spa", "hin"];
const languages = (none: string) => [{ value: "", label: none }, ...LANGUAGES.map(value => ({ value, label: languageName(value)! }))];

export function SettingsPage() {
  const app = useApp(), now = useSettings(), [tv, setTv] = useState<Tv | null>(null);
  useEffect(() => { void thisTv().then(setTv); }, []);
  const quality = qualities(undefined, undefined).find(one => one.value === now.maxBitrate)?.label ?? t.original;
  const check = async () => {
    if (!tv) return;
    const say = (on: boolean) => on ? t.supported : t.notSupported, notes = tvNotes();
    await choose(t.check, [
      { value: 0, label: "4K", note: say(tv.uhd) }, { value: 1, label: "HDR10", note: say(tv.hdr) }, { value: 2, label: "Dolby Vision", note: say(tv.dolbyVision) },
      { value: 3, label: "HEVC", note: say(tv.hevc) }, { value: 4, label: "AV1", note: say(tv.av1) }, { value: 5, label: "DTS", note: say(tv.dts.length > 0) },
      { value: 6, label: "webOS", note: String(tv.webos) }, { value: 7, label: t.model, note: tv.model || "—" }, { value: 8, label: t.appVersion, note: __APP_VERSION__ },
      ...(notes.hdr ? [{ value: 9, label: "HDR", note: notes.hdr }] : [])
    ]);
  };
  return (
    <Page title={t.settings} className="settings">
      <h3>{t.show}</h3>
      <Line first icon="translate-duotone" label={t.appLanguage} value={OWN.find(one => one.value === language)?.label} onPress={() => void choose(t.appLanguage, OWN, language).then(value => { if (value) setLanguage(value); })} />
      {hasTmdb && <Line icon="film-slate-duotone" label={t.arabicTitles} value={now.arabicTitles ? t.on : t.off} onPress={() => setSettings({ arabicTitles: !now.arabicTitles })} />}
      <Line icon="squares-four-duotone" label={t.growing} value={growing.find(one => one.value === now.growing)?.label} onPress={() => void choose(t.growing, growing, now.growing, t.growingNote).then(value => { if (value) setSettings({ growing: value, growingKnown: true }); })} />
      <h3>{t.play_}</h3>
      <Line icon="monitor-duotone" label={t.maxQuality} value={quality} onPress={() => void chooseQuality(t.maxQuality, qualities(undefined, undefined).map(one => one.value ? one : { ...one, note: t.maxQualityNote }), now.maxBitrate).then(value => { if (value != null) setSettings({ maxBitrate: value }); })} />
      <Line icon="television-duotone" label={t.autoNext} value={now.autoNext ? t.on : t.off} onPress={() => setSettings({ autoNext: !now.autoNext })} />
      <Line icon="timer-duotone" label={t.autoSkip} value={now.autoSkip ? t.on : t.off} onPress={() => setSettings({ autoSkip: !now.autoSkip })} />
      <Line icon="speaker-high-duotone" label={t.audioLanguage} value={languageName(now.audioLanguage) ?? t.asFile} onPress={() => void choose(t.audioLanguage, languages(t.asFile), now.audioLanguage).then(value => { if (value != null) setSettings({ audioLanguage: value }); })} />
      <h3>{t.subtitles}</h3>
      <Line icon="subtitles-duotone" label={t.subtitles} value={now.subtitlesOff ? t.off : t.on} onPress={() => setSettings({ subtitlesOff: !now.subtitlesOff })} />
      <Line icon="translate-duotone" label={t.subtitleLanguage} value={languageName(now.subtitleLanguage) ?? t.asFile} onPress={() => void choose(t.subtitleLanguage, languages(t.asFile), now.subtitleLanguage).then(value => { if (value != null) setSettings({ subtitleLanguage: value }); })} />
      <Line icon="sliders-horizontal-duotone" label={t.look} onPress={() => void pickLook()} />
      <div className="sample"><Words lines={[{ text: t.sample, top: false }]} /></div>
      <h3>{t.tv}</h3>
      <Line icon="info-duotone" label={t.check} value={tv ? [tv.uhd && "4K", tv.hdr && "HDR", tv.dolbyVision && "Dolby Vision"].filter(Boolean).join(" · ") : ""} onPress={() => void check()} />
      <h3>{t.account}</h3>
      <Line icon="user-duotone" label={t.server} value={app.emby.session.serverName || app.emby.session.userName} />
      <Line icon="sign-out-duotone" label={t.signOut} onPress={app.signOut} />
      {hasTmdb && <p className="source">{t.titleSource}</p>}
    </Page>
  );
}

export function MePage() {
  const app = useApp(), now = useSettings(), [editing, setEditing] = useState(false);
  const name = now.name || app.emby.session.userName;
  const recent = useLoaded(async () => app.library.withShows((await app.emby.items({ IncludeItemTypes: "Movie,Episode", Filters: "IsPlayed", SortBy: "DatePlayed", SortOrder: "Descending", Limit: 20, Fields: "ProductionYear,Genres,ProviderIds" })).Items), [app.emby]);
  const coming = useLoaded(async () => app.library.withShows((await app.emby.get<{ Items: Item[] }>("/Shows/Upcoming", { UserId: app.emby.session.userId, Limit: 40, Fields: "Overview,PremiereDate" })).Items), [app.emby]);
  useKeys(key => { if (key === KEY.back) { setEditing(false); return true; } }, editing);
  const root = useRef<HTMLDivElement>(null);
  useEffect(() => { if (editing) focusIn(root.current); }, [editing]);
  if (editing) return <div ref={root}><ViewerForm name={name} avatar={now.avatar} onDone={change => { if (change) setSettings(change); setEditing(false); }} /></div>;
  return (
    <Page className="me">
      <div className="hero viewer" data-stop="0">
        <Avatar name={name} avatar={now.avatar} size={200} />
        <h1 dir="auto">{name}</h1>
        <div className="buttons" data-row=""><Button first icon="user-duotone" onPress={() => setEditing(true)}>{t.changeMe}</Button></div>
      </div>
      {!!coming.value?.length && <Row title={t.calendar}>{coming.value.map(item => <WatchingCard key={item.Id} item={{ ...item, quality: item.PremiereDate ? [dayOf(item.PremiereDate)] : [] }} />)}</Row>}
      {!!recent.value?.length && <Row title={t.recent}>{recent.value.map(item => <PosterCard key={item.Id} item={item} />)}</Row>}
    </Page>
  );
}

const dayOf = (date: string) => new Date(date).toLocaleDateString(locale, { weekday: "long", day: "numeric", month: "long" });
