"use client";

import { useEffect, useRef, useState } from "react";
import { scrollThumb } from "@/lib/motion";
import { cn } from "@/lib/utils";

/** How long the indicator stays after the last scroll. */
const SILENT_MS = 900;

/**
 * A slim scroll indicator on the right edge, in place of the native scrollbar (hidden in
 * globals.css). It shows while the page scrolls and fades out shortly after; with reduced motion
 * it stays on. Decorative: keyboard and wheel scrolling are unchanged.
 */
export function ScrollIndicator() {
  const track = useRef<HTMLDivElement>(null);
  const thumb = useRef<HTMLDivElement>(null);
  const [visible, setVisible] = useState(false);
  const [scrollable, setScrollable] = useState(false);
  const [still, setStill] = useState(false);

  useEffect(() => {
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)");
    const syncReduce = () => setStill(reduce.matches);
    syncReduce();
    reduce.addEventListener("change", syncReduce);

    let timer: number | undefined;
    const measure = () => {
      const page = document.documentElement.scrollHeight;
      setScrollable(page - window.innerHeight > 4);
      const t = track.current;
      const th = thumb.current;
      if (!t || !th) return;
      const { height, offset } = scrollThumb(
        window.scrollY,
        window.innerHeight,
        page,
        t.clientHeight,
      );
      th.style.height = `${height}px`;
      th.style.transform = `translateY(${offset.toFixed(2)}px)`;
    };
    const onScroll = () => {
      measure();
      setVisible(true);
      window.clearTimeout(timer);
      timer = window.setTimeout(() => setVisible(false), SILENT_MS);
    };

    const first = requestAnimationFrame(measure);
    window.addEventListener("scroll", onScroll, { passive: true });
    window.addEventListener("resize", measure);
    const observer = new ResizeObserver(measure);
    observer.observe(document.documentElement);
    return () => {
      cancelAnimationFrame(first);
      window.clearTimeout(timer);
      reduce.removeEventListener("change", syncReduce);
      window.removeEventListener("scroll", onScroll);
      window.removeEventListener("resize", measure);
      observer.disconnect();
    };
  }, []);

  return (
    <div
      ref={track}
      aria-hidden
      className={cn(
        "pointer-events-none fixed top-1/2 right-2 z-40 h-[26vh] max-h-60 min-h-35 w-[5px] -translate-y-1/2 rounded-full bg-(--text-strong)/12 transition-opacity duration-300 ease-out md:right-3",
        scrollable && (still || visible) ? "opacity-100" : "opacity-0",
      )}
    >
      <div ref={thumb} className="w-full rounded-full bg-(--text-strong)/70" />
    </div>
  );
}
