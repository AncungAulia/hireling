import { describe, expect, it } from "vitest";
import { ringSegments } from "./Collateral";

const CIRCUMFERENCE = 300.3;

describe("ringSegments", () => {
  it("splits Auditor's 75 (10 self, 30 vouched, 2 vouchers) by the score formula", () => {
    const seg = ringSegments({
      selfStake: 10_000_000n,
      activeVouched: 30_000_000n,
      diverseVouchers: 2,
    });
    // Diversity is 2 / 12 of the score; the rest splits 1:3 between self-stake and vouchers.
    expect(seg.diversity).toBeCloseTo((2 / 12) * CIRCUMFERENCE, 0);
    expect(seg.self).toBeCloseTo((10 / 12) * 0.25 * CIRCUMFERENCE, 0);
    expect(seg.vouched).toBeCloseTo((10 / 12) * 0.75 * CIRCUMFERENCE, 0);
    expect(seg.self + seg.vouched + seg.diversity).toBeCloseTo(CIRCUMFERENCE, 0);
  });

  it("is all self-stake before any vouch counts", () => {
    const seg = ringSegments({ selfStake: 10_000_000n, activeVouched: 0n, diverseVouchers: 0 });
    expect(seg).toEqual({ self: CIRCUMFERENCE, vouched: 0, diversity: 0 });
  });

  it("draws nothing for a profile with no stake", () => {
    expect(ringSegments({ selfStake: 0n, activeVouched: 0n, diverseVouchers: 0 })).toEqual({
      self: 0,
      vouched: 0,
      diversity: 0,
    });
  });
});
