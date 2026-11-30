import { describe, expect, test } from "bun:test";
import { GnoChain, pPackagePath, type ChainProvider, type ChainWallet } from "../src/gnoChain";

const REALM = "gno.land/r/ns/hireling";
const AGENT = "g1abcdefghijklmnopqrstuvwxyz0123456789ab";
const MNEMONIC = "alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima";

const quote = (s: string) => `(${JSON.stringify(s)} string)`;

const jobJson = (over: Record<string, unknown> = {}) =>
  JSON.stringify({
    id: 7,
    agent: AGENT,
    hirer: "g1hirer",
    price: 1000000,
    brief: "audit gno.land/r/x/y",
    result: "",
    status: "open",
    createdAt: 100,
    acceptedAt: 0,
    deadline: 900,
    deliveredAt: 0,
    disputeId: 0,
    ...over,
  });

function setup(opts: { nowS?: number } = {}) {
  const evals: [string, string][] = [];
  const files: string[] = [];
  const calls: { path: string; method: string; args: string[] | null; endpoint: string; fee?: unknown }[] = [];
  const state = {
    evalResult: (_pkg: string, _expr: string): string => quote(""),
    callError: undefined as Error | undefined,
    nowS: opts.nowS ?? 1000,
  };
  const provider: ChainProvider = {
    async evaluateExpression(pkg, expr) {
      evals.push([pkg, expr]);
      return state.evalResult(pkg, expr);
    },
    async getFileContent(path) {
      files.push(path);
      return "a.gno\nb.gno";
    },
  };
  const wallet: ChainWallet = {
    async getAddress() {
      return AGENT;
    },
    async callMethod(path, method, args, endpoint, _funds, _dep, fee) {
      calls.push({ path, method, args, endpoint, fee });
      if (state.callError) throw state.callError;
      return { hash: "HASH123" };
    },
  };
  const chain = new GnoChain({ provider, wallet, realm: REALM, mnemonic: MNEMONIC, now: () => state.nowS });
  return { chain, evals, files, calls, state };
}

describe("GnoChain reads", () => {
  test("agentAddress comes from the wallet", async () => {
    expect(await setup().chain.agentAddress()).toBe(AGENT);
  });

  test("openJobIds evaluates OpenJobIDs on the realm and parses the list", async () => {
    const s = setup();
    s.state.evalResult = () => quote("3,1,2");
    expect(await s.chain.openJobIds(AGENT)).toEqual([1n, 2n, 3n]);
    expect(s.evals).toEqual([[REALM, `OpenJobIDs("${AGENT}")`]]);
  });

  test("openJobIds rejects an address that is not plain bech32 (no expression injection)", async () => {
    const s = setup();
    await expect(s.chain.openJobIds('g1x") + Evil("')).rejects.toThrow("chain: bad address");
    expect(s.evals).toHaveLength(0);
  });

  test("job evaluates JobJSON and parses the job", async () => {
    const s = setup();
    s.state.evalResult = () => quote(jobJson());
    const j = await s.chain.job(7n);
    expect(s.evals).toEqual([[REALM, "JobJSON(7)"]]);
    expect(j.id).toBe(7n);
    expect(j.status).toBe("open");
    expect(j.brief).toBe("audit gno.land/r/x/y");
  });

  test("limits reads MaxResult and AcceptWindow from the p package", async () => {
    const s = setup();
    s.state.evalResult = (_p, expr) => (expr === "MaxResult" ? "(4096 int)" : "(172800 int64)");
    expect(await s.chain.limits()).toEqual({ maxResultBytes: 4096, acceptWindowS: 172800 });
    expect(s.evals).toEqual([
      ["gno.land/p/ns/hireling", "MaxResult"],
      ["gno.land/p/ns/hireling", "AcceptWindow"],
    ]);
  });

  test("qfile goes through getFileContent", async () => {
    const s = setup();
    expect(await s.chain.qfile("gno.land/r/x/y")).toBe("a.gno\nb.gno");
    expect(s.files).toEqual(["gno.land/r/x/y"]);
  });

  test("now is the injected clock in unix seconds", () => {
    expect(setup({ nowS: 42 }).chain.now()).toBe(42);
  });

  test("pPackagePath swaps /r/ for /p/", () => {
    expect(pPackagePath("gno.land/r/ns/hireling")).toBe("gno.land/p/ns/hireling");
    expect(() => pPackagePath("gno.land/x/ns/hireling")).toThrow("chain: realm path");
  });
});

describe("GnoChain writes", () => {
  test("acceptJob and deliver call the realm and wait for commit, returning the hash", async () => {
    const s = setup();
    expect(await s.chain.acceptJob(5n)).toBe("HASH123");
    expect(await s.chain.deliver(5n, "the result")).toBe("HASH123");
    expect(s.calls[0]).toMatchObject({ path: REALM, method: "AcceptJob", args: ["5"], endpoint: "broadcast_tx_commit" });
    expect(s.calls[1]).toMatchObject({
      path: REALM,
      method: "Deliver",
      args: ["5", "the result"],
      endpoint: "broadcast_tx_commit",
    });
    expect((s.calls[1]!.fee as { gas_wanted: bigint }).gas_wanted).toBeGreaterThan(60000n);
  });

  test("errors never include the mnemonic or the signed tx", async () => {
    const s = setup();
    s.state.callError = new Error(`broadcast failed ${MNEMONIC} tx=${"QUJD".repeat(200)}`);
    const err = (await s.chain.acceptJob(5n).catch((e: Error) => e)) as Error;
    expect(err.message).not.toContain("alpha bravo");
    expect(err.message).not.toContain("QUJDQUJD");
    expect(err.message.startsWith("chain: AcceptJob failed")).toBe(true);
  });

  test("keeps the hireling panic reason in the message", async () => {
    const s = setup();
    s.state.callError = new Error("abci error: hireling: job 5 is not in progress\nstack...");
    const err = (await s.chain.deliver(5n, "r").catch((e: Error) => e)) as Error;
    expect(err.message).toContain("hireling: job 5 is not in progress");
  });

  test("a Deliver panic backs the job off: no broadcast until the delay passes", async () => {
    const s = setup();
    s.state.callError = new Error("hireling: result too long");
    await s.chain.deliver(5n, "r").catch(() => {});
    expect(s.calls).toHaveLength(1);
    const err = (await s.chain.deliver(5n, "r").catch((e: Error) => e)) as Error;
    expect(err.message).toBe("chain: Deliver for job 5 is backing off after a panic");
    expect(s.calls).toHaveLength(1);
    // another job is not affected
    await s.chain.deliver(6n, "r").catch(() => {});
    expect(s.calls).toHaveLength(2);
    // after the delay it tries again, and the delay grows
    s.state.nowS += 31;
    await s.chain.deliver(5n, "r").catch(() => {});
    expect(s.calls).toHaveLength(3);
    s.state.nowS += 31;
    await s.chain.deliver(5n, "r").catch(() => {});
    expect(s.calls).toHaveLength(3); // second delay is longer than 31 s
  });

  test("a network error does not back off", async () => {
    const s = setup();
    s.state.callError = new Error("fetch failed");
    await s.chain.deliver(5n, "r").catch(() => {});
    await s.chain.deliver(5n, "r").catch(() => {});
    expect(s.calls).toHaveLength(2);
  });

  test("success clears the backoff", async () => {
    const s = setup();
    s.state.callError = new Error("hireling: nope");
    await s.chain.deliver(5n, "r").catch(() => {});
    s.state.nowS += 31;
    s.state.callError = undefined;
    await s.chain.deliver(5n, "r");
    await s.chain.deliver(5n, "r");
    expect(s.calls).toHaveLength(3);
  });
});
