# Workstream #5 (week 0 stubs, `p/hireling`, registry/stake/trust, tavernboard, filetests, scripts) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver Wikan's part of the project after the ownership change (issue #1, PR #16): the Week 0 stubs and checks of issue #3, the pure package `sc/p/hireling`, the registry, stake and Trust API of `sc/r/hireling`, the `r/tavernboard` consumer realm, the adversarial filetests from PRD §10, and the `scripts/` (setup and seed). The `engine/` runner is Dilly's and is merged (see "Engine (Dilly's, done)").

**Architecture:** `p/hireling` is a pure package, tested with unit tests (`*_test.gno`) whose expected values come from PRD §5 and §6.1. The Wikan-owned files of `r/hireling` (`registry.gno`, `stake.gno`, `trust.gno`) build on it, and Ancung's job, dispute and council files plug in through a small package-private seam (names in `sc/CLAUDE.md`, Seams). Tavernboard and the filetests are written against the frozen `docs/interface.md`. All of this now targets `v1` (#26, interface in #27). The scripts are POSIX bash wrappers around `gnokey`, with a dry-run mode that the tests diff against golden output.

**Tech Stack:** Gno on the pinned toolchain (release binaries `v1.8.0-rc.1`, commit `fc79041f4`, #3), `gno`, `gnokey`, `gnodev`; bash + `shellcheck`.

**Spec:** `docs/PRD-Hireling.md` (behaviour, values; §5 parameters, §5.2 #25–37 v1 rules, §6.1 formula and example table, §9.3 pools, §10 filetest list), `docs/interface.md` (signatures, frozen), `sc/CLAUDE.md`, `scripts/CLAUDE.md`, `docs/gno-notes.md`. Issues and PRs: #5 (this workstream), #1 and PR #16 (ownership), #3 (week 0), #4 (`sc/` core), #9, #10, #11 and #19 (decisions), PR #21 (stubs), PR #22 (interface change: `/v0` paths, `Pool.RewardDebt`), PR #20 (persona rename), #26 (v1 stake redesign) and PR #27 (v1 interface), #38 (`r/tavernboard/v1`), #40 and PR #41 (no unbond freeze, `MaxWaitingJobs`, remaining job rules; Wikan's review lists four rules for the job and dispute code), #45 and #46 (cancelling an accepted job is a strike), #57 and PR #59 (council wallets only vote), PR #14 (Dilly's plan, which proposed the single `v1` deploy on 10 Dec).

## Ownership (from PR #16)

| Who | Owns |
|---|---|
| Wikan (this plan) | `sc/p/hireling` (whole package); `sc/r/hireling` registry, stake and Trust API (everything except `render.gno` and except jobs, escrow, disputes, council); `sc/r/tavernboard`; all `*_filetest.gno`; `scripts/`; Wikan's parts of #3 |
| Dilly | `engine/`; `sc/r/hireling/render.gno`; `apps/fe`; `design/` |
| Ancung | `sc/r/hireling` jobs, escrow, disputes, council (week-2 code); the deployer key and every deploy (namespace `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`); final review; `docs/` |

## Dependencies and order

Status on 9 Dec 2026. `v0` is live on Onyx as a deploy rehearsal (`p/hireling/v0`, `r/hireling/v0`, and the `r/tavernboard/v0` stub; recorded in PR #43). There is **one `v1` deploy, on 10 Dec, run by Ancung** (proposed in PR #14). It ships `p/hireling/v1`, `r/hireling/v1` and `r/tavernboard/v1` (renamed `r/snug/v1` in PR #87) together.

**Target: everything that changes `sc/` code, and every filetest, is merged before 10 Dec.** A filetest that finds a bug after 10 Dec cannot change the deployed packages, so the fix ships as a new `v2` path, and the realm and tavernboard are redeployed against it (#19 U1). Filetests run locally (`gno test`), so they do not need anything deployed.

| Task | Status (9 Dec) | Target | Blocked by |
|---|---|---|---|
| 0 Decisions (#19, #26, #40, #45, #57) | done | — | — |
| 1 #3 Wikan part: stubs, toolchain, OQ-9, JS client | stubs done (PR #21/#22); toolchain done; JS client check replaced by the merged engine. OQ-9 answered in practice: Render's paid buttons attach their amount with `txlink` `SetSend` (PR #17), and they were signed in Adena in the 8 Dec local run (#106) | — | — |
| 2 Test-environment harness | done: facts in `sc/CLAUDE.md`; `adv_00_harness` merged with PR #54 | — | — |
| 3–9 `p/hireling` and registry/stake/trust | done for `v0` (PR #23, #24); replaced in `v1` by PR #33 (`p/hireling/v1`) and PR #34 (`r/hireling/v1`), both merged | — | — |
| 10 Stake B: `RequestUnbond`, `Withdraw` | replaced in `v1` by PR #34 (merged) | — | — |
| 11 Demo consumer realm | done, PR #38 merged as `r/tavernboard/v1`; renamed to `r/snug/v1` in PR #87 (approved, open), with a Post button and a clearer abort in PR #111 and #113. `v0` stays the deployed stub (#32, option a) | ships in the 10 Dec deploy | PR #87 merge |
| 12 Filetests A: registry and stake | done, PR #54 merged | — | — |
| 13 Filetests B: payment guards, escrow | done, PR #61 merged. `adv_11` (render) is replaced by the Render unit tests of PR #17 (listed in `docs/THREATS.md` rows 21 and 35) | — | — |
| 14 Filetests C: disputes and council | done, PR #60 merged | — | — |
| 15 Filetests D: treasury and gas | done, PR #68 merged | — | — |
| E Filetests E: the PRD §10 bullets without a filetest | done, PR #71 merged (`adv_41`–`adv_52`, `adv_21b`). `adv_53_solvency` comes with `SolvencyJSON` in PR #102 (approved, open) | — | — |
| Review fixes: PR #56 (small fixes) | done, merged | — | — |
| 16 `scripts/setup-wsl.sh` + `lib.sh` | done, PR #65 merged | — | — |
| 17 `scripts/seed.sh` | done, PR #69 merged (state file for re-runs); the brief names the snug realm in PR #97 (approved, open). Live run on a local `gnodev` chain before the deploy; live run on `v1` after it | live seed on 10 Dec, `SEED_ACTIVATE=1` 3 days later | the 10 Dec deploy |
| Other Wikan PRs | #36 (`verify.sh`) and #39 (`gas-table.sh`) merged. #31 (Sybil table) and #62 (`docs/THREATS.md`) taken over by Ancung's session on 8 Dec, open | before 10 Dec where possible; neither changes realm code | review fixes on #31 |
| 18 Docs (`sc/CLAUDE.md`, `scripts/CLAUDE.md`, README) | open | 12 Dec, after the deploy (records the `v1` paths and tx hashes) | the 10 Dec deploy |

**Anything found after 10 Dec ships as `v2`.** That covers a red filetest from batch E or a later review, a bug the live seed exposes, and any change to `p/hireling/v1`, `r/hireling/v1` or `r/tavernboard/v1`. Only the testnet constant set exists for the hackathon. The feature freeze is 16 Dec.

## Global Constraints

- Everything in the repo and on GitHub is English (root `CLAUDE.md` rule 1).
- Network: Onyx, chain id `onyx-1`, RPC `https://rpc.onyx.testnets.gno.land:443`. Deployer namespace: `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`. Only Ancung deploys. Package paths are versioned: `v0` is live (rehearsal), `v1` is deployed once on 10 Dec, a later fix is `v2`.
- Dev OS: WSL Ubuntu (root `CLAUDE.md`), with `v1.8.0-rc.1` installed (Wikan's machine included). The `gno` installer does not support native Windows.
- Interface is frozen. A missing function means an `interface-change` issue, never a workaround.
- Every realm failure panics with a message that starts with `hireling: ` (tavernboard: `tavernboard: `).
- Amounts are `int64` ugnot; times are Unix seconds; `1 GNOT = 1_000_000 ugnot`.
- Limits: brief ≤ 2 KB (`MaxBrief`), result ≤ 4 KB (`MaxResult`), evidence ≤ 2 KB (`MaxEvidence`), name `MaxName` and desc `MaxDesc`. Values from the PRD (§5.2 #21, NFR-06): `MaxName = 32`, `MaxDesc = 280`, counted in bytes. Tests use the constant names, never the literals, except the pinned row in `params_test.gno`.
- Time windows (PRD §5): accept 2 days, default deadline 7 days (max 30), dispute window `T = DeliveredAt + 3 days` (dispute only `now < T`, release only `now ≥ T`), vote 5 days, unbond 7 days, vouch warm-up 3 days, council timelock 3 days.
- Filetests reference parameters **by constant name** (`phl.MinSelfStake`, …), never by literal, because testnet and mainnet values differ (PRD §5). Only the unit tests inside `p/hireling` pin the literal testnet values.
- Only import packages that are deployed on Onyx (`docs/gno-notes.md` §12).
- Secrets (`.env`, mnemonics, key passwords) are never logged, printed, committed or put in error messages.
- Scripts read keys and endpoints from env vars, never from arguments, and print every tx hash they produce.
- **Stay in folder:** `sc/p/hireling`, `sc/r/hireling` (except `render.gno`, which is Dilly's, and except Ancung's jobs, escrow, disputes and council files), `sc/r/tavernboard`, `sc/**/*_filetest.gno`, `scripts/`. Exceptions named by issue #3: `sc/CLAUDE.md` and the toolchain lines of the root `CLAUDE.md` (Ancung asked for them). Anything else needs an issue first. PRs touching `sc/` need Ancung's approval (root rule 9).
- Branches `test/5-…`, `feat/5-…`, `docs/5-…`, `chore/3-…`; PRs say `Part of #5` (or `Part of #3`), and only the last one says `Closes #5`.

## Review Focus

1. **`TrustScore` exactness.** PRD §6.1 is `floor(sqrt(G) × 10 × (1 + 0.1·N') × (1 − 0.25·strikes))` with `G` in GNOT. Since `10 × (1 + 0.1·N') = 10 + N'` and `1 − 0.25·s = (4 − s)/4`, the code implements it as `G = totalStakeUgnot / 1_000_000` (integer division, decided in #19), then `ISqrt(G × (10 + N')² × (4 − s)² / 16)`. For a whole-GNOT `G` this is exact, so every PRD §6.1 row is reproduced (`score_test.gno` pins them). The only deviation from the real-number formula is that a stake with a fraction of a GNOT is truncated to whole GNOT first (`24_999_999` ugnot scores like 24 GNOT, i.e. 48).
2. **Pool rounding and int64 overflow.** Share values may round down but never up, so the sum of all holders' values never exceeds the pool amount (PRD §9.3). Reward precision is `1e6` (#19), and `v1` carries the rounding remainder forward (`RewardRemainder`, #26).
3. **`p/hireling/v1` is immutable once deployed on 10 Dec** (PRD §5). The deploy freezes its constants and function behaviour; a fix after that needs a `v2` path (#19 U1).
4. **Same-block boundary at `T`.** `OpenDispute` at exactly `T` must fail and `Release` at exactly `T` must succeed. This relies on `SkipHeights` moving time in exact 5 s steps (Task 2, fact d), and `adv_12_dispute_release_boundary_t` pins the behaviour.
5. **Seams with Ancung's code.** Names and owners are in `sc/CLAUDE.md` (Seams). In `v1` there is no `seam_stubs.gno` and no freeze flag (#40): `job.gno` keeps a disputed job in `OpenJobs` until `Resolve`, and that is what holds back voucher payouts. The four rules from Wikan's #41 review are mapped to their tests in "#41 rules" below.
6. **Seed re-run after a partial failure.** Running `seed.sh` twice must skip the steps already done, vouch steps included. PR #69 fixes this with a local state file that records completed steps (being implemented now; Task 17).

---

### Task 0: Decisions (all answered)

First the decisions of #9, #10 and #11, answered by Ancung:

| Topic | Decision |
|---|---|
| Tavernboard `MinScore` (#9) | **`MinScore = 50`** (25 GNOT total stake, see Task 11). Keep it a named constant |
| Tavernboard post limits (#9) | `MaxPost = 280` bytes. Panics `tavernboard: empty post` and `tavernboard: post too long` |
| Tavernboard render (#9) | Newest first, at most 20 posts, one line `- <short addr> (score N): <escaped text>`, the header states `MinScore`, user text is escaped, no links |
| `IsTrusted` (#9) | `IsTrusted(addr, min)` is true when `TrustScore(addr) >= min` |
| Panic messages in filetests (#10) | Assert only the `hireling: ` prefix via `revive` (Task 2, fact a) |
| "Constant gas" (#10) | Gas with 1,000 vouchers ≤ 1.05 × gas with 1 voucher, for `Approve` and for `Resolve` |
| Interface vs PRD (#10) | `docs/interface.md` wins: `Vote(..., choice string)` with `yes\|no\|abstain`; no `pricingHint`; nobody (including the hirer) can `Release` before T, and the hirer uses `Approve` |
| LLM provider and model (#11) | Engine topic, Dilly's |

Decided in #19 (Ancung's answers to U1–U13). Rows marked **v1** were replaced later; the `v1` code follows the later decision.

| # | Decision |
|---|---|
| U1 | Versioned paths: `gno.land/{p,r}/<ns>/hireling/vN`, `gno.land/r/<ns>/tavernboard/vN`. A fix ships as a new version and the realm and tavernboard are redeployed against it. `sc/CLAUDE.md` names the current version. Only the testnet constant set exists for the hackathon |
| U2 | Constant types: amounts, `Bps` and times `int64`; counts `int`; sizes `int` bytes |
| U3 | `ISqrt(x < 0)` panics `hireling: negative input` |
| U4 | `TrustScore` panics on negative inputs; returns 0 when `strikes >= StrikeLimit`; computes in whole GNOT before `ISqrt`; saturates instead of overflowing |
| U5 | `SplitFee`: vouchers and treasury parts are floors, the remainder goes to the owner; `price <= 0` panics. `DisputeDeposit = max(price / 10, MinDisputeDeposit)`. **v1:** `OwnerSlash` is gone; the owner slash is the job's lock, `JobCollateral(price) = 2 × price` (#26) |
| U6 | `Pool`: first share 1:1, exported fields, precision `1e6`, `RewardDebt(shares)`. **v1:** `Pool.Slash` is not exported; `SlashVouchers` cuts both pools by `min(10%, JobCollateral(price))`, and `AddReward` carries a `RewardRemainder` (#26) |
| U7 | Tags: comma-separated, at most 5, each at most 20 chars of `[a-z0-9-]`. `agent == owner` panics. Non-`ugnot` coins panic. The whole send becomes self-stake. **v1:** `RegisterAgent` creates a **claim**, not a profile; the agent picks one claim with `AcceptRegistration(owner)`; a losing claimant gets a refund through `CancelRegistration` + `Withdraw` (#26, PRD §5.2 #29). There is no `Pending` status |
| U8 | Only `Active` agents and members can be vouched; the owner cannot vouch their own agent; N counts unique vouchers whose total active stake is `>= DiversityThreshold`; boundaries inclusive. **v1:** the owner unbonds free stake only (`selfStake − lockedStake`), each accepted job locks `2 × price`, and a voucher's unbond entry waits for every job accepted before the request (watermark) (#26) |
| U9 | **v1:** seam names are in `sc/CLAUDE.md`. `isFrozen` and `activeJobValue` no longer exist (#26, #40) |
| U10 | `ProfileJSON` and `TreasuryBalance` are Wikan's; `JobJSON` and `OpenJobIDs` are Ancung's. **v1:** `capacityLeft = (selfStake − lockedStake) / 2` |
| U11 | At `init` the council admin is the deployer address and the council is seeded with the three team addresses (no timelock); the timelock applies to later changes. **v1:** filetests use those three seeded addresses directly (Task 2, fact e) |
| U12 | No profile: score 0, so `IsTrusted(addr, min)` is `0 >= min` |
| U13 | **Replaced:** `v0` was deployed as a rehearsal; the single `v1` deploy is on 10 Dec (see "Dependencies and order") |

The "open conflicts" of the first version of this plan are settled:
- **Owner unbond** (U8): free stake only, decided in #26.
- **Freeze during a dispute:** removed, decided in #40 (PR #41). `RequestUnbond` works during a dispute; the disputed job stays in `OpenJobs` until `Resolve`.
- **Empty tags:** `""` means no tags; an empty element (`a,,b`, `,a`, `a,`) aborts. Decided during the #12 review and pinned by `TestRegisterAgentEmptyTagOK` and `TestRegisterAgentTagMiddleEmptyAborts`.
- **Negative stake, `DisputeDeposit(price <= 0)`, fully slashed pool:** panic, panic, takes 0. Pinned by `TestTrustScoreNegativeStakePanics`, `TestDisputeDepositNonPositivePanics` and `TestSlashVouchersFullySlashedPoolTakesZero` (`p/hireling/v1`).
- **`MaxName` / `MaxDesc`:** 32 / 280, counted in bytes.

- [x] **Step 1: Post Wikan's testnet address in #19** (done; it is the third seeded juror).
- [ ] **Step 2: Copy the decisions into `sc/CLAUDE.md`** in Task 18 (versioned paths, seam, council admin). Most of it is there already.

---

### Engine (Dilly's, done)

`engine/` and `sc/r/hireling/render.gno` belong to Dilly. The engine is merged on `main` and uses `@gnolang/gno-js-client` 3.1.0, so the JS client check of Task 1 Step 4 is no longer needed. Nothing in the engine is Wikan's work item. The only open input from Wikan is the OQ-9 answer (Task 1 Step 3).

---

### Task 1: Week 0 part of #3 (stubs, OQ-9, JS client, toolchain record)

Branch `chore/3-wikan-week0`; PRs say `Part of #3`.

- [x] **Step 0: Toolchain.** WSL Ubuntu with the release binaries `v1.8.0-rc.1` (commit `fc79041f4`) is installed on Wikan's machine. `scripts/setup-wsl.sh` (Task 16) now does this in one command.
- [x] **Step 1: Stubs from `docs/interface.md`** (PR #21, interface in PR #22).
- [x] **Step 2: Compile** (PR #21).
- [ ] **Step 3: OQ-9 check (TxLink and Actions tab with `-send`).** Test on local `gnodev` gnoweb first, then on the Onyx gnoweb. Question: can a TxLink (`$help&func=...`) or the gnoweb Actions tab attach a `-send` amount? The result, with the exact URL form that worked or the error seen, goes as a comment on **#2 and #6** (and #3).
- [x] **Step 4: Gno JS client check.** Replaced: the engine is merged with `gno-js-client` 3.1.0 (Dilly's).
- [x] **Step 5: Record the toolchain.** `sc/CLAUDE.md` Stack and Commands sections hold the release, commit, `GNOROOT`, the `CHECKSUMS.txt` check and the verified commands.

---

### Task 2: Test-environment harness (facts verified 30 Nov and 2 Dec)

Filetests target **`v1`** (#26, interface in #27): `v0` is a deploy rehearsal without jobs, disputes or withdrawals.

**Files:**
- Create: `sc/r/hireling/v1/filetests/adv_00_harness_filetest.gno` (in PR #54)

**Verified facts** (toolchain `v1.8.0-rc.1`; evidence in #32 and the realm unit tests of #24 and #34):

| # | Fact | Evidence |
|---|---|---|
| (a) | `revive(fn)` returns the panic value of a call that crossed into the realm, as a `string` | tavernboard `z_post_*` filetests; `mustAbort` in `r/hireling` unit tests |
| (b) | After `testing.SetRealm(testing.NewUserRealm(a))`, the realm sees `cur.Previous().IsUserCall() == true`; `SetOriginCaller` alone does not change it | `TestRegister*FromCodeRealmAborts`, `sc/CLAUDE.md` "Realm tests" |
| (c) | `testing.NewCodeRealm("gno.land/r/test/attacker")` makes `IsUserCall()` false | same tests |
| (d) | One height is 5 s, so `day = 17280` heights; `SkipHeights` clears the origin send, so call `pay` again after `days()` | `TestWarmupBoundaryInclusive`, `TestWithdrawBeforeUnlockAndBoundary` |
| (e) | The council is seeded at `init` with three jurors: `j1 = g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj` (also the first admin), `j2 = g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d`, `j3 = g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes`. Filetests act as them with `testing.SetRealm(testing.NewUserRealm(addr))` and never add other jurors for a normal dispute | `TestInitialCouncil`; every batch C filetest (PR #60) |
| (f) | `testing.IssueCoins(realmAddr, c)` + `testing.SetOriginSend(c)` make the realm balance and `OriginSend` agree | `pay()` in every realm test |
| (g) | `gno test` picks up filetests both in `filetests/` and in the package root | #32 |
| (h) | A filetest that calls a realm must start with `// PKGPATH: gno.land/r/test/<name>`, declare `package <name>` (same `<name>`), and define `func main(cur realm)`. File and package names are lowercase only (gno rejects an uppercase letter with "invalid file name") | #32, PR #60 (`adv_12_dispute_release_boundary_t`) |
| (i) | Calls into the realm pass `cross(cur)` using the **outer** `cur` of `main`. Helpers that call `testing.SetRealm` take `cur` first. A closure given to `revive` captures the outer `cur` | #32 |
| (j) | An in-test gas meter exists only as `gno test -print-runtime-metrics` (test-VM gas, not on-chain gas) | `gas_score_test.gno`, `gas_job_test.gno` |
| (k) | `gno test -run <pattern>` does not select filetests; run the whole package. `banker.GetCoin(addr, denom)` returns an `int64` | probe on #34 (30 Nov) |
| (l) | Refunds and payouts go to the pull ledger, so a balance change shows only after `Withdraw`. Filetests read it with a `withdrawDelta`/`withdrawn` helper that calls `Withdraw` and returns the `bal` change | batch B and C filetests |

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

Users: `u("alice")`, `"alice2"`, `"auditbot"`, `"bob"`, `"bot2"`, `"carol"`, `"dave"`, `"mallory"`, plus the seeded jurors `j1`, `j2`, `j3` of fact (e). Every filetest ends with `// Output:` listing one `<label>: ok` line per check, plus computed numbers printed with `println`.

- [x] **Step 1–2:** `adv_00_harness_filetest.gno` with one check per fact, passing (PR #54).
- [x] **Step 3:** fact (e) recorded above (council seeded at `init`, #53).

---

### Tasks 3–9: `p/hireling` and registry/stake/trust (done for `v0`, replaced in `v1`)

> **Done for `v0`, replaced in `v1` by PR #33 and PR #34** (both merged), as Task 10 below. The `v0` code (PR #23, PR #24) is what runs in the live rehearsal and does not change. The `v1` code follows #26, #40, #45 and #57. **Do not re-implement the `v0` rules** (`OwnerSlash`, `Pool.Slash`, `isFrozen`, `activeJobValue`, the old `capacityLeft`, the `Pending` status): they are gone on purpose. The full step lists are in the git history of this file (`6f5ee05`).

| Task | `v0` (done) | `v1` replacement (merged) | `v1` tests |
|---|---|---|---|
| 3 Constants, `ISqrt` | PR #23 | PR #33, `sc/p/hireling/v1`; adds `MaxWaitingJobs` (20, #40) | `params_test.gno`, `isqrt_test.gno` |
| 4 `TrustScore`, `RequiredSelfStake` | PR #23 | PR #33, same formula and PRD §6.1 table | `score_test.gno` |
| 5 `SplitFee`, `DisputeDeposit`, `OwnerSlash` | PR #23 | PR #33: `OwnerSlash` replaced by `JobCollateral(price)` and the `Self{Stake, Locked}` type (`Lock`, `Unlock`, `SlashLocked`, `TakeFree`) | `fee_test.gno`, `self_test.gno` |
| 6 `Pool` | PR #23 | PR #33: `Pool.Slash` replaced by `SlashVouchers` (min of 10% and `JobCollateral(price)`, pro rata); `AddReward` carries `RewardRemainder`; `CanExit`, `Tally`, `MinVotes` added | `pool_test.gno`, `vouchers_test.gno`, `exit_test.gno`, `tally_test.gno` |
| 7 Registry | PR #24 | PR #34: `RegisterAgent` creates a claim, `AcceptRegistration(owner)` by the agent key turns one claim into an `Active` profile, `CancelRegistration` refunds the others through `Withdraw`; no `Pending` status | `claim_test.gno`, `registry_test.gno` |
| 8 `Vouch`, `Activate` | PR #24 | PR #34: seams `slashVouchers(agent, price)` and `hasStakeIn`; `Activate` bounded to 50 vouches per call | `stake_test.gno`, `hasstake_test.gno`, `index_test.gno` |
| 9 Trust API, `ProfileJSON`, `TreasuryBalance` | PR #24 | PR #34: `ProfileJSON` reports `lockedStake`; `capacityLeft = (selfStake − lockedStake) / 2`; a claim and an unknown address score 0 | `trust_test.gno`, `trust_locked_test.gno`, `gas_score_test.gno` |

---

### Task 10: `r/hireling` stake B: `RequestUnbond` and `Withdraw`

> **Done for `v0` as a draft (PR #28, closed), replaced in `v1` by PR #34** (merged). The `v1` rules: locked self-stake, the owner unbonds free stake only, the voucher watermark, a partial unbond leaves 0 or ≥ `MinVouch`, claims instead of `pending`, no freeze (#40). Tests: `unbond_test.gno`, `slash_inactive_test.gno`, plus the dispute-time cases in `dispute_unbond_test.gno` (Ancung). `activeJobValue` and `adv_03c` no longer exist (see `adv_25`/`adv_26`).

---

### Task 11: `sc/r/tavernboard/v1` (done, PR #38)

> **Done in PR #38** (merged): `sc/r/tavernboard/v1` imports `r/hireling/v1` and ships in the 10 Dec deploy. **`r/tavernboard/v0` stays the live stub** and never changes (#32 closed, option a).

**Files** (all merged):
- `sc/r/tavernboard/v1/gnomod.toml` (module path `gno.land/r/<ns>/tavernboard/v1`), `sc/r/tavernboard/v1/tavernboard.gno`, `sc/r/tavernboard/v1/tavernboard_test.gno`
- `sc/r/tavernboard/v1/filetests/`: `z_post_untrusted_filetest.gno`, `z_post_trusted_filetest.gno`, `z_post_limits_filetest.gno`, `z_render_filetest.gno`

**Interfaces:** consumes `hireling.IsTrusted`, `hireling.TrustScore`, `hireling.RegisterMember` from `gno.land/r/<ns>/hireling/v1`. Produces `const MinScore int64 = 50` (#9), `const MaxPost = 280` (bytes), `func Post(cur realm, text string)`, `func Render(path string) string`.

**Arithmetic for `z_post_trusted`.** A member with no vouches has `N = 0`, so the score is `floor(10 × sqrt(S))` for `S` GNOT total stake, and `score >= 50` needs `S >= 25`. The test computes the stake from the constant, `(MinScore × MinScore + 99) / 100` GNOT = 25 GNOT. One GNOT less gives `24 GNOT → 48 < 50`.

- [x] Filetests and implementation (PR #38). The `v1` local chain check in `sc/CLAUDE.md` covers tavernboard on `gnodev` (105/105).
- [ ] After the 10 Dec deploy: post as a new address on Onyx, see it fail; register a member with 25 GNOT, see the post pass. Paste the tx hashes in Task 18.

---

### Tasks 12–15 and E: Adversarial filetests (one file per PRD §10 bullet)

**Status (2 Dec):** batch A (Task 12) is PR #54 (open). Batch B (Task 13, PR #61), batch C (Task 14, PR #60) and batch D (Task 15, PR #68) are merged. **Batch E** (being written now) covers the PRD §10 bullets that have no filetest yet and the gaps found in the review of PR #12; its list is below. Target for A and E: merged before 10 Dec. A filetest that turns red after 10 Dec means a `v2` fix.

All files go in `sc/r/hireling/v1/filetests/`, named `adv_NN_<slug>_filetest.gno` (lowercase only, fact h), and target the **v1** rules (#26, #40, #45, #57; PRD §5.2 #25–37). Each one copies the helper block, builds the setup in `main()`, and runs its checks. Where the expected value is a number, the file prints the computed value with `println` and the golden `// Output:` holds the exact number. Refunds and payouts are read after `Withdraw` (fact l).

Shared setup, called **S0** below. It goes in each file as a local `setup()` function:
1. `alice` registers `auditbot` with `RequiredSelfStake(0)` (a claim), then `auditbot` calls `AcceptRegistration(alice)`.
2. `bob` vouches `5 × MinVouch`, `carol` vouches `2 × MinVouch`. Then `days(3)` and `Activate(auditbot)`.
3. **Council: the three jurors seeded at `init`** (`j1`, `j2`, `j3`, fact e). The filetests vote as them with `testing.SetRealm(testing.NewUserRealm(addr))`. They do **not** queue extra jurors: with six eligible jurors, two yes votes are `Undecided` in `Tally`, so no guilty verdict is reached. A file that needs a council change (`adv_10`, `adv_22`, `adv_40`) queues it as `j1`, the first admin, and counts the seeded members.
4. **S1** = S0 + `dave` creates a job at price `P`, `auditbot` accepts (this locks `JobCollateral(P)`, so free self-stake must be at least `2 × P`; top up first if it is not) and delivers.

**Run (every task):** from `sc/`, `gno test ./r/hireling/v1/ -v`. Gas: `gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGas'`.

#### Task 12: Filetests A, registry and stake (PR #54, open)

| File | PRD §10 bullet | Checks |
|---|---|---|
| `adv_00_harness` | — | one check per Task 2 fact |
| `adv_01_claim_not_blocking` | registration hijack (§5.2 #29) | `mallory` claims `auditbot` first, then `alice`: both pass. `mallory` `AcceptRegistration(mallory)` → abort. `auditbot` `AcceptRegistration(alice)` → pass, owner is `alice`. `mallory` `CancelRegistration` + `Withdraw` → full refund; a second cancel → abort, refund 0 |
| `adv_03b_withdraw_before_unlock` | withdraw before `unlockAt` | `bob` `RequestUnbond(auditbot, MinVouch)`; one block before `unlockAt` `Withdraw` pays 0; at `unlockAt` it pays exactly `MinVouch`; a second `Withdraw` pays 0 |
| `adv_31_partial_unbond_rule` | partial unbond leaves 0 or ≥ `MinVouch` | leaving `MinVouch − 1` → abort; 0 and more than held → abort; full exit → pass; leaving exactly `MinVouch` → pass |
| `adv_39_stray_coins` | unpaid calls reject coins (§5.2 #33) | `pay(1)` on `AcceptJob`, `CancelJob`, `Activate`, `Withdraw` → abort each; `Vouch` with a non-ugnot coin → abort |
| `adv_24_diversity_not_pumpable` | sub-threshold or repeat vouch does not raise N | `MinVouch − 1` → abort; owner vouching own agent → abort; `bob` vouches twice → `diverseVouchers == 1`. The sub-threshold-but-accepted case is mainnet-only and prints `skipped (testnet)` |

#### Task 13: Filetests B, payment guards and escrow (PR #61, merged)

| File | Bullet |
|---|---|
| `adv_02_paid_call_from_code_realm` | `Vouch`/`CreateJob` from a code realm with a fake send → abort |
| `adv_06_release_before_t` | nobody can release before T (the hirer uses `Approve`) |
| `adv_07_fee_split_conservation` | total out ≤ total in |
| `adv_17b_cancel_strikes_ban` | banned owner pays `(1 + bans) × min`, reached through **three accepted-job cancels** (#45). This is cheaper than three disputes; `adv_17_banned_owner_double_stake` (batch C) covers the dispute path |
| `adv_19_member_not_hireable` | a Member cannot be a `CreateJob` target |
| `adv_20_capacity_and_min_price` | over capacity or under min price → abort |
| `adv_21_cancel_windows` | cancel before/after windows; anyone after expiry |
| `adv_23_warmup_vouch_slashable` | warm-up vouch: no score, no fee |
| `adv_25_stake_not_reused` | one deposit backs one job; `Inactive`/`Banned` agent cannot accept |
| `adv_26_owner_cannot_exit` | owner unbonds only free stake |
| `adv_36_waiting_jobs_limit` | at most `MaxWaitingJobs` waiting jobs (§5.2 #36) |
| `adv_37_direct_self_hire` | the agent and its owner cannot be the hirer |
| `adv_38_cancel_accepted_strike` | cancelling an accepted job gives 1 strike (§5.2 #37) |

**`adv_38` and `adv_21` (review of PR #12): done in #61.** Both read every refund after `Withdraw` (`withdrawDelta`, fact l).
- `adv_38` names each caller: the **agent** cancels accepted job X early (strike 1), the stranger `mallory` cancels Y after its work deadline (strike 2), the agent cancels open job Z (strikes stay 2), and the agent cancels accepted W (strike 3, `banned`). After each one it asserts the hirer's refund, `lockedStake == 0`, `selfStake` unchanged, and the strike count.
- `adv_21` names its callers too. The hirer `dave` and the stranger `mallory` cannot cancel before the accept or work deadline, including one block before it. At the deadline `mallory` cancels, and `dave` gets the refund (`mallory` gets 0). The #45 strike is asserted: 0 after the open-job cancel, 1 after the accepted-job cancel.
- Not covered by a filetest: an early cancel by the **owner** (only the unit test `TestAgentAndOwnerCancelEarly`). It goes in batch E.

#### Task 14: Filetests C, disputes, council, juror pay (PR #60, merged)

| File | Bullet |
|---|---|
| `adv_04_double_vote_and_non_juror` | double vote; non-juror vote |
| `adv_05_resolve_early_no_quorum` | no verdict without 2 matching votes; 1 yes + 2 abstain → refund, no strike, no slash |
| `adv_08_voucher_slash_capped` | vouchers lose `min(10%, 2 × P)`; Treasury gains exactly the drop |
| `adv_10_council_timelock_snapshot` | change applies after 3 days, not to open disputes; only the admin queues |
| `adv_12_dispute_release_boundary_t` | at exactly T: dispute fails, release succeeds |
| `adv_13_hirer_wins_no_profit` | victim ends at exactly the start balance |
| `adv_14_self_dealing_loss` | owner hiring own agent via a second account loses money |
| `adv_15_unbond_queue_slashed` | unbonding funds wait for older jobs and are cut on a slash |
| `adv_16_juror_pay_neutral` | juror pay identical for both verdicts; non-voters unpaid |
| `adv_17_banned_owner_double_stake` | banned owner pays more (dispute path) |
| `adv_22_related_juror_cannot_vote` | voucher and hirer on the council cannot vote; a juror who vouches after the snapshot cannot vote; the owner cannot join |
| `adv_23b_warmup_vouch_slashed` | a warm-up vouch is cut on a slash |
| `adv_33_dispute_no_trap` | no freeze, but no escape from a slash (§5.2 #32, #34) |
| `adv_40_council_wallets_only_vote` | council wallets only vote (#57, #59); with fewer than 2 eligible jurors `Resolve` goes to the fallback at once. Replaced `adv_40_too_few_jurors_free_refund` |

#### Task 15: Filetests D, treasury and gas (PR #68, merged)

| File | Bullet |
|---|---|
| `gas_job_test.gno` (was `adv_09`; a unit test, because the gas meter is `-print-runtime-metrics`, fact j) | 1,000 tiny vouches: `Approve` ratio 1.000, `Resolve` ratio 1.003 (limit 1.05, #10) |
| `adv_18_treasury_never_decreases` | no public function lowers the Treasury |

#### #41 rules: where each one is asserted

Wikan's review of PR #41 found that removing the freeze is safe only if the job and dispute code keeps four rules. Each needs an assert **right after** the call.

| Rule | Asserted right after the call by | Gap |
|---|---|---|
| 1. `AcceptJob` locks the collateral, raises `AcceptSeq` and inserts the job into `OpenJobs` in the same call | `TestRuleAcceptSetsLockSeqAndOpenJob` (lock `== 2P`, `AcceptSeq` 1, `OpenJobs` and `OpenJobIDs` hold the job); `adv_25_stake_not_reused` (`lockedStake == JobCollateral(p)` right after the first accept); `adv_26_owner_cannot_exit` (`lockedStake` and `capacityLeft == 0` right after the accept) | **The watermark of the next unbond equals the job's sequence number** is asserted only with the seam (`TestVoucherWatermarkWaitsForOldJobs` uses `seamAcceptJob`), not after a real `AcceptJob`. `adv_15` states "watermark 1" in a comment only. Batch E |
| 2. No path removes a disputed job from `OpenJobs` before `Resolve` | `TestRuleDisputedJobCannotLeave` (`CancelJob` by agent, owner and stranger and `Release` abort after 10 days; the job is still in `OpenJobs`); `adv_33_dispute_no_trap` (`bob`'s `Withdraw` pays 0 while A is open) | — |
| 3. `Resolve` slashes in the same call that removes the job from `OpenJobs` | `TestRuleResolveSlashesOnlyThatLock` (right after `Resolve`: self-stake down `2 × price`, voucher pool down, job out of `OpenJobs`); `adv_33_dispute_no_trap` (`lockedStake` drop right after `resolve`); `adv_15_unbond_queue_slashed` (`activeVouched` right after `resolve`) | — |
| 4. The owner slash comes only from J's lock; free stake and another job's lock are unchanged | `TestRuleResolveSlashesOnlyThatLock` (free stake unchanged, the other job's lock unchanged and still in `OpenJobs`); `TestGuiltyUsesOnlyItsOwnLock` | — |

#### Batch E: filetests still to write (target: merged before 10 Dec)

Every item comes from the PRD §10 mapping below or from the review of PR #12. Each item is a filetest unless it says otherwise. Names are given when the file is written.

1. **Deadline edges:** with a 1-day deadline, `AcceptJob` exactly at the deadline → abort, and anyone can cancel the job; `deadlineDays` −1 or 31 → abort; 0 means 7 days. (Unit: `TestAcceptBoundaryIsWorkDeadline`, `TestCreateJobChecks`, `TestCreateJobLimitsAndDefaults`.)
2. **Blank text and vote reason:** a blank brief, result or evidence → abort; an empty vote reason passes; a 281-byte reason → abort. (Unit: `TestCreateJobChecks`, `TestDeliverChecks`, `TestOpenDisputeChecks`, `TestVoteChecks`.)
3. **Juror-pay remainder:** when juror pay does not split evenly, each voter gets the same amount and the Treasury gets the remainder. (Unit: `TestNotGuiltyMoneyAndRemainder`.)
4. **Coins on unpaid job and dispute calls:** `Approve` and the unpaid dispute calls `Vote` and `Resolve` with 1 ugnot → abort (`adv_39` covers `AcceptJob`, `CancelJob`, `Activate`, `Withdraw`). (Unit: `TestUnpaidJobCallsRejectCoins`, `TestUnpaidDisputeCallsRejectCoins`.)
5. **Warm-up and unbonding voucher as juror:** a juror who is in warm-up or unbonding on the disputed agent cannot vote. Because council wallets cannot vouch (#57), the relation is made before the juror joins, as in `adv_22`. (Unit: `TestRelatedJurorsAreExcluded`.)
6. **Withdraw before `unlockAt` for a banned agent:** a voucher's stake is paid before `unlockAt` when the agent is banned and no older accepted job is open; with an older open job it still waits. (Unit: `TestBanWithoutOpenJobsPaysAtOnce`, `TestBanKeepsWatermark`.)
7. **Voucher during a 30-day job:** unbond during a 30-day job, `Withdraw` after 7 days pays no stake, it pays after the job closes; after a ban it still waits for that job. (Unit: `TestVoucherWaitsForRealJob`, `TestBanKeepsWatermark`.)
8. **Full exit after a slash below `MinVouch`:** a position cut below `MinVouch` by a slash can still exit in full. (Unit: `TestFullExitAfterSlashBelowMinVouch`.)
9. **Many small rewards into a large pool:** total paid never exceeds the rewards added, and the remainder is carried forward. (Unit: `TestRewardRemainderNeverOverpays`, `TestRewardRemainderNoLoss` in `p/hireling/v1`.)
10. **Owner cancels an accepted job early:** the owner's `CancelJob` passes, the hirer is refunded after `Withdraw`, and the agent gets 1 strike. (Unit: `TestAgentAndOwnerCancelEarly`.)
11. **#41 rule 1, watermark after a real `AcceptJob`:** after one `AcceptJob`, a voucher's next `RequestUnbond` entry has `Watermark == AcceptSeq` of that job. The watermark is not in any read API, so this is a **realm unit test** next to `TestRuleAcceptSetsLockSeqAndOpenJob`, not a filetest.
12. **`adv_11_render_escapes_user_text`:** a description with `[link](...)`, `![img](...)` and HTML renders as plain text; a name longer than `MaxName` → abort. Waits for Dilly's `render.gno` (PR #17). (Unit: `TestRegisterAgentLengths`, `TestProfileJSONEscapesText`.)

#### PRD §10 bullet → test

Names checked with `git grep` against `origin/main` and `origin/test/5-v1-filetests-a` (PR #54) on 2 Dec. "Batch E" means no filetest exists yet; the number refers to the batch E list above.

| # | PRD §10 bullet (short) | Filetest | Unit test | Status |
|---|---|---|---|---|
| 1 | Mallory claims first; claim does not block Alice; Mallory cancels for a full refund | `adv_01_claim_not_blocking` | `TestClaimHijackDoesNotBlockOwner` | PR #54 |
| 2 | `Vouch`/`CreateJob` from a code realm with a fake send | `adv_02_paid_call_from_code_realm` | `TestVouchFromCodeRealmAborts` | merged |
| 3 | Voucher unbonds during a dispute: allowed, paid only after the job closes, slashed; a later job does not delay it | `adv_33_dispute_no_trap`, `adv_15_unbond_queue_slashed` | `TestUnbondDuringDisputeWaitsForJobThenPaysAfterSlash`, `TestJobAcceptedAfterRequestDoesNotBlockPayout` | merged |
| 4 | Owner unbonds all free stake during a dispute, not 1 ugnot more; collateral still slashable | `adv_33_dispute_no_trap` | `TestOwnerTakesAllFreeStakeAndCollateralStaysSlashable` | merged |
| 5 | Before `unlockAt` no stake is paid, unless banned voucher with no older open job | `adv_03b_withdraw_before_unlock` (main rule) | `TestWithdrawBeforeUnlockAndBoundary`, `TestBanWithoutOpenJobsPaysAtOnce` | PR #54; banned exception: batch E (6) |
| 6 | Double vote; non-juror vote | `adv_04_double_vote_and_non_juror` | `TestVoteChecks` | merged |
| 7 | `Resolve` early without a verdict, with ≥ 2 eligible jurors | `adv_05_resolve_early_no_quorum` | — | merged |
| 8 | Release before 3 days by anyone but the hirer | `adv_06_release_before_t` | `TestReleaseBoundaryNoVouchers` | merged |
| 9 | Fee split rounding: total out ≤ total in | `adv_07_fee_split_conservation` | `TestSplitFeeRemainderToOwner` | merged |
| 10 | Voucher slash `min(10%, 2 × price)`; Treasury gains exactly the drop | `adv_08_voucher_slash_capped` | `TestGuiltyVoucherCap`, `TestSlashVouchersTestnetJob` | merged |
| 11 | 1,000 tiny vouches: gas constant for `Approve` and `Resolve` | — (`gas_job_test.gno`, fact j) | `TestGasJobApproveAt1000`, `TestGasJobResolveAt1000` | merged (#68) |
| 12 | Council change after 3 days; open disputes keep their electorate | `adv_10_council_timelock_snapshot` | `TestCouncilTimelockBoundary`, `TestCouncilChangeDoesNotAffectOpenDispute` | merged |
| 13 | Description with link/image/HTML shown as text; name > 32 rejected | — | `TestRegisterAgentLengths`, `TestProfileJSONEscapesText` | batch E (12), waits for PR #17 |
| 14 | `OpenDispute` at T fails; `Release` at T succeeds | `adv_12_dispute_release_boundary_t` | `TestOpenDisputeBoundary` | merged |
| 15 | Hirer wins: final balance equals the start | `adv_13_hirer_wins_no_profit` | `TestGuiltyMoney` | merged |
| 16 | Self-dealing loses money | `adv_14_self_dealing_loss` | `TestSelfDealingCostsMoney` | merged |
| 17 | Unbond queue is cut on a slash | `adv_15_unbond_queue_slashed` | `TestVoucherUnbondEntryIsSlashed` | merged |
| 18 | Juror pay same for both verdicts; non-voters unpaid | `adv_16_juror_pay_neutral` | — | merged |
| 19 | Owner with 1 banned agent needs 2× | `adv_17_banned_owner_double_stake`, `adv_17b_cancel_strikes_ban` | `TestBannedOwnerPaysMore` | merged |
| 20 | No public function reduces the Treasury | `adv_18_treasury_never_decreases` | `TestTreasuryLogMatchesBalance` | merged |
| 21 | Member is not a `CreateJob` target; agent and owner cannot hire | `adv_19_member_not_hireable`, `adv_37_direct_self_hire` | `TestCreateJobTargetMustBeActiveAgent` | merged |
| 22 | 20 waiting jobs block `CreateJob`; expired jobs count until cancelled | `adv_36_waiting_jobs_limit` | `TestWaitingJobsLimit` | merged |
| 23 | 1-day deadline edge; `deadlineDays` −1/31; 0 = 7 | — | `TestAcceptBoundaryIsWorkDeadline`, `TestCreateJobChecks`, `TestCreateJobLimitsAndDefaults` | batch E (1) |
| 24 | Blank brief/result/evidence; empty reason OK, > 280 bytes fails | — | `TestCreateJobChecks`, `TestDeliverChecks`, `TestOpenDisputeChecks`, `TestVoteChecks` | batch E (2) |
| 25 | Juror-pay remainder goes to the Treasury | — | `TestNotGuiltyMoneyAndRemainder` | batch E (3) |
| 26 | Only the admin queues; the first admin is the team deployer | `adv_10_council_timelock_snapshot` (non-admin queue aborts; `j1` queues) | `TestInitialCouncil`, `TestQueueCouncilChangeChecks` | merged |
| 27 | Council wallet cannot take other roles; a member with a profile or owner record cannot be added | `adv_40_council_wallets_only_vote`, `adv_22_related_juror_cannot_vote` (owner cannot join) | `TestCouncilWalletCannotTakeOtherRoles`, `TestNewMemberMustHaveNoOtherRoles` | merged |
| 28 | `CreateJob` above `(self − locked) / 2` or below min price | `adv_20_capacity_and_min_price` | `TestCreateJobChecks` | merged |
| 29 | Self-stake 10, job @5 accepted: a second @5 and an owner unbond of 1 ugnot fail | `adv_25_stake_not_reused`, `adv_26_owner_cannot_exit` | `TestAcceptJobNeedsFreeStake`, `TestOwnerCannotUnbondLockedStake` | merged |
| 30 | `Inactive` or `Banned` agent cannot `AcceptJob` | `adv_25_stake_not_reused` | `TestAcceptJobCallerAndStatus` | merged |
| 31 | Hirer cannot cancel before the deadlines; afterwards anyone can, full refund to the hirer | `adv_21_cancel_windows` | `TestAgentAndOwnerCancelEarly` | merged |
| 32 | Voucher unbonds during a 30-day job: paid only after the job closes, also after a ban | — (`adv_15` covers a 7-day disputed job) | `TestVoucherWaitsForRealJob`, `TestBanKeepsWatermark` | batch E (7) |
| 33 | Partial unbond below `MinVouch` fails; full exit works, even after a slash | `adv_31_partial_unbond_rule` (no slash) | `TestPartialUnbondRule`, `TestFullExitAfterSlashBelowMinVouch` | PR #54; after a slash: batch E (8) |
| 34 | 1 yes + 2 abstain, `Resolve` after 5 days: refund, no strike, no slash | `adv_05_resolve_early_no_quorum` | `TestNoVerdictAfterVoteWindow` | merged |
| 35 | Unpaid call with coins attached fails | `adv_39_stray_coins` (`AcceptJob`, `CancelJob`, `Activate`, `Withdraw`) | `TestUnpaidJobCallsRejectCoins`, `TestUnpaidDisputeCallsRejectCoins`, `TestStrayCoinsRejectedOnUnpaidCalls` | PR #54; `Approve` and dispute calls: batch E (4) |
| 36 | Many small rewards never overpay; remainder carried | — | `TestRewardRemainderNeverOverpays`, `TestRewardRemainderNoLoss` | batch E (9) |
| 37 | P2 `SolvencyJSON`: `held ≥ owed` after every step | — | — (`SolvencyJSON` is not in `v1`; nearest check `TestBooksMatchThroughFullFlow`) | batch E only if `SolvencyJSON` ships (P2) |
| 38 | Related juror (incl. warm-up or unbonding voucher) cannot vote; < 2 eligible jurors → fallback at once | `adv_22_related_juror_cannot_vote` (voucher, hirer, vouch after snapshot), `adv_40_council_wallets_only_vote` (lone juror → `Resolve` at once) | `TestRelatedJurorsAreExcluded`, `TestTooFewJurorsResolvesAtOnce`, `TestJurorWhoVouchesAfterSnapshotCannotVote` | merged; warm-up/unbonding juror: batch E (5) |
| 39 | Warm-up vouch: no score, no fee, cut on a slash | `adv_23_warmup_vouch_slashable`, `adv_23b_warmup_vouch_slashed` | `TestVouchWarmupNoScoreThenScore`, `TestVouchSlashableDuringWarmup` | merged |
| 40 | Sub-threshold or repeat vouch does not raise N | `adv_24_diversity_not_pumpable` | `TestDiversityCannotBePumped` | PR #54 |

- [ ] **Batch E: write the files → run → confirm they pass, or fail for a real bug → commit `test(sc): filetests batch E for the remaining PRD 10 bullets`.** A real bug found before 10 Dec is fixed in `v1`; after 10 Dec it ships as `v2`.

---

### Task 16: `scripts/setup-wsl.sh` (done, PR #65)

> **Done in PR #65** (merged), with `scripts/lib.sh`. `scripts/CLAUDE.md` describes it.

What the merged script does:
- Installs the release binaries `gno`, `gnokey` and `gnodev` (`*_linux_amd64`, `v1.8.0-rc.1`, commit `fc79041f4`) into `~/.local/bin`, after checking each against the release `CHECKSUMS.txt`. `GNO_TAG` and `GNO_COMMIT` are literals copied from `sc/CLAUDE.md`.
- Reuses an existing `GNOROOT` whose `git rev-parse HEAD` is the pinned commit; otherwise makes a shallow clone at the tag into `${HIRELING_GNOROOT:-$HOME/.cache/hireling/gno}` and fails if the commit differs. It never deletes a directory.
- Checks `gno version` against the pin and that `gnokey` and `gnodev` print their usage; prints the `PATH` and `GNOROOT` lines to add and never edits `~/.bashrc`.
- Is idempotent: with the right binaries and `GNOROOT` it prints `already installed` and changes nothing. apt runs only for a missing `git`, `curl`, `tar` or `sha256sum`.
- Env: `DRY_RUN=1`, `FORCE=1` (skips the WSL check), `HIRELING_TEST_CORRUPT=1` (test only).
- Verified in PR #65 with a fresh run, a second run, and a corrupted download.

---

### Task 17: `scripts/seed.sh` (PR #69; live on `v1` after the 10 Dec deploy)

**Files:** `scripts/seed.sh`, its dry-run tests and golden files, `scripts/.env.example` (PR #69).

**Target realm: `r/hireling/v1`, after the 10 Dec deploy.** Do not seed `v0`: coins sent to `r/hireling/v0` cannot be withdrawn, and `v0` vouches do not carry over to `v1`.

**Behaviour** (demo cast from PRD §11; amounts in env, in ugnot):
- Env vars, names only in `.env.example`: `GNO_RPC_URL`, `GNO_CHAIN_ID`, `HIRELING_REALM` (the `v1` path), the gnokey key **names** of the demo cast, `GNOKEY_PASSWORD`, and the seed amounts.
- Steps:
  1. `alice` `RegisterAgent(<auditbot addr>, "AuditBot", "Short code reviews", "code,review")` with `-send` the self-stake (this creates a claim).
  2. `auditbot` `AcceptRegistration(<alice addr>)` (turns the claim into an `Active` profile).
  3. `bob` and `carol` `Vouch`.
  4. `dave` `RegisterMember("Dave", "Hirer")`.
  5. Optional: `dave` `CreateJob(<auditbot>, brief, 7)`.
- **Re-runs (fixed in PR #69, being implemented now):** a local state file records each completed step, so a second run skips it, vouch steps included (a re-run must not vouch twice). A claim is not a profile, so a `ProfileJSON` check alone cannot tell that step 1 already ran; the state file is the record.
- The script refuses council addresses as demo keys (#57: council wallets only vote).
- The password goes to gnokey through `-insecure-password-stdin` and is never echoed. `DRY_RUN=1` prints each command instead of running it.
- **Vouch warm-up:** activation needs 3 days. Run steps 1–4 right after the 10 Dec deploy, so `Activate` can run on 13 Dec and the vouches count in the demo. The script prints the reminder and does not wait.

- [ ] **Step 1:** finish the re-run fix in PR #69; dry-run tests and `shellcheck` pass; merge before 10 Dec.
- [ ] **Step 2: After the 10 Dec deploy, run steps 1–4 live on Onyx against `r/hireling/v1`** with faucet-funded demo keys. Paste the tx hashes in the PR. Run `Activate` 3 days later. Run the job step and check that Dilly's engine picks it up.

---

### Task 18: Docs (12 Dec, after the deploy)

**Files:**
- Modify: `sc/CLAUDE.md`. The deployed `v1` package paths, versions and tx hashes; the current version becomes `v1`; anything later is `v2`.
- Modify: `scripts/CLAUDE.md`. Move `seed.sh` from planned to present, list the env vars and `DRY_RUN`, and add the test command.
- Modify: root `README.md` (owned by Ancung, but #5 asks for this section). Add a `## Tavernboard` section: what it is, the one-line `IsTrusted` check, and "post as a new address, see it fail; register with 25 GNOT and get trusted, see it pass". The "Agent runner" section belongs to Dilly.

- [ ] **Step 1: Write the three files.** No marketing, "do X, see Y" form.
- [ ] **Step 2: Check** that every command in the new README section was run in this session (root rule 6). Mark any that were not as "not proven yet".
- [ ] **Step 3: Commit** `docs: tavernboard section, sc and scripts guides`. The last PR of the workstream says `Closes #5`.
