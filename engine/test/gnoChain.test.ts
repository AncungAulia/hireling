import { describe, expect, test } from "bun:test";
import { GnoChain, pPackagePath, simulateTx, type ChainProvider, type ChainWallet, type TxPolicy } from "../src/gnoChain";
import { Tx as TxCodec, type Tx } from "@gnolang/tm2-js-client";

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

function setup(opts: { nowS?: number; tx?: Partial<TxPolicy>; simulate?: boolean } = {}) {
  const evals: [string, string][] = [];
  const files: string[] = [];
  const calls: {
    path: string;
    method: string;
    args: string[] | null;
    endpoint: string;
    fee?: { gas_wanted: bigint; gas_fee: string };
    maxDeposit?: Map<string, number>;
  }[] = [];
  const order: string[] = [];
  const simulated: { method: string; fee: { gas_wanted: bigint; gas_fee: string } }[] = [];
  const state = {
    evalResult: (_pkg: string, _expr: string): string => quote(""),
    callError: undefined as Error | undefined,
    nowS: opts.nowS ?? 1000,
    gasPrice: { amount: 1, denom: "ugnot", gas: 1000 } as { amount: number; denom: string; gas: number } | null | Error,
    balance: 5_000_000,
    simulateError: undefined as Error | undefined,
    simulateGas: 9_000_000n,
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
    async getGasPrice() {
      if (state.gasPrice instanceof Error) throw state.gasPrice;
      return state.gasPrice;
    },
    async getBalance(address, denom) {
      evals.push(["balance", `${address} ${denom}`]);
      return state.balance;
    },
  };
  const wallet: ChainWallet = {
    async getAddress() {
      return AGENT;
    },
    async callMethod(path, method, args, endpoint, _funds, maxDeposit, fee) {
      order.push("send");
      calls.push({ path, method, args, endpoint, fee, maxDeposit });
      if (state.callError) throw state.callError;
      return { hash: "HASH123" };
    },
  };
  if (opts.simulate) {
    wallet.simulate = async (_path, method, _args, _dep, fee) => {
      order.push("simulate");
      simulated.push({ method, fee });
      if (state.simulateError) throw state.simulateError;
      return state.simulateGas;
    };
  }
  const chain = new GnoChain({ provider, wallet, realm: REALM, mnemonic: MNEMONIC, now: () => state.nowS, tx: opts.tx });
  return { chain, evals, files, calls, state, order, simulated };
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
  // Format from keeper.go:2529 at gno fc79041 (Onyx), wrapped as "storage deposit processing encountered one or more errors: ...".
  const depositErr = (n: number) =>
    new Error(`storage deposit processing encountered one or more errors: not enough deposit to cover the storage usage: requires ${n}ugnot for ${n / 100} bytes`);

  test("AcceptJob over the deposit cap names ACCEPT_MAX_DEPOSIT_UGNOT", async () => {
    const s = setup();
    s.state.callError = depositErr(450_000);
    const err = (await s.chain.acceptJob(5n).catch((e: Error) => e)) as Error;
    expect(err.message).toBe("chain: AcceptJob failed: storage deposit 450000 ugnot is above the cap 400000 ugnot; raise ACCEPT_MAX_DEPOSIT_UGNOT");
  });

  test("Deliver over the deposit cap names DELIVER_MAX_DEPOSIT_UGNOT", async () => {
    const s = setup();
    s.state.callError = depositErr(650_000);
    const err = (await s.chain.deliver(5n, "r").catch((e: Error) => e)) as Error;
    expect(err.message).toBe("chain: Deliver failed: storage deposit 650000 ugnot is above the cap 600000 ugnot; raise DELIVER_MAX_DEPOSIT_UGNOT");
  });

  test("a non-deposit error keeps the plain message", async () => {
    const s = setup();
    s.state.callError = new Error("out of gas");
    const err = (await s.chain.acceptJob(5n).catch((e: Error) => e)) as Error;
    expect(err.message).toBe("chain: AcceptJob failed: out of gas");
  });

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
});

describe("GnoChain: v1 realm path, profile and balance reads", () => {
  test("pPackagePath keeps the /v1 suffix", () => {
    expect(pPackagePath("gno.land/r/g1abc/hireling/v1")).toBe("gno.land/p/g1abc/hireling/v1");
  });

  test("profile evaluates ProfileJSON for the agent and reads status and capacityLeft", async () => {
    const s = setup();
    s.state.evalResult = () => quote(JSON.stringify({ addr: AGENT, status: "active", capacityLeft: 4000000 }));
    expect(await s.chain.profile(AGENT)).toEqual({ status: "active", capacityLeft: 4000000n });
    expect(s.evals).toEqual([[REALM, `ProfileJSON("${AGENT}")`]]);
  });

  test("profile of an address without a profile ({}) has no capacity", async () => {
    const s = setup();
    s.state.evalResult = () => quote("{}");
    expect(await s.chain.profile(AGENT)).toEqual({ status: "none", capacityLeft: 0n });
  });

  test("profile rejects an address that is not plain bech32", async () => {
    const s = setup();
    await expect(s.chain.profile('g1x") + Evil("')).rejects.toThrow("chain: bad address");
    expect(s.evals).toHaveLength(0);
  });

  test("balance is the ugnot bank balance", async () => {
    const s = setup();
    s.state.balance = 12_345_678;
    expect(await s.chain.balance(AGENT)).toBe(12_345_678n);
    expect(s.evals).toEqual([["balance", `${AGENT} ugnot`]]);
  });

  test("balance rejects a bad address", async () => {
    await expect(setup().chain.balance("not an address")).rejects.toThrow("chain: bad address");
  });
});

describe("GnoChain: gas, fee and deposit policy", () => {
  test("defaults: 15M gas, fee from the node gas price plus a 50% margin, deposit caps per call", async () => {
    const s = setup(); // gas price 1 ugnot per 1000 gas: 15,000 ugnot, with margin 22,500
    await s.chain.acceptJob(5n);
    await s.chain.deliver(5n, "r");
    expect(s.calls[0]!.fee).toEqual({ gas_wanted: 15_000_000n, gas_fee: "22500ugnot" });
    expect(s.calls[1]!.fee).toEqual({ gas_wanted: 15_000_000n, gas_fee: "22500ugnot" });
    expect(s.calls[0]!.maxDeposit).toEqual(new Map([["ugnot", 400_000]]));
    expect(s.calls[1]!.maxDeposit).toEqual(new Map([["ugnot", 600_000]]));
  });

  test("the fee follows a changed gas price", async () => {
    const s = setup();
    s.state.gasPrice = { amount: 2, denom: "ugnot", gas: 1000 };
    await s.chain.acceptJob(5n);
    expect(s.calls[0]!.fee!.gas_fee).toBe("45000ugnot"); // 30,000 * 1.5
  });

  test("a price whose fee passes the hard maximum is not sent", async () => {
    const s = setup();
    s.state.gasPrice = { amount: 5, denom: "ugnot", gas: 1000 }; // 112,500 > 100,000
    const err = (await s.chain.acceptJob(5n).catch((e: Error) => e)) as Error;
    expect(err.message).toContain("above GAS_FEE_MAX_UGNOT");
    expect(s.calls).toHaveLength(0);
  });

  test("an unreadable gas price falls back to 1 ugnot per 1000 gas, margin included", async () => {
    const s = setup();
    s.state.gasPrice = new Error("abci down");
    await s.chain.acceptJob(5n);
    expect(s.calls[0]!.fee!.gas_fee).toBe("22500ugnot");
    const t = setup();
    t.state.gasPrice = null;
    await t.chain.acceptJob(5n);
    expect(t.calls[0]!.fee!.gas_fee).toBe("22500ugnot");
  });

  test("a gas price in another denom is not sent", async () => {
    const s = setup();
    s.state.gasPrice = { amount: 1, denom: "foo", gas: 1000 };
    await expect(s.chain.acceptJob(5n)).rejects.toThrow("not in ugnot");
    expect(s.calls).toHaveLength(0);
  });

  test("gas, margin, maximum and deposits are configurable", async () => {
    const s = setup({
      tx: { gasWanted: 20_000_000n, gasFeeMarginPct: 0, gasFeeMaxUgnot: 50_000n, acceptMaxDepositUgnot: 1n, deliverMaxDepositUgnot: 2n },
    });
    await s.chain.acceptJob(5n);
    await s.chain.deliver(5n, "r");
    expect(s.calls[0]!.fee).toEqual({ gas_wanted: 20_000_000n, gas_fee: "20000ugnot" });
    expect(s.calls[0]!.maxDeposit).toEqual(new Map([["ugnot", 1]]));
    expect(s.calls[1]!.maxDeposit).toEqual(new Map([["ugnot", 2]]));
  });

  test("requiredBalance covers both fees and both max deposits, plus a 25% margin", async () => {
    const s = setup();
    // (2 * 22,500 + 400,000 + 600,000) * 1.25
    expect(await s.chain.requiredBalance()).toBe(1_306_250n);
  });
});

describe("GnoChain: simulation before every send", () => {
  test("simulates with the same fee first, then sends", async () => {
    const s = setup({ simulate: true });
    await s.chain.acceptJob(5n);
    expect(s.order).toEqual(["simulate", "send"]);
    expect(s.simulated[0]).toEqual({ method: "AcceptJob", fee: s.calls[0]!.fee! });
  });

  test("a failed simulation is not sent", async () => {
    const s = setup({ simulate: true });
    s.state.simulateError = new Error("abci error: hireling: job 5 is not open");
    const err = (await s.chain.acceptJob(5n).catch((e: Error) => e)) as Error;
    expect(err.message).toContain("hireling: job 5 is not open");
    expect(s.calls).toHaveLength(0);
  });

  test("a simulation that needs more gas than GAS_WANTED is not sent", async () => {
    const s = setup({ simulate: true });
    s.state.simulateGas = 15_000_001n;
    const err = (await s.chain.deliver(5n, "r").catch((e: Error) => e)) as Error;
    expect(err.message).toContain("above GAS_WANTED");
    expect(s.calls).toHaveLength(0);
  });

  test("a simulation exactly at GAS_WANTED is sent", async () => {
    const s = setup({ simulate: true });
    s.state.simulateGas = 15_000_000n;
    await s.chain.deliver(5n, "r");
    expect(s.calls).toHaveLength(1);
  });

  test("simulate: false skips it", async () => {
    const s = setup({ simulate: true, tx: { simulate: false } });
    await s.chain.acceptJob(5n);
    expect(s.order).toEqual(["send"]);
  });

  test("simulation errors are redacted like send errors", async () => {
    const s = setup({ simulate: true });
    s.state.simulateError = new Error(`bad ${MNEMONIC} ${"QUJD".repeat(200)}`);
    const err = (await s.chain.acceptJob(5n).catch((e: Error) => e)) as Error;
    expect(err.message).not.toContain("alpha bravo");
    expect(err.message).not.toContain("QUJDQUJD");
  });
});

describe("GnoChain: no backoff of its own", () => {
  test("every call is sent: backoff belongs to the runner", async () => {
    const s = setup();
    s.state.callError = new Error("hireling: nope");
    await s.chain.deliver(5n, "r").catch(() => {});
    await s.chain.deliver(5n, "r").catch(() => {});
    expect(s.calls).toHaveLength(2);
  });
});

describe("simulateTx (#94)", () => {
  const signed = {
    messages: [{ type_url: "/vm.m_call", value: new Uint8Array([1, 2, 3]) }],
    fee: { gas_wanted: 15_000_000n, gas_fee: "22500ugnot" },
    signatures: [],
    memo: "",
  } as unknown as Tx;
  const ok = (gas: bigint) => ({ response: { ResponseBase: { Data: "" } }, gas }) as never;

  test("sends the raw tx bytes to .app/simulate, not their base64 text", async () => {
    let sent: { path: string; data: Uint8Array } | undefined;
    const used = await simulateTx(
      async (p) => {
        sent = p;
        return ok(0n);
      },
      signed,
      () => ({ gas_used: 8_892_293n }) as never,
    );
    expect(used).toBe(8_892_293n);
    expect(sent?.path).toBe(".app/simulate");
    expect(Array.from(sent!.data)).toEqual(Array.from(TxCodec.encode(signed).finish()));
  });

  test("turns a realm error into its log text", async () => {
    const err = simulateTx(
      async () => ok(0n),
      signed,
      () => ({ gas_used: 0n, response_base: { error: { type_url: "/abci.StringError" }, log: "panic: hireling: unknown job" } }) as never,
    );
    await expect(err).rejects.toThrow("simulate: panic: hireling: unknown job");
  });
});
