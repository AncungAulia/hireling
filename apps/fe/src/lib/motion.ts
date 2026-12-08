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

/** Width of one glass rib, the same as the CSS flutes' `background-size`. */
export const RIB = 16.3636;

/** cubic-bezier(x1, y1, x2, y2) as a function of x in 0..1 (Newton steps, then bisection). */
export function cubicBezier(x1: number, y1: number, x2: number, y2: number) {
  const at = (a: number, b: number, t: number) =>
    3 * a * t * (1 - t) ** 2 + 3 * b * t ** 2 * (1 - t) + t ** 3;
  return (x: number) => {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    let lo = 0;
    let hi = 1;
    let t = x;
    for (let i = 0; i < 30; i++) {
      const diff = at(x1, x2, t) - x;
      if (Math.abs(diff) < 1e-6) break;
      if (diff > 0) hi = t;
      else lo = t;
      t = (lo + hi) / 2;
    }
    return at(y1, y2, t);
  };
}

const easeOut = cubicBezier(0.23, 1, 0.32, 1);

/**
 * The theme switch's clip-path at progress t (0..1): one rectangle per glass rib, each opening
 * from its centre (ease-out), starting later the further the rib is from originX. The ribs line up
 * with the page's flutes. `spread` is the share of the time taken by the stagger.
 */
export function ribWipe(width: number, height: number, originX: number, t: number, spread = 0.55) {
  const count = Math.ceil(width / RIB);
  const far = Math.max(originX, width - originX) || 1;
  const points: string[] = [];
  for (let i = 0; i < count; i++) {
    const centre = (i + 0.5) * RIB;
    const delay = (Math.abs(centre - originX) / far) * spread;
    const local = Math.min(1, Math.max(0, (t - delay) / (1 - spread)));
    // A pixel wider than the rib when open, so no hairline shows between neighbours.
    const half = (easeOut(local) * (RIB + 1)) / 2;
    const left = (centre - half).toFixed(2);
    const right = (centre + half).toFixed(2);
    points.push(`${left}px 0`, `${left}px ${height}px`, `${right}px ${height}px`, `${right}px 0`);
  }
  return `polygon(${points.join(", ")})`;
}
