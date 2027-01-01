import { memo, useEffect, useRef, useState, type CSSProperties, type ReactNode } from "react";
import { flushSync } from "react-dom";
import { openItem, useApp, useLoaded } from "../app";
import { backdrop, logo, poster, wide } from "../emby/api";
import type { Item, Person } from "../emby/types";
import type { Tile } from "../library";
import { marksOf } from "../quality";
import { askSoon, peopleOf, useAsking, useTitle } from "../tmdb";
import { episodeLabel, genreName, length, rtl, t, titlesIn } from "../words";
import { inLine } from "../language";
import { arrived, lookOut } from "./ahead";
import { unfold, useHold } from "./focus";
import { Icon, type IconName } from "./Icon";

// --- Pictures ---------------------------------------------------------------

/** A picture read once it's near the screen and faded in, or read ahead of that and simply there. */
export function Img({ src, className, children }: { src: string | null; className?: string; children?: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [near, setNear] = useState<"" | "near" | "ahead">(""), [ready, setReady] = useState(false), [gone, setGone] = useState(false);
  useEffect(() => ref.current ? lookOut(ref.current, ahead => setNear(ahead ? "ahead" : "near")) : undefined, []);
  useEffect(() => { setReady(false); setGone(false); }, [src]);
  useEffect(() => { if (near && !src) arrived(ref.current); }, [near, src]);
  return (
    <div ref={ref} className={`img ${className ?? ""}`}>
      {near && src && !gone && <img src={src} alt="" decoding="async" className={`${ready ? "in" : ""}${near === "ahead" ? " ahead" : ""}`} onLoad={() => { setReady(true); arrived(ref.current); }} onError={() => { setGone(true); arrived(ref.current); }} />}
      {(!src || gone) && children}
    </div>
  );
}

// --- Buttons ------------------------------------------------------------------

export function Button({ icon, children, onPress, main, first, on, className, disabled, label }: {
  icon?: IconName; children?: ReactNode; onPress: () => void; main?: boolean; first?: boolean; on?: boolean; className?: string; disabled?: boolean; label?: string;
}) {
  return (
    <button type="button" tabIndex={-1} data-f={first ? "first" : ""} disabled={disabled} aria-label={label} onClick={onPress}
      className={`button${main ? " main" : ""}${on ? " on" : ""}${children == null ? " round" : ""} ${className ?? ""}`}>
      {icon && <Icon name={icon} size={34} />}
      {children != null && <span>{children}</span>}
    </button>
  );
}

export const Spinner = () => <div className="spinner" role="progressbar" aria-label={t.working} />;

export function Empty({ words, onAgain, again = t.tryAgain }: { words: string; onAgain?: () => void; again?: string }) {
  return (
    <div className="empty" data-row="">
      <Icon name="ghost-duotone" size={110} />
      <p>{words}</p>
      {onAgain && <Button first onPress={onAgain}>{again}</Button>}
    </div>
  );
}

// --- The quality of a file ------------------------------------------------------

/** Dolby's two Ds, drawn. */
const Dolby = ({ size }: { size: number }) => (
  <svg width={size * 1.4} height={size} viewBox="0 0 28 20" fill="currentColor" aria-hidden="true">
    <path d="M0 0h3.4c5.7 0 9.6 4.2 9.6 10s-3.9 10-9.6 10H0zM28 0h-3.4C18.9 0 15 4.2 15 10s3.9 10 9.6 10H28z" />
  </svg>
);

export function Marks({ marks, soft }: { marks: string[] | undefined; soft?: boolean }) {
  if (!marks?.length) return null;
  return (
    <span className={`marks${soft ? " soft" : ""}`} dir="ltr">
      {marks.map(mark => /^Dolby /.test(mark)
        ? <span key={mark} className="mark"><Dolby size={soft ? 13 : 17} /><span>{mark.slice(6)}</span></span>
        : <span key={mark} className="mark">{mark}</span>)}
    </span>
  );
}

export const share = (item: Item): number | null => {
  const at = item.UserData?.PlaybackPositionTicks ?? 0;
  return at > 0 && item.RunTimeTicks ? Math.min(1, at / item.RunTimeTicks) : null;
};
export const Progress = ({ value }: { value: number }) => <div className="progress"><i style={{ width: `${Math.max(2, value * 100)}%` }} /></div>;

export const Rating = ({ value }: { value: number | undefined }) =>
  value ? <span className="rating"><Icon name="star-fill" size={24} /><span>{value.toFixed(1)}</span></span> : null;

// --- Cards ----------------------------------------------------------------------

/**
 * [width] is the card's own. The stylesheet makes it that times `--k`, which is more than one in the
 * row the remote is on, so a row grows without anything being drawn anew.
 */
export function Card({ className, width, onPress, onHold, onReached, children, first, label }: {
  className: string; width: number; onPress: () => void; onHold?: () => void; onReached?: () => void; children: ReactNode; first?: boolean; label: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  useHold(ref, onHold);
  return (
    <div ref={ref} className={`card ${className}`} style={{ "--w": width } as CSSProperties} tabIndex={-1} role="button" aria-label={label}
      data-f={first ? "first" : ""} data-hold={onHold ? "" : undefined} onClick={onPress} onFocus={onReached}>
      {children}
    </div>
  );
}

type CardProps = { item: Item; onReached?: (item: Item) => void; width?: number; note?: ReactNode; rank?: number; numbered?: boolean; first?: boolean;
  /** The first press opens the card to say what the title is about, and the second goes to its page. */
  opens?: boolean;
};

/** What a title is about, seen once it's in the app's language or is known not to be had in it. */
export function Words({ of, className = "", children }: { of: Item | undefined; className?: string; children: ReactNode }) {
  return <p className={`${className}${useAsking(of) ? " asking" : ""}`} dir="auto">{children}</p>;
}

/** A card that opens beside its poster on the first press. ui/focus.ts moves the others out of its way. */
function useOpening(opens: boolean | undefined, open: () => void) {
  const [seen, setSeen] = useState(false);
  const press = () => {
    const card = document.activeElement?.closest<HTMLElement>(".card");
    // Under the pointer a row stays small, with no room to read beside its cards.
    const small = document.documentElement.classList.contains("pointer") && card?.closest("[data-grow]:not([data-grown])");
    if (!opens || !card || card.hasAttribute("data-open") || small) return open();
    flushSync(() => setSeen(true));
    unfold(card);
  };
  return { press, kind: opens ? " opens" : "", seen };
}

/** What a title is about, in short, beside its poster: how it's rated, its quality, what happens in it and who's in it. */
function About({ item: given }: { item: Item }) {
  const app = useApp(), item = useTitle(given, true), sign = logo(app.emby, item, 500), name = <b className="called" dir="auto">{item.Name}</b>;
  const { value: more } = useLoaded(async () => {
    const whole = await app.emby.item(given.Id), names = await peopleOf(given).catch(() => new Map<string, string>());
    const file = given.Type === "Series" ? (await app.library.ask({ ParentId: given.Id, IncludeItemTypes: "Episode", Limit: 1, Fields: "MediaSources" }).catch(() => []))[0] : whole;
    return { whole, marks: marksOf(file?.MediaSources?.[0]), cast: (whole.People ?? []).filter(one => one.Type === "Actor").slice(0, 4).map(one => names.get(one.Name.toLowerCase()) ?? one.Name) };
  }, [app, given.Id]);
  // Names that are all in English read from the left in either language.
  const cast = more?.cast ?? [], arabic = rtl && cast.some(one => /[\u0600-\u06FF]/.test(one));
  return (
    <div className="about-it">
      <Img src={backdrop(app.emby, item, 1280)} className="behind" />
      <div className="telling-it">
        {sign ? <Sign src={sign}>{name}</Sign> : name}
        <span className="line"><Rating value={item.CommunityRating} /><span>{inLine(item.ProductionYear, item.Type === "Series" ? t.series : length(item.RunTimeTicks ?? more?.whole.RunTimeTicks), genreName(item.Genres?.[0]))}</span><Marks marks={more?.marks} /></span>
        <Words of={given}>{item.Overview || more?.whole.Overview || t.noAbout}</Words>
        <span className="cast" dir={arabic ? "rtl" : "ltr"}>{cast.map(one => `\u2068${one}\u2069`).join(arabic ? "، " : ", ")}</span>
        <span className="again">{t.pressAgain}</span>
      </div>
    </div>
  );
}

export const PosterCard = memo(function PosterCard({ item: given, onReached, width = 178, note, rank, numbered, first, opens }: CardProps) {
  const app = useApp(), item = useTitle(given), opening = useOpening(opens, () => openItem(app, given));
  const title = item.Type === "Episode" ? item.SeriesName ?? item.Name : item.Name;
  const part = share(item), watched = part == null && item.UserData?.Played;
  const left = item.Type === "Series" && !watched ? item.UserData?.UnplayedItemCount ?? 0 : 0;
  const facts = note ?? inLine(item.Type === "Episode" ? episodeLabel(item) : item.ProductionYear, item.Type === "Episode" ? item.ProductionYear : genreName(item.Genres?.[0]));
  const card = (
    <>
      <Img src={poster(app.emby, item, 360)} className="art"><b dir="auto">{title}</b></Img>
      <div className="over">
        {(part != null || watched) && <i className="shade" />}
        {part != null && <div className="foot"><Progress value={part} /></div>}
        {watched && <div className="foot seen"><Icon name="check" size={22} /><span>{t.watched}</span></div>}
        {rank != null && !numbered ? <span className="rank">{rank}</span> : left > 0 && <span className="badge">{left > 99 ? "99+" : left}</span>}
      </div>
      <b className="name" dir="auto">{title}</b>
      <span className="facts" dir="auto">{facts}</span>
    </>
  );
  // A large number before the poster, standing on the same line.
  return (
    <Card className={`poster${numbered ? ` numbered${(rank ?? 0) > 9 ? " two" : ""}` : ""}${opening.kind}`} first={first} width={width} label={title} onPress={opening.press} onHold={() => app.menu(given)} onReached={() => { if (opens) askSoon(given); onReached?.(given); }}>
      {numbered ? <><i className="number">{rank}</i><div className="side">{card}</div></> : opens ? <div className="face">{card}</div> : card}
      {opening.seen && <About item={given} />}
    </Card>
  );
});

/** What to carry on with: a wide picture with its name on it, how long is left, and how far in. */
export const WatchingCard = memo(function WatchingCard({ item: given, onReached, width = 376 }: CardProps) {
  const app = useApp(), item = useTitle(given);
  const title = item.Type === "Episode" ? item.SeriesName ?? item.Name : item.Name;
  const part = share(item);
  const left = part == null ? "" : length((item.RunTimeTicks ?? 0) - (item.UserData?.PlaybackPositionTicks ?? 0));
  return (
    <Card className="wide" width={width} label={title} onPress={() => app.play({ item: given })} onHold={() => app.menu(given)} onReached={onReached && (() => onReached(given))}>
      <Img src={backdrop(app.emby, item, 640) ?? wide(app.emby, item)} className="art" />
      <div className="over">
        <i className="shade" />
        <Marks marks={item.quality} soft />
        {left && <span className="left">{left}</span>}
        <div className="foot">
          {item.Type === "Episode" && <small>{episodeLabel(item)}</small>}
          <b dir="auto">{title}</b>
          {part != null && <Progress value={part} />}
        </div>
      </div>
    </Card>
  );
});

/** A title's backdrop with its logo on it, and why it's here under it. */
export const WideCard = memo(function WideCard({ item: given, onReached, width = 376, note, big, first, opens }: CardProps & { big?: boolean }) {
  const app = useApp(), item = useTitle(given), opening = useOpening(opens, () => openItem(app, given)), back = backdrop(app.emby, item, big ? 1280 : 640), sign = back ? logo(app.emby, item, big ? 500 : 320) : null;
  return (
    <Card className={`wide${big ? " big" : ""}${opening.kind}`} first={first} width={width} label={item.Name} onPress={opening.press} onHold={() => app.menu(given)} onReached={() => { if (opens) askSoon(given); onReached?.(given); }}>
      <div className="face">
        <Img src={back ?? poster(app.emby, item, 640)} className="art" />
        {sign && <div className="over"><i className="shade" /><Sign src={sign} /></div>}
        <b className="name" dir="auto">{item.Name}</b>
        <span className="facts" dir="auto">{note ?? kindAndYear(item)}</span>
      </div>
      {opening.seen && <About item={given} />}
    </Card>
  );
});

const kindAndYear = (item: Item) => inLine(item.Type === "Series" ? t.series : t.movie, item.ProductionYear, genreName(item.Genres?.[0]));
/** A logo, or [children] where it can't be read. */
function Sign({ src, children }: { src: string; children?: ReactNode }) {
  const [gone, setGone] = useState<string | null>(null);
  return gone === src ? <>{children}</> : <img className="logo" src={src} alt="" decoding="async" onError={() => setGone(src)} />;
}

/** The title a spotlight is about: its picture over two rows, with what it's about on it. */
export const LeadCard = memo(function LeadCard({ item: given, onReached, width = 815 }: CardProps) {
  const app = useApp(), item = useTitle(given, true), sign = logo(app.emby, item, 600), name = <b className="called" dir="auto">{item.Name}</b>;
  return (
    <Card className="wide big lead" width={width} label={item.Name} onPress={() => openItem(app, given)} onHold={() => app.menu(given)} onReached={onReached && (() => onReached(given))}>
      <Img src={backdrop(app.emby, item, 1280)} className="art" />
      <div className="over">
        <i className="shade" />
        <div className="telling">
          {sign ? <Sign src={sign}>{name}</Sign> : name}
          <span className="line"><Rating value={item.CommunityRating} /><span>{kindAndYear(item)}</span></span>
          {item.Overview && <Words of={given}>{item.Overview}</Words>}
        </div>
      </div>
    </Card>
  );
});

/** One of the four beside it. */
export const SmallCard = memo(function SmallCard({ item: given, onReached, width = 386 }: CardProps) {
  const app = useApp(), item = useTitle(given), sign = logo(app.emby, item, 320), name = <div className="foot"><b dir="auto">{item.Name}</b></div>;
  return (
    <Card className="wide small" width={width} label={item.Name} onPress={() => openItem(app, given)} onHold={() => app.menu(given)} onReached={onReached && (() => onReached(given))}>
      <Img src={backdrop(app.emby, item, 640)} className="art" />
      <div className="over"><i className="shade" />{sign ? <Sign src={sign}>{name}</Sign> : name}</div>
    </Card>
  );
});

export const EpisodeCard = memo(function EpisodeCard({ item: given, onReached, width = 376 }: CardProps) {
  const app = useApp(), item = useTitle(given), part = share(item);
  return (
    <Card className="wide" width={width} label={item.Name} onPress={() => app.play({ item: given })} onHold={() => app.menu(given)} onReached={onReached && (() => onReached(given))}>
      <Img src={wide(app.emby, item)} className="art" />
      <div className="over">
        {(part != null || item.UserData?.Played) && <i className="shade" />}
        {part != null && <div className="foot"><Progress value={part} /></div>}
        {part == null && item.UserData?.Played && <div className="foot seen"><Icon name="check" size={22} /><span>{t.watched}</span></div>}
      </div>
      <b className="name" dir="auto">{item.IndexNumber != null ? `${item.IndexNumber}. ` : ""}{item.Name}</b>
      <span className="facts">{length(item.RunTimeTicks)}</span>
    </Card>
  );
});

const GOLD = ["#E0B25C", "#78521C"];
/** A picture printed in our gold, drawn once so the TV has nothing to work out while the row moves. */
export function GoldPrint({ src, width }: { src: string | null; width: number }) {
  const ref = useRef<HTMLCanvasElement>(null), [near, setNear] = useState(false), [ready, setReady] = useState(false);
  useEffect(() => ref.current ? lookOut(ref.current, () => setNear(true)) : undefined, []);
  useEffect(() => {
    if (!near) return;
    if (!src) return arrived(ref.current);
    let live = true;
    const image = new Image();
    image.onload = () => {
      arrived(ref.current);
      const canvas = ref.current, draw = live ? canvas?.getContext("2d") : null;
      if (!canvas || !draw) return;
      const size = Math.max(canvas.width / image.naturalWidth, canvas.height / image.naturalHeight), across = image.naturalWidth * size, down = image.naturalHeight * size;
      draw.filter = "grayscale(1) contrast(1.12)";
      draw.drawImage(image, (canvas.width - across) / 2, (canvas.height - down) / 2, across, down);
      draw.filter = "none";
      draw.globalCompositeOperation = "multiply";
      const gold = draw.createLinearGradient(0, 0, 0, canvas.height);
      GOLD.forEach((color, at) => gold.addColorStop(at, color));
      draw.fillStyle = gold;
      draw.fillRect(0, 0, canvas.width, canvas.height);
      setReady(true);
    };
    image.onerror = () => arrived(ref.current);
    image.src = src;
    return () => { live = false; };
  }, [near, src]);
  return <div className="img art gold"><canvas ref={ref} width={width} height={Math.round(width * 9 / 16)} className={ready ? "in" : ""} /></div>;
}

export const TileCard = memo(function TileCard({ tile, onPress, onReached, width = 376 }: { tile: Tile; onPress: () => void; onReached?: (item: Item) => void; width?: number }) {
  const app = useApp(), name = tile.genre ? genreName(tile.name)! : tile.name;
  return (
    <Card className="wide tile" width={width} label={name} onPress={onPress} onReached={onReached && tile.face ? () => onReached(tile.face!) : undefined}>
      <GoldPrint src={tile.face ? backdrop(app.emby, tile.face, 640) ?? wide(app.emby, tile.face) : null} width={500} />
      <div className="over">
        <i className="shade brown" />
        <div className="foot"><b dir="auto">{name}</b>{tile.count != null && <small>{titlesIn(tile.count)}</small>}</div>
      </div>
    </Card>
  );
});

export function PersonCard({ person }: { person: Person }) {
  const app = useApp();
  return (
    <Card className="person" width={170} label={person.Name} onPress={() => app.open({ name: "person", id: person.Id, title: person.Name })}>
      <Img src={person.PrimaryImageTag ? app.emby.image(person.Id, "Primary", person.PrimaryImageTag, 300) : null} className="art"><Icon name="user-duotone" size={70} /></Img>
      <b className="name" dir="auto">{person.Name}</b>
      <span className="facts" dir="auto">{person.Role}</span>
    </Card>
  );
}

// --- A row of cards ----------------------------------------------------------------

export function Row({ title, note, children, onAll, height, stop = 24, grow }: { title?: string; note?: string; children: ReactNode; onAll?: () => void; height?: number; stop?: number; /** It's the large one while the remote is on it. "top" is for the numbered ones, which may be the only ones that do. */ grow?: boolean | "top" }) {
  return (
    <section className="row" data-stop={stop} data-grow={grow === "top" ? "top" : grow ? "" : undefined}>
      {title != null && <h2><span dir="auto">{title}</span>{note && <small>{note}</small>}</h2>}
      <div className="frame" style={height ? { height } : undefined}>
        <div className="track" data-row="" data-track="80">
          {children}
          {onAll && <button type="button" tabIndex={-1} data-f="" className="all" aria-label={t.all} onClick={onAll}><Icon name={rtl ? "caret-left" : "caret-right"} size={34} /></button>}
        </div>
      </div>
    </section>
  );
}

// --- Over the page --------------------------------------------------------------------

/** A small picture of [image], blurred once, so the TV has nothing to work out while the page moves. */
function blurred(image: HTMLImageElement): HTMLCanvasElement {
  const small = document.createElement("canvas"), large = document.createElement("canvas");
  small.width = 48; small.height = 27; large.width = 384; large.height = 216;
  const fill = (canvas: HTMLCanvasElement, from: CanvasImageSource, width: number, height: number, blur: number) => {
    const draw = canvas.getContext("2d")!, size = Math.max(canvas.width / width, canvas.height / height), pad = blur * 2;
    draw.imageSmoothingQuality = "high";
    if (blur) draw.filter = `blur(${blur}px)`;
    draw.drawImage(from, (canvas.width - width * size) / 2 - pad, (canvas.height - height * size) / 2 - pad, width * size + pad * 2, height * size + pad * 2);
  };
  fill(small, image, image.naturalWidth || 1, image.naturalHeight || 1, 0);
  fill(large, small, 48, 27, 14);
  return large;
}

/** The blurred picture of what the remote is on, behind everything. */
export function Ambient({ src }: { src: string | null }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const room = ref.current;
    if (!src || !room) return;
    let live = true;
    // Only where the remote rests, not every card on the way there.
    const timer = window.setTimeout(() => {
      const image = new Image();
      image.onload = () => {
        if (!live) return;
        room.appendChild(blurred(image));
        while (room.children.length > 2) room.firstChild!.remove();
      };
      image.src = src;
    }, 260);
    return () => { live = false; window.clearTimeout(timer); };
  }, [src]);
  return <div ref={ref} className="ambient" />;
}

export function Toast({ words }: { words: string | null }) {
  return words ? <div className="toast" role="status">{words}</div> : null;
}

export const Avatar = ({ name, avatar, size }: { name: string; avatar: string; size: number }) => (
  <span className="avatar" style={{ width: size, height: size, fontSize: size * 0.42 }}>
    {avatar ? <img src={`./avatars/${avatar}.webp`} alt="" /> : (name.trim()[0] ?? "B").toUpperCase()}
  </span>
);

