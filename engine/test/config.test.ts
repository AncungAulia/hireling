import { describe, expect, test } from "bun:test";
import { loadConfig } from "../src/config";

const fullEnv: Record<string, string | undefined> = {
  GNO_RPC_URL: "https://rpc.example:443",
  GNO_CHAIN_ID: "onyx-1",
  HIRELING_REALM: "gno.land/r/ns/hireling",
  AGENT_MNEMONIC: "word1 word2 word3",
  LLM_BASE_URL: "https://llm.example/v1",
  LLM_API_KEY: "sk-secret-key-value",
  LLM_MODEL: "some-model",
  LLM_REASONING_EFFORT: "medium",
};

describe("loadConfig", () => {
  test("loads all vars", () => {
    const c = loadConfig(fullEnv);
    expect(c.rpcUrl).toBe("https://rpc.example:443");
    expect(c.chainId).toBe("onyx-1");
    expect(c.realm).toBe("gno.land/r/ns/hireling");
    expect(c.mnemonic).toBe("word1 word2 word3");
    expect(c.llmBaseUrl).toBe("https://llm.example/v1");
    expect(c.llmApiKey).toBe("sk-secret-key-value");
    expect(c.llmModel).toBe("some-model");
    expect(c.llmReasoningEffort).toBe("medium");
    expect(c.pollIntervalMs).toBe(5000);
  });

  test("returns trimmed string values", () => {
    const env = { ...fullEnv, GNO_RPC_URL: "  https://rpc.example:443\n", LLM_API_KEY: " sk-x ", AGENT_MNEMONIC: " a b c " };
    const c = loadConfig(env);
    expect(c.rpcUrl).toBe("https://rpc.example:443");
    expect(c.llmApiKey).toBe("sk-x");
    expect(c.mnemonic).toBe("a b c");
  });

  test("throws naming every missing var", () => {
    const env = { ...fullEnv, AGENT_MNEMONIC: undefined, LLM_MODEL: "" };
    expect(() => loadConfig(env)).toThrow(/AGENT_MNEMONIC.*LLM_MODEL|LLM_MODEL.*AGENT_MNEMONIC/);
  });

  test("never echoes secret values", () => {
    const words = Array.from({ length: 24 }, (_, i) => `word${i + 1}`).join(" ");
    const env = { ...fullEnv, AGENT_MNEMONIC: words, POLL_INTERVAL_MS: "abc" };
    let msg = "";
    try {
      loadConfig(env);
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).not.toBe("");
    expect(msg).not.toContain("word1");
    expect(msg).not.toContain("sk-secret-key-value");
  });

  test("rejects interval below 1000", () => {
    expect(() => loadConfig({ ...fullEnv, POLL_INTERVAL_MS: "999" })).toThrow(/POLL_INTERVAL_MS/);
  });

  test("LLM_REASONING_EFFORT is required and must be low, medium or high", () => {
    expect(() => loadConfig({ ...fullEnv, LLM_REASONING_EFFORT: undefined })).toThrow("LLM_REASONING_EFFORT");
    for (const v of ["low", "medium", "high"]) {
      expect(String(loadConfig({ ...fullEnv, LLM_REASONING_EFFORT: v }).llmReasoningEffort)).toBe(v);
    }
    let msg = "";
    try {
      loadConfig({ ...fullEnv, LLM_REASONING_EFFORT: "turbo-secret" });
    } catch (e) {
      msg = (e as Error).message;
    }
    expect(msg).toContain("LLM_REASONING_EFFORT");
    expect(msg).not.toContain("turbo-secret");
  });
});

describe("loadConfig: gas, deposits, backoff and state", () => {
  test("defaults", () => {
    const c = loadConfig(fullEnv);
    expect(c.tx).toEqual({
      gasWanted: 15_000_000n,
      gasFeeMarginPct: 50,
      gasFeeMaxUgnot: 100_000n,
      acceptMaxDepositUgnot: 200_000n,
      deliverMaxDepositUgnot: 400_000n,
      simulate: true,
    });
    expect(c.backoff).toEqual({ baseS: 30, maxS: 600 });
    expect(c.maxSendAttempts).toBe(5);
    expect(c.maxReviewAttempts).toBe(3);
    expect(c.minWorkTimeS).toBe(3600);
    expect(c.stateFile).toBe(".state/attempts.json");
    expect(c.agentSkill).toBe("audit");
  });

  test("every value can be set", () => {
    const c = loadConfig({
      ...fullEnv,
      GAS_WANTED: "20000000",
      GAS_FEE_MARGIN_PCT: "10",
      GAS_FEE_MAX_UGNOT: "50000",
      ACCEPT_MAX_DEPOSIT_UGNOT: "1",
      DELIVER_MAX_DEPOSIT_UGNOT: "2",
      SIMULATE_TXS: "false",
      BACKOFF_BASE_S: "5",
      BACKOFF_MAX_S: "50",
      MAX_SEND_ATTEMPTS: "7",
      MAX_REVIEW_ATTEMPTS: "2",
      MIN_WORK_TIME_S: "7200",
      STATE_FILE: "/var/lib/bot/state.json",
    });
    expect(c.tx).toEqual({
      gasWanted: 20_000_000n,
      gasFeeMarginPct: 10,
      gasFeeMaxUgnot: 50_000n,
      acceptMaxDepositUgnot: 1n,
      deliverMaxDepositUgnot: 2n,
      simulate: false,
    });
    expect(c.backoff).toEqual({ baseS: 5, maxS: 50 });
    expect(c.maxSendAttempts).toBe(7);
    expect(c.maxReviewAttempts).toBe(2);
    expect(c.minWorkTimeS).toBe(7200);
    expect(c.stateFile).toBe("/var/lib/bot/state.json");
  });

  test("rejects bad numbers and names the variable, not the value", () => {
    for (const k of [
      "GAS_WANTED",
      "GAS_FEE_MARGIN_PCT",
      "GAS_FEE_MAX_UGNOT",
      "ACCEPT_MAX_DEPOSIT_UGNOT",
      "DELIVER_MAX_DEPOSIT_UGNOT",
      "BACKOFF_BASE_S",
      "BACKOFF_MAX_S",
      "MAX_SEND_ATTEMPTS",
      "MAX_REVIEW_ATTEMPTS",
      "MIN_WORK_TIME_S",
    ]) {
      for (const bad of ["abc", "-1", "1.5"]) {
        let msg = "";
        try {
          loadConfig({ ...fullEnv, [k]: bad });
        } catch (e) {
          msg = (e as Error).message;
        }
        expect(msg).toContain(k);
      }
    }
    expect(() => loadConfig({ ...fullEnv, GAS_WANTED: "0" })).toThrow("GAS_WANTED");
    expect(() => loadConfig({ ...fullEnv, MAX_SEND_ATTEMPTS: "0" })).toThrow("MAX_SEND_ATTEMPTS");
    expect(() => loadConfig({ ...fullEnv, BACKOFF_BASE_S: "0" })).toThrow("BACKOFF_BASE_S");
  });

  test("the maximum backoff cannot be below the first delay", () => {
    expect(() => loadConfig({ ...fullEnv, BACKOFF_BASE_S: "100", BACKOFF_MAX_S: "50" })).toThrow("BACKOFF_MAX_S");
  });

  test("SIMULATE_TXS accepts true or false only", () => {
    expect(loadConfig({ ...fullEnv, SIMULATE_TXS: "true" }).tx.simulate).toBe(true);
    expect(() => loadConfig({ ...fullEnv, SIMULATE_TXS: "yes" })).toThrow("SIMULATE_TXS");
  });
});

describe("AGENT_SKILL", () => {
  test("audit or explain; explain gets its own default state file", () => {
    expect(loadConfig({ ...fullEnv, AGENT_SKILL: "audit" }).agentSkill).toBe("audit");
    const c = loadConfig({ ...fullEnv, AGENT_SKILL: " explain " });
    expect(c.agentSkill).toBe("explain");
    expect(c.stateFile).toBe(".state/attempts-explain.json");
  });

  test("STATE_FILE still wins over the skill default", () => {
    const c = loadConfig({ ...fullEnv, AGENT_SKILL: "explain", STATE_FILE: "/tmp/e.json" });
    expect(c.stateFile).toBe("/tmp/e.json");
  });

  test("anything else is rejected by name", () => {
    expect(() => loadConfig({ ...fullEnv, AGENT_SKILL: "Audit" })).toThrow("AGENT_SKILL must be audit or explain");
    expect(() => loadConfig({ ...fullEnv, AGENT_SKILL: "summarize" })).toThrow("AGENT_SKILL must be audit or explain");
  });
});
