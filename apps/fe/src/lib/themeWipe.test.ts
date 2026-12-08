import { describe, expect, it } from "vitest";
import { cubicBezier, RIB, ribWipe } from "./motion";

/** The [left, right] x of each rib in a ribWipe polygon. */
function ribs(clip: string): [number, number][] {
  const xs = [...clip.matchAll(/(-?[\d.]+)px (-?[\d.]+)/g)].map((m) => Number(m[1]));
  const out: [number, number][] = [];
  for (let i = 0; i < xs.length; i += 4) out.push([xs[i], xs[i + 2]]);
  return out;
}

describe("cubicBezier", () => {
  it("keeps the ends and follows an ease-out", () => {
    const ease = cubicBezier(0.23, 1, 0.32, 1);
    expect(ease(0)).toBe(0);
    expect(ease(1)).toBe(1);
    expect(ease(0.5)).toBeGreaterThan(0.85);
  });

  it("is the identity for a linear curve", () => {
    expect(cubicBezier(0, 0, 1, 1)(0.3)).toBeCloseTo(0.3, 4);
  });
});

describe("ribWipe", () => {
  it("has one rib per flute across the width", () => {
    expect(ribs(ribWipe(1440, 900, 0, 0.5))).toHaveLength(Math.ceil(1440 / RIB));
  });

  it("is closed at the start and covers every rib at the end", () => {
    expect(ribs(ribWipe(400, 300, 200, 0)).every(([l, r]) => l === r)).toBe(true);
    ribs(ribWipe(400, 300, 200, 1)).forEach(([l, r], i) => {
      expect(l).toBeLessThanOrEqual(i * RIB);
      expect(r).toBeGreaterThanOrEqual((i + 1) * RIB);
    });
  });

  it("opens the ribs near the origin first", () => {
    const open = ribs(ribWipe(1440, 900, 1400, 0.4)).map(([l, r]) => r - l);
    expect(open[open.length - 1]).toBeGreaterThan(open[0]);
    expect(open[0]).toBe(0);
  });
});
