import { describe, expect, test } from "bun:test";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Attempts, FileAttemptStore } from "../src/backoff";
import { BriefRejected, type Reviewer } from "../src/llm";
import { ACCEPT_WINDOW_S, DEADLINE_MARGIN_S, DEFAULT_MIN_WORK_TIME_S, Runner, type Logger } from "../src/runner";
import { FakeChain } from "./fake-chain";

const AGENT = "g1agent";
const NOW = 1_800_000_000;
const POLICY = { baseS: 30, maxS: 600 };

class StubReviewer implements Reviewer {
  briefs: string[] = [];
  checks: string[] = [];
  failNext = false;
  failAlways = false;
  checkError: Error | undefined;
  /** Runs inside check or review, to change chain state while the runner is busy. */
  during: (() => void) | undefined;
  async check(brief: string): Promise<void> {
    this.checks.push(brief);
    this.during?.();
    if (this.checkError) throw this.checkError;
  }
  async review(brief: string): Promise<string> {
    this.briefs.push(brief);
    this.during?.();
    if (this.failNext || this.failAlways) {
      this.failNext = false;
      throw new Error("llm: request failed");
    }
    return `review of ${brief}`;
  }
}

function setup(opts: { maxSendAttempts?: number; maxReviewAttempts?: number; minWorkTimeS?: number } = {}) {
  const chain = new FakeChain({ agent: AGENT, nowS: NOW });
  const reviewer = new StubReviewer();
  const logs: { msg: string; f?: object }[] = [];
  const infos: string[] = [];
  const log: Logger = {
    info: (msg) => infos.push(msg),
    warn: (msg, f) => logs.push({ msg, f }),
  };
  const mk = (extra: { attempts?: Attempts } = {}) =>
    new Runner({
      chain,
      reviewer,
      log,
      attempts: extra.attempts ?? new Attempts({ policy: POLICY }),
      maxSendAttempts: opts.maxSendAttempts,
      maxReviewAttempts: opts.maxReviewAttempts,
      minWorkTimeS: opts.minWorkTimeS,
    });
  const warned = (msg: string) => logs.filter((l) => l.msg === msg).length;
  return { chain, reviewer, logs, infos, mk, warned };
}

describe("Runner", () => {
  test("accepts then delivers an open job in one tick", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
    expect(chain.calls.deliver).toEqual([1n]);
    expect(report.delivered).toEqual([1n]);
    expect(report.accepted).toEqual([1n]);
    expect(chain.getJob(1n).status).toBe("delivered");
    expect(chain.getJob(1n).result).toBe("review of b1");
  });

  test("restart after accept delivers without accepting again", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress", acceptedAt: NOW });
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(chain.calls.deliver).toEqual([1n]);
    expect(report.delivered).toEqual([1n]);
  });

  test("restart after deliver does nothing", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, status: "delivered" });
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(chain.calls.deliver).toEqual([]);
    expect(chain.calls.job).toEqual([]);
    expect(reviewer.briefs).toEqual([]);
    expect(report).toEqual({ accepted: [], delivered: [], skipped: [], failed: [] });
  });

  test("two ticks never deliver twice", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    const runner = mk();
    await runner.tick();
    const second = await runner.tick();
    expect(chain.calls.deliver).toEqual([1n]);
    expect(reviewer.briefs).toHaveLength(1);
    expect(second.delivered).toEqual([]);
  });

  test("skips open job past accept window", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, createdAt: NOW - ACCEPT_WINDOW_S });
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(chain.calls.deliver).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("skips in_progress job past deadline", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, status: "in_progress", deadline: NOW + DEADLINE_MARGIN_S });
    const report = await mk().tick();
    expect(chain.calls.deliver).toEqual([]);
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("reviewer failure leaves the job for the next tick", async () => {
    const { chain, reviewer, logs, mk } = setup();
    chain.addJob({ id: 1n, brief: "SECRET-BRIEF" });
    reviewer.failNext = true;
    const runner = mk();
    const first = await runner.tick();
    expect(chain.calls.deliver).toEqual([]);
    expect(first.failed).toEqual([1n]);
    expect(logs).toHaveLength(1);
    expect(JSON.stringify(logs)).not.toContain("SECRET-BRIEF");
    chain.nowS += 31; // backoff after the failed review
    const second = await runner.tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
    expect(chain.calls.deliver).toEqual([1n]);
    expect(second.delivered).toEqual([1n]);
    expect(reviewer.briefs).toHaveLength(2);
  });

  test("deliver failure reuses cached result", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.failNext("deliver");
    const runner = mk();
    const first = await runner.tick();
    expect(first.failed).toEqual([1n]);
    expect(chain.getJob(1n).status).toBe("in_progress");
    chain.nowS += 31; // backoff after the failed Deliver
    const second = await runner.tick();
    expect(second.delivered).toEqual([1n]);
    expect(chain.getJob(1n).status).toBe("delivered");
    expect(reviewer.briefs).toHaveLength(1);
  });

  test("does not deliver when the deadline passed while the LLM ran", async () => {
    const { chain } = setup();
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + 100 });
    const slow: Reviewer = {
      async check() {},
      async review(b) {
        chain.nowS += 120;
        return `review of ${b}`;
      },
    };
    const runner = new Runner({ chain, reviewer: slow, log: { info() {}, warn() {} } });
    const report = await runner.tick();
    expect(chain.calls.deliver).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("drops cached results for jobs no longer listed", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.failNext("deliver");
    const runner = mk();
    await runner.tick(); // review cached, deliver failed
    const real = chain.openJobIds.bind(chain);
    chain.openJobIds = async () => [];
    await runner.tick(); // job vanished from the listing
    chain.openJobIds = real;
    await runner.tick(); // listed again: must review again, cache was dropped
    expect(reviewer.briefs).toHaveLength(2);
  });

  test("accept window can be overridden", async () => {
    const { chain } = setup();
    chain.addJob({ id: 1n, createdAt: NOW - 100 });
    const runner = new Runner({
      chain,
      reviewer: new StubReviewer(),
      log: { info() {}, warn() {} },
      acceptWindowS: 50,
    });
    const report = await runner.tick();
    expect(report.skipped).toEqual([1n]);
    expect(chain.calls.acceptJob).toEqual([]);
  });

  test("one failing job does not block another", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.addJob({ id: 2n, brief: "b2" });
    chain.failNext("acceptJob");
    const report = await mk().tick();
    expect(report.failed).toEqual([1n]);
    expect(report.delivered).toEqual([2n]);
    expect(chain.getJob(2n).status).toBe("delivered");
    expect(reviewer.briefs).toEqual(["b2"]);
  });

  test("skips a job whose agent is not ours", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, agent: "g1other" });
    chain.openJobIds = async () => [1n]; // a stale listing that still names the job
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("tick never throws when listing fails", async () => {
    const { chain, logs, mk } = setup();
    chain.failNext("openJobIds");
    const report = await mk().tick();
    expect(report).toEqual({ accepted: [], delivered: [], skipped: [], failed: [] });
    expect(logs).toHaveLength(1);
  });

  test("run stops on abort and ticks do not overlap", async () => {
    const { mk } = setup();
    const runner = mk();
    let active = 0;
    let max = 0;
    let count = 0;
    runner.tick = async () => {
      active++;
      max = Math.max(max, active);
      count++;
      await new Promise((r) => setTimeout(r, 5));
      active--;
      return { accepted: [], delivered: [], skipped: [], failed: [] };
    };
    const ac = new AbortController();
    const done = runner.run(1, ac.signal);
    await new Promise((r) => setTimeout(r, 40));
    ac.abort();
    await done;
    expect(max).toBe(1);
    expect(count).toBeGreaterThan(1);
    const seen = count;
    await new Promise((r) => setTimeout(r, 20));
    expect(count).toBe(seen);
  });

  test("run resolves promptly on abort during a long interval", async () => {
    const { mk } = setup();
    const runner = mk();
    const ac = new AbortController();
    const done = runner.run(60_000, ac.signal);
    await new Promise((r) => setTimeout(r, 10));
    ac.abort();
    await done;
  });
});

describe("Runner: failed sends back off", () => {
  test("a failed AcceptJob is not sent again on every tick", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.failAlways("acceptJob");
    const runner = mk();
    for (let i = 0; i < 5; i++) await runner.tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
    expect(chain.calls.deliver).toEqual([]);
  });

  test("the AcceptJob delay doubles: 30 s, then 60 s", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.failAlways("acceptJob");
    const runner = mk();
    await runner.tick(); // attempt 1
    chain.nowS += 29;
    await runner.tick();
    expect(chain.calls.acceptJob).toHaveLength(1);
    chain.nowS += 1;
    await runner.tick(); // attempt 2, next delay 60
    expect(chain.calls.acceptJob).toHaveLength(2);
    chain.nowS += 59;
    await runner.tick();
    expect(chain.calls.acceptJob).toHaveLength(2);
    chain.nowS += 1;
    await runner.tick();
    expect(chain.calls.acceptJob).toHaveLength(3);
  });

  test("a failed Deliver of any kind (not only hireling panics) backs off", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    chain.failAlways("deliver");
    const runner = mk();
    for (let i = 0; i < 5; i++) await runner.tick();
    expect(chain.calls.deliver).toEqual([1n]);
  });

  test("backoff is per job: another job is still served", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.addJob({ id: 2n, brief: "b2" });
    chain.failNext("acceptJob"); // only job 1's first call
    const runner = mk();
    await runner.tick();
    expect(chain.getJob(2n).status).toBe("delivered");
    await runner.tick();
    expect(chain.calls.acceptJob).toEqual([1n, 2n]);
  });

  test("stops after the attempt limit and logs so the job can be cancelled", async () => {
    const { chain, mk, warned } = setup({ maxSendAttempts: 3 });
    chain.addJob({ id: 1n, brief: "b1" });
    chain.failAlways("acceptJob");
    const runner = mk();
    for (let i = 0; i < 20; i++) {
      await runner.tick();
      chain.nowS += 1000;
    }
    expect(chain.calls.acceptJob).toHaveLength(3);
    expect(warned("giving up")).toBe(1); // once, not on every tick
  });

  test("Deliver stops after the attempt limit too, and keeps the result cached", async () => {
    const { chain, reviewer, mk, warned } = setup({ maxSendAttempts: 2 });
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    chain.failAlways("deliver");
    const runner = mk();
    for (let i = 0; i < 10; i++) {
      await runner.tick();
      chain.nowS += 1000;
    }
    expect(chain.calls.deliver).toHaveLength(2);
    expect(reviewer.briefs).toHaveLength(1);
    expect(warned("giving up")).toBe(1);
  });

  test("the send limit holds after a restart (state file)", async () => {
    const dir = mkdtempSync(join(tmpdir(), "runner-"));
    const file = join(dir, "state.json");
    const { chain, mk } = setup({ maxSendAttempts: 2 });
    chain.addJob({ id: 1n, brief: "b1" });
    chain.failAlways("acceptJob");
    const first = mk({ attempts: new Attempts({ policy: POLICY, store: new FileAttemptStore(file) }) });
    for (let i = 0; i < 4; i++) {
      await first.tick();
      chain.nowS += 1000;
    }
    expect(chain.calls.acceptJob).toHaveLength(2);
    const second = mk({ attempts: new Attempts({ policy: POLICY, store: new FileAttemptStore(file) }) });
    await second.tick();
    expect(chain.calls.acceptJob).toHaveLength(2);
  });

  test("a lost AcceptJob response: the job is re-read and Deliver goes on without a second accept", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.loseResponseOnce("acceptJob"); // commits, then throws
    const runner = mk();
    const first = await runner.tick();
    expect(first.failed).toEqual([1n]);
    expect(chain.getJob(1n).status).toBe("in_progress");
    chain.nowS += 31;
    const second = await runner.tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
    expect(second.delivered).toEqual([1n]);
  });

  test("a lost Deliver response: after the delay the job is delivered, so nothing is sent again", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    chain.loseResponseOnce("deliver");
    const runner = mk();
    await runner.tick();
    expect(chain.getJob(1n).status).toBe("delivered");
    chain.nowS += 31;
    await runner.tick();
    expect(chain.calls.deliver).toEqual([1n]);
  });

  test("the job is re-read right before AcceptJob: a cancel during the checks stops the send", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.during = () => {
      chain.getJobRef(1n).status = "cancelled";
    };
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("the job is re-read right before Deliver: a cancel during the review stops the send", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    reviewer.during = () => {
      chain.getJobRef(1n).status = "cancelled";
    };
    const report = await mk().tick();
    expect(chain.calls.deliver).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });
});

describe("Runner: failed reviews back off", () => {
  test("a failing review is not repeated on every tick", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.failAlways = true;
    const runner = mk();
    for (let i = 0; i < 5; i++) await runner.tick();
    expect(reviewer.briefs).toHaveLength(1);
    expect(chain.calls.deliver).toEqual([]);
  });

  test("stops after the review attempt limit and logs", async () => {
    const { chain, reviewer, mk, warned } = setup({ maxReviewAttempts: 3 });
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.failAlways = true;
    const runner = mk();
    for (let i = 0; i < 20; i++) {
      await runner.tick();
      chain.nowS += 1000;
    }
    expect(reviewer.briefs).toHaveLength(3);
    expect(warned("giving up")).toBe(1);
    expect(chain.calls.deliver).toEqual([]);
  });

  test("the review limit holds after a restart (state file)", async () => {
    const dir = mkdtempSync(join(tmpdir(), "runner-"));
    const file = join(dir, "state.json");
    const { chain, reviewer, mk } = setup({ maxReviewAttempts: 2 });
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.failAlways = true;
    const first = mk({ attempts: new Attempts({ policy: POLICY, store: new FileAttemptStore(file) }) });
    for (let i = 0; i < 5; i++) {
      await first.tick();
      chain.nowS += 1000;
    }
    expect(reviewer.briefs).toHaveLength(2);
    const second = mk({ attempts: new Attempts({ policy: POLICY, store: new FileAttemptStore(file) }) });
    await second.tick();
    expect(reviewer.briefs).toHaveLength(2);
  });

  test("an unreadable source after the accept is a failed review: no error text is delivered", async () => {
    const { chain, reviewer, mk, warned } = setup({ maxReviewAttempts: 2 });
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    reviewer.failAlways = true; // review throws, like fetchSource failing inside it
    const runner = mk();
    for (let i = 0; i < 6; i++) {
      await runner.tick();
      chain.nowS += 1000;
    }
    expect(chain.calls.deliver).toEqual([]);
    expect(chain.getJob(1n).result).toBe("");
    expect(warned("giving up")).toBe(1);
  });

  test("no review is paid for when Deliver has given up", async () => {
    const dir = mkdtempSync(join(tmpdir(), "runner-"));
    const file = join(dir, "state.json");
    const { chain, reviewer, mk } = setup({ maxSendAttempts: 1 });
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    chain.failAlways("deliver");
    await mk({ attempts: new Attempts({ policy: POLICY, store: new FileAttemptStore(file) }) }).tick();
    expect(reviewer.briefs).toHaveLength(1);
    chain.nowS += 1000;
    // restart: the result cache is gone, but the limit is not
    await mk({ attempts: new Attempts({ policy: POLICY, store: new FileAttemptStore(file) }) }).tick();
    expect(reviewer.briefs).toHaveLength(1);
  });
});

describe("Runner: checks before AcceptJob", () => {
  test("a brief that names no realm is never accepted, and the log says so once", async () => {
    const { chain, reviewer, mk, warned } = setup();
    chain.addJob({ id: 1n, brief: "no realm here" });
    reviewer.checkError = new BriefRejected("brief does not name exactly one realm");
    const runner = mk();
    for (let i = 0; i < 3; i++) await runner.tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(chain.calls.deliver).toEqual([]);
    expect(reviewer.briefs).toEqual([]);
    expect(warned("not accepting: brief names no single realm")).toBe(1);
  });

  test("an unreadable source before the accept is retried with backoff, then the job is accepted", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.checkError = new Error("source: cannot read realm");
    const runner = mk();
    for (let i = 0; i < 4; i++) await runner.tick();
    expect(reviewer.checks).toHaveLength(1);
    expect(chain.calls.acceptJob).toEqual([]);
    reviewer.checkError = undefined;
    chain.nowS += 31;
    const report = await runner.tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
    expect(report.delivered).toEqual([1n]);
  });

  test("an open job past min(createdAt + window, deadline) is skipped, deadline first", async () => {
    const { chain, mk } = setup({ minWorkTimeS: 0 });
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + DEADLINE_MARGIN_S }); // deadline before the window ends
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("an open job just inside the limit is accepted", async () => {
    const { chain, mk } = setup({ minWorkTimeS: 0 });
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + DEADLINE_MARGIN_S + 1 });
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
  });

  test("the accept window keeps the margin too", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", createdAt: NOW - ACCEPT_WINDOW_S + DEADLINE_MARGIN_S });
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("an expired job is logged once, not on every tick", async () => {
    const { chain, mk, warned } = setup();
    chain.addJob({ id: 1n, brief: "b1", createdAt: NOW - ACCEPT_WINDOW_S });
    const runner = mk();
    for (let i = 0; i < 3; i++) await runner.tick();
    expect(warned("skipping expired job")).toBe(1);
  });

  test("price above capacityLeft: not accepted", async () => {
    const { chain, mk, warned } = setup();
    chain.addJob({ id: 1n, brief: "b1", price: 5_000_001n });
    chain.profileInfo = { status: "active", capacityLeft: 5_000_000n };
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
    expect(warned("not accepting: price above capacity")).toBe(1);
  });

  test("price equal to capacityLeft: accepted", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", price: 5_000_000n });
    chain.profileInfo = { status: "active", capacityLeft: 5_000_000n };
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
  });

  test("an agent without a profile has no capacity: not accepted", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.profileInfo = { status: "none", capacityLeft: 0n };
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
  });

  test("balance below the requirement: not accepted", async () => {
    const { chain, mk, warned } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.requiredUgnot = 1_000_000n;
    chain.balanceUgnot = 999_999n;
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
    expect(warned("not accepting: balance too low")).toBe(1);
  });

  test("balance equal to the requirement: accepted", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    chain.balanceUgnot = chain.requiredUgnot;
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
  });

  test("an already accepted job needs neither capacity nor balance to be delivered", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress" });
    chain.balanceUgnot = 0n;
    chain.profileInfo = { status: "active", capacityLeft: 0n };
    await mk().tick();
    expect(chain.calls.deliver).toEqual([1n]);
  });

  test("Deliver is only for in_progress jobs before deadline minus margin", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress", deadline: NOW + DEADLINE_MARGIN_S + 1 });
    await mk().tick();
    expect(chain.calls.deliver).toEqual([1n]);
  });
});

describe("Runner: minimum work time before AcceptJob (#45)", () => {
  test("the default is one hour", () => {
    expect(DEFAULT_MIN_WORK_TIME_S).toBe(3600);
  });

  test("a job with less than the minimum work time left is not accepted, and logged once", async () => {
    const { chain, mk, warned } = setup({ minWorkTimeS: 3600 });
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + 3600 }); // exactly the minimum: not enough
    const runner = mk();
    const report = await runner.tick();
    await runner.tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
    expect(warned("not accepting: too little time to work")).toBe(1);
  });

  test("a job with more than the minimum work time left is accepted", async () => {
    const { chain, mk } = setup({ minWorkTimeS: 3600 });
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + 3601 });
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
  });

  test("the rule uses one hour when no option is given", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + 1800 });
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
  });

  test("the job is checked again right before AcceptJob: time passing during the checks stops the send", async () => {
    const { chain, reviewer, mk } = setup({ minWorkTimeS: 3600 });
    chain.addJob({ id: 1n, brief: "b1", deadline: NOW + 3601 });
    reviewer.during = () => {
      chain.nowS += 5;
    };
    const report = await mk().tick();
    expect(chain.calls.acceptJob).toEqual([]);
    expect(report.skipped).toEqual([1n]);
  });

  test("a job already accepted is delivered even with less than the minimum left", async () => {
    const { chain, mk } = setup({ minWorkTimeS: 3600 });
    chain.addJob({ id: 1n, brief: "b1", status: "in_progress", acceptedAt: NOW, deadline: NOW + 600 });
    await mk().tick();
    expect(chain.calls.deliver).toEqual([1n]);
  });
});

describe("Runner: no new jobs while the LLM is failing (#45)", () => {
  test("after a failed review a new open job is not accepted, and logged once", async () => {
    const { chain, reviewer, mk, warned } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.failNext = true;
    const runner = mk();
    await runner.tick(); // job 1 is accepted, its review fails
    chain.addJob({ id: 2n, brief: "b2" });
    const report = await runner.tick();
    await runner.tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
    expect(report.skipped).toContain(2n);
    expect(warned("not accepting: the last review failed")).toBe(1);
  });

  test("the already accepted job still retries its review after its backoff, and its success clears the flag", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.failNext = true;
    const runner = mk();
    await runner.tick();
    chain.addJob({ id: 2n, brief: "b2" });
    chain.nowS += 31; // backoff of job 1 is over
    const report = await runner.tick();
    expect(report.delivered).toEqual([1n, 2n]);
    expect(chain.calls.acceptJob).toEqual([1n, 2n]); // jobs are handled in id order: job 1 clears the flag first
  });

  test("a failing review of one job also stops accepting others while the backoff of the first runs", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    reviewer.failAlways = true;
    const runner = mk();
    await runner.tick();
    chain.addJob({ id: 2n, brief: "b2" });
    chain.nowS += 31;
    await runner.tick(); // review of job 1 fails again; job 2 is not accepted
    expect(chain.calls.acceptJob).toEqual([1n]);
  });

  test("a brief that is rejected or a source that cannot be read before the accept is not an LLM failure", async () => {
    const { chain, reviewer, mk } = setup();
    chain.addJob({ id: 1n, brief: "no realm" });
    reviewer.checkError = new BriefRejected("no realm");
    const runner = mk();
    await runner.tick();
    reviewer.checkError = new Error("source: unreadable");
    await runner.tick();
    reviewer.checkError = undefined;
    chain.addJob({ id: 2n, brief: "b2" });
    chain.nowS += 31;
    await runner.tick();
    expect(chain.calls.acceptJob).toContain(2n);
  });

  test("a new runner starts as not failing", async () => {
    const { chain, mk } = setup();
    chain.addJob({ id: 1n, brief: "b1" });
    await mk().tick();
    expect(chain.calls.acceptJob).toEqual([1n]);
  });
});
