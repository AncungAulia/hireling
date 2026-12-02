import { describe, expect, it } from "vitest";
import {
  drawStart,
  isHeaderPill,
  isPastReveal,
  parallaxRange,
  scrollThumb,
  splitWords,
} from "./motion";

describe("splitWords", () => {
  it("splits on any whitespace and drops empty parts", () => {
    expect(splitWords("  Trust travels.\n Far ")).toEqual(["Trust", "travels.", "Far"]);
  });
});

describe("isPastReveal", () => {
  it("is true above 85% of the viewport and false below it", () => {
    expect(isPastReveal(100, 1000)).toBe(true);
    expect(isPastReveal(849, 1000)).toBe(true);
    expect(isPastReveal(850, 1000)).toBe(false);
    expect(isPastReveal(2400, 1000)).toBe(false);
  });

  it("treats a block scrolled above the viewport as past", () => {
    expect(isPastReveal(-500, 1000)).toBe(true);
  });
});

describe("drawStart", () => {
  it("hides the path on the side it is drawn towards", () => {
    expect(drawStart("right")).toBe("inset(0% 100% 0% 0%)");
    expect(drawStart("up")).toBe("inset(100% 0% 0% 0%)");
    expect(drawStart("down")).toBe("inset(0% 0% 100% 0%)");
  });
});

describe("parallaxRange", () => {
  it("is symmetric around the resting position", () => {
    expect(parallaxRange(40)).toEqual([-40, 40]);
  });
});

describe("isHeaderPill", () => {
  it("turns into a pill only after 20 px of scroll", () => {
    expect(isHeaderPill(0)).toBe(false);
    expect(isHeaderPill(20)).toBe(false);
    expect(isHeaderPill(21)).toBe(true);
  });
});

describe("scrollThumb", () => {
  it("sizes the thumb by the share of the page on screen", () => {
    expect(scrollThumb(0, 1000, 10_000, 200).height).toBe(20);
    expect(scrollThumb(0, 1000, 4000, 200).height).toBe(50);
  });

  it("never goes below the minimum length", () => {
    expect(scrollThumb(0, 500, 100_000, 200).height).toBe(20);
  });

  it("runs from the top of the track to the bottom", () => {
    expect(scrollThumb(0, 1000, 4000, 200).offset).toBe(0);
    expect(scrollThumb(1500, 1000, 4000, 200).offset).toBe(75);
    expect(scrollThumb(3000, 1000, 4000, 200).offset).toBe(150);
  });

  it("clamps overscroll", () => {
    expect(scrollThumb(-80, 1000, 4000, 200).offset).toBe(0);
    expect(scrollThumb(9000, 1000, 4000, 200).offset).toBe(150);
  });
});
