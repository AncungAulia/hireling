import { DEFAULT_ACCEPT_MAX_DEPOSIT_UGNOT, DEFAULT_DELIVER_MAX_DEPOSIT_UGNOT } from "./gnoChain";

export type ReasoningEffort = "low" | "medium" | "high";

/** What the agent does with a brief (#123): `audit` (Auditor) or `explain` (Explainer). */
export type AgentSkill = "audit" | "explain";

export interface Config {
  rpcUrl: string;
  chainId: string;
  realm: string;
  mnemonic: string;
  llmBaseUrl: string;
  llmApiKey: string;
  llmModel: string;
  llmReasoningEffort: ReasoningEffort;
  agentSkill: AgentSkill;
  pollIntervalMs: number;
  /** Gas, fee and storage-deposit policy of the agent's txs (ugnot, gas units). */
  tx: {
    gasWanted: bigint;
    gasFeeMarginPct: number;
    gasFeeMaxUgnot: bigint;
    acceptMaxDepositUgnot: bigint;
    deliverMaxDepositUgnot: bigint;
    simulate: boolean;
  };
  /** Per-job retry delay in seconds: first delay, doubling up to the maximum. */
  backoff: { baseS: number; maxS: number };
  maxSendAttempts: number;
  maxReviewAttempts: number;
  /** AcceptJob only if at least this many seconds are left before the work deadline (#45). */
  minWorkTimeS: number;
  /** File with failure counters, so attempt limits survive a restart. */
  stateFile: string;
}

const DEFAULT_POLL_INTERVAL_MS = 5000;
const MIN_POLL_INTERVAL_MS = 1000;

const REQUIRED = [
  "GNO_RPC_URL",
  "GNO_CHAIN_ID",
  "HIRELING_REALM",
  "AGENT_MNEMONIC",
  "LLM_BASE_URL",
  "LLM_API_KEY",
  "LLM_MODEL",
  "LLM_REASONING_EFFORT",
] as const;

type Env = Record<string, string | undefined>;

// Optional non-negative integer. Errors name the variable, never its value.
function int(env: Env, name: string, dflt: number, min = 0): number {
  const raw = env[name]?.trim();
  if (!raw) return dflt;
  const n = Number(raw);
  if (!/^\d+$/.test(raw) || !Number.isSafeInteger(n) || n < min) {
    throw new Error(`${name} must be an integer >= ${min}`);
  }
  return n;
}

// Error messages name variables only, never their values (they may be secrets).
export function loadConfig(env: Env): Config {
  const missing = REQUIRED.filter((k) => !env[k]?.trim());
  if (missing.length > 0) {
    throw new Error(`Missing required env vars: ${missing.join(", ")}`);
  }

  const effort = env.LLM_REASONING_EFFORT!.trim();
  if (effort !== "low" && effort !== "medium" && effort !== "high") {
    throw new Error("LLM_REASONING_EFFORT must be one of: low, medium, high");
  }

  const rawInterval = env.POLL_INTERVAL_MS?.trim();
  let pollIntervalMs = DEFAULT_POLL_INTERVAL_MS;
  if (rawInterval) {
    pollIntervalMs = Number(rawInterval);
    if (!Number.isInteger(pollIntervalMs) || pollIntervalMs < MIN_POLL_INTERVAL_MS) {
      throw new Error(
        `POLL_INTERVAL_MS must be an integer >= ${MIN_POLL_INTERVAL_MS}`,
      );
    }
  }

  const rawSim = env.SIMULATE_TXS?.trim();
  if (rawSim && rawSim !== "true" && rawSim !== "false") throw new Error("SIMULATE_TXS must be true or false");

  const skill = env.AGENT_SKILL?.trim() || "audit";
  if (skill !== "audit" && skill !== "explain") throw new Error("AGENT_SKILL must be audit or explain");

  const baseS = int(env, "BACKOFF_BASE_S", 30, 1);
  const maxS = int(env, "BACKOFF_MAX_S", 600, 1);
  if (maxS < baseS) throw new Error("BACKOFF_MAX_S must be >= BACKOFF_BASE_S");

  return {
    rpcUrl: env.GNO_RPC_URL!.trim(),
    chainId: env.GNO_CHAIN_ID!.trim(),
    realm: env.HIRELING_REALM!.trim(),
    mnemonic: env.AGENT_MNEMONIC!.trim(),
    llmBaseUrl: env.LLM_BASE_URL!.trim(),
    llmApiKey: env.LLM_API_KEY!.trim(),
    llmModel: env.LLM_MODEL!.trim(),
    llmReasoningEffort: effort,
    agentSkill: skill,
    pollIntervalMs,
    tx: {
      gasWanted: BigInt(int(env, "GAS_WANTED", 15_000_000, 1)),
      gasFeeMarginPct: int(env, "GAS_FEE_MARGIN_PCT", 50),
      gasFeeMaxUgnot: BigInt(int(env, "GAS_FEE_MAX_UGNOT", 100_000, 1)),
      acceptMaxDepositUgnot: BigInt(int(env, "ACCEPT_MAX_DEPOSIT_UGNOT", Number(DEFAULT_ACCEPT_MAX_DEPOSIT_UGNOT))),
      deliverMaxDepositUgnot: BigInt(int(env, "DELIVER_MAX_DEPOSIT_UGNOT", Number(DEFAULT_DELIVER_MAX_DEPOSIT_UGNOT))),
      simulate: rawSim !== "false",
    },
    backoff: { baseS, maxS },
    maxSendAttempts: int(env, "MAX_SEND_ATTEMPTS", 5, 1),
    maxReviewAttempts: int(env, "MAX_REVIEW_ATTEMPTS", 3, 1),
    minWorkTimeS: int(env, "MIN_WORK_TIME_S", 3600),
    // Each skill has its own default, so two agents can run side by side from engine/.
    stateFile: env.STATE_FILE?.trim() || (skill === "audit" ? ".state/attempts.json" : ".state/attempts-explain.json"),
  };
}
