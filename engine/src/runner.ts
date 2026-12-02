import { Attempts, type BackoffPolicy } from "./backoff";
import type { HirelingChain, Job } from "./chain";
import { BriefRejected, type Reviewer } from "./llm";

export const ACCEPT_WINDOW_S = 2 * 86400; // PRD §5 accept deadline
export const DEADLINE_MARGIN_S = 60; // don't start a tx this close to a deadline; needs an NTP-synchronised clock
export const DEFAULT_BACKOFF: BackoffPolicy = { baseS: 30, maxS: 600 };
export const DEFAULT_MAX_SEND_ATTEMPTS = 5;
export const DEFAULT_MAX_REVIEW_ATTEMPTS = 3;
export const DEFAULT_MIN_WORK_TIME_S = 3600; // #45: a job accepted with less time left will probably earn the agent a strike

export interface Logger {
  info(msg: string, f?: object): void;
  warn(msg: string, f?: object): void;
}

export interface TickReport {
  accepted: bigint[];
  delivered: bigint[];
  skipped: bigint[];
  failed: bigint[];
}

// Chain state is the durable truth. Local state is the result cache (saves an LLM call when a Deliver
// is retried) and the failure counters in `attempts` (optionally kept in a file, so limits survive a restart).
export class Runner {
  private readonly chain: HirelingChain;
  private readonly reviewer: Reviewer;
  private readonly log: Logger;
  private agent: string | undefined;
  private readonly acceptWindowS: number;
  private readonly attempts: Attempts;
  private readonly maxSend: number;
  private readonly maxReview: number;
  private readonly minWorkTimeS: number;
  // Result of the most recent review of any job. In memory only: a new runner starts as "not failing".
  private lastReviewFailed = false;
  private readonly results = new Map<bigint, string>();
  private readonly logged = new Set<string>();

  constructor(deps: {
    chain: HirelingChain;
    reviewer: Reviewer;
    log: Logger;
    acceptWindowS?: number;
    attempts?: Attempts;
    maxSendAttempts?: number;
    maxReviewAttempts?: number;
    minWorkTimeS?: number;
  }) {
    this.acceptWindowS = deps.acceptWindowS ?? ACCEPT_WINDOW_S;
    this.chain = deps.chain;
    this.reviewer = deps.reviewer;
    this.log = deps.log;
    this.attempts = deps.attempts ?? new Attempts({ policy: DEFAULT_BACKOFF });
    this.maxSend = deps.maxSendAttempts ?? DEFAULT_MAX_SEND_ATTEMPTS;
    this.maxReview = deps.maxReviewAttempts ?? DEFAULT_MAX_REVIEW_ATTEMPTS;
    this.minWorkTimeS = deps.minWorkTimeS ?? DEFAULT_MIN_WORK_TIME_S;
  }

  async tick(): Promise<TickReport> {
    const report: TickReport = { accepted: [], delivered: [], skipped: [], failed: [] };
    let ids: bigint[];
    try {
      this.agent ??= await this.chain.agentAddress();
      ids = [...(await this.chain.openJobIds(this.agent))].sort((a, b) =>
        a < b ? -1 : a > b ? 1 : 0,
      );
    } catch (err) {
      this.log.warn("poll failed", { error: errMessage(err) });
      return report;
    }
    const listed = new Set(ids);
    for (const key of this.results.keys()) if (!listed.has(key)) this.results.delete(key);
    this.attempts.prune(listed);
    for (const key of [...this.logged]) {
      if (!listed.has(BigInt(key.slice(key.lastIndexOf("|") + 1)))) this.logged.delete(key);
    }
    for (const id of ids) {
      try {
        await this.handle(id, this.agent, report);
      } catch (err) {
        report.failed.push(id);
        this.log.warn("job failed", { id: String(id), error: errMessage(err) });
      }
    }
    return report;
  }

  private async handle(id: bigint, agent: string, report: TickReport): Promise<void> {
    let job: Job = await this.chain.job(id);
    if (job.agent !== agent) {
      report.skipped.push(id);
      return;
    }
    if (job.status === "open") {
      const accepted = await this.accept(job, agent, report);
      if (!accepted) return;
      job = accepted;
    }
    if (job.status !== "in_progress") {
      report.skipped.push(id);
      return;
    }
    await this.deliver(job, report);
  }

  // Everything that can say "no" without spending gas comes before the AcceptJob tx.
  // Returns the job as read after the accept, or null when the job was skipped (it is then in the report).
  // A failed send throws, after it was counted.
  private async accept(job: Job, agent: string, report: TickReport): Promise<Job | null> {
    const id = job.id;
    const skip = (): null => {
      report.skipped.push(id);
      return null;
    };
    // PRD 5: AcceptJob is valid only before min(createdAt + AcceptWindow, deadline).
    const lastAcceptAt = (j: Job) => Math.min(j.createdAt + this.acceptWindowS, j.deadline) - DEADLINE_MARGIN_S;
    // #45: with little time left the review may not finish; an accepted job that is cancelled late is a strike.
    const tooLittleTime = (j: Job) => this.chain.now() >= j.deadline - this.minWorkTimeS;
    if (this.chain.now() >= lastAcceptAt(job)) {
      this.logOnce("skipping expired job", id, "accept window or deadline is over");
      return skip();
    }
    if (tooLittleTime(job)) {
      this.logOnce("not accepting: too little time to work", id, "less than MIN_WORK_TIME_S is left before the deadline", {
        minWorkTimeS: this.minWorkTimeS,
      });
      return skip();
    }
    if (this.lastReviewFailed) {
      this.logOnce("not accepting: the last review failed", id, "the LLM may be down; accepting resumes after a review succeeds");
      return skip();
    }

    const sendKey = `accept:${id}`;
    const gate = this.attempts.gate(sendKey, this.chain.now(), this.maxSend);
    if (gate === "exhausted") {
      this.logOnce("giving up", id, "AcceptJob failed too often; the hirer can cancel the job", { step: "accept" });
      return skip();
    }
    if (gate === "wait") return skip();

    // A brief with no single realm, or an unreadable source, is never accepted: a fixed error text would be
    // paid as finished work. Reading the source is free, so it retries with backoff and no attempt limit.
    const sourceKey = `source:${id}`;
    if (this.attempts.gate(sourceKey, this.chain.now(), Infinity) === "wait") return skip();
    try {
      await this.reviewer.check(job.brief);
      this.attempts.reset(sourceKey);
    } catch (err) {
      if (err instanceof BriefRejected) {
        this.logOnce("not accepting: brief names no single realm", id, "the hirer can cancel the job");
        return skip();
      }
      this.attempts.fail(sourceKey, this.chain.now());
      throw err;
    }

    const profile = await this.chain.profile(agent);
    if (job.price > profile.capacityLeft) {
      this.logOnce("not accepting: price above capacity", id, "capacityLeft is lower than the job price", {
        price: String(job.price),
        capacityLeft: String(profile.capacityLeft),
        profile: profile.status,
      });
      return skip();
    }

    const balance = await this.chain.balance(agent);
    const need = await this.chain.requiredBalance();
    if (balance < need) {
      this.logOnce("not accepting: balance too low", id, "the agent wallet cannot pay for AcceptJob and Deliver", {
        balance: String(balance),
        required: String(need),
      });
      return skip();
    }

    // The checks took time, and an earlier lost response may hide a committed tx: read the job again.
    const fresh = await this.chain.job(id);
    if (fresh.status !== "open") {
      if (fresh.status === "in_progress") return fresh;
      return skip();
    }
    if (this.chain.now() >= lastAcceptAt(fresh) || tooLittleTime(fresh)) return skip();

    try {
      await this.chain.acceptJob(id);
    } catch (err) {
      this.attempts.fail(sendKey, this.chain.now());
      throw err;
    }
    this.attempts.reset(sendKey);
    report.accepted.push(id);
    this.log.info("accepted", { id: String(id) });
    return await this.chain.job(id);
  }

  private async deliver(job: Job, report: TickReport): Promise<void> {
    const id = job.id;
    const lastDeliverAt = (j: Job) => j.deadline - DEADLINE_MARGIN_S;
    if (this.chain.now() >= lastDeliverAt(job)) {
      this.logOnce("skipping expired job", id, "deadline is over");
      report.skipped.push(id);
      return;
    }
    // Check both limits before paying for an LLM review: a result that cannot be sent is wasted.
    const sendKey = `deliver:${id}`;
    const reviewKey = `review:${id}`;
    const sendGate = this.attempts.gate(sendKey, this.chain.now(), this.maxSend);
    const reviewGate = this.results.has(id) ? "ok" : this.attempts.gate(reviewKey, this.chain.now(), this.maxReview);
    if (sendGate === "exhausted" || reviewGate === "exhausted") {
      this.logOnce("giving up", id, "no result could be delivered; the hirer can cancel the job", {
        step: sendGate === "exhausted" ? "deliver" : "review",
      });
      report.skipped.push(id);
      return;
    }
    if (sendGate === "wait" || reviewGate === "wait") {
      report.skipped.push(id);
      return;
    }

    let result = this.results.get(id);
    if (result === undefined) {
      try {
        result = await this.reviewer.review(job.brief);
      } catch (err) {
        this.attempts.fail(reviewKey, this.chain.now());
        if (!(err instanceof BriefRejected)) this.lastReviewFailed = true; // a rejected brief is not an LLM failure
        throw err;
      }
      this.attempts.reset(reviewKey);
      this.lastReviewFailed = false;
      this.results.set(id, result);
    }

    // The review can take minutes and a lost response can hide a committed tx: read the job again, then check
    // that it is still in progress and that the deadline is still ahead.
    const fresh = await this.chain.job(id);
    if (fresh.status !== "in_progress") this.results.delete(id);
    if (fresh.status !== "in_progress" || this.chain.now() >= lastDeliverAt(fresh)) {
      report.skipped.push(id);
      return;
    }
    try {
      await this.chain.deliver(id, result);
    } catch (err) {
      this.attempts.fail(sendKey, this.chain.now());
      throw err;
    }
    this.attempts.reset(sendKey);
    this.results.delete(id);
    report.delivered.push(id);
    this.log.info("delivered", { id: String(id) });
  }

  // One warning per job and message until the job leaves the listing, so a skipped job does not fill the log.
  private logOnce(msg: string, id: bigint, reason: string, f: object = {}): void {
    const key = `${msg}|${id}`;
    if (this.logged.has(key)) return;
    this.logged.add(key);
    this.log.warn(msg, { id: String(id), reason, ...f });
  }

  async run(intervalMs: number, signal: AbortSignal): Promise<void> {
    while (!signal.aborted) {
      await this.tick();
      await sleep(intervalMs, signal);
    }
  }
}

function errMessage(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}

// Resolves after ms, or as soon as the signal aborts.
function sleep(ms: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    if (signal.aborted) return resolve();
    const done = () => {
      clearTimeout(timer);
      signal.removeEventListener("abort", done);
      resolve();
    };
    const timer = setTimeout(done, ms);
    signal.addEventListener("abort", done);
  });
}
