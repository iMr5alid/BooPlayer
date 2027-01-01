/** The list that comes in from the side to pick one thing. */
import { useEffect, useRef, useState } from "react";
import { focusIn, KEY, useKeys, useScope } from "./focus";
import { Icon, type IconName } from "./Icon";
import { t } from "../words";

export type Option<T> = { value: T; label: string; note?: string; icon?: IconName; /** The note goes under the label. */ tall?: boolean };
type Ask = { title: string; about?: string; options: Option<unknown>[]; current: unknown; answer: (value: unknown) => void };

let show: ((ask: Ask | null) => void) | null = null;

/** Asks for one of `options`. Null when it was closed. */
export function choose<T>(title: string, options: Option<T>[], current?: T, about?: string): Promise<T | null> {
  return new Promise(resolve => {
    if (!show) return resolve(null);
    show({ title, about, options, current, answer: value => resolve(value as T | null) });
  });
}

/** Asks for a quality, and once more for one under the original: 0 is the original. Null when nothing was picked. */
export async function chooseQuality(title: string, options: Option<number>[], current: number): Promise<number | null> {
  const value = await choose(title, options, current);
  // Going back up isn't a loss.
  if (!value || value === current || current > 0 && value > current) return value;
  const sure = await choose(t.qualityWarn, [{ value: false, label: t.qualityKeep }, { value: true, label: t.qualityIgnore }], false, t.qualityWarnNote);
  return sure == null ? null : sure ? value : 0;
}

export const sheetOpen = { current: false };

export function SheetHost() {
  const [ask, setAsk] = useState<Ask | null>(null);
  useEffect(() => { show = setAsk; return () => { show = null; }; }, []);
  sheetOpen.current = ask != null;
  return ask && <Sheet key={ask.title} ask={ask} close={value => { setAsk(null); ask.answer(value); }} />;
}

function Sheet({ ask, close }: { ask: Ask; close: (value: unknown) => void }) {
  const ref = useRef<HTMLDivElement>(null);
  useScope(ref);
  useEffect(() => { focusIn(ref.current); }, []);
  useKeys(key => {
    if (key === KEY.back) { close(null); return true; }
    if (key === KEY.left || key === KEY.right) return true;
  });
  return (
    <div className="sheetback" onClick={event => { if (event.target === event.currentTarget) close(null); }}>
      <div className="sheet" ref={ref} data-scope="" role="dialog" aria-label={ask.title}>
        <h2 dir="auto">{ask.title}</h2>
        {ask.about && <p dir="auto">{ask.about}</p>}
        <div className="view"><div data-page="" className="options">
          {ask.options.map((option, at) => (
            <div key={at} data-row="">
              <button type="button" tabIndex={-1} data-f={option.value === ask.current ? "first" : ""} className={`option${option.value === ask.current ? " on" : ""}${option.tall ? " tall" : ""}`} onClick={() => close(option.value)}>
                {option.icon && <Icon name={option.icon} size={32} />}
                <span dir="auto">{option.label}</span>
                {option.note && <small dir="auto">{option.note}</small>}
                {option.value === ask.current && <Icon name="check" size={28} className="tick" />}
              </button>
            </div>
          ))}
        </div></div>
      </div>
    </div>
  );
}
