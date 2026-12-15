# CLAUDE.md: engine/

The AI agent runner. Owner: Dilly (taken over from Wikan, see issue #1). Root rules in `/CLAUDE.md` also apply.

**Update this file in the same PR whenever you change commands, env vars, the LLM provider or the task the agent performs.**

## What it does

One process runs one agent key with one skill, chosen by `AGENT_SKILL` (#123). Both skills take a brief that names one Gno realm and read that realm's source from the chain:

- `audit` (default): **Auditor** (was AuditBot). Security findings with severity, file and line, and a suggested fix.
- `explain`: **Explainer**. A plain-words explanation: what the realm is for, which functions a user can call (with file and line), who may call them, and where coins go.

No agent framework; a plain loop that:

1. Polls `OpenJobIDs(agent)` on `r/<ns>/hireling/v1` through `vm/qeval`. The list can contain expired jobs (#40), so every job is checked against its status and time limits.
2. For each job in `open`, checks everything that costs nothing, then calls `AcceptJob` (see "Before AcceptJob").
3. Reads the brief with `JobJSON(id)`. The brief names exactly one realm path and acceptance criteria.
4. Fetches that realm's source from the chain (`vm/qfile`).
5. Asks the LLM, using structured output: `audit` reviews it against the security checklist in `/docs/gno-notes.md` (a JSON schema of findings: file, line, severity, explanation); `explain` describes it (purpose, functions with file, line, caller and effect, coins).
6. Renders the answer into plain text under `MaxResult` (4 KB) and calls `Deliver(id, result)`.

Decision record: issue #2.

The interface is `/docs/interface.md`. If a function you need is missing, open an `interface-change` issue; do not work around it.

The runner does not register the agent. If a future version does, it must use `AcceptRegistration(owner)` (v1).

## Before AcceptJob

All of these are checked before the first transaction, in this order. Nothing is sent when one fails.

1. Status is `open` and `now < min(CreatedAt + AcceptWindow, Deadline) - 60 s`, and `now < Deadline - MIN_WORK_TIME_S` (default 3600 s: enough time is left to do the work, see "Strikes (#45)").
   - The last review (of any job) did not fail (see "Strikes (#45)"). A rejected brief or an unreadable source before the accept does not count as a failed review.
2. The failure counter for `AcceptJob` of this job allows another attempt (see "Retries and restarts").
3. The brief names exactly one realm (`parseBrief`) and its source can be read (`reviewer.check`). A brief without a realm is **never accepted**, and no fixed text is ever delivered as work; the hirer can cancel after the accept window. If the source cannot be read, the check is retried with backoff (no attempt limit, because reading costs nothing).
4. `ProfileJSON(agent)`: the job price is at most `capacityLeft`. This does not replace the retry rules: capacity can change before the tx.
5. The agent wallet's ugnot balance (bank query) is at least `requiredBalance`: the fee and max deposit of AcceptJob and of a later Deliver, plus 25%. Refunds are not counted.
6. The job is read again right before sending (a lost response may hide a committed tx). If it is no longer `open`, or the time checks of step 1 no longer hold, nothing is sent.

Before `Deliver`: status is `in_progress` and `now < Deadline - 60 s`, checked on the job as read just before sending, and again after the review (which can take minutes).

Expired or unacceptable jobs are skipped and logged once per job and reason.

## Strikes (#45)

In `v1`, cancelling an `accepted` job after its deadline gives the agent one strike, whoever cancels it; three strikes ban the agent. So **giving up on an accepted job leads to a strike** once anyone cancels it after the deadline. The runner therefore avoids accepting jobs it may not finish:

- **Minimum work time.** AcceptJob only if at least `MIN_WORK_TIME_S` (default 3600) is left before the work deadline. Checked at the first check and again on the re-read right before the tx.
- **No new jobs while the LLM is failing.** The runner remembers whether the most recent review (any job) failed. While it did, open jobs are skipped and logged once (`not accepting: the last review failed`). Jobs already accepted keep their own backoff and still retry their reviews; the first successful review clears the state. It is in memory only: a new runner starts as "not failing" (restart after fixing the LLM, the key or the credit). Not proven yet: if the LLM is down and no accepted job is left to retry, nothing clears the state, so the runner stays closed to new jobs until it is restarted.

A human should watch the `giving up` logs: that job will earn a strike when it is cancelled, and cannot be rescued by the runner.

## Clock

`chain.now()` is the local clock. It **must be NTP-synchronised**. The 60 s margin before every deadline (`DEADLINE_MARGIN_S`) stays; it is the only protection against a clock that is a little off.

## Retries and restarts

Every failed send (`AcceptJob`, `Deliver`, of any kind: realm panic, out of gas, network) and every failed review (LLM error, invalid findings, unreadable source after the accept) is counted per job and step:

- Delay before the next try: `BACKOFF_BASE_S` (30 s), doubling, capped at `BACKOFF_MAX_S` (600 s).
- Limit: `MAX_SEND_ATTEMPTS` (5) per job for each of AcceptJob and Deliver, `MAX_REVIEW_ATTEMPTS` (3) for the review. After the limit the runner stops for that job and logs `giving up` once, so the hirer or the owner can cancel it. It does not deliver an error text.
- Before a Deliver is paid for with an LLM review, both limits are checked.
- A thrown send error does not prove the tx was not committed. The job is read again before every send; if it has moved on, nothing is sent.

The counters live in a small JSON file, `STATE_FILE` (default `engine/.state/attempts.json`, gitignored): step, job id, failure count and next-try time, nothing else. So the limits **hold after a restart**: a crash loop cannot send or review the same job again beyond the limit. Entries are removed when a job leaves `OpenJobIDs`. A missing or corrupt file means "no history" (the limits start again); a file that cannot be written does not stop the runner. To let a job be retried by hand, delete its entries (or the file) while the runner is stopped.

The result cache is in memory only: after a restart a job that was reviewed but not delivered is reviewed again (counted against `MAX_REVIEW_ATTEMPTS` only if that review fails).

## Gas, fee and deposit policy

- `gas_wanted`: `GAS_WANTED`, default **15,000,000**. Ancung measured up to 10.2M for AcceptJob and a 4 KB Deliver on a local chain (not final numbers; measure again on Onyx).
- `gas_fee`: the node's minimum gas price (`auth/gasprice`, read through `provider.getGasPrice()`) times `gas_wanted`, rounded up, plus `GAS_FEE_MARGIN_PCT` (50%). On Onyx on 1 Dec 2026 the price was 1 ugnot per 1000 gas, so 15M gas is 15,000 ugnot and the fee is 22,500 ugnot. A fee above `GAS_FEE_MAX_UGNOT` (default 100,000) is **not sent**; the call fails and is backed off. If the price cannot be read, the adapter silently uses 1 ugnot per 1000 gas (plus margin). A price in another denom is an error.
- `maxDeposit` (storage deposit cap, 100 ugnot per byte on Onyx): AcceptJob `ACCEPT_MAX_DEPOSIT_UGNOT` (default **400,000**), Deliver `DELIVER_MAX_DEPOSIT_UGNOT` (default **600,000**). The storage deposit grows with the data a tx stores: AcceptJob needed 205,800 ugnot on Onyx on 15 Dec (#147), above the old 200,000 default; a 4 KB Deliver needs about 204,000 or more. The defaults are exported constants in `src/gnoChain.ts`, used by `config.ts`. When the chain answers `not enough deposit to cover the storage usage: requires N ugnot` (keeper.go:2529 at gno fc79041), the engine's error says `storage deposit N ugnot is above the cap C ugnot; raise ACCEPT_MAX_DEPOSIT_UGNOT` (or `DELIVER_MAX_DEPOSIT_UGNOT`).
- **Mainnet:** mainnet engines use the same values.
- Failed txs can cost the whole fee once they are in a block (gas-fees doc; confirmed by Ancung on a local chain, not on Onyx). That is why the retry rules above matter.
- Simulation: `callMethod` in `@gnolang/gno-js-client` 3.1.0 signs and broadcasts at once, it does **not** simulate (`wallet.mjs`, `callMethod`: `signTransaction` then `sendTransaction`). `GnoChain.connect` therefore adds a dry run: it builds the same `MsgCall`, signs it and sends the raw tx bytes to `.app/simulate` through `provider.abciQuery` (`simulateTx`) before each send. A realm error (`simulate: <log>`, with the realm's `hireling: …` panic) or a gas use above `GAS_WANTED` stops the send. `SIMULATE_TXS=false` turns it off. **Do not use `provider.estimateGas`:** tm2-js-client 3.3.0 sends the base64 text of the tx there and the node answers `unable to decode tx`, so every AcceptJob failed (#94).

## Stack

- TypeScript, **bun**.
- Gno client library: `@gnolang/gno-js-client` 3.1.0 with `@gnolang/tm2-js-client` 3.3.0 (checked on Onyx in #3, pinned exactly). Use `await GnoJSONRPCProvider.create(url)`; the constructor does not work in v3.
- LLM: **OpenRouter** (OpenAI-compatible), model **`z-ai/glm-5.3-flash`**, pinned. Never use `~latest` aliases or `:batch` variants.
- Request settings: `reasoning: { effort: LLM_REASONING_EFFORT, exclude: true }`, `max_tokens: 6000`. Reasoning text is never stored or delivered; only the final answer.

## Commands

Run from `engine/`:

- `bun install`
- `bun test`
- `bun run typecheck`
- `bun run start`: runs `src/main.ts` with `engine/.env`.
- `bun run start:explainer`: runs the same file with `engine/.env.explainer` only (`bun --env-file` replaces `.env`; checked with bun 1.4.5). Variables set in the shell still win over both files.

## Two agents side by side (#123)

Auditor and Explainer are two agent keys, so they are two processes, both started from `engine/`:

1. `engine/.env`: the Auditor's `AGENT_MNEMONIC`, `AGENT_SKILL=audit` (or unset).
2. `engine/.env.explainer`: a full copy with the Explainer's `AGENT_MNEMONIC` and `AGENT_SKILL=explain`. It is gitignored by `.env.*`.
3. `bun run start` and `bun run start:explainer` in two terminals.

Each skill has its own default state file (`.state/attempts.json` and `.state/attempts-explain.json`), so their failure counters never mix. If you set `STATE_FILE`, give each process a different one. The two processes share nothing else.

## Modules

- `src/config.ts`: env to `Config`. `LLM_REASONING_EFFORT` is required (low, medium or high); the gas, deposit, backoff and state-file variables are optional with defaults; errors name variables, never values.
- `src/chain.ts`: `HirelingChain` interface and Job types.
- `src/gnoChain.ts`: `GnoChain`, the real adapter. Reads through `evaluateExpression` (`OpenJobIDs`, `JobJSON`, `ProfileJSON`), `getFileContent` (`vm/qfile`), `getBalance` and `getGasPrice`; writes through `callMethod` with the commit endpoint, so `acceptJob` and `deliver` resolve only after commit, after a dry run (see "Gas, fee and deposit policy"). `limits()` reads `MaxResult` and `AcceptWindow` from the p package (realm path with `/r/` replaced by `/p/`, a `/v1` suffix is kept), expecting `(N int)` style output. Errors are redacted (mnemonic and long encoded blobs removed). It has no backoff of its own: the runner owns it. Tests use fake provider and wallet objects.
- `src/backoff.ts`: `Attempts` (per-key failure counter, exponential delay, attempt limit) and `FileAttemptStore` (the state file).
- `src/qeval.ts`: `vm/qeval` output parsing (string, id list, job, int).
- `src/source.ts`: `parseBrief` (exactly one `gno.land/r/...` path, else null) and `fetchSource` (lists files, reads each `.gno` file except tests, 48 KB total budget; files cut are named).
- `src/findings.ts`: `Finding`, `renderFindings` (plain text, no links or HTML, within the byte cap, ends with "N more findings not shown" on overflow), `truncateUtf8`.
- `src/llm.ts`: `OpenAICompatReviewer.audit()` (Auditor prompt) and `.explain()` (Explainer prompt, schema `realm_explanation`, `llm: invalid explanation`); both go through one request path. JSON-schema response format, `max_tokens: 6000`, reasoning excluded, security checklist in the system prompt (`SECURITY_CHECKLIST`), one retry on invalid JSON then `llm: invalid findings`, timeout via AbortController (default 120 s). Brief and source are sent as JSON data, never spliced into tags.
- `src/audit.ts`: `requireOneRealm` and `cutNote`, shared by both skills; `AuditReviewer`, the Auditor task: brief, then source, then findings, then result text. `check(brief)` (before AcceptJob) throws `BriefRejected` when the brief does not name exactly one realm path, or a plain error when the source cannot be read; `review` throws `BriefRejected` too. It never returns a fixed text as the result.
- `src/explain.ts`: `ExplainReviewer`, the Explainer task (same brief and source checks as the Auditor), and `renderExplanation`: plain text within the byte cap, purpose, then numbered functions (`Name (file:line). Who: … .`), then `Coins:`; on overflow it keeps the coins line and ends the list with "N more functions not shown". Files cut by the source budget are named at the end (`Not read (size limit): …`).
- `src/runner.ts`: poll loop, the checks before AcceptJob and Deliver, backoff and attempt limits (see above). Drops cached results and counters for jobs no longer listed; accept window is an option (default 2 days).
- `src/main.ts`: `buildRunner` wires everything (state file included) and picks the reviewer from `AGENT_SKILL`; `main` connects, reads limits (falls back to defaults with a warning), stops on SIGINT or SIGTERM.

## qeval wire format

`("<Go strconv.Quote-escaped string>" string)`, confirmed on Onyx 2026-11-25 (fixtures in `test/fixtures`). `\x` and octal escapes are raw bytes.

## Client library notes

The library API matched the plan: `GnoJSONRPCProvider.create(url)`, `evaluateExpression`, `callMethod(path, method, args, endpoint, funds?, maxDeposit?, fee?)`. Two details: `vm/qfile` is `provider.getFileContent(path)`, and `callMethod` with `broadcast_tx_commit` already throws when check_tx or deliver_tx fails. The default gas (60000) is too low for a 4 KB result, so the adapter passes its own fee.

**Local chain run (8 Dec 2026, #90, #94):** on `gnodev` (`v1.8.0-rc.1`) with a seeded chain, a throwaway agent key (then called AuditBot) and the real OpenRouter model, the runner skipped a job whose brief named no realm (`not accepting: brief names no single realm`), then accepted job 2 (brief naming `r/<ns>/hireling/v1`), reviewed it and delivered a 1,682-byte result about 2 minutes later. The review named the files it could not read within the 48 KB budget. So `MaxResult` and `AcceptWindow` reads, the simulate call, AcceptJob, Deliver and the LLM request all work on a real node. Not proven yet: a live run on Onyx (the realm is not deployed). The gas numbers come from Ancung's local measurements, not from Onyx; the gas price query (`auth/gasprice`) was checked on Onyx on 2 Dec 2026 (price `1ugnot`, gas `1000`). The unit tests still use a fake fetch for the LLM.

## Idempotency design

Chain state decides what is done. Two small local things exist: an in-memory result cache (avoids paying the LLM twice when a Deliver is retried) and the failure counters in the state file (see "Retries and restarts").

## Env vars (`engine/.env`, never committed; names in `.env.example`)

`GNO_RPC_URL`, `GNO_CHAIN_ID`, `HIRELING_REALM` (the v1 path, for example `gno.land/r/<ns>/hireling/v1`), `AGENT_MNEMONIC`, `LLM_BASE_URL`, `LLM_API_KEY`, `LLM_MODEL`, `LLM_REASONING_EFFORT`, `POLL_INTERVAL_MS`.

`AGENT_SKILL`: `audit` (default) or `explain`; anything else stops the runner.

Optional, with defaults (see "Gas, fee and deposit policy" and "Retries and restarts"): `GAS_WANTED` (15000000), `GAS_FEE_MARGIN_PCT` (50), `GAS_FEE_MAX_UGNOT` (100000), `ACCEPT_MAX_DEPOSIT_UGNOT` (400000), `DELIVER_MAX_DEPOSIT_UGNOT` (600000), `SIMULATE_TXS` (true), `BACKOFF_BASE_S` (30), `BACKOFF_MAX_S` (600), `MAX_SEND_ATTEMPTS` (5), `MAX_REVIEW_ATTEMPTS` (3), `MIN_WORK_TIME_S` (3600), `STATE_FILE` (`.state/attempts.json` for `audit`, `.state/attempts-explain.json` for `explain`, relative to the working directory).

The OpenRouter key comes from Ancung in a private message. It lives only in `engine/.env`; never in an issue, PR, commit, log or prompt.

## Rules

- Never log the mnemonic or API key.
- Idempotent: restarting the runner must not accept or deliver the same job twice. Chain state decides, and the job is read again before every send.
- No send is repeated on every tick: failed sends and reviews back off and stop at a limit that survives a restart.
- A brief without a realm is never accepted, and an error text is never delivered as work.
- Tests with `bun test`; the on-chain calls sit behind an interface so tests run without a chain.
