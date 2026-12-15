import { describe, expect, it } from "vitest";
import { ringPercent, snugVerdict } from "./verdict";

describe("ringPercent", () => {
  it("is the score, capped at 100", () => {
    expect(ringPercent(0)).toBe(0);
    expect(ringPercent(42)).toBe(42);
    expect(ringPercent(100)).toBe(100);
    expect(ringPercent(300)).toBe(100);
  });
});

describe("snugVerdict", () => {
  it("passes at or above the bar of 50", () => {
    expect(snugVerdict(75)).toEqual({
      passes: true,
      title: "Can post on The Snug",
      detail: "Score 75 clears its bar of 50",
    });
    expect(snugVerdict(50).passes).toBe(true);
  });

  it("says how many points are missing below the bar", () => {
    expect(snugVerdict(42)).toEqual({
      passes: false,
      title: "Can't post on The Snug yet",
      detail: "Needs 8 more points to reach 50",
    });
    expect(snugVerdict(49).detail).toBe("Needs 1 more point to reach 50");
    expect(snugVerdict(0).detail).toBe("Needs 50 more points to reach 50");
  });
});
