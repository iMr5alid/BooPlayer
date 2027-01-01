import { memo, useEffect, useRef, useState, type ReactNode } from "react";
import { openItem, useApp } from "../app";
import { backdrop, logo, poster, wide } from "../emby/api";
import type { Item, Person } from "../emby/types";
import type { Tile } from "../library";
import { usePatched } from "../store";
import { count, episodeLabel, length, t, titlesIn } from "../words";
import { useHold } from "./focus";
import { Icon, type IconName } from "./Icon";

// --- Pictures ---------------------------------------------------------------

const waiting = new WeakMap<Element, () => void>();
let eye: IntersectionObserver | null = null;
const watch = (node: Element, seen: () => void) => {
  eye ??= new IntersectionObserver(entries => {
    for (const entry of entries) if (entry.isIntersecting) { waiting.get(entry.target)?.(); eye!.unobserve(entry.target); }
  }, { rootMargin: "500px 700px" });
  waiting.set(node, seen);
  eye.observe(node);
  return () => eye!.unobserve(node);
};

/** A picture read once it's near the screen, and faded in. */
export function Img({ src, className, children }: { src: string | null; className?: string; children?: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [near, setNear] = useState(false), [ready, setReady] = useState(false), [gone, setGone] = useState(false);
  useEffect(() => ref.current ? watch(ref.current, () => setNear(true)) : undefined, []);
  useEffect(() => { setReady(false); setGone(false); }, [src]);
  return (
    <div ref={ref} className={`img ${className ?? ""}`}>
      {near && src && !gone && <img src={src} alt="" decoding="async" className={ready ? "in" : ""} onLoad={() => setReady(true)} onError={() => setGone(true)} />}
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

export function Empty({ words, onAgain }: { words: string; onAgain?: () => void }) {
  return (
    <div className="empty" data-row="">
      <Icon name="ghost-duotone" size={110} />
      <p>{words}</p>
      {onAgain && <Button first onPress={onAgain}>{t.tryAgain}</Button>}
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
        ? <span key={mark} className="mark"><Dolby size={soft ? 13 : 17} />{mark.slice(6)}</span>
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
  value ? <span className="rating"><Icon name="star-fill" size={24} />{value.toFixed(1)}</span> : null;

// --- Cards ----------------------------------------------------------------------

function Card({ className, width, onPress, onHold, onReached, children, first, label }: {
  className: string; width: number; onPress: () => void; onHold?: () => void; onReached?: () => void; children: ReactNode; first?: boolean; label: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  useHold(ref, onHold);
  return (
    <div ref={ref} className={`card ${className}`} style={{ width }} tabIndex={-1} role="button" aria-label={label}
      data-f={first ? "first" : ""} data-hold={onHold ? "" : undefined} onClick={onPress} onFocus={onReached}>
      {children}
    </div>
  );
}

type CardProps = { item: Item; onReached?: (item: Item) => void; width?: number; note?: string; rank?: number; first?: boolean };

export const PosterCard = memo(function PosterCard({ item: given, onReached, width = 178, note, rank, first }: CardProps) {
  const app = useApp(), item = usePatched(given);
  const title = item.Type === "Episode" ? item.SeriesName ?? item.Name : item.Name;
  const part = share(item), watched = part == null && item.UserData?.Played;
  const left = item.Type === "Series" && !watched ? item.UserData?.UnplayedItemCount ?? 0 : 0;
  const facts = note ?? [item.Type === "Episode" ? episodeLabel(item) : item.Genres?.[0], item.ProductionYear].filter(Boolean).join(" · ");
  return (
    <Card className="poster" first={first} width={width} label={title} onPress={() => openItem(app, item)} onHold={() => app.menu(item)} onReached={onReached && (() => onReached(item))}>
      <Img src={poster(app.emby, item, 360)} className="art"><b dir="auto">{title}</b></Img>
      <div className="over" style={{ height: width * 1.5 }}>
        {(part != null || watched) && <i className="shade" />}
        {part != null && <div className="foot"><Progress value={part} /></div>}
        {watched && <div className="foot seen"><Icon name="check" size={22} />{t.watched}</div>}
        {rank != null ? <span className="rank">{rank}</span> : left > 0 && <span className="badge">{left > 99 ? "99+" : left}</span>}
      </div>
      <b className="name" dir="auto">{title}</b>
      <span className="facts" dir="auto">{facts}</span>
    </Card>
  );
});

/** What to carry on with: a wide picture with its name on it, how long is left, and how far in. */
export const WatchingCard = memo(function WatchingCard({ item: given, onReached, width = 376 }: CardProps) {
  const app = useApp(), item = usePatched(given);
  const title = item.Type === "Episode" ? item.SeriesName ?? item.Name : item.Name;
  const part = share(item);
  const left = part == null ? "" : length((item.RunTimeTicks ?? 0) - (item.UserData?.PlaybackPositionTicks ?? 0));
  return (
    <Card className="wide" width={width} label={title} onPress={() => app.play({ item })} onHold={() => app.menu(item)} onReached={onReached && (() => onReached(item))}>
      <Img src={backdrop(app.emby, item, 640) ?? wide(app.emby, item)} className="art" />
      <div className="over" style={{ height: width * 9 / 16 }}>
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
export const WideCard = memo(function WideCard({ item, onReached, width = 376, note }: CardProps) {
  const app = useApp(), back = backdrop(app.emby, item, 640), sign = back ? logo(app.emby, item, 320) : null;
  return (
    <Card className="wide" width={width} label={item.Name} onPress={() => openItem(app, item)} onHold={() => app.menu(item)} onReached={onReached && (() => onReached(item))}>
      <Img src={back ?? poster(app.emby, item, 640)} className="art" />
      {sign && <div className="over" style={{ height: width * 9 / 16 }}><i className="shade" /><img className="logo" src={sign} alt="" /></div>}
      <b className="name" dir="auto">{item.Name}</b>
      <span className="facts" dir="auto">{note ?? [item.Type === "Series" ? t.series : t.movie, item.ProductionYear, item.Genres?.[0]].filter(Boolean).join(" · ")}</span>
    </Card>
  );
});

export const EpisodeCard = memo(function EpisodeCard({ item: given, onReached, width = 376 }: CardProps) {
  const app = useApp(), item = usePatched(given), part = share(item);
  return (
    <Card className="wide" width={width} label={item.Name} onPress={() => app.play({ item })} onHold={() => app.menu(item)} onReached={onReached && (() => onReached(item))}>
      <Img src={wide(app.emby, item)} className="art" />
      <div className="over" style={{ height: width * 9 / 16 }}>
        {(part != null || item.UserData?.Played) && <i className="shade" />}
        {part != null && <div className="foot"><Progress value={part} /></div>}
        {part == null && item.UserData?.Played && <div className="foot seen"><Icon name="check" size={22} />{t.watched}</div>}
      </div>
      <b className="name" dir="auto">{item.IndexNumber != null ? `${item.IndexNumber}. ` : ""}{item.Name}</b>
      <span className="facts">{length(item.RunTimeTicks)}</span>
    </Card>
  );
});

export const TileCard = memo(function TileCard({ tile, onPress, onReached, width = 376 }: { tile: Tile; onPress: () => void; onReached?: (item: Item) => void; width?: number }) {
  const app = useApp();
  return (
    <Card className="wide tile" width={width} label={tile.name} onPress={onPress} onReached={onReached && tile.face ? () => onReached(tile.face!) : undefined}>
      <Img src={tile.face ? backdrop(app.emby, tile.face, 640) ?? wide(app.emby, tile.face) : null} className="art" />
      <div className="over" style={{ height: width * 9 / 16 }}>
        <i className="shade full" />
        <div className="foot"><b dir="auto">{tile.name}</b>{tile.count != null && <small>{titlesIn(tile.count)}</small>}</div>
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

export function Row({ title, note, children, onAll, height }: { title: string; note?: string; children: ReactNode; onAll?: () => void; height?: number }) {
  return (
    <section className="row" data-stop="24">
      <h2><span dir="auto">{title}</span>{note && <small>{note}</small>}</h2>
      <div className="frame" style={height ? { height } : undefined}>
        <div className="track" data-row="" data-track="80">
          {children}
          {onAll && <button type="button" tabIndex={-1} data-f="" className="all" aria-label={t.all} onClick={onAll}><Icon name="caret-left" size={34} /></button>}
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

export { count };
