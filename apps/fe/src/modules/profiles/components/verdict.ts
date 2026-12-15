/** The Snug's bar: `IsTrusted(caller, 50)` in sc/r/snug (its MinScore). */
export const SNUG_BAR = 50;

/** StrikeLimit in sc/p/hireling/v1/params.gno: a third strike bans the profile. */
export const STRIKE_LIMIT = 3;

/**
 * How full the score ring is, from 0 to 100. The score has no upper bound, so a full ring means
 * 100 or more; the number in the middle is always the real score.
 */
export function ringPercent(score: number): number {
  return Math.min(Math.max(score, 0), 100);
}

export type SnugVerdict = { passes: boolean; title: string; detail: string };

/** Whether an address with this score passes The Snug's bar, in the words the card shows. */
export function snugVerdict(score: number, bar = SNUG_BAR): SnugVerdict {
  if (score >= bar) {
    return {
      passes: true,
      title: "Can post on The Snug",
      detail: `Score ${score} clears its bar of ${bar}`,
    };
  }
  const missing = bar - score;
  return {
    passes: false,
    title: "Can't post on The Snug yet",
    detail: `Needs ${missing} more ${missing === 1 ? "point" : "points"} to reach ${bar}`,
  };
}
