import { describe, expect, it } from "vitest";
import {
  formatAddress,
  formatDate,
  formatGnot,
  formatGnotAmount,
  formatNumber,
  parseGnot,
} from "./format";

describe("parseGnot", () => {
  it("parses plain amounts without floats", () => {
    expect(parseGnot("0.1")).toBe(100_000n);
    expect(parseGnot("1")).toBe(1_000_000n);
    expect(parseGnot(" 2 ")).toBe(2_000_000n);
    expect(parseGnot("1.000001")).toBe(1_000_001n);
  });

  it("rejects everything else", () => {
    for (const bad of ["", "1.0000001", "-1", "1e3", "1,5", "abc", ".", "1."]) {
      expect(parseGnot(bad)).toBeNull();
    }
  });
});

describe("formatGnot", () => {
  it("shows GNOT with the unit", () => {
    expect(formatGnot(1_500_000n)).toBe("1.5 GNOT");
    expect(formatGnot(100_000n)).toBe("0.1 GNOT");
    expect(formatGnot(0n)).toBe("0 GNOT");
    expect(formatGnot(1_234_000_000n)).toBe("1,234 GNOT");
    expect(formatGnot(400_000_000n)).toBe("400 GNOT");
  });

  it("keeps one ugnot exact", () => {
    expect(formatGnot(1n)).toBe("0.000001 GNOT");
  });
});

describe("formatAddress and formatNumber", () => {
  it("shortens an address to g1 plus 4 and the last 4", () => {
    expect(formatAddress("g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5")).toBe("g1jg8m…sqf5");
  });

  it("groups thousands", () => {
    expect(formatNumber(12480)).toBe("12,480");
    expect(formatNumber(240n)).toBe("240");
  });
});

describe("formatDate", () => {
  it("prints Unix seconds in UTC and en-US", () => {
    expect(formatDate(0)).toBe("Jan 1, 1970, 12:00 AM UTC");
  });
});

describe("formatGnotAmount", () => {
  it("drops the unit and keeps grouping and decimals", () => {
    expect(formatGnotAmount(40_000_000n)).toBe("40");
    expect(formatGnotAmount(1_234_500_000n)).toBe("1,234.5");
    expect(formatGnotAmount(0n)).toBe("0");
  });
});
