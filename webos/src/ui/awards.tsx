/** The awards: their shapes, drawn for this app, and the card that opens the titles that won them. */
import { useApp } from "../app";
import { poster } from "../emby/api";
import { inLine } from "../language";
import type { Award } from "../winners";
import { awardName, t } from "../words";
import { Card, Img } from "./parts";
import type { Awarded } from "../library";
import drawn from "./awardShapes.json";

const SHAPES = drawn as unknown as Record<string, [path: string, opacity: number, holes: number][]>;
/** What's shown for each kind, in this order. */
export const AWARDS_OF = { movies: ["oscar", "bafta", "globe", "critics", "palm"], series: ["emmy", "globeTv"] } as Record<"movies" | "series", Award[]>;

function Shape({ name, size, turned }: { name: string; size: number; turned?: boolean }) {
  const laurel = name === "laurel";
  return (
    <svg className={turned ? "turned" : undefined} width={laurel ? size / 2 : size} height={size} viewBox={laurel ? "1 0 32 64" : "0 0 64 64"} aria-hidden="true">
      {(SHAPES[name] ?? SHAPES.globe).map(([path, opacity, holes], at) => <path key={at} d={path} opacity={opacity} fillRule={holes ? "evenodd" : "nonzero"} />)}
    </svg>
  );
}

/** The gold the shapes are filled with. It's in the page once. */
export const AwardGold = () => (
  <svg className="awardgold" width="0" height="0" aria-hidden="true">
    <defs><linearGradient id="awardgold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#F6DA9C" /><stop offset=".55" stopColor="#E0B25C" /><stop offset="1" stopColor="#A8772B" /></linearGradient></defs>
  </svg>
);

export const AwardShapes = ({ awards, size }: { awards: Award[]; size: number }) => <span className="awards">{awards.map(name => <Shape key={name} name={name} size={size} />)}</span>;

/** What a title won, in words. */
export const awardNames = (awards: Award[]) => inLine(...awards.map(awardName));

export const awardsTitle = (kind: keyof typeof AWARDS_OF, between = " / ") => (kind === "movies" ? t.awardMovies : t.awardSeries).replace("/", between);

export function AwardsCard({ kind, awarded, onReached, onPress }: { kind: keyof typeof AWARDS_OF; awarded: Awarded; onReached?: () => void; onPress: () => void }) {
  const app = useApp(), title = awardsTitle(kind).split(" / ");
  return (
    <Card className="awardcard" width={806} label={title.join(" ")} onPress={onPress} onReached={onReached}>
      <div className="text">
        <div className="head"><Shape name="laurel" size={108} /><b>{title[0]}<br />{title[1]}</b><Shape name="laurel" size={108} turned /></div>
        <AwardShapes awards={AWARDS_OF[kind]} size={62} />
      </div>
      <div className="fan">{awarded.items.slice(0, 3).map(item => <Img key={item.Id} className="art" src={poster(app.emby, item, 300)} />)}</div>
    </Card>
  );
}
