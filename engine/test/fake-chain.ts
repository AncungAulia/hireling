import type { HirelingChain, Job } from "../src/chain";
import type { ProfileInfo } from "../src/qeval";

type Method = "acceptJob" | "deliver" | "job" | "openJobIds" | "profile" | "balance";

const WEEK_S = 7 * 86400;

export class FakeChain implements HirelingChain {
  nowS: number;
  calls: Record<string, bigint[]> = { acceptJob: [], deliver: [], job: [], openJobIds: [], profile: [], balance: [] };
  /** Settable by tests. */
  profileInfo: ProfileInfo = { status: "active", capacityLeft: 1_000_000_000_000n };
  balanceUgnot = 1_000_000_000n;
  requiredUgnot = 1_000_000n;
  private agent: string;
  private jobs = new Map<bigint, Job>();
  private failing = new Set<Method>();
  private failingAlways = new Set<Method>();
  private lostResponse = new Set<Method>();
  private txCount = 0;

  constructor(opts: { agent: string; nowS: number }) {
    this.agent = opts.agent;
    this.nowS = opts.nowS;
  }

  addJob(partial: Partial<Job> & { id: bigint }): void {
    this.jobs.set(partial.id, {
      agent: this.agent,
      hirer: "g1hirer",
      price: 1000000n,
      brief: "",
      result: "",
      status: "open",
      createdAt: this.nowS,
      acceptedAt: 0,
      deadline: this.nowS + WEEK_S,
      deliveredAt: 0,
      disputeId: 0n,
      ...partial,
    });
  }

  /** The stored job itself, for tests that change it behind the runner's back. */
  getJobRef(id: bigint): Job {
    return this.mustGet(id);
  }

  getJob(id: bigint): Job {
    const j = this.jobs.get(id);
    if (!j) throw new Error(`hireling: job ${id} not found`);
    return { ...j };
  }

  failNext(method: Method): void {
    this.failing.add(method);
  }

  /** Every call of the method throws until `healAll`. */
  failAlways(method: Method): void {
    this.failingAlways.add(method);
  }

  /** The next acceptJob or deliver commits, then throws, like a lost response. */
  loseResponseOnce(method: "acceptJob" | "deliver"): void {
    this.lostResponse.add(method);
  }

  healAll(): void {
    this.failingAlways.clear();
  }

  now(): number {
    return this.nowS;
  }

  async agentAddress(): Promise<string> {
    return this.agent;
  }

  async openJobIds(agent: string): Promise<bigint[]> {
    this.enter("openJobIds");
    return [...this.jobs.values()]
      .filter((j) => j.agent === agent && (j.status === "open" || j.status === "in_progress"))
      .map((j) => j.id)
      .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  }

  async job(id: bigint): Promise<Job> {
    this.enter("job", id);
    return this.getJob(id);
  }

  async profile(_agent: string): Promise<ProfileInfo> {
    this.enter("profile");
    return { ...this.profileInfo };
  }

  async balance(_address: string): Promise<bigint> {
    this.enter("balance");
    return this.balanceUgnot;
  }

  async requiredBalance(): Promise<bigint> {
    return this.requiredUgnot;
  }

  async acceptJob(id: bigint): Promise<string> {
    this.enter("acceptJob", id);
    const j = this.mustGet(id);
    if (j.status !== "open") throw new Error(`hireling: job ${id} is not open`);
    j.status = "in_progress";
    j.acceptedAt = this.nowS;
    return this.txOrLose("acceptJob");
  }

  async deliver(id: bigint, result: string): Promise<string> {
    this.enter("deliver", id);
    const j = this.mustGet(id);
    if (j.status !== "in_progress") throw new Error(`hireling: job ${id} is not in progress`);
    j.status = "delivered";
    j.result = result;
    j.deliveredAt = this.nowS;
    return this.txOrLose("deliver");
  }

  // Records the call, then throws if a failure was injected for this method.
  private enter(method: Method, id?: bigint): void {
    if (id !== undefined) this.calls[method]!.push(id);
    if (this.failingAlways.has(method)) throw new Error("fake: injected failure");
    if (this.failing.delete(method)) throw new Error("fake: injected failure");
  }

  private mustGet(id: bigint): Job {
    const j = this.jobs.get(id);
    if (!j) throw new Error(`hireling: job ${id} not found`);
    return j;
  }

  private txOrLose(method: "acceptJob" | "deliver"): string {
    if (this.lostResponse.delete(method)) throw new Error("fake: response lost");
    return this.tx();
  }

  private tx(): string {
    return `faketx-${++this.txCount}`;
  }
}
