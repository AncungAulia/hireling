import { describe, expect, test } from "bun:test";
import { Attempts } from "../src/backoff";
import { buildRunner } from "../src/main";
import { loadConfig } from "../src/config";
import { FakeChain } from "./fake-chain";

const cfg = loadConfig({
  GNO_RPC_URL: "https://rpc.example:443",
  GNO_CHAIN_ID: "onyx-1",
  HIRELING_REALM: "gno.land/r/ns/hireling",
  AGENT_MNEMONIC: "word1 word2 word3",
  LLM_BASE_URL: "https://llm.example/v1",
  LLM_API_KEY: "sk-secret",
  LLM_MODEL: "m",
  LLM_REASONING_EFFORT: "low",
});

describe("buildRunner", () => {
  test("a job goes brief -> qfile -> LLM -> findings text -> deliver", async () => {
    const chain = new FakeChain({ agent: "g1agent", nowS: 1_800_000_000 });
    chain.addJob({ id: 1n, brief: "audit gno.land/r/x/y please" });
    const qfileCalls: string[] = [];
    const qfile = async (data: string) => {
      qfileCalls.push(data);
      return data === "gno.land/r/x/y" ? "a.gno" : "package y";
    };
    const requests: unknown[] = [];
    const fakeFetch = (async (_url: unknown, init?: RequestInit) => {
      requests.push(JSON.parse(init!.body as string));
      const content = JSON.stringify({
        findings: [{ file: "a.gno", line: 1, severity: "low", explanation: "nit" }],
        verdict: "Fine.",
      });
      return new Response(JSON.stringify({ choices: [{ message: { content } }] }), { status: 200 });
    }) as unknown as typeof fetch;

    const runner = buildRunner({
      cfg,
      chain,
      qfile,
      limits: { maxResultBytes: 4096, acceptWindowS: 172800 },
      log: { info() {}, warn() {} },
      fetch: fakeFetch,
      attempts: new Attempts({ policy: cfg.backoff }),
    });
    const report = await runner.tick();
    expect(report.delivered).toEqual([1n]);
    // once for the check before AcceptJob, once for the review
    expect(qfileCalls).toEqual(["gno.land/r/x/y", "gno.land/r/x/y/a.gno", "gno.land/r/x/y", "gno.land/r/x/y/a.gno"]);
    expect(requests).toHaveLength(1);
    expect(chain.getJob(1n).result).toContain("Verdict: Fine.");
    expect(chain.getJob(1n).result).toContain("LOW a.gno:1 nit");
  });

  test("a brief without a realm is not accepted: no tx, no LLM call, no text delivered", async () => {
    const chain = new FakeChain({ agent: "g1agent", nowS: 1_800_000_000 });
    chain.addJob({ id: 1n, brief: "please review my code" });
    let llmCalls = 0;
    const fakeFetch = (async () => {
      llmCalls++;
      return new Response("{}", { status: 200 });
    }) as unknown as typeof fetch;
    const runner = buildRunner({
      cfg,
      chain,
      qfile: async () => "",
      limits: { maxResultBytes: 4096, acceptWindowS: 172800 },
      log: { info() {}, warn() {} },
      fetch: fakeFetch,
      attempts: new Attempts({ policy: cfg.backoff }),
    });
    const report = await runner.tick();
    expect(report.skipped).toEqual([1n]);
    expect(chain.calls.acceptJob).toEqual([]);
    expect(chain.calls.deliver).toEqual([]);
    expect(llmCalls).toBe(0);
    expect(chain.getJob(1n).result).toBe("");
  });
});

describe("buildRunner with AGENT_SKILL=explain", () => {
  test("a job goes brief -> qfile -> Explainer prompt -> explanation text -> deliver", async () => {
    const explainCfg = { ...cfg, agentSkill: "explain" as const };
    const chain = new FakeChain({ agent: "g1agent", nowS: 1_800_000_000 });
    chain.addJob({ id: 1n, brief: "explain gno.land/r/x/y" });
    const qfile = async (data: string) => (data === "gno.land/r/x/y" ? "a.gno" : "package y");
    const prompts: string[] = [];
    const fakeFetch = (async (_url: unknown, init?: RequestInit) => {
      prompts.push(JSON.parse(init!.body as string).messages[0].content);
      const content = JSON.stringify({
        purpose: "Stores a number.",
        functions: [{ name: "Set", file: "a.gno", line: 4, caller: "anyone", effect: "Sets the number." }],
        coins: "No coins move.",
      });
      return new Response(JSON.stringify({ choices: [{ message: { content } }] }), { status: 200 });
    }) as unknown as typeof fetch;

    const runner = buildRunner({
      cfg: explainCfg,
      chain,
      qfile,
      limits: { maxResultBytes: 4096, acceptWindowS: 172800 },
      log: { info() {}, warn() {} },
      fetch: fakeFetch,
      attempts: new Attempts({ policy: cfg.backoff }),
    });
    const report = await runner.tick();
    expect(report.delivered).toEqual([1n]);
    expect(prompts).toHaveLength(1);
    expect(prompts[0]).toContain("You are Explainer");
    expect(chain.getJob(1n).result).toBe(
      "What it is for: Stores a number.\nFunctions you can call:\n1. Set (a.gno:4). Who: anyone. Sets the number.\nCoins: No coins move.",
    );
  });
});
