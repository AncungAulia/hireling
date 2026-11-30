import { describe, expect, test } from "bun:test";
import { AuditReviewer } from "../src/audit";
import type { Auditor } from "../src/llm";

const bytes = (s: string) => new TextEncoder().encode(s).length;

function setup(opts: { files?: { name: string; content: string }[]; cut?: string[]; maxResultBytes?: number } = {}) {
  const audits: unknown[] = [];
  const queried: string[] = [];
  const llm: Auditor = {
    async audit(input) {
      audits.push(input);
      return {
        findings: [{ file: "a.gno", line: 2, severity: "high", explanation: "caller from argument" }],
        verdict: "Fails.",
      };
    },
  };
  const fetchSource = async (realm: string) => {
    queried.push(realm);
    return { files: opts.files ?? [{ name: "a.gno", content: "package a" }], cut: opts.cut ?? [] };
  };
  return { audits, queried, reviewer: new AuditReviewer({ llm, fetchSource, maxResultBytes: opts.maxResultBytes }) };
}

describe("AuditReviewer", () => {
  test("no realm in the brief: delivers a fixed message and never calls the LLM", async () => {
    const { reviewer, audits, queried } = setup();
    expect(await reviewer.review("please look at my code")).toBe("Brief does not name a realm.");
    expect(audits).toHaveLength(0);
    expect(queried).toHaveLength(0);
  });

  test("fetches the named realm, audits, renders findings", async () => {
    const { reviewer, audits, queried } = setup();
    const out = await reviewer.review("audit gno.land/r/a/b for auth bugs");
    expect(queried).toEqual(["gno.land/r/a/b"]);
    expect(audits).toHaveLength(1);
    expect(out).toContain("Verdict: Fails.");
    expect(out).toContain("HIGH a.gno:2");
  });

  test("names the files that were cut", async () => {
    const { reviewer } = setup({ cut: ["big.gno", "other.gno"] });
    const out = await reviewer.review("audit gno.land/r/a/b");
    expect(out).toContain("Not reviewed (size limit): big.gno, other.gno");
    expect(bytes(out)).toBeLessThanOrEqual(4096);
  });

  test("honours a smaller result cap", async () => {
    const { reviewer } = setup({ maxResultBytes: 120 });
    expect(bytes(await reviewer.review("audit gno.land/r/a/b"))).toBeLessThanOrEqual(120);
  });
});
