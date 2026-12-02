import { describe, expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { parseIdList, parseJob, parseProfile, parseQevalInt, parseQevalString } from "../src/qeval";

describe("parseQevalInt", () => {
  test("parses typed integer constants", () => {
    expect(parseQevalInt("(4096 int)")).toBe(4096);
    expect(parseQevalInt("(172800 int64)\n")).toBe(172800);
    expect(parseQevalInt("(7 uint64)")).toBe(7);
  });
  test("rejects anything else", () => {
    for (const bad of ["", "(abc int)", '("5" string)', "(1.5 float64)", "(-3 int)", "(99999999999999999999 int)"]) {
      expect(() => parseQevalInt(bad)).toThrow("qeval:");
    }
  });
});

const fixture = (name: string) =>
  readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8");

describe("parseQevalString", () => {
  test("plain string", () => {
    expect(parseQevalString('("1,2" string)')).toBe("1,2");
  });

  test("escaped quotes", () => {
    expect(parseQevalString(String.raw`("{\"id\":1}" string)`)).toBe('{"id":1}');
  });

  test("Go escapes", () => {
    expect(parseQevalString(String.raw`("\x41" string)`)).toBe("A");
    expect(parseQevalString(String.raw`("\u00e9" string)`)).toBe("é");
    expect(parseQevalString(String.raw`("\U0001F600" string)`)).toBe("😀");
    const raw = String.raw`("a\tb\\c\'d\101" string)`;
    expect(parseQevalString(raw)).toBe("a\tb\\c'dA");
  });

  test("x and octal escapes are bytes, decoded as UTF-8", () => {
    expect(parseQevalString(String.raw`("\xc3\xa9" string)`)).toBe("é");
    expect(parseQevalString(String.raw`("\303\251" string)`)).toBe("é");
    expect(parseQevalString(String.raw`("\xff" string)`)).toBe("�");
  });

  test("rejects surrogate code points", () => {
    expect(() => parseQevalString(String.raw`("\ud800" string)`)).toThrow(/^qeval: /);
    expect(() => parseQevalString(String.raw`("\U0000DFFF" string)`)).toThrow(/^qeval: /);
  });
  test("tolerates surrounding whitespace and trailing newline", () => {
    expect(parseQevalString('  ("hi" string)\n')).toBe("hi");
  });

  test("simple fixture from Onyx", () => {
    expect(parseQevalString(fixture("qeval-string-simple.txt"))).toBe(
      "# Gno.land's blog\n\nNo posts.",
    );
  });

  test("real fixture from Onyx", () => {
    const s = parseQevalString(fixture("qeval-string.txt"));
    expect(s.startsWith("# GovDAO\n## Members")).toBe(true);
    expect(s).toContain(String.raw`\-`);
  });

  test("rejects bad wrapper and bad escapes with qeval: prefix", () => {
    expect(() => parseQevalString("hello")).toThrow(/^qeval: /);
    expect(() => parseQevalString('("abc" int)')).toThrow(/^qeval: /);
    expect(() => parseQevalString(String.raw`("\q" string)`)).toThrow(/^qeval: /);
    expect(() => parseQevalString(String.raw`("\xZZ" string)`)).toThrow(/^qeval: /);
  });

  test("error message truncates long input", () => {
    let caught: unknown;
    try {
      parseQevalString("x".repeat(500));
    } catch (e) {
      caught = e;
    }
    expect(caught).toBeInstanceOf(Error);
    const msg = (caught as Error).message;
    expect(msg).toMatch(/^qeval: /);
    expect(msg.length).toBeLessThan(200);
    expect(msg).not.toContain("x".repeat(81)); // input capped at 80 chars
  });
});

describe("parseIdList", () => {
  test("empty", () => {
    expect(parseIdList("")).toEqual([]);
  });
  test("sorted and deduped", () => {
    expect(parseIdList("3,1,1")).toEqual([1n, 3n]);
    expect(parseIdList("3,1,2")).toEqual([1n, 2n, 3n]);
  });
  test("rejects garbage", () => {
    expect(() => parseIdList("1,x")).toThrow(/^qeval: /);
  });
});

const baseJob = {
  id: 7,
  agent: "g1agent",
  hirer: "g1hirer",
  price: 5000000,
  brief: "do it",
  result: "",
  status: "open",
  createdAt: 100,
  acceptedAt: 0,
  deadline: 200,
  deliveredAt: 0,
  disputeId: 0,
};

describe("parseJob", () => {
  test("accepts numbers", () => {
    const j = parseJob(JSON.stringify(baseJob));
    expect(j.id).toBe(7n);
    expect(j.price).toBe(5000000n);
    expect(j.disputeId).toBe(0n);
    expect(j.createdAt).toBe(100);
    expect(j.status).toBe("open");
  });
  test("accepts numeric strings", () => {
    const j = parseJob(
      JSON.stringify({ ...baseJob, price: "5000000", id: "7", createdAt: "100" }),
    );
    expect(j.price).toBe(5000000n);
    expect(j.id).toBe(7n);
    expect(j.createdAt).toBe(100);
  });
  test("unknown status throws", () => {
    expect(() => parseJob(JSON.stringify({ ...baseJob, status: "weird" }))).toThrow(/^qeval: /);
  });
  test("missing key throws", () => {
    const { brief: _b, ...rest } = baseJob;
    expect(() => parseJob(JSON.stringify(rest))).toThrow(/^qeval: .*brief/);
  });
  test("non-numeric value throws", () => {
    expect(() => parseJob(JSON.stringify({ ...baseJob, price: "abc" }))).toThrow(/^qeval: /);
  });
  test("invalid JSON throws", () => {
    expect(() => parseJob("{nope")).toThrow(/^qeval: /);
  });
});

describe("parseProfile", () => {
  test("reads status and capacityLeft", () => {
    const p = parseProfile(JSON.stringify({ addr: "g1x", status: "active", capacityLeft: 5000000, selfStake: 10000000 }));
    expect(p).toEqual({ status: "active", capacityLeft: 5000000n });
  });
  test("{} (no profile) has no status and zero capacity", () => {
    expect(parseProfile("{}")).toEqual({ status: "none", capacityLeft: 0n });
  });
  test("rejects non-JSON, non-objects and a bad capacityLeft", () => {
    for (const bad of ["", "[]", "nope", '{"status":"active","capacityLeft":"x"}', '{"status":"active","capacityLeft":-1}']) {
      expect(() => parseProfile(bad)).toThrow("qeval:");
    }
  });
});
