// Every amount, number and date shown to people goes through here (docs/ui-profile.md).
// Amounts are bigint ugnot on chain and are never turned into floats.
export const LOCALE = "en-US";
// Fixed time zone so the server and the browser render the same date (no hydration mismatch).
export const TIME_ZONE = "UTC";

const UGNOT_PER_GNOT = 1_000_000n;
const GROUPED = new Intl.NumberFormat(LOCALE, { maximumFractionDigits: 0 });
const DATE_TIME = new Intl.DateTimeFormat(LOCALE, {
  year: "numeric",
  month: "short",
  day: "numeric",
  hour: "numeric",
  minute: "2-digit",
  timeZone: TIME_ZONE,
  timeZoneName: "short",
});

/** 1_500_000n gives "1.5 GNOT". Trailing zeros are dropped, thousands are grouped. */
export function formatGnot(ugnot: bigint): string {
  const negative = ugnot < 0n;
  const abs = negative ? -ugnot : ugnot;
  const whole = GROUPED.format(abs / UGNOT_PER_GNOT);
  const fraction = (abs % UGNOT_PER_GNOT).toString().padStart(6, "0").replace(/0+$/, "");
  return `${negative ? "-" : ""}${whole}${fraction ? `.${fraction}` : ""} GNOT`;
}

/** 40_000_000n gives "40": formatGnot without the unit, for a figure whose label names it. */
export function formatGnotAmount(ugnot: bigint): string {
  return formatGnot(ugnot).replace(/ GNOT$/, "");
}

const GNOT_INPUT = /^(\d+)(?:\.(\d{1,6}))?$/;

/** "0.1" gives 100000n. Returns null for anything that is not a plain amount with up to 6 decimals. */
export function parseGnot(input: string): bigint | null {
  const match = GNOT_INPUT.exec(input.trim());
  if (!match) return null;
  const [, whole, fraction = ""] = match;
  return BigInt(whole) * UGNOT_PER_GNOT + BigInt(fraction.padEnd(6, "0"));
}

/** A plain count or score with thousands grouping. */
export function formatNumber(value: number | bigint): string {
  return GROUPED.format(value);
}

/** "g1" plus 4 characters, an ellipsis, and the last 4: g1jg8m…sqf5. */
export function formatAddress(addr: string): string {
  if (addr.length <= 14) return addr;
  return `${addr.slice(0, 6)}…${addr.slice(-4)}`;
}

/** Unix seconds as "Jan 1, 1970, 12:00 AM UTC". */
export function formatDate(unixSeconds: number): string {
  // Newer ICU puts a narrow no-break space before AM/PM; one plain space keeps the output stable.
  return DATE_TIME.format(new Date(unixSeconds * 1000)).replace(/\s/g, " ");
}
