"use client";

import { gsap } from "gsap";
import { CustomEase } from "gsap/CustomEase";
import { DrawSVGPlugin } from "gsap/DrawSVGPlugin";
import { MorphSVGPlugin } from "gsap/MorphSVGPlugin";
import Image from "next/image";
import { useLayoutEffect, useRef } from "react";
import { EASE_OUT } from "@/lib/motion";
import { INTRO_DONE } from "./events";

gsap.registerPlugin(CustomEase, DrawSVGPlugin, MorphSVGPlugin);
const OUT = CustomEase.create("hl-intro-out", `M0,0 C${EASE_OUT} 1,1`);

export type IntroVariant = "coins" | "morph" | "draw";

// The Hireling mark (design/logo/hireling-mark.svg): two coins joined by one band.
const BAND =
  "M0 105V75A30 30 0 0 1 30 45H86A4 4 0 0 0 90 41V15A15 15 0 0 1 120 15V45A30 30 0 0 1 90 75H34A4 4 0 0 0 30 79V105A15 15 0 0 1 0 105Z";
// A single round coin, as a path, for the morph variant.
const COIN = "M20 60A40 40 0 1 1 100 60A40 40 0 1 1 20 60Z";
const WORD = "Hireling";
const COIN_IMG = "/assets/coin-front-clean.webp";

/**
 * A once-per-visit intro: the Hireling mark forms in one of three ways, flies into the header
 * logo's place, and the dark curtain lifts onto the hero. Click or any key skips it. With reduced
 * motion it does not play. While it plays, <html data-intro="playing"> holds the hero's own
 * entrance (LandingMotion) until INTRO_DONE.
 */
export function Intro({ variant, onDone }: { variant: IntroVariant; onDone: () => void }) {
  const root = useRef<HTMLDivElement>(null);

  useLayoutEffect(() => {
    const html = document.documentElement;
    const finish = () => {
      delete html.dataset.intro;
      onDone();
    };
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      finish();
      window.dispatchEvent(new Event(INTRO_DONE));
      return;
    }
    html.dataset.intro = "playing";
    const el = root.current;
    if (!el) return;
    const q = gsap.utils.selector(el);

    const ctx = gsap.context(() => {
      const tl = gsap.timeline({ defaults: { ease: OUT }, onComplete: finish });
      tl.set(q("[data-letter]"), { yPercent: 110 });

      if (variant === "coins") {
        // Two glass coins drift in from opposite corners and settle into the mark's dots, then
        // the band is drawn between them.
        tl.set(q("[data-dot], [data-band]"), { opacity: 0 })
          .fromTo(
            q("[data-coin='a']"),
            { x: -window.innerWidth * 0.35, y: -window.innerHeight * 0.3, scale: 5, rotate: -40 },
            { x: 0, y: 0, scale: 1, rotate: 0, duration: 1.2 },
          )
          .fromTo(
            q("[data-coin='b']"),
            { x: window.innerWidth * 0.35, y: window.innerHeight * 0.3, scale: 5, rotate: 40 },
            { x: 0, y: 0, scale: 1, rotate: 0, duration: 1.2 },
            "<",
          )
          .to(q("[data-dot]"), { opacity: 1, duration: 0.25 }, "-=0.2")
          .to(q("[data-coin]"), { opacity: 0, duration: 0.25 }, "<")
          .fromTo(
            q("[data-band]"),
            { opacity: 1, clipPath: "inset(0% 100% 0% 0%)" },
            { clipPath: "inset(0% 0% 0% 0%)", duration: 0.7 },
            "-=0.1",
          );
      } else if (variant === "morph") {
        // One round coin swells in, then reshapes into the band while the two dots appear.
        tl.set(q("[data-coin]"), { opacity: 0 })
          .set(q("[data-band]"), { morphSVG: COIN })
          .set(q("[data-dot]"), { opacity: 0, scale: 0.6, transformOrigin: "50% 50%" })
          .fromTo(
            q("[data-band]"),
            { scale: 0.6, opacity: 0, transformOrigin: "50% 50%" },
            { scale: 1, opacity: 1, duration: 0.7 },
          )
          .to(q("[data-band]"), { morphSVG: BAND, duration: 1 }, "+=0.1")
          .to(q("[data-dot]"), { opacity: 1, scale: 1, duration: 0.5, stagger: 0.1 }, "-=0.45");
      } else {
        // The mark is drawn as an outline, then fills in.
        tl.set(q("[data-coin]"), { opacity: 0 })
          .set(q("[data-band], [data-dot]"), {
            fillOpacity: 0,
            stroke: "currentColor",
            strokeWidth: 1.5,
          })
          .fromTo(
            q("[data-band], [data-dot]"),
            { drawSVG: "0%" },
            { drawSVG: "100%", duration: 1.3, stagger: 0.12 },
          )
          .to(q("[data-band], [data-dot]"), { fillOpacity: 1, duration: 0.5 }, "-=0.2")
          .to(q("[data-band], [data-dot]"), { strokeWidth: 0, duration: 0.3 }, "<");
      }

      // The word rises letter by letter.
      tl.to(q("[data-letter]"), { yPercent: 0, duration: 0.7, stagger: 0.035 }, "-=0.35");

      // The mark flies into the header logo's place while the curtain lifts.
      tl.add(() => {
        const target = document.querySelector("[data-header] a[href='#top']");
        const group = q("[data-group]")[0] as HTMLElement | undefined;
        if (!target || !group) return;
        const from = group.getBoundingClientRect();
        const to = target.getBoundingClientRect();
        gsap.to(group, {
          x: to.left + to.width / 2 - (from.left + from.width / 2),
          y: to.top + to.height / 2 - (from.top + from.height / 2),
          scale: to.width / from.width,
          duration: 1,
          ease: OUT,
        });
        window.dispatchEvent(new Event(INTRO_DONE));
      }, "+=0.35");
      tl.to(q("[data-curtain]"), { clipPath: "inset(0% 0% 100% 0%)", duration: 1, ease: OUT }, "<");
      tl.to({}, { duration: 1 });

      const skip = () => tl.progress(1);
      window.addEventListener("keydown", skip, { once: true });
      el.addEventListener("pointerdown", skip, { once: true });
    }, el);

    return () => {
      ctx.revert();
      delete html.dataset.intro;
    };
  }, [variant, onDone]);

  return (
    <div ref={root} className="fixed inset-0 z-60 text-(--hero-ink)" aria-hidden>
      <div data-curtain className="absolute inset-0 bg-(--hero-base) [clip-path:inset(0%)]" />
      <div className="absolute inset-0 flex items-center justify-center">
        {/* Four times the header logo (24 px mark, 8 px gap, 18 px word), so it lands exactly. */}
        <div data-group className="flex items-center gap-8">
          <span className="relative size-24">
            <svg viewBox="0 0 120 120" className="size-full overflow-visible" fill="currentColor">
              <path data-band d={BAND} />
              <circle data-dot cx="15" cy="15" r="15" />
              <circle data-dot cx="105" cy="105" r="15" />
            </svg>
            <Image
              data-coin="a"
              src={COIN_IMG}
              alt=""
              width={256}
              height={256}
              className="absolute top-0 left-0 size-6 max-w-none"
            />
            <Image
              data-coin="b"
              src={COIN_IMG}
              alt=""
              width={256}
              height={256}
              className="absolute right-0 bottom-0 size-6 max-w-none"
            />
          </span>
          <span className="flex text-[4.5rem] leading-none font-medium">
            {WORD.split("").map((letter, i) => (
              <span key={i} className="inline-block overflow-hidden pb-[0.12em]">
                <span data-letter className="inline-block">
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
