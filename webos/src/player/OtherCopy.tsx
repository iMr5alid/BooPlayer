/**
 * Says what in a file the TV lacks, each with a red cross, and counts down to the version it can
 * play. Nothing plays when it's closed without a choice.
 */
import { useEffect, useRef, useState } from "react";
import { backdrop, type Emby } from "../emby/api";
import { focusIn, KEY, useKeys, useScope } from "../ui/focus";
import { Icon } from "../ui/Icon";
import { Button, Img } from "../ui/parts";
import { otherGo, otherMoving, otherThere, t } from "../words";
import type { Review } from "./otherCopy";

/** A moment to see what the page is about before it counts. */
const READING_MS = 1400, FROM = 3;

export function OtherCopy({ emby, review, onPlay, onClose }: { emby: Emby; review: Review; onPlay: (request: Review["request"]) => void; onClose: () => void }) {
  const ref = useRef<HTMLDivElement>(null), { other, missing } = review;
  const [counting, setCounting] = useState(other != null), [left, setLeft] = useState(FROM), [started, setStarted] = useState(false);
  useScope(ref);
  useEffect(() => { focusIn(ref.current); }, [counting]);
  useKeys(key => { if (key === KEY.back) { onClose(); return true; } });
  useEffect(() => {
    if (!counting || !other) return;
    const wait = window.setTimeout(() => {
      if (!started) return setStarted(true);
      if (left > 1) return setLeft(left - 1);
      onPlay(other.request);
    }, started ? 1000 : READING_MS);
    return () => window.clearTimeout(wait);
  }, [counting, left, onPlay, other, started]);
  return (
    <div className="othercopy" ref={ref} data-scope="">
      <div className="heroart"><Img src={backdrop(emby, review.request.item, 1920)} /><i /></div>
      <div className="inside">
        <h1>{t.otherTitle}</h1>
        {missing.map(one => <p key={one} className="lacks"><Icon name="x" size={46} /><bdi>{one}</bdi></p>)}
        <div className={`goes${other ? " there" : ""}`}>
          {counting && <div className="count"><svg viewBox="0 0 100 100"><circle cx="50" cy="50" r="45" /><circle cx="50" cy="50" r="45" pathLength="100" className={started ? "run" : ""} /></svg><b key={left}>{left}</b></div>}
          <span>{!other ? t.otherNone : counting ? otherMoving(other.quality) : otherThere(other.quality)}</span>
        </div>
        <div className="buttons" data-row="" data-edge="stay" key={String(counting)}>
          {other && <Button main first onPress={() => onPlay(other.request)}>{counting ? t.otherNow : otherGo(other.quality)}</Button>}
          {counting ? <Button onPress={() => setCounting(false)}>{t.cancel}</Button> : <>
            <Button first={!other} onPress={() => onPlay(review.request)}>{t.otherLower}</Button>
            <Button onPress={onClose}>{t.back}</Button>
          </>}
        </div>
      </div>
    </div>
  );
}
