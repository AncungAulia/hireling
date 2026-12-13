import { AuditReviewer } from "./audit";
import { Attempts, FileAttemptStore } from "./backoff";
import type { HirelingChain } from "./chain";
import { loadConfig, type Config } from "./config";
import { MAX_RESULT_BYTES } from "./findings";
import { ExplainReviewer } from "./explain";
import { GnoChain, type ChainLimits } from "./gnoChain";
import { OpenAICompatReviewer, type Reviewer } from "./llm";
import { ACCEPT_WINDOW_S, Runner, type Logger } from "./runner";
import { fetchSource, type QFile } from "./source";

/** Wires config, chain, LLM and source reader into a Runner. No network until tick(). */
export function buildRunner(deps: {
  cfg: Config;
  chain: HirelingChain;
  qfile: QFile;
  limits: ChainLimits;
  log: Logger;
  fetch?: typeof fetch;
  /** Failure counters; defaults to the state file named in the config. */
  attempts?: Attempts;
}): Runner {
  const { cfg } = deps;
  const llm = new OpenAICompatReviewer({
    baseUrl: cfg.llmBaseUrl,
    apiKey: cfg.llmApiKey,
    model: cfg.llmModel,
    reasoningEffort: cfg.llmReasoningEffort,
    fetch: deps.fetch,
  });
  // AGENT_SKILL picks the task (#123). Both read the brief and the source the same way.
  const task = {
    llm,
    fetchSource: (realmPath: string) => fetchSource(realmPath, deps.qfile),
    maxResultBytes: deps.limits.maxResultBytes,
  };
  const reviewer: Reviewer = cfg.agentSkill === "explain" ? new ExplainReviewer(task) : new AuditReviewer(task);
  return new Runner({
    chain: deps.chain,
    reviewer,
    log: deps.log,
    acceptWindowS: deps.limits.acceptWindowS,
    attempts: deps.attempts ?? new Attempts({ policy: cfg.backoff, store: new FileAttemptStore(cfg.stateFile) }),
    maxSendAttempts: cfg.maxSendAttempts,
    maxReviewAttempts: cfg.maxReviewAttempts,
    minWorkTimeS: cfg.minWorkTimeS,
  });
}

// Logs carry job ids and error messages only: never the mnemonic, the API key, briefs or results.
const log: Logger = {
  info: (msg, f) => console.log(JSON.stringify({ level: "info", msg, ...f })),
  warn: (msg, f) => console.warn(JSON.stringify({ level: "warn", msg, ...f })),
};

async function main(): Promise<void> {
  const cfg = loadConfig(process.env);
  const chain = await GnoChain.connect(cfg);
  let limits: ChainLimits = { maxResultBytes: MAX_RESULT_BYTES, acceptWindowS: ACCEPT_WINDOW_S };
  try {
    limits = await chain.limits();
  } catch (err) {
    log.warn("could not read limits from the p package, using defaults", {
      error: err instanceof Error ? err.message : String(err),
    });
  }
  const runner = buildRunner({ cfg, chain, qfile: (d) => chain.qfile(d), limits, log });

  const ac = new AbortController();
  const stop = () => ac.abort();
  process.on("SIGINT", stop);
  process.on("SIGTERM", stop);

  log.info("started", { realm: cfg.realm, skill: cfg.agentSkill, address: await chain.agentAddress() });
  await runner.run(cfg.pollIntervalMs, ac.signal);
  log.info("stopped");
}

if (import.meta.main) {
  main().catch((err) => {
    console.error(err instanceof Error ? err.message : String(err));
    process.exit(1);
  });
}
