"use client";

import { gsap } from "gsap";
import { CustomEase } from "gsap/CustomEase";
import { MorphSVGPlugin } from "gsap/MorphSVGPlugin";
import { useLayoutEffect, useRef, useState } from "react";
import { EASE_OUT } from "@/lib/motion";
import { INTRO_DONE } from "./events";

gsap.registerPlugin(CustomEase, MorphSVGPlugin);
const OUT = CustomEase.create("hl-intro-out", `M0,0 C${EASE_OUT} 1,1`);

// The Hireling mark (design/logo/hireling-mark.svg): two coins joined by one band.
const BAND =
  "M0 105V75A30 30 0 0 1 30 45H86A4 4 0 0 0 90 41V15A15 15 0 0 1 120 15V45A30 30 0 0 1 90 75H34A4 4 0 0 0 30 79V105A15 15 0 0 1 0 105Z";
// One round coin, as a path, which the band grows out of.
const COIN = "M20 60A40 40 0 1 1 100 60A40 40 0 1 1 20 60Z";
const WORD = "Hireling";
/** Vertical strips the dark splits into on the way out. */
const STRIPS = 44;

/**
 * The intro, on every load. A round coin swells in and reshapes into the Hireling mark,
 * "Hireling" rises letter by letter, then the dark splits into the hero's flutes, which thin out
 * from the centre while the hero's own entrance plays behind them.
 *
 * The overlay is in the static HTML, so nothing flashes before it. An inline script in the root
 * layout sets <html data-intro="playing"> (page does not scroll, hero entrance waits for
 * INTRO_DONE), or "skip" when motion is reduced; with "skip", or without JavaScript, the overlay is
 * hidden by CSS. Click or any key skips it.
 */
export function Intro() {
  const root = useRef<HTMLDivElement>(null);
  const [gone, setGone] = useState(false);

  useLayoutEffect(() => {
    const html = document.documentElement;
    const finish = () => {
      delete html.dataset.intro;
      setGone(true);
    };
    const el = root.current;
    if (html.dataset.intro !== "playing" || !el) {
      finish();
      return;
    }
    const q = gsap.utils.selector(el);

    const ctx = gsap.context(() => {
      const tl = gsap.timeline({ defaults: { ease: OUT }, onComplete: finish });
      tl.fromTo(
        q("[data-band]"),
        { scale: 0.6, opacity: 0, transformOrigin: "50% 50%" },
        { scale: 1, opacity: 1, duration: 0.7 },
      )
        .to(q("[data-band]"), { morphSVG: BAND, duration: 1 }, "+=0.1")
        .fromTo(
          q("[data-dot]"),
          { opacity: 0, scale: 0.6, transformOrigin: "50% 50%" },
          { opacity: 1, scale: 1, duration: 0.5, stagger: 0.1 },
          "-=0.45",
        )
        .fromTo(
          q("[data-letter]"),
          { yPercent: 110, opacity: 1 },
          { yPercent: 0, duration: 0.7, stagger: 0.035 },
          "-=0.35",
        )
        .addLabel("out", "+=0.45")
        .add(() => window.dispatchEvent(new Event(INTRO_DONE)), "out")
        .set(q("[data-curtain]"), { opacity: 0 }, "out")
        .set(q("[data-strips]"), { opacity: 1 }, "out")
        .to(q("[data-group]"), { opacity: 0, scale: 0.96, duration: 0.5 }, "out")
        .to(
          q("[data-strip]"),
          { scaleX: 0, duration: 0.9, stagger: { each: 0.012, from: "center" } },
          "out+=0.1",
        );

      const skip = () => tl.progress(1);
      window.addEventListener("keydown", skip, { once: true });
      el.addEventListener("pointerdown", skip, { once: true });
    }, el);

    return () => ctx.revert();
  }, []);

  if (gone) return null;

  return (
    <div ref={root} className="intro fixed inset-0 z-60 text-(--hero-ink)" aria-hidden>
      <div data-curtain className="absolute inset-0 bg-(--hero-base)" />
      <div data-strips className="absolute inset-0 flex opacity-0">
        {Array.from({ length: STRIPS }, (_, i) => (
          // Each strip overlaps the next by a pixel, so no hairline shows between them.
          <span key={i} data-strip className="-mr-px h-full flex-1 bg-(--hero-base)" />
        ))}
      </div>
      <div className="absolute inset-0 flex items-center justify-center">
        <div data-group className="flex items-center gap-5 md:gap-8">
          <svg
            viewBox="0 0 120 120"
            className="size-16 overflow-visible md:size-24"
            fill="currentColor"
          >
            {/* Start states are in the markup, so the first paint already matches the timeline. */}
            <path data-band d={COIN} opacity="0" />
            <circle data-dot cx="15" cy="15" r="15" opacity="0" />
            <circle data-dot cx="105" cy="105" r="15" opacity="0" />
          </svg>
          <span className="flex text-5xl leading-none font-medium md:text-[4.5rem]">
            {WORD.split("").map((letter, i) => (
              <span key={i} className="inline-block overflow-hidden pb-[0.12em]">
                <span data-letter className="inline-block opacity-0">
                  {letter}
                </span>
              </span>
            ))}
          </span>
        </div>
      </div>
    </div>
  );
}
