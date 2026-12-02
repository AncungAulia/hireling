import { describe, expect, test } from "bun:test";
import { renderFindings, truncateUtf8, type Finding } from "../src/findings";

const bytes = (s: string) => new TextEncoder().encode(s).length;
const f = (i: number, over: Partial<Finding> = {}): Finding => ({
  file: "board.gno",
  line: i,
  severity: "medium",
  explanation: `Problem number ${i}: the caller is taken from an argument.`,
  ...over,
});

describe("renderFindings", () => {
  test("renders verdict and findings as plain text, high severity first", () => {
    const out = renderFindings([f(1, { severity: "low" }), f(2, { severity: "high" })], "Not safe.");
    expect(out).toContain("Verdict: Not safe.");
    expect(out.indexOf("HIGH board.gno:2")).toBeLessThan(out.indexOf("LOW board.gno:1"));
  });
  test("no findings", () => {
    expect(renderFindings([], "Looks fine.")).toContain("No findings.");
  });
  test("strips Markdown links and HTML", () => {
    const out = renderFindings([f(1, { explanation: "see [docs](https://evil.example/x) <b>now</b>" })], "v");
    expect(out).not.toContain("](");
    expect(out).not.toContain("evil.example");
    expect(out).not.toContain("<b>");
    expect(out).toContain("docs");
  });
  test("200 findings stay within 4096 bytes and say how many are hidden", () => {
    const many = Array.from({ length: 200 }, (_, i) => f(i + 1));
    const out = renderFindings(many, "Many issues.");
    expect(bytes(out)).toBeLessThanOrEqual(4096);
    expect(out).toMatch(/\n\d+ more findings not shown$/);
    const shown = (out.match(/^\d+\. /gm) ?? []).length;
    const hidden = Number(/(\d+) more findings not shown$/.exec(out)![1]);
    expect(shown + hidden).toBe(200);
  });
  test("multibyte text never exceeds the cap", () => {
    const many = Array.from({ length: 100 }, (_, i) => f(i, { explanation: "é".repeat(300) }));
    expect(bytes(renderFindings(many, "ü".repeat(2000)))).toBeLessThanOrEqual(4096);
  });
  test("custom cap", () => {
    const many = Array.from({ length: 50 }, (_, i) => f(i));
    expect(bytes(renderFindings(many, "v", 1000))).toBeLessThanOrEqual(1000);
  });
});

describe("truncateUtf8", () => {
  test("keeps characters whole", () => {
    expect(truncateUtf8("a" + "😀".repeat(10), 6)).toBe("a😀");
  });
});
