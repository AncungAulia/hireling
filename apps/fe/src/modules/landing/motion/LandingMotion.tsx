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
  EASE_IN_OUT,
  EASE_OUT,
  isHeaderPill,
  isPastReveal,
  parallaxRange,
} from "@/lib/motion";

gsap.registerPlugin(ScrollTrigger, CustomEase);
const OUT = CustomEase.create("hl-out", `M0,0 C${EASE_OUT} 1,1`);
const IN_OUT = CustomEase.create("hl-in-out", `M0,0 C${EASE_IN_OUT} 1,1`);

const all = <T extends Element = HTMLElement>(sel: string, root: ParentNode = document) =>
  Array.from(root.querySelectorAll<T>(sel));

/** True when the element is visible on screen now (display: none parents report a zero box). */
const shown = (el: Element) => el.getClientRects().length > 0;

/**
 * The landing's motion, driven by data attributes in the section markup:
 * - `data-hero`: the page-load sequence (heading words, `data-hero-in` text, `data-hero-card` cards).
 * - `data-words`: heading words rise from behind a mask.
 * - `data-reveal`: fades in with a 30 px rise the first time it enters.
 * - `data-fill`: words brighten one by one while the block scrolls through.
 * - `data-clip`: opens with a scrubbed clip-path.
 * - `data-grow`: collateral pillars grow from their base, scrubbed.
 * - `data-draw`: the hire path is drawn as the section scrolls.
 * - `data-parallax="n"`: a decorative layer drifts n px either way.
 * Everything sits inside `prefers-reduced-motion: no-preference`; with reduced motion content
 * simply shows. Blocks already past their trigger on load show at once.
 */
export function LandingMotion() {
  useEffect(() => {
    const root = document.documentElement;
    const header = document.querySelector<HTMLElement>("[data-header]");
    const onScroll = () => header?.toggleAttribute("data-scrolled", isHeaderPill(window.scrollY));
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });

    const mm = gsap.matchMedia();
    mm.add("(prefers-reduced-motion: no-preference)", () => {
      const lenis = new Lenis({ anchors: { offset: -88 } });
      lenis.on("scroll", ScrollTrigger.update);
      const tick = (time: number) => lenis.raf(time * 1000);
      gsap.ticker.add(tick);
      gsap.ticker.lagSmoothing(0);

      const vh = window.innerHeight;
      const past = (el: Element) => isPastReveal(el.getBoundingClientRect().top, vh);

      // Hero: once per visit, on load.
      const hero = document.querySelector("[data-hero]");
      if (hero) {
        gsap
          .timeline({ defaults: { ease: OUT } })
          .from(all("[data-word]", hero), { yPercent: 110, duration: 1.1, stagger: 0.06 })
          .from(
            all("[data-hero-in]", hero),
            { y: 24, opacity: 0, duration: 0.9, stagger: 0.1 },
            0.35,
          )
          .from(
            all("[data-hero-card]", hero),
            { y: 120, opacity: 0, duration: 1.4, stagger: 0.08 },
            0.45,
          );
        all("[data-hero-card]", hero).forEach((card, i) =>
          // fromTo with immediateRender off, so it does not record the entrance's start offset.
          gsap.fromTo(
            card,
            { y: 0 },
            {
              y: -40 - i * 12,
              ease: "none",
              immediateRender: false,
              scrollTrigger: { trigger: hero, start: "top top", end: "bottom top", scrub: true },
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
          duration: 0.9,
          ease: OUT,
          stagger: 0.05,
          scrollTrigger: { trigger: group, start: "top 85%", once: true },
        });
      });

      all("[data-reveal]").forEach((el) => {
        if (past(el)) return;
        gsap.from(el, {
          y: 30,
          opacity: 0,
          duration: 0.8,
          ease: OUT,
          clearProps: "transform,opacity",
          scrollTrigger: { trigger: el, start: "top 85%", once: true },
        });
      });

      all("[data-fill]").forEach((el) => {
        gsap.fromTo(
          all("[data-fill-word]", el),
          { opacity: 0.25 },
          {
            opacity: 1,
            ease: "none",
            stagger: 0.1,
            scrollTrigger: { trigger: el, start: "top 85%", end: "top 45%", scrub: true },
          },
        );
      });

      all("[data-clip]").forEach((el) => {
        gsap.fromTo(
          el,
          { clipPath: "inset(14% 14% 14% 14% round 24px)" },
          {
            clipPath: "inset(0% 0% 0% 0% round 0px)",
            ease: "none",
            scrollTrigger: { trigger: el, start: "top 95%", end: "top 45%", scrub: true },
          },
        );
      });

      const pillars = all("[data-grow]");
      if (pillars.length) {
        gsap.fromTo(
          pillars,
          { scaleY: 0.08 },
          {
            scaleY: 1,
            ease: IN_OUT,
            stagger: 0.12,
            scrollTrigger: {
              trigger: pillars[0].parentElement?.parentElement ?? pillars[0],
              start: "top 85%",
              end: "top 35%",
              scrub: true,
            },
          },
        );
      }

      all<SVGSVGElement>("[data-draw]").forEach((svg) => {
        if (!shown(svg)) return;
        gsap.fromTo(
          svg,
          { clipPath: drawStart(svg.dataset.draw as DrawDirection) },
          {
            clipPath: "inset(0% 0% 0% 0%)",
            ease: "none",
            scrollTrigger: {
              trigger: svg.closest("section") ?? svg,
              start: "top 60%",
              end: "bottom 90%",
              scrub: true,
            },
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
            ease: "none",
            scrollTrigger: {
              trigger: el.closest("section") ?? el,
              start: "top bottom",
              end: "bottom top",
              scrub: true,
            },
          },
        );
      });

      return () => {
        gsap.ticker.remove(tick);
        lenis.destroy();
      };
    });
    // Reduced motion, or the media query did not match: show everything.
    root.classList.remove("motion-pending");

    return () => {
      window.removeEventListener("scroll", onScroll);
      mm.revert();
    };
  }, []);

  return null;
}
