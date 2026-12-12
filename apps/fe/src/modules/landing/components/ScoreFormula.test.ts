import { describe, expect, it } from "vitest";
import { CASES } from "./ScoreFormula";

// p/hireling/v1: score = floor(sqrt(total stake in GNOT) × (10 + counted vouchers)), counted capped at 5.
const score = (stakeGnot: bigint, vouchers: number) =>
  Math.floor(Math.sqrt(Number(stakeGnot)) * (10 + Math.min(vouchers, 5)));

describe("ScoreFormula cases", () => {
  it.each(CASES)("$label scores what the formula gives", ({ stake, vouchers, score: shown }) => {
    expect(score(stake, vouchers)).toBe(shown);
  });
});
