# Workstream #5 (week 0 stubs, `p/hireling`, registry/stake/trust, tavernboard, filetests, scripts) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver Wikan's part of the project after the ownership change (issue #1, PR #16): the Week 0 stubs and checks of issue #3, the pure package `sc/p/hireling`, the registry, stake and Trust API of `sc/r/hireling`, the `r/tavernboard` consumer realm, the adversarial filetests from PRD §10, and the `scripts/` (setup and seed). The `engine/` runner moved to Dilly and is only summarised in "Handed over to Dilly".

**Architecture:** `p/hireling` is a pure package, tested with unit tests (`*_test.gno`) whose expected values come from PRD §5 and §6.1. The Wikan-owned files of `r/hireling` (`registry.gno`, `stake.gno`, `trust.gno`) build on it, and Ancung's job, dispute and council files plug in through a small package-private seam fixed in #19 (names and owners in Task 0). Tavernboard and the filetests are written against the frozen `docs/interface.md`. A filetest that needs Ancung's week-2 code fails until that code lands, which is intended (TDD across workstreams). The scripts are POSIX bash wrappers around `gnokey`, with a dry-run mode that the tests diff against golden output.

**Tech Stack:** Gno on the pinned toolchain (release binaries `v1.8.0-rc.1`, commit `fc79041f4`, #3), `gno`, `gnokey`, `gnodev`; bash + `shellcheck`; for the Gno JS client check only, bun in a scratch folder outside the repo.

**Spec:** `docs/PRD-Hireling.md` (behaviour, values; §5 parameters, §6.1 formula and example table, §9.3 pools, §10 filetest list), `docs/interface.md` (signatures, frozen), `sc/CLAUDE.md`, `scripts/CLAUDE.md`, `docs/gno-notes.md`. Issues and PRs: #5 (this workstream), #1 and PR #16 (ownership), #3 (week 0), #4 (`sc/` core), #9, #10, #11 and #19 (decisions), PR #21 (stubs), PR #22 (interface change: `/v0` paths, `Pool.RewardDebt`), PR #20 (persona rename).

## Ownership (from PR #16)

| Who | Owns |
|---|---|
| Wikan (this plan) | `sc/p/hireling` (whole package); `sc/r/hireling` registry, stake and Trust API (everything except `render.gno` and except jobs, escrow, disputes, council); `sc/r/tavernboard`; all `*_filetest.gno`; `scripts/`; Wikan's parts of #3 |
| Dilly | `engine/`; `sc/r/hireling/render.gno`; `apps/fe`; `design/` |
| Ancung | `sc/r/hireling` jobs, escrow, disputes, council (week-2 code); the deployer key and every deploy (namespace `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`); final review; `docs/` |

## Dependencies and order

Today is 29 Nov 2026. Dates are targets inside the windows of PRD §12 and issue #1: #3 first (Dilly waits on it), P0 `sc/` by the 1 Dec testnet deploy (NFR-07), tavernboard, then the filetests in week 2 (4–10 Dec), then the scripts.

| Task | Target date | Blocked by |
|---|---|---|
| 0 Decisions (issue #19, U1–U13, all answered) | done 29 Nov | — |
| 1 #3 Wikan part: stubs (done, PR #21/#22), OQ-9, JS client, toolchain record | 29–30 Nov (OQ-9 answer posted by 30 Nov; Dilly's cut-off is 4 Dec) | — |
| 2 Test-environment harness spike | 30 Nov | Task 1 stubs |
| 3 `p/hireling`: constants, `ISqrt` | 30 Nov | Task 1 |
| 4 `p/hireling`: `TrustScore`, `RequiredSelfStake` | 30 Nov | Task 3 |
| 5 `p/hireling`: `SplitFee`, `DisputeDeposit`, `OwnerSlash` | 30 Nov | Task 3 |
| 6 `p/hireling`: `Pool` | 1 Dec (morning) | Task 3 |
| 7 `r/hireling` registry | 1 Dec | Tasks 2, 3 |
| 8 `r/hireling` stake A: `Vouch`, `Activate` | 1 Dec | Tasks 6, 7 |
| 9 `r/hireling` Trust API, `ProfileJSON`, `TreasuryBalance` | 1 Dec | Tasks 4, 8 |
| **`v0` deploy of `p/hireling` and the P0 realm** (scope: `p/hireling`, registry, `Vouch`, `Activate`, Trust API, `ProfileJSON`, `TreasuryBalance`) | **1 Dec, run by Ancung** | Tasks 3–9 merged |
| 10 `r/hireling` stake B: `RequestUnbond`, `Withdraw` (ships in `v1`, with the Render pages of #17) | 2–3 Dec | Task 8 |
| 11 `r/tavernboard` (deployed by Ancung against the current version path; redeployed when `v1` ships) | 2–3 Dec | Task 9 deployed (or local `gnodev`) |
| 12 Filetests A: registry and stake (only Wikan's code) | 4–6 Dec | Tasks 2, 7, 8, 10 |
| 13 Filetests B: payment guards, render, escrow | 8–10 Dec | Ancung's job/escrow code (week 2); `adv_11` also needs Dilly's `render.gno` |
| 14 Filetests C: disputes and council | 9–11 Dec | Ancung's dispute/council code (week 2) |
| 15 Filetests D: treasury and gas | 10–11 Dec | Tasks 13, 14 |
| 16 `scripts/setup-wsl.sh` | 3 Dec | Task 1 (pinned toolchain) |
| 17 `scripts/seed.sh` | dry-run 4 Dec; live register and vouch steps 5 Dec; live job step 11 Dec | `v0` deploy; Ancung's `CreateJob` for the job step |
| 18 Docs (`sc/CLAUDE.md`, `scripts/CLAUDE.md`, README Tavernboard section) | 12 Dec | everything above |

A bug found after the `v0` deploy never edits `v0` (packages are immutable): it ships as a new `v1` path, and the realm and tavernboard are redeployed against it (#19 U1). Only the testnet constant set exists for the hackathon.

Write the week-2 filetests against the stubs on the dates shown. They compile at once and turn green when Ancung's code lands. Week 2 ends on 10 Dec, so the hard stop for green filetests is 12 Dec, before the feature freeze on 16 Dec.

Start with Task 0 and Task 1.

## Global Constraints

- Everything in the repo and on GitHub is English (root `CLAUDE.md` rule 1).
- Network: Onyx, chain id `onyx-1`, RPC `https://rpc.onyx.testnets.gno.land:443`. Deployer namespace: `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`. Only Ancung deploys. Package paths are versioned (`/v0` now, Task 0).
- Dev OS: WSL Ubuntu (root `CLAUDE.md`). Wikan's machine is Windows without WSL today, so installing WSL Ubuntu is step 0 of Task 1. The `gno` installer does not support native Windows.
- Interface is frozen. A missing function means an `interface-change` issue, never a workaround.
- Every realm failure panics with a message that starts with `hireling: ` (tavernboard: `tavernboard: `).
- Amounts are `int64` ugnot; times are Unix seconds; `1 GNOT = 1_000_000 ugnot`.
- Limits: brief ≤ 2 KB (`MaxBrief`), result ≤ 4 KB (`MaxResult`), evidence ≤ 2 KB (`MaxEvidence`), name `MaxName` and desc `MaxDesc`. Values from the PRD (§5.2 #21, NFR-06): `MaxName = 32`, `MaxDesc = 280`; the PRD says characters, the stubs count bytes (ASCII names are the same). Tests use the constant names, never the literals, except the pinned row in `params_test.gno`.
- Time windows (PRD §5): accept 2 days, default deadline 7 days (max 30), dispute window `T = DeliveredAt + 3 days` (dispute only `now < T`, release only `now ≥ T`), vote 5 days, unbond 7 days, vouch warm-up 3 days, council timelock 3 days.
- Filetests reference parameters **by constant name** (`phl.MinSelfStake`, …), never by literal, because testnet and mainnet values differ (PRD §5). Only the unit tests inside `p/hireling` pin the literal testnet values.
- Only import packages that are deployed on Onyx (`docs/gno-notes.md` §12).
- Secrets (`.env`, mnemonics, key passwords) are never logged, printed, committed or put in error messages.
- Scripts read keys and endpoints from env vars, never from arguments, and print every tx hash they produce.
- **Stay in folder:** `sc/p/hireling`, `sc/r/hireling` (except `render.gno`, which is Dilly's, and except Ancung's jobs, escrow, disputes and council files), `sc/r/tavernboard`, `sc/**/*_filetest.gno`, `scripts/`. Exceptions named by issue #3: `sc/CLAUDE.md` and the toolchain lines of the root `CLAUDE.md` (Ancung asked for them). Anything else needs an issue first. PRs touching `sc/` need Ancung's approval (root rule 9).
- Branches `test/5-…`, `feat/5-…`, `docs/5-…`, `chore/3-…`; PRs say `Part of #5` (or `Part of #3`), and only the last one says `Closes #5`.

## Review Focus

1. **`TrustScore` exactness.** PRD §6.1 is `floor(sqrt(G) × 10 × (1 + 0.1·N') × (1 − 0.25·strikes))` with `G` in GNOT. Since `10 × (1 + 0.1·N') = 10 + N'` and `1 − 0.25·s = (4 − s)/4`, the plan implements it as `G = totalStakeUgnot / 1_000_000` (integer division, decided in #19), then `ISqrt(G × (10 + N')² × (4 − s)² / 16)`. For a whole-GNOT `G` this is exact (the floor of a square root equals the floor of the square root of the floor), so every PRD §6.1 row is reproduced (Task 4 pins them). The only deviation from the real-number formula is that a stake with a fraction of a GNOT is truncated to whole GNOT first (`24_999_999` ugnot scores like 24 GNOT, i.e. 48).
2. **Pool rounding and int64 overflow.** Share values may round down but never up, so the sum of all holders' values never exceeds the pool amount (PRD §9.3). Decided in #19: reward precision is `1e6` (not the PRD's `1e12`) and the index is `AccRewardPerShare += reward × 1e6 / TotalShares`, safe for about 9.2M GNOT of cumulative reward. Task 6 pins a large reward below that limit.
3. **`p/hireling` is immutable once deployed** (PRD §5). The 1 Dec `v0` deploy freezes its constants and function behaviour; a fix would need a `v1` path (#19 U1). Tasks 3–6 must be complete and reviewed first.
4. **Same-block boundary at `T`.** `OpenDispute` at exactly `T` must fail and `Release` at exactly `T` must succeed. This relies on `SkipHeights` moving time in exact 5 s steps. Task 2 verifies that, and `adv_12` pins the behaviour.
5. **Seams with Ancung's code** (fee credit, voucher slash, balances). Names and owners are fixed in #19 (U9, Task 0). In `v1` there is no `seam_stubs.gno` and no freeze flag (#40): `job.gno` keeps a disputed job in `OpenJobs` until `Resolve`, and that is what holds back voucher payouts (see `sc/CLAUDE.md`, Seams).
6. **Seed re-run after a partial failure.** Running `seed.sh` twice must skip the steps already done. Pinned by the `seed dry-run with existing profiles skips register steps` golden test (Task 17).

---

### Task 0: Decisions (all answered)

First the decisions of #9, #10 and #11, answered by Ancung:

| Topic | Decision |
|---|---|
| Tavernboard `MinScore` (#9) | **`MinScore = 50`** (25 GNOT total stake, see Task 11). Keep it a named constant |
| Tavernboard post limits (#9) | `MaxPost = 280` bytes. Panics `tavernboard: empty post` and `tavernboard: post too long` |
| Tavernboard render (#9) | Newest first, at most 20 posts, one line `- <short addr> (score N): <escaped text>`, the header states `MinScore`, user text is escaped, no links |
| `IsTrusted` (#9) | `IsTrusted(addr, min)` is true when `TrustScore(addr) >= min` (Ancung adds this to `docs/interface.md` in PR #16) |
| Panic messages in filetests (#10) | Assert only the `hireling: ` prefix via `revive`, if the pinned toolchain supports it (Task 2 checks); otherwise tell Ancung, who publishes exact messages |
| "Constant gas" (#10) | Gas with 1,000 vouchers ≤ 1.05 × gas with 1 voucher, for `Approve` and for `Resolve`. In-test meter if one exists, else `scripts/gas-check.sh` with `-simulate only` on `gnodev` |
| Interface vs PRD (#10) | `docs/interface.md` wins: `Vote(..., choice string)` with `yes\|no\|abstain`; no `pricingHint`; nobody (including the hirer) can `Release` before T, and the hirer uses `Approve` |
| LLM provider and model (#11) | Engine topic, now Dilly's (see "Handed over to Dilly") |

Decided in #19 (Ancung's answers to U1–U13; these are decisions, not open questions):

| # | Decision |
|---|---|
| U1 | Versioned paths: `gno.land/p/<ns>/hireling/v0`, `gno.land/r/<ns>/hireling/v0`, `gno.land/r/<ns>/tavernboard/v0`. A fix ships as `v1` and the realm and tavernboard are redeployed against it. README and `sc/CLAUDE.md` name the current version. Only the testnet constant set exists for the hackathon (mainnet set is roadmap) |
| U2 | Constant types as proposed: amounts, `Bps` and times `int64`; counts `int`; sizes `int` bytes |
| U3 | `ISqrt(x < 0)` panics `hireling: negative input` |
| U4 | `TrustScore` panics on negative `diverseVouchers` or `strikes`; returns 0 when `strikes >= StrikeLimit`; computes in whole GNOT (`stake / 1_000_000`) before `ISqrt`; saturates to `MaxInt64` if a multiplication would still overflow (never panics on large stakes) |
| U5 | `SplitFee`: vouchers and treasury parts are floors, the remainder goes to the **owner**; `price <= 0` panics. `DisputeDeposit = max(price / 10 (floor), MinDisputeDeposit)`. `OwnerSlash`: negative input panics, `selfStake == 0` returns 0 |
| U6 | `Pool`: first share is 1:1; fields `TotalShares`, `TotalAmount`, `AccRewardPerShare` exported; `Deposit(0)`, `Withdraw` of more shares than exist and `AddReward` with 0 shares panic (the realm sends that 15% to the Treasury when `TotalShares == 0`); precision `1e6` with `AccRewardPerShare += reward × 1e6 / TotalShares`; new `func (p *Pool) RewardDebt(shares int64) int64` |
| U7 | Tags: comma-separated, at most 5, each at most 20 chars of `[a-z0-9-]`, else panic. `agent == owner` panics. A profile already at the address panics. Any non-`ugnot` coin in the send panics. The whole send becomes self-stake. `Pending` scores 0. After `TopUpSelfStake` the agent is `Active` again once `selfStake >= RequiredSelfStake(bans)` |
| U8 | Only `Active` agents and `Active` members can be vouched. The owner cannot vouch their own agent. N counts unique vouchers whose **total active stake** in that target is `>= DiversityThreshold`. All boundaries inclusive (`now >= since + VouchWarmup`, `now >= unlockAt`). Owner self-stake unbonds through `RequestUnbond(target = agent)` by the owner: same queue, slashable during the delay, removed from capacity at request time; panics if it would leave `selfStake` below `RequiredSelfStake` while the agent has active jobs |
| U9 | Seam names: `isFrozen(agent) bool` lives in Ancung's `dispute.gno` (stubbed `false`); `activeJobValue(agent) int64` (stubbed `0`); Wikan owns `addVoucherReward(agent, amount)`, `slashVouchers(agent) (removed int64)`, `creditBalance(who, amount)`, `addTreasury(amount)` in `stake.gno`. The stubs sit in `seam_stubs.gno` (PR #21), which Ancung replaces |
| U10 | `ProfileJSON` and `TreasuryBalance` are Wikan's (`trust.gno`); `JobJSON` and `OpenJobIDs` are Ancung's. `capacityLeft = selfStake (unfrozen) - activeJobValue(agent)`; with no jobs it equals `selfStake` |
| U11 | At `init` the council admin is the deployer address `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj` and the council is seeded with the three team addresses (no timelock); the timelock applies to later changes. Filetests use `testutils` addresses for these. Dilly and Wikan post their testnet addresses in #19 |
| U12 | No profile: score 0, so `IsTrusted(addr, min)` is `0 >= min` |
| U13 | `v0` on 1 Dec: `p/hireling`, registry, `Vouch`, `Activate`, Trust API, `ProfileJSON`, `TreasuryBalance`. `v1` on 2–3 Dec: `RequestUnbond`, `Withdraw`, Render pages (#17) |

Interface change from #19 (additive, PR #22): package paths gain `/v0`; `func (p *Pool) RewardDebt(shares int64) int64`.

Open conflicts to confirm with Ancung (not resolved in code or tests):
- `MaxName = 32`, `MaxDesc = 280` (PRD §5.2 #21, NFR-06), measured in bytes.
- `TrustScore` for a negative stake, `DisputeDeposit` for `price <= 0`, `Pool` behaviour when `TotalAmount == 0` but shares exist (fully slashed), and empty tags or an empty tag in the list: not decided in #19. No tests until Ancung answers.

- [ ] **Step 1: Post Wikan's testnet address in #19** (the council seed needs it; Dilly posts hers too). Never paste a mnemonic or key.
- [ ] **Step 2: Copy the decisions into `sc/CLAUDE.md`** in Task 18 (versioned paths, seam, council admin).

---

### Handed over to Dilly (was Tasks 8–12 and the engine part of Task 15)

`engine/` and `sc/r/hireling/render.gno` belong to Dilly now. The engine core is done in **PR #13** (config, qeval parsing, LLM reviewer, runner loop, in-memory fake chain; 54 bun tests). Nothing here is Wikan's work item, except the two inputs marked "from Wikan".

Design that PR #13 implements (kept so it is not lost):
- All chain access sits behind a `HirelingChain` interface (`agentAddress`, `openJobIds`, `job`, `acceptJob`, `deliver`, `now`), so `bun test` runs on a `FakeChain`. Qeval strings come back as `("…" string)`.
- The result is cut to ≤ 4096 **bytes** (`MaxResult`) without splitting a code point.
- `Runner.tick` per job: skip foreign jobs; accept an `open` job only inside the accept window; deliver an `in_progress` job only before `deadline − margin`; cache the review result in memory so a failed `Deliver` does not call the LLM twice; one failing job never blocks another. Restart safety comes from chain state only (no local files), so a restart after `AcceptJob` delivers without accepting again.
- Secrets (`AGENT_MNEMONIC`, `LLM_API_KEY`) are never logged or put in errors.

Open follow-ups from Ancung's review of PR #13:
1. `llm.ts:44`: `AbortSignal.timeout` never fires on bun 1.3.13 when nothing else keeps the event loop alive. Use `AbortController` + `setTimeout` cleared in `finally`, and pin `"packageManager": "bun@1.4.5"`.
2. `runner.ts:84-92`: re-check `now()` after `review()` (or make the margin larger than the LLM timeout), so `Deliver` cannot land after the deadline.
3. `llm.ts:57`: `<brief>${brief}</brief>` lets a hirer close the delimiter. JSON-encode the brief or escape the tags.
4. Rebase after #7 (both edit the Stack section of `engine/CLAUDE.md`); keep #7's LLM line.
5. Later decisions from #2 and #7: `max_tokens` 6000 (not 900), `reasoning: { effort, exclude: true }`, `LLM_REASONING_EFFORT` in config, a structured-output schema, and fetching the realm source via `vm/qfile`.
6. Nit `runner.ts:23`: prune `results` entries for ids no longer in `openJobIds`.
7. Nit `runner.ts:4`: confirm `ACCEPT_WINDOW_S` against the deployed `AcceptWindow`.

Still to do on Dilly's side:
- **Chain adapter** (old Task 12): `vm/qeval` for `OpenJobIDs("<agent>")` and `JobJSON(<id>)`, signed calls `AcceptJob` and `Deliver` without `-send`, wait for commit and return the tx hash, a fixed gas wanted and fee chosen from a `-simulate` measurement, `main.ts` with SIGINT and SIGTERM, live smoke on `gnodev` once Ancung's escrow exists. **From Wikan:** the JS client result of Task 1 Step 4, posted on #5 and #6.
- `engine/CLAUDE.md` and the README "Agent runner" section (old Task 15).
- **From Wikan:** the OQ-9 answer (Task 1 Step 3). Dilly's cut-off is 4 Dec; without an answer Dilly assumes "cannot send".

---

### Task 1: Week 0 part of #3 (stubs, OQ-9, JS client, toolchain record)

Ancung wants #3 first because Dilly waits on it. Branch `chore/3-wikan-week0`; PRs say `Part of #3`. **The stubs (Steps 1 and 2) are done:** PR #21 (stubs, compile as written, under the `/v0` paths, with `seam_stubs.gno` stubbing `isFrozen` and `activeJobValue`) and PR #22 (interface change: `/v0`, `Pool.RewardDebt`). Steps 0 and 3–6 are still open.

**Files:**
- Create: `sc/gnowork.toml`
- Create: `sc/p/hireling/gnomod.toml`, `sc/p/hireling/hireling.gno` (stubs)
- Create: `sc/r/hireling/gnomod.toml`, `sc/r/hireling/{registry,stake,job,dispute,trust,render}.gno` (stubs, one file per area as in `sc/CLAUDE.md`), `sc/r/hireling/seam_stubs.gno` (`isFrozen` returns `false`, `activeJobValue` returns `0`, until Ancung's files exist)
- Create: `sc/r/tavernboard/gnomod.toml`, `sc/r/tavernboard/tavernboard.gno` (stub)
- Modify: `sc/CLAUDE.md`, root `CLAUDE.md` (toolchain and namespace lines only)

- [ ] **Step 0: Toolchain.** Install WSL Ubuntu (the dev OS per root `CLAUDE.md`). Install the release binaries `v1.8.0-rc.1` (commit `fc79041f4`, matches Onyx `UPGRADES.md`) and make a shallow clone of the same tag for `GNOROOT`, as Ancung did in #3. Verify with `gno version`, `gnokey version`, `gnodev --help`. If the release page has no WSL-compatible binary or the commit differs, stop and ask on #3.
- [x] **Step 1: Write the stubs from `docs/interface.md`** (done in PR #21, interface in PR #22).
  - Module paths: `gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0`, `gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0`, `gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/tavernboard/v0`. `sc/gnowork.toml` lists the three folders so `r/` imports `p/` in local tests.
  - Every function and type of `interface.md` exists with its exact signature (`cur realm` first for state changes). Bodies are `panic("hireling: not implemented")` (`tavernboard: not implemented` there), read functions return zero values where a panic would hide compile problems. Constants are declared with the value `0` and a comment `// set in Task 3`, so the Task 3 tests fail first.
  - `Render` stubs return `""`. `render.gno` stays a stub for Dilly.
- [x] **Step 2: Compile** (done in PR #21). `gno test ./sc/... -v` (no tests yet: expect "no test files" and no compile error) and `gno lint ./sc/...`. Any syntax difference from interrealm v2 in `interface.md` goes to an `interface-change` issue (root rule 3), not into a silent edit. Record the exact commands that worked.
- [ ] **Step 3: OQ-9 check (TxLink and Actions tab with `-send`).** Use the hello realm of #3 (ask Ancung for its path, and for a payable function if it has none). Test on local `gnodev` gnoweb first, then confirm on the Onyx gnoweb.
  - Question: can a TxLink (`$help&func=...`) or the gnoweb Actions tab attach a `-send` amount?
  - Result, with the exact URL form that worked or the error seen, goes as a comment on **#2 and #6** (and #3). Target 30 Nov, the latest acceptable date is 4 Dec (Dilly's cut-off).
- [ ] **Step 4: Gno JS client check.** In a throwaway folder outside the repo, install `@gnolang/gno-js-client` with bun and check (a) a `vm/qeval` call on a string-returning function against Onyx, and (b) a signed call that carries a `-send` amount, with a throwaway funded testnet key whose mnemonic is never printed. Post on **#5 and #6**: package version, working code snippet, the raw qeval output (Dilly turns it into the engine fixture), and whether the client waits for commit and returns the tx hash. If either check fails, say what failed and the options (shelling out to `gnokey`); do not choose for Dilly.
- [ ] **Step 5: Record the toolchain.** `sc/CLAUDE.md` Stack and Commands sections: release binaries `v1.8.0-rc.1`, commit `fc79041f4`, `GNOROOT` shallow clone of that tag, the deployer namespace, the verified test and lint commands from Step 2. Root `CLAUDE.md`: the same toolchain line and namespace in "Network" and "Decided stack". Do not touch anything else in the root file.
- [ ] **Step 6: Commits.** `feat(sc): add workspace and interface stubs compiled from docs/interface.md` and `docs: record Onyx toolchain v1.8.0-rc.1 and deployer namespace`. The bodies paste the compile output.

---

### Task 2: Test-environment harness (facts verified 30 Nov)

Filetests target **`v1`** (#26, interface in #27): `v0` is a deploy rehearsal without jobs, disputes or withdrawals.

**Files:**
- Create: `sc/r/hireling/v1/filetests/adv_00_harness_filetest.gno`

**Verified facts** (toolchain `v1.8.0-rc.1`; evidence in #32 and the realm unit tests of #24 and #34):

| # | Fact | Evidence |
|---|---|---|
| (a) | `revive(fn)` returns the panic value of a call that crossed into the realm, as a `string` | tavernboard `z_post_*` filetests; `mustAbort` in `r/hireling` unit tests |
| (b) | After `testing.SetRealm(testing.NewUserRealm(a))`, the realm sees `cur.Previous().IsUserCall() == true`; `SetOriginCaller` alone does not change it | `TestRegister*FromCodeRealmAborts`, `sc/CLAUDE.md` "Realm tests" |
| (c) | `testing.NewCodeRealm("gno.land/r/test/attacker")` makes `IsUserCall()` false | same tests |
| (d) | One height is 5 s, so `day = 17280` heights; `SkipHeights` clears the origin send, so call `pay` again after `days()` | `TestWarmupBoundaryInclusive`, `TestWithdrawBoundaryInclusive` |
| (e) | Council seeding at `init` (#19 U11): **open** until Ancung's `dispute.gno` lands; record the admin and seeded addresses then | — |
| (f) | `testing.IssueCoins(realmAddr, c)` + `testing.SetOriginSend(c)` make the realm balance and `OriginSend` agree | `pay()` in every realm test |
| (g) | `gno test` picks up filetests both in `filetests/` and in the package root (checked with a deliberately failing probe in each) | #32 |
| (h) | A filetest that calls a realm must start with `// PKGPATH: gno.land/r/test/<name>`, declare `package <name>` (same `<name>`), and define `func main(cur realm)`. Without the header gno aborts with "crossing function declared in non-realm package"; a different package name aborts with "package name main does not match path element" | #32 |
| (i) | Calls into the realm pass `cross(cur)` using the **outer** `cur` of `main`. Helpers that call `testing.SetRealm` take `cur` first. A closure given to `revive` captures the outer `cur`; it must not declare its own `cur realm` parameter and cross again, or the caller becomes the filetest package instead of the user | #32 (a trusted post aborted until this was fixed) |
| (j) | An in-test gas meter exists only as `gno test -print-runtime-metrics` (test-VM gas, not on-chain gas) | #34 `hasstake_test.gno` |
| (k) | `gno test -run <pattern>` does not select filetests; run the whole package. `banker.GetCoin(addr, denom)` returns an `int64`, not a coin | probe of this helper block on #34 (30 Nov): `register: ok`, PASS |

**Helper block** (copy verbatim into every filetest; filetests cannot share code):

```go
// PKGPATH: gno.land/r/test/adv_NN_slug
package adv_NN_slug

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/p/nt/testutils/v0"

	phl "gno.land/p/<ns>/hireling/v1"
	"gno.land/r/<ns>/hireling/v1"
)

const day = 17280 // heights per day at 5 s per height (fact d)

var hrl = chain.PackageAddress("gno.land/r/<ns>/hireling/v1")

func as(cur realm, a address) { testing.SetRealm(testing.NewUserRealm(a)) }
func asCode(cur realm)        { testing.SetRealm(testing.NewCodeRealm("gno.land/r/test/attacker")) }
func noPay()                  { testing.SetOriginSend(chain.NewCoins()) }
func pay(amt int64) {
	c := chain.NewCoins(chain.NewCoin("ugnot", amt))
	testing.IssueCoins(hrl, c)
	testing.SetOriginSend(c)
}
func days(n int)            { testing.SkipHeights(int64(n * day)) }
func bal(a address) int64   { return banker.NewReadonlyBanker().GetCoin(a, "ugnot") }
func u(name string) address { return testutils.TestAddress(name) }

// mustAbort prints "<label>: ok" when fn aborts with a "hireling: " message.
// The golden output never holds the message, so it survives wording changes.
func mustAbort(cur realm, label string, fn func()) {
	r := revive(fn)
	if s, ok := r.(string); ok && len(s) > 10 && s[:10] == "hireling: " {
		println(label + ": ok")
		return
	}
	println(label+": FAIL", r)
}

func mustPass(cur realm, label string, fn func()) {
	if r := revive(fn); r != nil {
		println(label+": FAIL", r)
		return
	}
	println(label + ": ok")
}

// noPayout runs fn (an abort is ignored) and checks that who received nothing.
func noPayout(cur realm, label string, who address, fn func()) {
	before := bal(who)
	revive(fn)
	if bal(who) == before {
		println(label + ": ok")
		return
	}
	println(label+": FAIL paid", bal(who)-before)
}

var _ = phl.MinVouch

func main(cur realm) {
	alice := u("alice")
	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	mustPass(cur, "register", func() { hireling.RegisterMember(cross(cur), "alice", "d") })
	noPay()
}

// Output:
// register: ok
```

Users: `u("alice")`, `"auditbot"`, `"bob"`, `"carol"`, `"dave"`, `"juror1"`, `"juror2"`, `"juror3"`, `"mallory"`. Every filetest ends with `// Output:` listing one `<label>: ok` line per check, plus computed numbers printed with `println`.

- [ ] **Step 1:** write `adv_00_harness_filetest.gno` with the block above and one check per fact (a)–(d), (f), (h), (i); each prints one line.
- [ ] **Step 2:** run `gno test ./r/hireling/v1/ -v` from `sc/`. Expected: `adv_00` passes.
- [ ] **Step 3:** when Ancung's `dispute.gno` lands, add fact (e) (admin and seeded council in tests) to this table and to the harness.
- [ ] **Step 4: Commit.** `test(sc): add v1 filetest harness`.

---

### Task 3: `sc/p/hireling` constants and `ISqrt`

**Files:**
- Modify: `sc/p/hireling/hireling.gno` (split into `params.gno`, `score.gno`, `fee.gno`, `pool.gno` if it grows)
- Create: `sc/p/hireling/params_test.gno`, `sc/p/hireling/isqrt_test.gno`

**Interfaces:** the constants of `interface.md` and `func ISqrt(x int64) int64` (floor of the square root, integer Newton method, no floats).

Testnet values from PRD §5 (these literals appear **only** in `params_test.gno`):

| Constant | Value |
|---|---|
| `MinSelfStake` | `10_000_000` (10 GNOT) |
| `MinVouch` | `1_000_000` |
| `DiversityThreshold` | `1_000_000` |
| `DiversityCap` | `5` |
| `MinJobPrice` | `100_000` (0.1 GNOT) |
| `DisputeDepositBps` | `1000` |
| `MinDisputeDeposit` | `100_000` (0.1 GNOT) |
| `AcceptWindow` | `172800` (2 days) |
| `DefaultDeadline` / `MaxDeadline` | `604800` / `2592000` (7 / 30 days) |
| `DisputeWindow` | `259200` (3 days) |
| `VoteWindow` | `432000` (5 days) |
| `UnbondDelay` | `604800` (7 days) |
| `VouchWarmup` | `259200` (3 days) |
| `SlashJobMultiplier` | `2` |
| `VoucherSlashBps` | `1000` |
| `FeeOwnerBps` / `FeeVoucherBps` / `FeeTreasuryBps` | `8000` / `1500` / `500` |
| `StrikeLimit` | `3` |
| `CouncilTimelock` | `259200` (3 days) |
| `MaxBrief` / `MaxResult` / `MaxEvidence` | `2048` / `4096` / `2048` |
| `MaxName` / `MaxDesc` | `32` / `280` (PRD §5.2 #21, NFR-06) |

- [ ] **Step 1: Failing tests.**
  - `params_test.gno`: `TestTestnetValues` asserts each row of the table. `TestFeeSplitSumsTo10000`: `FeeOwnerBps + FeeVoucherBps + FeeTreasuryBps == 10000` (by name). `TestDiversityThresholdAtLeastMinVouch`: `DiversityThreshold >= MinVouch`. `TestConstantTypes` (decided in #19, U2): compile-time checks that amounts, `Bps` and times are `int64` and counts and sizes are `int` (for example `var _ int64 = MinSelfStake`, `var _ int = MaxBrief`).
  - `isqrt_test.gno` (table): `0→0`, `1→1`, `2→1`, `3→1`, `4→2`, `15→3`, `16→4`, `24_000_000→4898`, `1_000_000_000→31622`, `math.MaxInt64→3037000499`. `TestISqrtNegativePanics`: `ISqrt(-1)` and `ISqrt(math.MinInt64)` panic with exactly `hireling: negative input` (decided in #19, U3). A property test over a range plus the powers of two and their neighbours: `r := ISqrt(x)`, then `r <= x/r` (when `r > 0`) and `(r+1) > x/(r+1)`, written so it cannot overflow.
- [ ] **Step 2: Run** `gno test ./sc/p/hireling/ -v`. Expected: FAIL (stub constants are 0, `ISqrt` panics `not implemented`).
- [ ] **Step 3: Implement** the constants and `ISqrt`. For `x < 0` panic `hireling: negative input`.
- [ ] **Step 4: Run** the same command. Expected: all pass. Run `gno lint ./sc/p/hireling/` and `gno fmt`.
- [ ] **Step 5: Commit** `feat(sc): add p/hireling parameters and ISqrt`. The body pastes the test output.

---

### Task 4: `TrustScore` and `RequiredSelfStake`

**Files:** modify `sc/p/hireling/score.gno`; create `sc/p/hireling/score_test.gno`.

**Interfaces:**
- `func TrustScore(totalStakeUgnot int64, diverseVouchers int, strikes int) int64` (PRD §6.1). Decided in #19 (U4), in this order:
  1. `diverseVouchers < 0` or `strikes < 0`: panic `hireling: negative input`.
  2. `strikes >= StrikeLimit`: return 0 (banned).
  3. `G = totalStakeUgnot / 1_000_000` (whole GNOT, integer division); `N' = min(diverseVouchers, DiversityCap)`.
  4. **Formula:** `score = ISqrt(G × (10 + N')² × (4 − strikes)² / 16)`. This is the PRD formula `floor(sqrt(G) × 10 × (1 + 0.1·N') × (1 − 0.25·strikes))` rewritten with `10 × (1 + 0.1·N') = 10 + N'` and `1 − 0.25·s = (4 − s)/4`. For whole-GNOT `G` it is exact.
  5. If a multiplication would overflow `int64`, saturate to `math.MaxInt64` and never panic. With `G <= 9_223_372_036_854`, `(10+N')² <= 225` and `(4−s)² <= 16` the product is at most about `3.3e16`, so this guard is defensive and unreachable for any `int64` stake; keep it anyway (NFR-04) and do not write a test that claims to reach it.
- `func RequiredSelfStake(bannedAgents int) int64` = `MinSelfStake × (1 + bannedAgents)`.

- [ ] **Step 1: Failing tests** (`TestTrustScoreExamples` is the PRD §6.1 table plus the demo rows, stakes written as `GNOT × 1_000_000`; every expected value was recomputed with the formula above, all rows use whole GNOT so they equal the PRD real-number formula):

| Case | totalStake (GNOT) | diverseVouchers | strikes | Expected |
|---|---|---|---|---|
| Owner only | 100 | 0 | 0 | 100 |
| Owner + 1 voucher | 400 | 1 | 0 | 220 |
| Owner + Bob + Carol | 400 | 2 | 0 | 240 |
| 30 vouchers × 10, N capped | 400 | 30 | 0 | 300 |
| `N = DiversityCap` exactly | 400 | 5 | 0 | 300 |
| 300 fake wallets below threshold (N = 0) | 400 | 0 | 0 | 200 |
| No stake | 0 | 0 | 0 | 0 |
| Tavernboard threshold (`MinScore` 50) | 25 | 0 | 0 | 50 |
| One GNOT below the threshold | 24 | 0 | 0 | 48 |
| Non-square stake | 10 | 0 | 0 | 31 |
| Non-square stake with diversity | 10 | 1 | 0 | 34 |
| Testnet demo: Alice 10 + Bob 20 + Carol 10 | 40 | 2 | 0 | 75 |
| One strike (−25%) | 100 | 0 | 1 | 75 |
| Two strikes | 100 | 0 | 2 | 50 |
| Diversity and one strike | 400 | 2 | 1 | 180 |
| Diversity and two strikes | 100 | 5 | 2 | 75 |

  - Whole-GNOT truncation (decided in #19): `24_999_999` ugnot, N = 0, strikes 0 → 48 (same as 24 GNOT, not 49); `999_999` ugnot → 0; `1_000_000` ugnot → 10 (`G = 1`, `ISqrt(100)`); `10_999_999` ugnot, N = 1 → 34 (`G = 10`).
  - Banned: `strikes == StrikeLimit` → 0 for stakes of 400 GNOT with N = 5; `strikes == StrikeLimit + 1` → 0; `strikes == StrikeLimit − 1` is not zero (400 GNOT, N = 5, 2 strikes → `ISqrt(400 × 225 × 4 / 16) = 150`).
  - Panics with message prefix `hireling: `: `diverseVouchers = -1`, `strikes = -1`.
  - Large stake, no panic: `math.MaxInt64` ugnot, N = 5, strikes 0 → `G = 9_223_372_036_854`, product `G × 225` = `2_075_258_708_292_150`, score `45_555_007` (hand-computed; confirm on the first run and, if it differs, recompute from the formula, never edit the formula to match).
  - Property tests: score never decreases when the stake grows (fixed N and strikes); `N = 6` and `N = 5` give the same score; each extra strike (0 → 1 → 2) lowers it.
  - `TestRequiredSelfStake`: `0 → MinSelfStake`, `1 → 2×MinSelfStake`, `2 → 3×MinSelfStake` (by name).
  - Negative `totalStakeUgnot` is not decided in #19 (see Task 0); no test.
- [ ] **Step 2: Run** `gno test ./sc/p/hireling/ -run "TrustScore|RequiredSelfStake" -v`. Expected: FAIL.
- [ ] **Step 3: Implement** both functions.
- [ ] **Step 4: Run** `gno test ./sc/p/hireling/ -v`. Expected: all pass.
- [ ] **Step 5: Commit** `feat(sc): add TrustScore and RequiredSelfStake with PRD 6.1 example table`.

---

### Task 5: `SplitFee`, `DisputeDeposit`, `OwnerSlash`

**Files:** modify `sc/p/hireling/fee.gno`; create `sc/p/hireling/fee_test.gno`.

**Interfaces** (decided in #19, U5):
- `SplitFee(price int64) (owner, vouchers, treasury int64)`: `vouchers = price × FeeVoucherBps / 10000` (floor), `treasury = price × FeeTreasuryBps / 10000` (floor), `owner = price − vouchers − treasury`, so the rounding remainder goes to the owner and the parts always sum to `price`. `price <= 0` panics. Use overflow-safe math (divide first or split, NFR-04).
- `DisputeDeposit(price int64) int64` = `max(price / 10 (floor), MinDisputeDeposit)` (`price / 10` equals `price × DisputeDepositBps / 10000` for `DisputeDepositBps = 1000`).
- `OwnerSlash(price, selfStake int64) int64` = `min(SlashJobMultiplier × price, selfStake)`. Negative `price` or `selfStake` panics; `selfStake == 0` returns 0.

- [ ] **Step 1: Failing tests.**
  - `SplitFee` exact cases (divisible prices, PRD §5.1): `50 GNOT → (40 GNOT, 7.5 GNOT, 2.5 GNOT)`; `1 GNOT → (800_000, 150_000, 50_000)`; `MinJobPrice → (80_000, 15_000, 5_000)`.
  - `SplitFee` remainder goes to the owner (table, order owner, vouchers, treasury): `1 → (1, 0, 0)`; `7 → (6, 1, 0)`; `99 → (81, 14, 4)`; `MinJobPrice + 1` (`100_001`) `→ (80_001, 15_000, 5_000)`; `MinJobPrice × 3 + 7` (`300_007`) `→ (240_006, 45_001, 15_000)`; `1_000_000_007 → (800_000_006, 150_000_001, 50_000_000)`. For each: the parts sum to `price` and each is `>= 0`.
  - `SplitFee` panics (prefix `hireling: `) for `price == 0` and `price == -1`.
  - `DisputeDeposit`: `50 GNOT → 5 GNOT` (PRD §5.1), `5 GNOT → 500_000`, `MinJobPrice → MinDisputeDeposit` (the minimum wins), `999_999 → MinDisputeDeposit` (floor 99_999 is below the minimum), `10 × MinDisputeDeposit → MinDisputeDeposit` (equality point), `1_000_005 → 100_000` (floor of 100_000.5), `1_999_999 → 199_999` (floor, above the minimum).
  - `OwnerSlash`: price 50 GNOT, self-stake 100 GNOT → 100 GNOT (PRD §5.1); price 10 GNOT, self-stake 100 GNOT → 20 GNOT; price 60 GNOT, self-stake 100 GNOT → 100 GNOT (capped); price 5 GNOT, self-stake 3 GNOT → 3 GNOT; self-stake 0 → 0; `price = -1` and `selfStake = -1` panic with prefix `hireling: `.
  - `DisputeDeposit` for `price <= 0` is not decided in #19; no test.
- [ ] **Step 2: Run** `gno test ./sc/p/hireling/ -run "SplitFee|DisputeDeposit|OwnerSlash" -v`. Expected: FAIL.
- [ ] **Step 3: Implement** with overflow-safe math.
- [ ] **Step 4: Run** `gno test ./sc/p/hireling/ -v`. Expected: pass.
- [ ] **Step 5: Commit** `feat(sc): add SplitFee, DisputeDeposit and OwnerSlash`.

---

### Task 6: `Pool` share accounting

**Files:** modify `sc/p/hireling/pool.gno`; create `sc/p/hireling/pool_test.gno`.

**Interfaces** (PRD §9.3 with the decisions of #19, U6): `type Pool struct{ TotalShares, TotalAmount, AccRewardPerShare int64 }` with exported fields (values only; the realm owns the instances), `Deposit(amount) shares`, `Withdraw(shares) amount`, `ValueOf(shares)`, `Slash(bps) removed`, `AddReward(amount)`, `PendingReward(shares, rewardDebt)`, and the new `RewardDebt(shares) int64`.
- The first share is 1:1: `Deposit(a)` into an empty pool returns `a` shares. Later deposits mint `amount × TotalShares / TotalAmount` (floor). Share value is `shares × TotalAmount / TotalShares`. `Slash` cuts `TotalAmount` in one operation.
- Rewards use precision `1e6`: `AccRewardPerShare += reward × 1e6 / TotalShares`; `RewardDebt(shares) = shares × AccRewardPerShare / 1e6`; `PendingReward(shares, debt) = shares × AccRewardPerShare / 1e6 − debt`. This is safe up to about 9.2M GNOT of cumulative reward.
- Panics (prefix `hireling: `): `Deposit(0)`, `Withdraw` of more shares than `TotalShares`, `AddReward` into a pool with `TotalShares == 0`. The realm checks `TotalShares == 0` first and sends that 15% to the Treasury instead.

- [ ] **Step 1: Failing tests** (amounts in ugnot):
  - `TestFirstShareIsOneToOne`: on a fresh `Pool`, `Deposit(5_000_000)` returns `5_000_000`, `TotalShares == 5_000_000`, `TotalAmount == 5_000_000`, `ValueOf(5_000_000) == 5_000_000`.
  - `TestValueNeverExceedsDeposit`: after one deposit of `MinVouch`, `ValueOf(shares) == MinVouch`; after a second deposit of `MinVouch + 1`, the sum of both `ValueOf` values is `<= 2 × MinVouch + 1`.
  - `TestRoundingNeverCreatesValue` (mandatory in PRD §9.3): many deposits of odd amounts (`1`, `3`, `7`, `MinVouch + 1`, `999_999_937`) and then a slash; the sum of `ValueOf` over all holders is `<= TotalAmount` after every step.
  - `TestSlashTenPercent`: pool with two equal holders and `TotalAmount = 1_000_000_000` (two deposits of `500_000_000`). `Slash(VoucherSlashBps)` returns `removed == 100_000_000`; `TotalAmount` after is `900_000_000`; each holder's `ValueOf` is `450_000_000` (±1); the shares are unchanged.
  - `TestSlashTwice`: two slashes leave `81%` of the original (`810_000_000`, ±1), `removed` values sum to the total drop.
  - `TestDepositAfterSlash`: after the 10% slash above, a new `Deposit(90_000_000)` mints `90_000_000 × 1_000_000_000 / 900_000_000 = 100_000_000` shares.
  - `TestWithdrawAll`: depositing then withdrawing all shares returns `ValueOf` and leaves `TotalShares == 0`.
  - `TestRewardProRata` (PRD §5.1 voucher share): Bob deposits `200 GNOT` (`200_000_000` shares), Carol `100 GNOT`, then `AddReward(7_500_000)`: `AccRewardPerShare == 25_000`, `PendingReward(bobShares, 0) == 5_000_000`, `PendingReward(carolShares, 0) == 2_500_000`.
  - `TestRewardNewHolderAfterReward` (the `RewardDebt` source): Alice deposits `100_000_000`, `AddReward(15_000_000)` (`Acc = 150_000`, Alice pending `15_000_000`). Bob deposits `100_000_000` and stores `debt = RewardDebt(bobShares) = 15_000_000`, so `PendingReward(bobShares, debt) == 0`. Then `AddReward(10_000_000)` (`Acc = 200_000`): Bob pending `5_000_000`, Alice pending `20_000_000`.
  - `TestRewardNoOverflow`: two equal holders of `100_000_000`, `AddReward(15_000_000)` (the voucher share of a 100 GNOT job): each holder gets exactly `7_500_000`. Then a large reward below the limit, `AddReward(9_000_000_000_000)` (9M GNOT) on the same pool: no abort, no wrap (`AccRewardPerShare` stays positive), and the sum of both holders' `PendingReward` is `<= 9_000_000_000_000 + 15_000_000`. Behaviour above about 9.2M GNOT of cumulative reward is not specified; no test.
  - Panic tests: `Deposit(0)`; `Withdraw(TotalShares + 1)`; `AddReward(1)` on an empty pool.
- [ ] **Step 2: Run** `gno test ./sc/p/hireling/ -run Pool -v`. Expected: FAIL.
- [ ] **Step 3: Implement** `Pool` with overflow-safe arithmetic (NFR-04) and precision `1e6`.
- [ ] **Step 4: Run** `gno test ./sc/p/hireling/ -v`. Expected: all pass. This closes `p/hireling`: ask Ancung to review it before the 1 Dec `v0` deploy.
- [ ] **Step 5: Commit** `feat(sc): add share-based Pool with slash and reward index`.

---

### Task 7: `r/hireling` registry (`registry.gno`)

**Files:** modify `sc/r/hireling/registry.gno`; create `sc/r/hireling/registry_test.gno`.

**Interfaces:** `RegisterAgent(cur, agent, name, desc, tags)`, `AcceptRegistration(cur)`, `RegisterMember(cur, name, desc)`, `TopUpSelfStake(cur, target)`. Internals: `Profile` (PRD §9.2), `OwnerRecord{BannedCount}`, `profiles` and `owners` as `avl.Tree`. All guards from PRD §9.3: `cur.Previous().IsUserCall()` + `OriginSend`, validate first, mutate after, `panic("hireling: …")`.

Behaviour stated by the PRD (F1, F1b, §5, §5.2 #6, #21, #22) and by #19 (U7):
- `RegisterAgent`: stake `>= RequiredSelfStake(owner's BannedCount)`; name `<= MaxName`, desc `<= MaxDesc`; creates a `Pending` Agent profile owned by the caller; the stake is held by the realm. The **whole send** becomes self-stake. Tags: comma-separated, at most 5, each at most 20 chars of `[a-z0-9-]`. `agent == owner` panics. A profile already existing at `agent` panics. Any non-`ugnot` coin in the send panics.
- `AcceptRegistration`: called by the agent key; only a `Pending` Agent profile at the caller's address; makes it `Active`.
- `RegisterMember`: stake `>= MinSelfStake`, the whole send becomes self-stake; a profile already existing at the caller panics; a non-`ugnot` coin panics; the caller becomes an `Active` Member immediately (`Owner == Addr`); members cannot be hired.
- `TopUpSelfStake`: the owner of `target` adds the sent amount to the self-stake. An `Inactive` agent becomes `Active` again once `selfStake >= RequiredSelfStake(owner's BannedCount)`.

- [ ] **Step 1: Failing unit tests** (use the Task 2 facts for `SetRealm`, `SetOriginSend`; names refer to constants):
  - `TestRegisterAgentPendingThenActive`: alice registers auditbot with `pay(RequiredSelfStake(0))` → profile `Pending`, `selfStake == RequiredSelfStake(0)`, owner is alice; `auditbot` `AcceptRegistration` → `Active`.
  - `TestRegisterAgentBelowStakeAborts`: `pay(RequiredSelfStake(0) − 1)` aborts. No send aborts.
  - `TestRegisterAgentFromCodeRealmAborts`: `NewCodeRealm` caller with a send aborts (guard uses `IsUserCall`).
  - `TestRegisterAgentLengths`: name of `MaxName + 1` bytes aborts, name of `MaxName` passes; desc of `MaxDesc + 1` aborts, `MaxDesc` passes.
  - `TestRegisterAgentTags`: `"code,review"` passes; five tags pass; six tags abort; a tag of 20 chars passes and 21 aborts; `"Code"`, `"a_b"` and `"a b"` abort; `"a-1"` passes.
  - `TestRegisterAgentSelfOwnedAborts`: `alice` registering `alice` as `agent` aborts.
  - `TestRegisterAgentExistingProfileAborts`: registering an address that already has a `Pending`, `Active` or member profile aborts, and the existing profile is unchanged.
  - `TestRegisterNonUgnotCoinAborts`: a send of `RequiredSelfStake(0)` ugnot plus 1 `uatom` aborts (for `RegisterAgent`, `RegisterMember` and `TopUpSelfStake`); a send of only `uatom` aborts.
  - `TestWholeSendBecomesSelfStake`: `pay(RequiredSelfStake(0) + 3 × MinVouch)` gives `selfStake == RequiredSelfStake(0) + 3 × MinVouch` (same for `RegisterMember` with `MinSelfStake + 7`).
  - `TestRegisterMemberTwiceAborts`: a second `RegisterMember` from the same address aborts; `RegisterMember` from an address that already owns a profile aborts.
  - `TestAcceptRegistrationWrongCaller`: mallory (no pending profile) aborts; alice (owner, not the agent) aborts.
  - `TestRegisterAgentForeignAddress` (PRD §10 first bullet): after alice registered auditbot, mallory registering the same `agent` address aborts and the profile still shows owner alice.
  - `TestRegisterMember`: with `pay(MinSelfStake)` the caller is `Active`, kind Member; with less aborts.
  - `TestTopUp`: owner adds `MinVouch` and `selfStake` grows by exactly that; a non-owner aborts; no send aborts.
  - `TestTopUpReactivation` (U7): through the test seam, an agent is `Inactive` with `selfStake == 0` and its owner has `BannedCount == 1`, so `RequiredSelfStake(1) = 2 × MinSelfStake`. Top-up of `MinSelfStake` leaves it `Inactive`; a further top-up of `MinSelfStake − 1` leaves it `Inactive`; one more ugnot makes `selfStake == RequiredSelfStake(1)` and the agent `Active` (inclusive boundary). A `Pending` agent stays `Pending` after a top-up.
  - `TestBannedOwnerPaysMore` (PRD §5.2 #22): with an owner record whose `BannedCount == 1` (set through the unit-test seam that Ancung's ban code will use later), `RegisterAgent` with `RequiredSelfStake(0)` aborts and with `RequiredSelfStake(1)` passes.
  - Empty tags, an empty tag in the list (`"a,,b"`) and a negative send are not decided in #19; no tests.
- [ ] **Step 2: Run** `gno test ./sc/r/hireling/ -run "Register|Accept|TopUp" -v`. Expected: FAIL (stubs panic).
- [ ] **Step 3: Implement** `registry.gno`. No pointers to internal state are returned (PRD §10 point 3). Emit `AgentRegistered`, `RegistrationAccepted`, `MemberRegistered`, `SelfStakeToppedUp` with `chain.Emit`.
- [ ] **Step 4: Run** the same command, then `gno lint ./sc/r/hireling/` and `gno fmt`. Expected: pass.
- [ ] **Step 5: Commit** `feat(sc): add registry for agents and members`. The body pastes the test output.

---

### Task 8: `r/hireling` stake A: `Vouch` and `Activate` (`stake.gno`)

**Files:** modify `sc/r/hireling/stake.gno`; create `sc/r/hireling/stake_test.gno`.

**Interfaces:** `Vouch(cur, target)` (`-send >= MinVouch`; the vouch goes into the target's **inactive** pool and is slashable at once), `Activate(cur, target)` (anyone; moves vouches that passed `VouchWarmup` into the **active** pool). Two `Pool` values per target (PRD §9.3). `activeVouched` is the value of the active pool. Decided in #19 (U8): only `Active` agents and `Active` members can be vouched; the owner cannot vouch their own agent; N counts unique vouchers whose **total active stake** in that target is `>= DiversityThreshold`; boundaries are inclusive.

Seam (U9), owned by Wikan in `stake.gno`: `addVoucherReward(agent address, amount int64)` (adds the voucher share to the active pool's reward index; when the active pool has `TotalShares == 0` the amount goes to `addTreasury` instead), `slashVouchers(agent address) (removed int64)` (cuts both pools, including queued unbonds, by `VoucherSlashBps`), `creditBalance(who address, amount int64)` (shared pull ledger read by `Withdraw`), `addTreasury(amount int64)`. Provided by others: `isFrozen(agent address) bool` (Ancung's `dispute.gno`) and `activeJobValue(agent address) int64`, both stubbed in `seam_stubs.gno` (PR #21).

- [ ] **Step 1: Check the seam stubs** from PR #21 match the names above (`isFrozen`, `activeJobValue`), and write the seam into `sc/CLAUDE.md` later (Task 18).
- [ ] **Step 2: Failing unit tests:**
  - `TestVouchBelowMinAborts`: `pay(MinVouch − 1)` aborts; `pay(MinVouch)` passes.
  - `TestVouchFromCodeRealmAborts`: code-realm caller with a send aborts.
  - `TestVouchWarmupNoScoreThenScore`: auditbot has self-stake `MinSelfStake`, `bob` vouches `2 × MinVouch` and `carol` vouches `MinVouch`. Before `days(3)`, `activeVouched == 0` and `Activate` changes nothing. After `days(3)` and `Activate`, `activeVouched` is the sum of both vouches and the active pool holds them.
  - `TestVouchSlashableDuringWarmup`: a warm-up vouch is part of the pool that `slashVouchers` cuts by `VoucherSlashBps` (calls the seam function directly; value drops by 10% ±1).
  - `TestActivateAnyoneCanCall`: mallory can call `Activate` and cannot change anyone's amounts.
  - `TestVouchTargetMustBeActive`: vouching a `Pending`, `Inactive` or `Banned` agent aborts (statuses set through the test seam); vouching an `Active` agent and an `Active` member passes.
  - `TestOwnerCannotVouchOwnAgent`: `alice` `Vouch(auditbot)` aborts; `alice` `TopUpSelfStake` is her path.
  - `TestWarmupBoundaryInclusive`: bob vouches at time `t`. After `SkipHeights(3 × day − 1 block)` (`t + VouchWarmup − 5 s`) `Activate` changes nothing; after one more block (`now == t + VouchWarmup`) `Activate` moves the vouch into the active pool.
  - `TestDiversityCountsUniqueVouchers`: bob vouches twice (`MinVouch` each) and carol once; after warm-up and `Activate`, `diverseVouchers == 2`, and the owner (`alice`) is never counted. On testnet `DiversityThreshold == MinVouch`, so "total below threshold" can only be tested under `if phl.DiversityThreshold > phl.MinVouch` (mainnet constants): two vouches of `MinVouch` each from one voucher count once only when their sum reaches `DiversityThreshold`.
  - `TestVoucherRewardWithoutVouchersGoesToTreasury`: `addVoucherReward(auditbot, 1_000_000)` with an empty active pool raises `TreasuryBalance()` by exactly `1_000_000`.
  - `TestCapacityLeftEqualsSelfStakeWithoutJobs`: with `activeJobValue` stubbed to `0`, `capacityLeft == selfStake` (read through `ProfileJSON` once Task 9 exists).
- [ ] **Step 3: Run** `gno test ./sc/r/hireling/ -run "Vouch|Activate" -v`. Expected: FAIL.
- [ ] **Step 4: Implement.** Emit `Vouched` and `VouchActivated`.
- [ ] **Step 5: Run** the same command, then lint and fmt. Expected: pass.
- [ ] **Step 6: Commit** `feat(sc): add Vouch and Activate with warm-up pools`.

---

### Task 9: `r/hireling` Trust API and profile read API (`trust.gno`)

**Files:** modify `sc/r/hireling/trust.gno`; create `sc/r/hireling/trust_test.gno`.

**Interfaces:** `TrustScore(addr address) int64`, `IsTrusted(addr address, min int64) bool` (true when `TrustScore(addr) >= min`, decided in #9), `ProfileJSON(addr address) string`, `TreasuryBalance() int64` (both Wikan's, decided in #19 U10; `JobJSON` and `OpenJobIDs` are Ancung's). `TrustScore` builds on `p/hireling.TrustScore` with `selfStake + activeVouched`, `diverseVouchers`, `strikes`; `Pending`, `Inactive` and `Banned` profiles score 0, and so does an address with no profile (U7, U12). `capacityLeft = selfStake (unfrozen) − activeJobValue(agent)`, which equals `selfStake` while `activeJobValue` is stubbed to `0`.

- [ ] **Step 1: Failing unit tests:**
  - `TestScoreMatchesPackageFormula`: testnet demo: alice `10 GNOT` self-stake, bob vouches `20 GNOT`, carol `10 GNOT`. Before `days(3)` the score is `phl.TrustScore(10 GNOT, 0, 0) = 31`. After `days(3)` and `Activate` it is `phl.TrustScore(40 GNOT, 2, 0) = 75` (Task 4 table). `ProfileJSON` reports `score` 75, `activeVouched` 30 GNOT in ugnot, `diverseVouchers` 2.
  - `TestIsTrustedBoundary`: with score 75: `IsTrusted(addr, 75)` true, `IsTrusted(addr, 76)` false, `IsTrusted(addr, 0)` true.
  - `TestInactiveAndBannedScoreZero`: a profile in `Inactive` or `Banned` status (set through the test seam) scores 0.
  - `TestPendingAndUnknownScoreZero` (U7, U12): a `Pending` agent scores 0 (it becomes non-zero only after `AcceptRegistration`); an address with no profile scores 0, `IsTrusted(unknown, 0)` is true and `IsTrusted(unknown, 1)` is false.
  - `TestBannedByStrikes`: a profile with `StrikeLimit` strikes scores 0 even if `Active` in the seam.
  - `TestProfileJSONCapacityLeft`: `capacityLeft` equals `selfStake` with no jobs.
  - `TestTreasuryBalance`: starts at 0; `addTreasury(5)` makes it 5.
  - `TestDiversityCannotBePumped` (PRD §10 last bullet): one voucher vouching twice with `DiversityThreshold` each counts once (`diverseVouchers == 1`); a vouch of `MinVouch − 1` aborts at `Vouch`. N counts unique vouchers whose total active stake is `>= DiversityThreshold`. The "below `DiversityThreshold` but at least `MinVouch`" case only exists when `DiversityThreshold > MinVouch` (mainnet constants), so that part is skipped on testnet.
  - `TestProfileJSONEscapesText`: name and desc containing `"`, `\` and newline give valid JSON (parse back, or compare to the expected escaped string).
- [ ] **Step 2: Run** `gno test ./sc/r/hireling/ -run "Score|Trusted|ProfileJSON" -v`. Expected: FAIL.
- [ ] **Step 3: Implement** `trust.gno`. Read functions have no `cur realm` and return no internal pointers.
- [ ] **Step 4: Run** `gno test ./sc/r/hireling/ -v`. Expected: pass.
- [ ] **Step 5: Commit** `feat(sc): add Trust API and ProfileJSON`.
- [ ] **Step 6: Ping Ancung for the 1 Dec `v0` deploy** (`p/hireling/v0` first, then `r/hireling/v0`). Paste the passing test output in the PR (root workflow rule 5).

---

### Task 10: `r/hireling` stake B: `RequestUnbond` and `Withdraw` (ships in `v1`, 2–3 Dec)

> **Superseded by #26.** This task was built for the #19 U8 rules (PR #28, kept as a reference draft). The `v1` rules (locked self-stake, owner unbonds free stake only, voucher watermark, partial unbond leaves 0 or ≥ `MinVouch`, claims instead of `pending`) are implemented in `sc/r/hireling/v1` by PR #34, with `p/hireling/v1` in PR #33. The text below is kept for history; `activeJobValue` and `adv_03c` no longer exist (see `adv_25`/`adv_26` in Task 13).

**Files:** modify `sc/r/hireling/stake.gno`; extend `sc/r/hireling/stake_test.gno`.

**Interfaces:** `RequestUnbond(cur, target, amount)` (voucher, or the owner for `target = agent` to unbond self-stake; panics during an active dispute; the amount moves into the inactive pool with `unlockAt = now + UnbondDelay` and stays slashable), `Withdraw(cur)` (pull payment of matured unbonds + pending rewards + juror pay credited by Ancung's code; money leaves only here, never in a loop). Owner self-stake unbond (#19 U8): same queue, slashable during the delay, removed from capacity at request time, and it panics if it would leave `selfStake` below `RequiredSelfStake` while the agent has active jobs (`activeJobValue > 0`). Boundary: a queue entry is payable when `now >= unlockAt` (inclusive).

This task and Render pages (#17) ship in `v1` after the `v0` deploy of Task 9; the `v0` realm has no `RequestUnbond` or `Withdraw` in its scope.

- [ ] **Step 1: Failing unit tests:**
  - `TestUnbondQueuesAndRemovesFromScore`: after `RequestUnbond(auditbot, MinVouch)` by bob, `activeVouched` drops by `MinVouch` (±1) and the score recomputes.
  - `TestUnbondMoreThanOwnedAborts`; `TestUnbondZeroAborts`.
  - `TestUnbondDuringDisputeAborts`: `isFrozen` is stubbed `false` until Ancung's `dispute.gno` replaces `seam_stubs.gno`, so a unit test cannot set the flag. The check is covered by filetest `adv_03a` (Task 13); here only assert that `RequestUnbond` consults `isFrozen` once Ancung's file lands (add the unit test in that PR).
  - `TestWithdrawBeforeUnlock`: after `days(6)`, `Withdraw` pays nothing (`bal` delta 0); this does **not** assert that it aborts (decided in review). After the unlock time, `Withdraw` pays exactly `MinVouch`.
  - `TestWithdrawBoundaryInclusive`: bob requests an unbond at time `t`. After `SkipHeights(7 × day − 1 block)` (`now == unlockAt − 5 s`) `Withdraw` pays 0; after one more block (`now == t + UnbondDelay`) it pays exactly `MinVouch`.
  - `TestWithdrawNothingToPay`: caller with no balance and no queue: `bal` delta 0, no state change.
  - `TestWithdrawPaysRewardAndUnbondTogether`: seed a credited reward through `creditBalance`, then one `Withdraw` pays reward + matured unbond; a second `Withdraw` pays 0 (no double pay).
  - `TestUnbondQueueIsSlashed`: after an unbond request, `slashVouchers` cuts the queued amount by `VoucherSlashBps` too; the later payout is that reduced value (PRD §5 and §10).
  - `TestOwnerSelfStakeUnbond` (U8): `alice` `RequestUnbond(auditbot, MinVouch)` with `selfStake == MinSelfStake + MinVouch`: `selfStake` falls by `MinVouch` at request time, `capacityLeft` falls with it, the score recomputes, and after `UnbondDelay` `Withdraw` pays exactly `MinVouch`. A non-owner, non-voucher caller aborts.
  - `TestOwnerSelfStakeUnbondIsSlashable`: after the request, `slashVouchers` and the owner slash apply to the queued amount (the later payout is the reduced value).
  - `TestOwnerUnbondBelowRequiredWithoutJobs`: with `activeJobValue == 0`, unbonding all self-stake is allowed and the agent becomes `Inactive` (score 0). The "panics if it would leave `selfStake` below `RequiredSelfStake` while the agent has active jobs" case needs `activeJobValue > 0`, which only Ancung's code can produce; it is covered by filetest `adv_03c` (Task 13).
- [ ] **Step 2: Run** `gno test ./sc/r/hireling/ -run "Unbond|Withdraw" -v`. Expected: FAIL.
- [ ] **Step 3: Implement.** State is updated before the banker call. Use `NewBanker(BankerTypeRealmSend, cur)`; read balances with `GetCoin`, not `GetCoins` (PRD §9.3). Emit `UnbondRequested` and `Withdrawn`.
- [ ] **Step 4: Run** `gno test ./sc/r/hireling/ -v`. Expected: all pass.
- [ ] **Step 5: Commit** `feat(sc): add RequestUnbond and Withdraw with slashable unbond queue`.

---

### Task 11: `sc/r/tavernboard`

**Files:**
- Create: `sc/r/tavernboard/gnomod.toml` (from the Task 1 stub; module path `gno.land/r/<ns>/tavernboard/v0`)
- Create: `sc/r/tavernboard/tavernboard.gno`
- Create: `sc/r/tavernboard/filetests/` (location per Task 2): `z_post_untrusted_filetest.gno`, `z_post_trusted_filetest.gno`, `z_post_limits_filetest.gno`, `z_render_filetest.gno`

**Interfaces:**
- Consumes (imported from `gno.land/r/<ns>/hireling/v0`): `hireling.IsTrusted(addr address, min int64) bool`, `hireling.TrustScore(addr address) int64`, `hireling.RegisterMember(cur, name, desc)`.
- Produces: `const MinScore int64 = 50` (decided in #9, one named constant), `const MaxPost = 280` (bytes), `func Post(cur realm, text string)`, `func Render(path string) string`. Posts are stored in an `avl.Tree` keyed by `seqid`, each one `{ID, Author address, Text string, Score int64, At int64}`.

**Arithmetic for `z_post_trusted`.** A member with no vouches has `N = 0`, so the score is `floor(10 × sqrt(S))` for `S` GNOT total stake, and `score >= 50` needs `S >= 25`. The test computes the stake from the constant, `(MinScore × MinScore + 99) / 100` GNOT, which is `25` GNOT for `MinScore = 50`. It is above `MinSelfStake` (10 GNOT), so `RegisterMember` accepts it. One GNOT less gives `24 GNOT → 48 < 50` (`TrustScore` table in Task 4).

- [ ] **Step 1: Write the filetests** (helper block from Task 2):
  - `z_post_untrusted`: a fresh `mallory` (no profile, score 0, #19 U12) calls `Post("hello")` → abort with exactly `tavernboard: trust score too low` (interface text).
  - `z_post_trusted`: `bob` `RegisterMember` with `(MinScore×MinScore+99)/100` GNOT. The test asserts `hireling.TrustScore(bob) >= MinScore` and prints `25 GNOT` as the computed stake, then `Post("hello")` passes. A second member `carol` with one GNOT less aborts (`24 GNOT → 48`). This file passes once Task 7 and Task 9 are deployed.
  - `z_post_limits`: `Post("")` → abort `tavernboard: empty post`. `Post(strings.Repeat("a", MaxPost+1))` → abort `tavernboard: post too long`. `Post(strings.Repeat("a", MaxPost))` → pass (by a trusted member).
  - `z_render`: two posts, one with `[x](https://e.example)` and `<b>`. `Render("")` lists the newest first, at most 20 posts (post 21 times, then count lines), uses the line shape `- <short addr> (score N): <escaped text>`, shows no `](` or `<b>`, and the header states `MinScore`.
- [ ] **Step 2: Run** `gno test ./sc/r/tavernboard/ -v`. Expected: compile OK; the checks fail on the missing implementation.
- [ ] **Step 3: Implement `Post` and `Render`.**
  - `Post` order: validate the length (empty first, then too long), then `IsTrusted(cur.Previous().Address(), MinScore)`, then store.
  - Store the score that was current at posting time.
  - `Render` escapes with `sanitize.InlineText` (`gno.land/p/nt/markdown/sanitize/v0`), replaces `|`, shows at most 20 posts newest first, and shows nothing user-controlled as a link.
  - Emit `chain.Emit("Posted", "id", …, "author", …)`.
- [ ] **Step 4: Run** the same command. Expected: `z_post_untrusted`, `z_post_limits` (with a trusted member) and `z_render` pass once Tasks 7–9 are in; record the run in the PR.
- [ ] **Step 5: Run `gno lint ./sc/r/tavernboard/` and `gno fmt`,** then commit `feat(sc): add tavernboard consumer realm`. Ask Ancung to deploy it after the P0 realm.

---

### Tasks 12–15: Adversarial filetests (one file per PRD §10 bullet)

**Status (2 Dec):** Task 12 is PR #54, Task 14 and the dispute rows of Task 13 are PR #60, the escrow rows of Task 13 are batch B (#55). Juror filetests act as the three council members seeded at `init` with `testing.SetRealm`; `adv_40_council_wallets_only_vote` checks that council wallets only vote (#57, #59) and records the accepted limit (roles held before joining).

All files go in `sc/r/hireling/v1/filetests/`, named `adv_NN_<slug>_filetest.gno`, and target the **v1** rules (#26, #40, #45; PRD §5.2 #25–37). Each one copies the helper block, builds the setup in `main()`, and runs its checks. Where the expected value is a number, the file prints the computed value with `println` and the golden `// Output:` holds the exact number, derived from the constants as written in the table.

Shared setup, called **S0** below. It goes in each file as a local `setup()` function:
1. `alice` registers `auditbot` with `RequiredSelfStake(0)` (a claim), then `auditbot` calls `AcceptRegistration(alice)`.
2. `bob` vouches `5 × MinVouch`, `carol` vouches `2 × MinVouch`. Then `days(3)` and `Activate(auditbot)`.
3. Council: the admin from Task 2 (e) queues `juror1..3`, then `days(3)` and `ApplyCouncilChange` for each (Ancung's code, week 2). At `init` the realm already seeded the council with the three team addresses (#19 U11); the filetests use `testutils` addresses for admin and jurors.
4. **S1** = S0 + `dave` creates a job at price `P = MinJobPrice × 5`, `auditbot` accepts (this locks `JobCollateral(P)`, so self-stake must be at least `2 × P`; top up first if it is not) and delivers (Ancung's code, week 2).

Each task below is one commit: write the files, run them (they must fail only with "not implemented"-type aborts or wrong output against the stubs, never with a compile error), commit. When Ancung's code lands, rerun and paste the green output in the PR.

**Run (every task):** from `sc/`, `gno test ./r/hireling/v1/ -v`. Expected before the dependency lands: compiles, checks fail. Expected after: all `ok`.

#### Task 12: Filetests A, registry and stake (`test(sc): adversarial filetests for registry and vouching`, 4–6 Dec)

Needs only Wikan's code (#34), so these go first.

| File | PRD §10 bullet | Checks (label → expectation) |
|---|---|---|
| `adv_01_claim_not_blocking` (= #26 `adv_28`) | registration hijack (§5.2 #29) | `mallory` `RegisterAgent(auditbot, …)` first, then `alice`: both pass (claims do not block). `mallory` `AcceptRegistration(mallory)` → abort (she is not the agent). `auditbot` `AcceptRegistration(alice)` → pass; `ProfileJSON(auditbot)` has `"owner":"<alice>"`. `mallory` `CancelRegistration(auditbot)` → pass, then `Withdraw` → `bal(mallory)` delta is exactly her claim. A second cancel → abort |
| `adv_03b_withdraw_before_unlock` | withdraw before `unlockAt` | S0 steps 1–2. No accepted job. `bob` `RequestUnbond(auditbot, MinVouch)` (leaves `4 × MinVouch`), then `SkipHeights(7 × day − 1 block)` (`now == unlockAt − 5 s`), `noPayout("withdraw before unlock", bob, Withdraw)` (no assumption that it aborts, only that the `bal(bob)` change is `0`). Then one more block (`now == unlockAt`, inclusive boundary of #19 U8), `Withdraw` → pass, change exactly `MinVouch` (no slash happened, so no rounding is expected) |
| `adv_31_partial_unbond_rule` | partial unbond leaves 0 or ≥ `MinVouch` (§10) | S0. `carol` (`2 × MinVouch`) `RequestUnbond(auditbot, MinVouch + 1)` → abort (would leave `MinVouch − 1`). Full exit `RequestUnbond(auditbot, 2 × MinVouch)` → pass |
| `adv_39_stray_coins` (was `adv_33`; #40 gave that number to `adv_33_dispute_no_trap`) | unpaid calls reject coins; paid calls take ugnot only (§5.2 #33) | `pay(1)` on `Activate`, `AcceptRegistration`, `CancelRegistration`, `Withdraw` → abort each. `Vouch` with a non-ugnot coin → abort |
| `adv_24_diversity_not_pumpable` | sub-threshold or repeat vouch does not raise N | S0 step 1. On testnet `DiversityThreshold == MinVouch` (both 1 GNOT), so "below threshold but accepted" cannot happen: `mallory` `Vouch` with `pay(MinVouch − 1)` → abort. `bob` vouches `DiversityThreshold` twice. After `days(3)` and `Activate`, `ProfileJSON(auditbot).diverseVouchers == 1` (N counts unique vouchers with total active stake `>= DiversityThreshold`; the owner `alice` is never counted). The sub-threshold-but-accepted check (a vouch of at least `MinVouch` and below `DiversityThreshold` leaves N unchanged) is **mainnet-only**: it runs under `if phl.DiversityThreshold > phl.MinVouch`, and on testnet prints `adv_24 subthreshold: skipped (testnet)` |

#### Task 13: Filetests B, payment guards, render, escrow (`test(sc): adversarial filetests for payment guards and job escrow`, 8–10 Dec)

Wait for Ancung's job and escrow code. `adv_11` also waits for Dilly's `render.gno`.

| File | Bullet | Checks |
|---|---|---|
| `adv_02_paid_call_from_code_realm` | Vouch/CreateJob from a code realm with a fake send | S0. `SetRealm(NewCodeRealm("gno.land/r/test/attacker"))` + `pay(MinVouch)`: `Vouch(auditbot)` → abort, `CreateJob(auditbot, "b", 7)` with `pay(MinJobPrice)` → abort. `TrustScore(auditbot)` unchanged |
| `adv_11_render_escapes_user_text` | escaped desc; name > `MaxName` rejected | `RegisterMember("x", "[link](https://evil.example) ![img](https://i.imgur.com/a.png) <b>hi</b>")`. `Render("agent/<addr>")` contains no `](`, no `<b>` and no `![`, and does contain the escaped text. `RegisterMember(strings.Repeat("a", MaxName+1), "d")` → abort |
| `adv_17_banned_owner_double_stake` | banned owner pays (1 + bans) × min | Drive `auditbot` to `StrikeLimit` strikes via S1 + guilty disputes in a loop (`StrikeLimit` times, each with a new job, topping up self-stake between rounds). Then `alice` `RegisterAgent(bot2)` with `RequiredSelfStake(0)` → abort, and with `RequiredSelfStake(1)` → pass |
| `adv_19_member_not_hireable` | a Member cannot be `CreateJob` target | `carol` `RegisterMember` with `MinSelfStake`. `dave` `CreateJob(carol, …)` with `pay(MinJobPrice)` → abort |
| `adv_33_dispute_no_trap` (replaces `adv_03a` and #26 `adv_32`; #40) | no freeze, but no escape from a slash (§5.2 #32, #34) | Job A accepted (seq 1) and delivered; `dave` disputes A. `bob` `RequestUnbond(auditbot, 5×MinVouch)` → pass (no freeze). Job B is accepted and disputed next, because `alice`'s unbond of her free stake drops the agent to `inactive` and `AcceptJob` would then abort; `alice` `RequestUnbond(auditbot, free)` → pass; one more ugnot → abort. Jurors vote right after each `OpenDispute` (5-day vote window). `days(8)`: `bob` `Withdraw` pays 0 (A still open). Job B accepted **after** the request and disputed. Guilty verdict on A + `Resolve` → `bob` `Withdraw` pays his entry after `SlashVouchers(active, inactive, P)` although B's dispute is still open (print the value; golden output holds it). A's collateral is slashed in full (`lockedStake` drops by `2 × P`) |
| `adv_36_waiting_jobs_limit` (#40) | at most `MaxWaitingJobs` open jobs per agent (§5.2 #36) | S0 with enough capacity. 20 `CreateJob` (any hirers) → pass, the 21st → abort. `AcceptJob` one → the 21st passes. `CancelJob` one open job → another passes. `days(2)` so every open job is past its accept deadline: `CreateJob` still aborts (expired jobs count) until anyone cancels one |
| `adv_37_direct_self_hire` (#40) | the agent and its owner cannot be the hirer (§10) | S0. `alice` (owner) `CreateJob(auditbot, …)` → abort; `auditbot` `CreateJob(auditbot, …)` → abort. `alice2` (another wallet of `alice`) → pass: the known limit, printed in the output |
| `adv_38_cancel_accepted_strike` (#45) | cancelling an accepted job gives 1 strike (§5.2 #37) | Job X accepted, `auditbot` `CancelJob(X)` → pass, `strikes == 1`. Job Y accepted, missed past its work deadline, `mallory` `CancelJob(Y)` → pass, `strikes == 2`. Each time: `bal(dave)` delta = price, `lockedStake` back to its value before the accept, `selfStake` unchanged (no slash). An `open` job cancelled → strikes unchanged. A third accepted-job cancel → `status == banned` |
| `adv_26_owner_cannot_exit` (replaces `adv_03c`) | owner unbonds only free stake (§5.2 #26) | Self-stake exactly `2 × P`, job @`P` accepted (`lockedStake == 2 × P`, `capacityLeft == 0`). `alice` `RequestUnbond(auditbot, 1)` → abort. After `Approve`, the same call → pass; `selfStake` falls by 1 at request time, and the agent turns `inactive` if it drops below `RequiredSelfStake(0)` |
| `adv_25_stake_not_reused` | one deposit backs one job (§5.2 #25) | Self-stake `2 × P`, two jobs @`P` created (`CreateJob` locks nothing). First `AcceptJob` → pass, second → abort. An `inactive` or `banned` agent's `AcceptJob` → abort |
| `adv_15_unbond_queue_slashed` (incl. #26 `adv_27`) | unbonding funds wait for older jobs and stay slashable (§5.2 #27, #28) | S1 (job accepted, `AcceptSeq` 1). `bob` `RequestUnbond(auditbot, 5×MinVouch)` before any dispute (watermark 1). `days(7)`: `noPayout` on `Withdraw` (job 1 still open). Guilty dispute + `Resolve`; `Withdraw` → `bob` receives his entry's value after `SlashVouchers(active, inactive, P)`. Print the computed value; the golden output holds it exactly |
| `adv_23_warmup_vouch_slashable` | warm-up vouch: no score, no fee, slashable | S0 without step 2's `days(3)`. Score equals `phl.TrustScore(selfStake, 0, 0)`. S1 job approved → `bob` reward via `Withdraw` = `0`. Guilty dispute on a second job → `bob`'s eventual withdrawal is cut by `VoucherSlashBps` |
| `adv_06_release_before_T` | nobody can release before T | S1. `days(2)`: `Release` as `mallory` → abort, as `dave` (the hirer) → abort, as `alice` → abort. The hirer ends a job early with `Approve` (decided in #10). `days(1)`: `Release` as `mallory` → pass |
| `adv_07_fee_split_conservation` | total out ≤ total in | For prices `MinJobPrice`, `MinJobPrice+1`, `MinJobPrice×3+7`, `1_000_000_007`: assert `owner+vouchers+treasury == price` from `p/hireling.SplitFee`. Then a full S1 approve: `bal(hrl)` after all `Withdraw`s ≥ sum of all stakes still held (self-stake + vouches) + `TreasuryBalance()` |
| `adv_12_dispute_release_boundary_t` (lowercase: gno rejects uppercase in file and package names) | at exactly T: dispute fails, release succeeds | Job A delivered; `SkipHeights(3×day − 1)` → `OpenDispute` passes (now = T−5 s). Job B delivered; `days(3)` → `OpenDispute` abort, `Release` pass |
| `adv_20_capacity_and_min_price` | over capacity or under min price | S0. `CreateJob` with `pay(MinJobPrice − 1)` → abort. With `pay(capacityLeft + 1)` → abort; with `pay(capacityLeft)` → pass (`capacityLeft = (selfStake − lockedStake) / 2`) |
| `adv_21_cancel_windows` | cancel before/after windows; anyone after expiry | Job X open: `days(1)` `dave` `CancelJob` → abort; `days(1)` `mallory` `CancelJob` → pass, and `bal(dave)` delta = price (the refund always goes to the hirer). Job Y accepted, deadline 7 days: `days(6)` `CancelJob` → abort; `days(1)` → pass, refund = price, `lockedStake` back to 0 |

#### Task 14: Filetests C, disputes, council, juror pay (`test(sc): adversarial filetests for disputes and council`, 9–11 Dec)

Wait for Ancung's dispute and council code.

| File | Bullet | Checks |
|---|---|---|
| `adv_04_double_vote_and_non_juror` | double vote; non-juror vote | S1 + dispute. `juror1` `Vote(id, "yes", "r")` pass, again → abort. `mallory` `Vote` → abort |
| `adv_05_resolve_early_no_quorum` (incl. #26 `adv_30`) | no verdict without 2 matching votes (§5.2 #31) | S1 + dispute: `juror1` `yes`, `juror2` and `juror3` `abstain`. `Resolve` → abort. `days(5)` `Resolve` → pass, job `refunded`, `strikes == 0`, no slash |
| `adv_08_voucher_slash_capped` (incl. #26 `adv_29`) | vouchers lose `min(10%, 2 × P)` (§5.2 #30) | Two runs. (1) `P` large enough that 10% binds: drop = `floor(10% × pools)`. (2) testnet `P = 0.1 GNOT` with 7 GNOT vouched: drop = `JobCollateral(P)` = 0.2 GNOT, not 0.7. In both, `TreasuryBalance()` delta = voucher drop + (owner slash − juror pay) exactly; print the computed values |
| `adv_10_council_timelock_snapshot` | change applies after 3 days, not to open disputes; `Tally` uses the snapshot | Dispute D open with `juror1..3`. Admin queues remove `juror3`; `ApplyCouncilChange` at `days(2)` → abort; at `days(3)` → pass. `juror3` can still `Vote(D, …)` → pass. On a new dispute D2 `juror3` → abort |
| `adv_13_hirer_wins_no_profit` | victim ends at exactly start balance | `dave` sends `P` + `DisputeDeposit(P)` (tracked in the test), guilty verdict, `Resolve`, `dave` `Withdraw` → `bal(dave)` delta == `P + DisputeDeposit(P)` exactly |
| `adv_14_self_dealing_loss` | owner hires own agent via alt account | `alice2` (second account of `alice`) hires, guilty verdict. Combined in − out for `alice`+`alice2` < 0. `bob`+`carol` lost funds == treasury increase from vouchers (none to `alice2`) |
| `adv_16_juror_pay_neutral` | juror pay identical for guilty and not guilty; non-voters unpaid | Two disputes with the same `P`. D1: `juror1`,`juror2` yes; D2: `juror1`,`juror2` no; `juror3` never votes. After `Resolve` and `Withdraw`: `juror1` pay D1 == pay D2 == `DisputeDeposit(P) / 2`; `juror3` == 0 |
| `adv_22_related_juror_cannot_vote` | owner, hirer, voucher on council cannot vote | Council = the three seeded jurors plus `bob`, `dave`, `alice` (queued + applied; six members). Dispute by `dave`. `bob`, `dave`, `alice` `Vote` → abort each; `juror1` → pass |

#### Task 15: Filetests D, treasury and gas (`test(sc): adversarial filetests for treasury and gas`, 10–11 Dec)

| File | Bullet | Checks |
|---|---|---|
| `adv_09a_gas_1_voucher` / `adv_09b_gas_1000_vouchers` | gas stays constant with 1,000 tiny vouches | Same script, 1 vs 1,000 vouchers (`TestAddress("v<i>")`, each `MinVouch`). Decided in #10: gas with 1,000 vouchers ≤ 1.05 × gas with 1 voucher, for `Approve` and for `Resolve`. If Task 2 found an in-test gas meter, measure both calls and print the ratio. If not, these files only prove that the calls succeed, and the ratio is measured by `scripts/gas-check.sh` (`gnodev` + `gnokey … -simulate only`), which stays the fallback |
| `adv_18_treasury_never_decreases` | no public function lowers the treasury | Run S1 → approve, a guilty dispute, a not-guilty dispute, unbond + `Withdraw` for every party, cancel paths. After **each** call, assert `TreasuryBalance() >= previous` and print one `ok` line per step |

- [ ] **Step (each task): write files → run → confirm they compile and fail for the right reason → commit.** The commit body pastes the run summary.

---

### Task 16: `scripts/setup-wsl.sh` (3 Dec)

**Files:**
- Create: `scripts/setup-wsl.sh`, `scripts/lib.sh` (shared `log`, `die`, `need <cmd>`, `run` that echoes the command when `DRY_RUN=1` instead of running it)

**Behaviour:**
- It installs the **release binaries** `v1.8.0-rc.1` (commit `fc79041f4`), as pinned and used in #3. It does not build from source. `GNO_TAG` and `GNO_COMMIT` are copied as literals from `sc/CLAUDE.md` (set in Task 1), with a comment that names `sc/CLAUDE.md` as the source.
- It makes a shallow clone of `gnolang/gno` at `GNO_TAG` into `~/.cache/hireling/gno` and uses it as `GNOROOT` (as Ancung did). It fails if `git rev-parse HEAD` does not match the commit of the tag recorded in `sc/CLAUDE.md`, and fails if `gno version` does not report the pinned release.
- The script targets WSL Ubuntu, as the root `CLAUDE.md` says. It refuses to run unless `uname -r` contains `microsoft` or `WSL`, or unless `FORCE=1`. It installs the apt packages `git curl` it needs and prints the PATH and `GNOROOT` lines to add. Wikan's machine is Windows without WSL today, so Step 2 needs WSL first.
- It is idempotent: a second run, with the right version already installed, makes no changes and prints `already installed`.

- [ ] **Step 1: Write the script and run `shellcheck scripts/*.sh`.** Expected: no warnings.
- [ ] **Step 2: Run** `bash scripts/setup-wsl.sh` in a fresh WSL Ubuntu. Expected: `gno version`, `gnokey version` and `gnodev --help` all work, and the printed version matches the pin. Run it again and check that the second run prints `already installed`.
- [ ] **Step 3: Commit** `chore(scripts): add setup-wsl.sh pinned to the Onyx release binaries`. The body holds both runs' output.

---

### Task 17: `scripts/seed.sh` (dry-run 4 Dec, live 5 Dec and 11 Dec)

**Files:**
- Create: `scripts/seed.sh`, `scripts/test/seed-dry-run.sh`, `scripts/test/seed-fresh.golden`, `scripts/test/seed-existing.golden`, `scripts/.env.example`

**Behaviour** (demo cast from PRD §11; the amounts are my demo defaults, in env, in ugnot):
- Env vars, names only in `.env.example`: `GNO_RPC_URL`, `GNO_CHAIN_ID`, `HIRELING_REALM`, `KEY_ALICE`, `KEY_AUDITBOT`, `KEY_BOB`, `KEY_CAROL`, `KEY_DAVE` (gnokey keybase key **names**), `GNOKEY_PASSWORD`, `SEED_SELF_STAKE` (default `10000000`), `SEED_VOUCH_BOB` (`20000000`), `SEED_VOUCH_CAROL` (`10000000`), `SEED_JOB_PRICE` (`1000000`), `SEED_JOB_BRIEF` (a short code-review request with acceptance criteria).
- Steps:
  1. `alice` `RegisterAgent(<auditbot addr>, "AuditBot", "Short code reviews", "code,review")` with `-send SEED_SELF_STAKE`.
  2. `auditbot` `AcceptRegistration`.
  3. `bob` and `carol` `Vouch`.
  4. `dave` `RegisterMember("Dave", "Hirer")` with `-send SEED_SELF_STAKE`.
  5. `dave` `CreateJob(<auditbot>, brief, 7)` with `-send SEED_JOB_PRICE` (Ancung's code, so live only from 11 Dec).
- Before each register step, the script queries `ProfileJSON` through `vm/qeval` and skips the step if the profile exists. Vouch and job steps always run. It prints `skip <step>` or the tx hash for each step (grep `TX HASH` from the gnokey output).
- The password goes to gnokey through `-insecure-password-stdin`, read from `GNOKEY_PASSWORD`, and is never echoed (it is masked in dry-run output too).
- `DRY_RUN=1` prints each gnokey command instead of running it. `SEED_FAKE_PROFILES="alice-agent,dave"` makes the existence checks return true, for the tests.
- Vouch activation needs 3 days on testnet. The script prints a reminder to call `Activate` after 3 days and does not wait. Run steps 1–4 as early as possible after the 1 Dec deploy, so the vouches are active for the demo.

- [ ] **Step 1: Write the golden files and `seed-dry-run.sh`.**
  - `seed-dry-run.sh` runs `DRY_RUN=1 bash scripts/seed.sh` with a fixed fake env and diffs the output against `seed-fresh.golden`.
  - It runs again with `SEED_FAKE_PROFILES` set and diffs against `seed-existing.golden`, which skips the register steps.
- [ ] **Step 2: Run** `bash scripts/test/seed-dry-run.sh`. Expected: FAIL (no `seed.sh` yet).
- [ ] **Step 3: Implement `seed.sh`** using `scripts/lib.sh`.
- [ ] **Step 4: Run** `bash scripts/test/seed-dry-run.sh` and `shellcheck scripts/*.sh scripts/test/*.sh`. Expected: `PASS fresh`, `PASS existing`, no shellcheck warnings.
- [ ] **Step 5: After the 1 Dec deploy, run steps 1–4 live on Onyx with the faucet-funded demo keys (5 Dec); run the job step once Ancung's escrow is deployed (11 Dec).** Paste the tx hashes in the PR. Check that Dilly's engine picks up the seeded job.
- [ ] **Step 6: Commit** `chore(scripts): add seed.sh for demo profiles, vouches and a job`.

---

### Task 18: Docs (12 Dec)

**Files:**
- Modify: `sc/CLAUDE.md`. Layout and owners as in PR #16, the seam of U9 and its final names, the commands that were verified in Tasks 1–15, the deployed package paths (current version `v0`, later `v1`), versions and tx hashes, the verified test-environment facts of Task 2.
- Modify: `scripts/CLAUDE.md`. Move `setup-wsl.sh` and `seed.sh` from planned to present, list the env vars and `DRY_RUN`, and add the test command.
- Modify: root `README.md` (owned by Ancung, but #5 asks for this section). Add a `## Tavernboard` section: what it is, the one-line `IsTrusted` check, and "post as a new address, see it fail; register with 25 GNOT and get trusted, see it pass". The "Agent runner" section belongs to Dilly.

- [ ] **Step 1: Write the three files.** No marketing, "do X, see Y" form.
- [ ] **Step 2: Check** that every command in the new README section was run in this session (root rule 6). Mark any that were not as "not proven yet".
- [ ] **Step 3: Commit** `docs: tavernboard section, sc and scripts guides`. The last PR of the workstream says `Closes #5`.
