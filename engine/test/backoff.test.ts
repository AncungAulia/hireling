import { describe, expect, test } from "bun:test";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Attempts, FileAttemptStore } from "../src/backoff";

const policy = { baseS: 30, maxS: 100 };

describe("Attempts", () => {
  test("a fresh key is open", () => {
    expect(new Attempts({ policy }).gate("accept:1", 1000, 3)).toBe("ok");
  });

  test("delay doubles after each failure and is capped", () => {
    const a = new Attempts({ policy });
    a.fail("accept:1", 1000); // delay 30
    expect(a.gate("accept:1", 1029, 9)).toBe("wait");
    expect(a.gate("accept:1", 1030, 9)).toBe("ok");
    a.fail("accept:1", 1030); // delay 60
    expect(a.gate("accept:1", 1089, 9)).toBe("wait");
    expect(a.gate("accept:1", 1090, 9)).toBe("ok");
    a.fail("accept:1", 1090); // delay 100 (capped from 120)
    expect(a.gate("accept:1", 1189, 9)).toBe("wait");
    expect(a.gate("accept:1", 1190, 9)).toBe("ok");
  });

  test("stops for good once the attempt limit is reached", () => {
    const a = new Attempts({ policy });
    a.fail("deliver:1", 0);
    a.fail("deliver:1", 100);
    expect(a.gate("deliver:1", 1_000_000, 2)).toBe("exhausted");
  });

  test("keys are independent and reset clears one", () => {
    const a = new Attempts({ policy });
    a.fail("accept:1", 0);
    expect(a.gate("accept:2", 1, 3)).toBe("ok");
    expect(a.gate("deliver:1", 1, 3)).toBe("ok");
    a.reset("accept:1");
    expect(a.gate("accept:1", 1, 3)).toBe("ok");
  });

  test("prune keeps only entries of live job ids", () => {
    const a = new Attempts({ policy });
    a.fail("accept:1", 0);
    a.fail("review:2", 0);
    a.prune(new Set([2n]));
    expect(a.gate("accept:1", 1, 3)).toBe("ok");
    expect(a.gate("review:2", 1, 3)).toBe("wait");
  });
});

describe("FileAttemptStore", () => {
  const dir = mkdtempSync(join(tmpdir(), "attempts-"));

  test("the limit survives a restart", () => {
    const file = join(dir, "sub", "a.json");
    const first = new Attempts({ policy, store: new FileAttemptStore(file) });
    first.fail("review:7", 500);
    first.fail("review:7", 600);
    const second = new Attempts({ policy, store: new FileAttemptStore(file) });
    expect(second.gate("review:7", 10_000, 2)).toBe("exhausted");
    expect(second.gate("review:7", 600, 9)).toBe("wait");
  });

  test("a corrupt or missing file starts empty", () => {
    const file = join(dir, "bad.json");
    writeFileSync(file, "{not json");
    expect(new Attempts({ policy, store: new FileAttemptStore(file) }).gate("accept:1", 0, 1)).toBe("ok");
    expect(new Attempts({ policy, store: new FileAttemptStore(join(dir, "none.json")) }).gate("accept:1", 0, 1)).toBe("ok");
  });

  test("the file holds counters and times only", () => {
    const file = join(dir, "c.json");
    new Attempts({ policy, store: new FileAttemptStore(file) }).fail("accept:3", 40);
    expect(JSON.parse(readFileSync(file, "utf8"))).toEqual({ "accept:3": { failures: 1, until: 70 } });
    rmSync(dir, { recursive: true, force: true });
  });
});
