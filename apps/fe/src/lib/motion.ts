// Pure motion helpers for the landing. GSAP and the DOM stay out of this file so it can be tested.

/** Entering or responding: cubic-bezier(0.23, 1, 0.32, 1). */
export const EASE_OUT = "0.23, 1, 0.32, 1";
/** Moving across the screen: cubic-bezier(0.77, 0, 0.175, 1). */
export const EASE_IN_OUT = "0.77, 0, 0.175, 1";

/** Where reveals start: when an element's top passes 85% of the viewport height. */
export const REVEAL_AT = 0.85;

/** Scroll distance after which the header turns into a pill. */
export const HEADER_PILL_AFTER = 20;

/** Splits a sentence into words for the masked heading reveal. Spaces are not kept. */
export function splitWords(text: string): string[] {
  return text.split(/\s+/).filter(Boolean);
}

/**
 * True when an element is already past its reveal point when motion is set up (for example after a
 * reload halfway down). Such blocks show at once instead of animating.
 */
export function isPastReveal(top: number, viewportHeight: number, at = REVEAL_AT): boolean {
  return top < viewportHeight * at;
}

export type DrawDirection = "right" | "up" | "down";

/** The clip-path a path starts from before it is drawn in the given direction. */
export function drawStart(direction: DrawDirection): string {
  if (direction === "up") return "inset(100% 0% 0% 0%)";
  if (direction === "down") return "inset(0% 0% 100% 0%)";
  return "inset(0% 100% 0% 0%)";
}

/** A parallax layer moves from -depth to +depth pixels while its section crosses the viewport. */
export function parallaxRange(depth: number): [number, number] {
  return [-depth, depth];
}

/** Whether the header should be a pill at this scroll position. */
export function isHeaderPill(scrollY: number): boolean {
  return scrollY > HEADER_PILL_AFTER;
}

/** The scroll indicator's thumb never gets shorter than this. */
export const THUMB_MIN = 20;

/**
 * Size and offset of the scroll indicator's thumb. Its length is proportional to the share of the
 * page that is on screen, so it also shows how long the page is.
 */
export function scrollThumb(
  scrollY: number,
  viewportHeight: number,
  pageHeight: number,
  trackHeight: number,
): { height: number; offset: number } {
  const range = pageHeight - viewportHeight;
  const height = Math.min(
    trackHeight,
    Math.max(THUMB_MIN, trackHeight * (viewportHeight / pageHeight)),
  );
  if (range <= 0) return { height, offset: 0 };
  const progress = Math.min(1, Math.max(0, scrollY / range));
  return { height, offset: progress * (trackHeight - height) };
}
