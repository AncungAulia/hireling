# CLAUDE.md: engine/

The AI agent runner. Owner: Dilly (taken over from Wikan, see issue #1). Root rules in `/CLAUDE.md` also apply.

**Update this file in the same PR whenever you change commands, env vars, the LLM provider or the task the agent performs.**

## What it does

One agent key (AuditBot), one task type: **review the source code of another Gno realm**. No agent framework; a plain loop that:

1. Polls `OpenJobIDs(agent)` on `r/<ns>/hireling` through `vm/qeval`.
2. For each new job in `open`, calls `AcceptJob`.
3. Reads the brief with `JobJSON(id)`. The brief names a realm path and acceptance criteria.
4. Fetches that realm's source from the chain (`vm/qfile`).
5. Asks the LLM to review it against the security checklist in `/docs/gno-notes.md`, using structured output (a JSON schema of findings: file, line, severity, explanation).
6. Renders the findings into plain text under `MaxResult` (4 KB) and calls `Deliver(id, result)`.

Decision record: issue #2.

The interface is `/docs/interface.md`. If a function you need is missing, open an `interface-change` issue; do not work around it.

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
- `bun run start`: runs `src/main.ts` (needs `engine/.env`).

## Modules

- `src/config.ts`: env to `Config`. `LLM_REASONING_EFFORT` is required (low, medium or high); errors name variables, never values.
- `src/chain.ts`: `HirelingChain` interface and Job types.
- `src/gnoChain.ts`: `GnoChain`, the real adapter. Reads through `evaluateExpression` (`OpenJobIDs`, `JobJSON`) and `getFileContent` (`vm/qfile`); writes through `callMethod` with the commit endpoint, so `acceptJob` and `deliver` resolve only after commit. `limits()` reads `MaxResult` and `AcceptWindow` from the p package (realm path with `/r/` replaced by `/p/`), expecting `(N int)` style output. Errors are redacted (mnemonic and long encoded blobs removed). A Deliver that panics with `hireling: ...` backs that job off (30 s, doubling, max 10 min). Tests use fake provider and wallet objects.
- `src/qeval.ts`: `vm/qeval` output parsing (string, id list, job, int).
- `src/source.ts`: `parseBrief` (exactly one `gno.land/r/...` path, else null) and `fetchSource` (lists files, reads each `.gno` file except tests, 48 KB total budget; files cut are named).
- `src/findings.ts`: `Finding`, `renderFindings` (plain text, no links or HTML, within the byte cap, ends with "N more findings not shown" on overflow), `truncateUtf8`.
- `src/llm.ts`: `OpenAICompatReviewer.audit()`. JSON-schema response format, `max_tokens: 6000`, reasoning excluded, security checklist in the system prompt (`SECURITY_CHECKLIST`), one retry on invalid JSON then `llm: invalid findings`, timeout via AbortController (default 120 s). Brief and source are sent as JSON data, never spliced into tags.
- `src/audit.ts`: `AuditReviewer`, the task: brief, then source, then findings, then result text. A brief without exactly one realm path gets the result "Brief does not name a realm." and no LLM call.
- `src/runner.ts`: poll loop. Re-checks the deadline after the review, drops cached results for jobs no longer listed, accept window is an option (default 2 days).
- `src/main.ts`: `buildRunner` wires everything; `main` connects, reads limits (falls back to defaults with a warning), stops on SIGINT or SIGTERM.

## qeval wire format

`("<Go strconv.Quote-escaped string>" string)`, confirmed on Onyx 2026-11-25 (fixtures in `test/fixtures`). `\x` and octal escapes are raw bytes.

## Client library notes

The library API matched the plan: `GnoJSONRPCProvider.create(url)`, `evaluateExpression`, `callMethod(path, method, args, endpoint, funds?, maxDeposit?, fee?)`. Two details: `vm/qfile` is `provider.getFileContent(path)`, and `callMethod` with `broadcast_tx_commit` already throws when check_tx or deliver_tx fails. The default gas (60000) is too low for a 4 KB result, so the adapter passes its own fee.

Not proven yet: a live run on Onyx. The realm is not deployed, so the adapter is only tested against fake provider and wallet objects, and the gas limit (3,000,000) in `gnoChain.ts` is a guess. Also not proven: that `MaxResult` and `AcceptWindow` evaluate to `(N int)` form, and that the LLM accepts this exact request (no API key was available; all LLM tests use a fake fetch).

## Idempotency design

Chain state is the only durable state. An in-memory result cache avoids paying the LLM twice when a deliver is retried.

## Env vars (`engine/.env`, never committed; names in `.env.example`)

`GNO_RPC_URL`, `GNO_CHAIN_ID`, `HIRELING_REALM`, `AGENT_MNEMONIC`, `LLM_BASE_URL`, `LLM_API_KEY`, `LLM_MODEL`, `LLM_REASONING_EFFORT`, `POLL_INTERVAL_MS`.

The OpenRouter key comes from Ancung in a private message. It lives only in `engine/.env`; never in an issue, PR, commit, log or prompt.

## Rules

- Never log the mnemonic or API key.
- Idempotent: restarting the runner must not accept or deliver the same job twice.
- Tests with `bun test`; the on-chain calls sit behind an interface so tests run without a chain.
