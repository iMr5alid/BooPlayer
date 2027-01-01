import { useCallback, useEffect, useRef, useState } from "react";
import { useApp } from "../app";
import { poster } from "../emby/api";
import type { Item } from "../emby/types";
import { useStart } from "../ui/focus";
import { Empty, PosterCard, Spinner } from "../ui/parts";
import { t } from "../words";
import { Page } from "./Page";

const ACROSS = 8, LINE = 372, AROUND = 3;

/**
 * Posters in lines, read a page at a time. Only the lines around the remote are
 * there, so a library of thousands costs what a small one does.
 */
export function Grid({ title, load, head, note, start = "posters" }: {
  title: string; load: (start: number) => Promise<Item[]>; head?: React.ReactNode; note?: (item: Item) => React.ReactNode; start?: "posters" | "head";
}) {
  const app = useApp();
  const [items, setItems] = useState<Item[]>([]), [state, setState] = useState<"loading" | "more" | "end" | "failed">("loading");
  const [line, setLine] = useState(0), [art, setArt] = useState<string | null>(null);
  const reading = useRef(false), turn = useRef(0), posters = useRef<HTMLDivElement>(null), above = useRef<HTMLDivElement>(null);
  useStart(start === "head" ? above : posters, items.length > 0);

  const read = useCallback(async (start: number) => {
    if (reading.current) return;
    reading.current = true;
    const mine = turn.current;
    try {
      const more = await load(start);
      if (mine !== turn.current) return;
      setItems(old => {
        const known = new Set(start ? old.map(item => item.Id) : []);
        return [...(start ? old : []), ...more.filter(item => !known.has(item.Id))];
      });
      setState(more.length ? "more" : "end");
    } catch (error) {
      console.warn("[BooPlayer]", error);
      if (mine === turn.current) setState("failed");
    } finally {
      if (mine === turn.current) reading.current = false;
    }
  }, [load]);
  useEffect(() => {
    turn.current += 1;
    reading.current = false;
    setItems([]); setLine(0); setState("loading");
    void read(0);
    return () => { turn.current += 1; };
  }, [read]);

  const lines = Math.ceil(items.length / ACROSS);
  useEffect(() => { if (state === "more" && line > lines - 5) void read(items.length); }, [items.length, line, lines, read, state]);

  return (
    <Page title={title} art={art}>
      <div ref={above}>{head}</div>
      {state === "loading" ? <Spinner /> : !items.length ? <Empty words={state === "failed" ? t.loadFailed : t.nothing} onAgain={state === "failed" ? () => void read(0) : undefined} /> : (
        <div ref={posters} className="grid" style={{ height: lines * LINE + 60 }}>
          {Array.from({ length: lines }, (_, at) => Math.abs(at - line) <= AROUND && (
            <div key={at} className="gridline" data-row="near" data-stop="200" style={{ top: at * LINE }}>
              {items.slice(at * ACROSS, (at + 1) * ACROSS).map((item, across) => (
                <PosterCard key={item.Id} item={item} first={start === "posters" && at + across === 0} note={note?.(item)} onReached={reached => { setLine(at); setArt(poster(app.emby, reached, 64)); }} />
              ))}
            </div>
          ))}
        </div>
      )}
    </Page>
  );
}
