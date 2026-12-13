"use client";

import { gsap } from "gsap";
import { CustomEase } from "gsap/CustomEase";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import Lenis from "lenis";
import "lenis/dist/lenis.css";
import { useEffect } from "react";
import {
  type DrawDirection,
  drawStart,
  EASE_OUT,
  isHeaderPill,
  isPastReveal,
  parallaxRange,
} from "@/lib/motion";
import { INTRO_DONE } from "../intro/events";

gsap.registerPlugin(ScrollTrigger, CustomEase);

/** Where scroll reveals start: as soon as the top of the block is on screen (#132). */
const REVEAL_START = "top 95%";
/** Reveal length: short enough that a thumb flick does not outrun it (#132). */
const REVEAL_S = 0.5;

/** Space kept above a section when a link scrolls to it, for the fixed header. */
const HEADER_OFFSET = 88;
/** Set by the boot script in the root layout when the address named a section. */
const SCROLL_TO_KEY = "hireling:scroll-to";
const OUT = CustomEase.create("hl-out", `M0,0 C${EASE_OUT} 1,1`);

const all = <T extends Element = HTMLElement>(sel: string, root: ParentNode = document) =>
  Array.from(root.querySelectorAll<T>(sel));

/** True when the element is visible on screen now (display: none parents report a zero box). */
const shown = (el: Element) => el.getClientRects().length > 0;

/**
 * The landing's motion, driven by data attributes in the section markup:
 * - `data-hero`: the page-load sequence (heading words, `data-hero-in` text, `data-hero-card` cards).
 * - `data-words`: heading words rise from behind a mask.
 * - `data-reveal`: fades in with a short rise as soon as it enters.
 * - `data-clip`: opens once with a clip-path when it comes into view (fine pointer only).
 * - `data-grow`: collateral pillars rise from their base once, when they come into view (fine
 *   pointer only).
 * - `data-draw`: the hire path draws itself once when its section comes into view (fine pointer
 *   only).
 * - `data-parallax="n"`: a decorative layer drifts n px either way.
 * Everything sits inside `prefers-reduced-motion: no-preference`; with reduced motion content
 * simply shows. Blocks already past their trigger on load show at once.
 *
 * On a touch screen (`pointer: coarse`, #132) a flick outruns long reveals, and clip-path is not
 * reliably composited, so each frame repaints: the clip-path reveals are skipped (the content just
 * shows) and the hero cards do not wait for the intro, so the largest image paints on load.
 */
export function LandingMotion() {
  useEffect(() => {
    const root = document.documentElement;
    const header = document.querySelector<HTMLElement>("[data-header]");
    const onScroll = () => header?.toggleAttribute("data-scrolled", isHeaderPill(window.scrollY));
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });

    // In-page links (#section) scroll to their section without writing the hash into the
    // address. Lenis glides there when it runs; with reduced motion the page jumps.
    let smooth: Lenis | null = null;
    const onClick = (event: MouseEvent) => {
      const link = (event.target as Element | null)?.closest<HTMLAnchorElement>('a[href^="#"]');
      if (!link || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey)
        return;
      const id = link.getAttribute("href")?.slice(1) ?? "";
      const target = id === "top" ? 0 : document.getElementById(id);
      if (target === null) return;
      event.preventDefault();
      if (smooth) {
        smooth.scrollTo(target, { offset: -HEADER_OFFSET });
      } else {
        const top =
          target === 0 ? 0 : target.getBoundingClientRect().top + window.scrollY - HEADER_OFFSET;
        window.scrollTo(0, top);
      }
    };
    document.addEventListener("click", onClick);

    // Arrived through "/#section" (e.g. from the 404 page): the boot script stripped the hash and
    // left the id here. Jump there before the motion is set up, so sections above it show at once.
    let target: string | null = null;
    try {
      target = sessionStorage.getItem(SCROLL_TO_KEY);
      sessionStorage.removeItem(SCROLL_TO_KEY);
    } catch {
      // Storage blocked: the page simply starts at the top.
    }
    const section = target ? document.getElementById(target) : null;
    if (section) {
      window.scrollTo(0, section.getBoundingClientRect().top + window.scrollY - HEADER_OFFSET);
      onScroll();
    }

    const mm = gsap.matchMedia();
    mm.add("(prefers-reduced-motion: no-preference)", () => {
      const lenis = new Lenis({
        // A longer glide than the default (lerp 0.1), close to the Qredit reference (about 600 ms
        // to settle 90% of a wheel step, measured).
        lerp: 0.07,
      });
      smooth = lenis;
      // Lenis keeps its own scroll target; put it on the section too, or it glides there from 0.
      if (section)
        lenis.scrollTo(section, { offset: -HEADER_OFFSET, immediate: true, force: true });
      lenis.on("scroll", ScrollTrigger.update);
      const tick = (time: number) => lenis.raf(time * 1000);
      // Prioritized: Lenis scrolls before GSAP writes this frame's transforms. Scrolling after
      // them forced a style recalculation on every frame (#119).
      gsap.ticker.add(tick, false, true);
      gsap.ticker.lagSmoothing(0);

      const vh = window.innerHeight;
      const coarse = window.matchMedia("(pointer: coarse)").matches;
      const past = (el: Element) => isPastReveal(el.getBoundingClientRect().top, vh);

      // Hero: once per visit, on load.
      const hero = document.querySelector("[data-hero]");
      if (hero) {
        // When an intro is playing (data-intro on <html>), the hero waits for its end.
        const waiting = root.dataset.intro === "playing";
        // On touch screens the cards are not part of the entrance: they show on load, under the
        // intro, so the largest image paints without waiting for it (#132).
        const cards = coarse ? [] : all("[data-hero-card]", hero);
        const heroIn = gsap
          .timeline({ defaults: { ease: OUT }, paused: waiting })
          .from(all("[data-word]", hero), { yPercent: 110, duration: 1.1, stagger: 0.06 })
          .from(
            all("[data-hero-in]", hero),
            { y: 24, opacity: 0, duration: 0.9, stagger: 0.1 },
            0.35,
          )
          .from(cards, { y: 120, opacity: 0, duration: 1.4, stagger: 0.08 }, 0.45);
        if (waiting) {
          window.addEventListener(INTRO_DONE, () => heroIn.play(), { once: true });
        }
        all("[data-hero-card]", hero).forEach((card, i) =>
          // fromTo with immediateRender off, so it does not record the entrance's start offset.
          gsap.fromTo(
            card,
            { y: 0 },
            {
              y: -40 - i * 12,
              ease: "none",
              immediateRender: false,
              scrollTrigger: { trigger: hero, start: "top top", end: "bottom top", scrub: 1.2 },
            },
          ),
        );
      }
      root.classList.remove("motion-pending");

      // Headings outside the hero.
      all("[data-words]").forEach((group) => {
        if (hero?.contains(group) || past(group)) return;
        gsap.from(all("[data-word]", group), {
          yPercent: 110,
          duration: 0.6,
          ease: OUT,
          stagger: 0.04,
          scrollTrigger: { trigger: group, start: REVEAL_START, once: true },
        });
      });

      all("[data-reveal]").forEach((el) => {
        if (past(el)) return;
        gsap.from(el, {
          y: 16,
          opacity: 0,
          duration: REVEAL_S,
          ease: OUT,
          clearProps: "transform,opacity",
          scrollTrigger: { trigger: el, start: REVEAL_START, once: true },
        });
      });

      // The coin image opens once, in time, when it comes into view.
      all("[data-clip]").forEach((el) => {
        if (coarse || past(el)) return;
        gsap.fromTo(
          el,
          { clipPath: "inset(14% 14% 14% 14% round 24px)" },
          {
            clipPath: "inset(0% 0% 0% 0% round 0px)",
            duration: 1.6,
            ease: OUT,
            clearProps: "clipPath",
            scrollTrigger: { trigger: el, start: "top 80%", once: true },
          },
        );
      });

      // Pillars rise from their base once, in time rather than tied to the scroll, so they do not
      // follow a fast flick. A clip-path reveal keeps their corners and fill undistorted.
      const pillars = all("[data-grow]");
      if (!coarse && pillars.length && !past(pillars[0])) {
        gsap.fromTo(
          pillars,
          { clipPath: "inset(100% 0% 0% 0%)" },
          {
            clipPath: "inset(0% 0% 0% 0%)",
            duration: 1.6,
            ease: OUT,
            stagger: 0.18,
            clearProps: "clipPath",
            scrollTrigger: {
              trigger: pillars[0].parentElement?.parentElement ?? pillars[0],
              start: "top 75%",
              once: true,
            },
          },
        );
      }

      // The hire path draws itself once, in time, when its section comes into view.
      all<SVGSVGElement>("[data-draw]").forEach((svg) => {
        if (coarse || !shown(svg)) return;
        const section = svg.closest("section") ?? svg;
        if (past(section)) return;
        gsap.fromTo(
          svg,
          { clipPath: drawStart(svg.dataset.draw as DrawDirection) },
          {
            clipPath: "inset(0% 0% 0% 0%)",
            duration: 2.4,
            ease: OUT,
            delay: 0.3,
            clearProps: "clipPath",
            scrollTrigger: { trigger: section, start: "top 45%", once: true },
          },
        );
      });

      all("[data-parallax]").forEach((el) => {
        if (hero?.contains(el) && el.hasAttribute("data-hero-card")) return;
        const [from, to] = parallaxRange(Number(el.dataset.parallax) || 30);
        gsap.fromTo(
          el,
          { y: from },
          {
            y: to,
            ease: OUT,
            scrollTrigger: {
              trigger: el.closest("section") ?? el,
              start: "top bottom",
              end: "bottom top",
              scrub: 1.2,
            },
          },
        );
      });

      return () => {
        gsap.ticker.remove(tick);
        smooth = null;
        lenis.destroy();
      };
    });
    // Reduced motion, or the media query did not match: show everything.
    root.classList.remove("motion-pending");

    return () => {
      document.removeEventListener("click", onClick);
      window.removeEventListener("scroll", onScroll);
      mm.revert();
    };
  }, []);

  return null;
}
