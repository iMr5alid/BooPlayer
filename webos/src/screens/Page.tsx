import { useEffect, useRef, type ReactNode } from "react";
import { isLight, useSettings } from "../store";
import { Ambient } from "../ui/parts";

/** A page that moves under the remote, over the blurred picture of what it's on. */
export function Page({ children, art = null, behind, onMoved, title, className }: {
  children: ReactNode; art?: string | null; behind?: ReactNode; onMoved?: (to: number) => void; title?: string; className?: string;
}) {
  const ref = useRef<HTMLDivElement>(null), latest = useRef(onMoved), light = isLight(useSettings());
  latest.current = onMoved;
  useEffect(() => {
    const node = ref.current;
    if (!node) return;
    const moved = (event: Event) => latest.current?.((event as CustomEvent<number>).detail);
    node.addEventListener("moved", moved);
    return () => node.removeEventListener("moved", moved);
  }, []);
  return (
    <>
      {/* The one thing that fills the screen under the rows, and what a TV that falls behind gains the most without. */}
      {!light && <Ambient src={art} />}
      {behind}
      <div className="view">
        <div className={`page ${className ?? ""}${light ? " light" : ""}`} data-page="" ref={ref}>
          {title != null && <h1 className="title" dir="auto">{title}</h1>}
          {children}
        </div>
      </div>
    </>
  );
}
