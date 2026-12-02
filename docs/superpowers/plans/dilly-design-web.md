# Workstream #6 (design, Render, engine, then web) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Revision 2 (28 Nov).** Rewritten after Ancung's review of #14 and the ownership change in #1 / PR #16. Dilly now also owns `sc/r/hireling/render.gno` and `engine/` (continuing from #13). Priorities follow the PRD: Render is P0, the engine P1, the landing page P2.

**Revision 3 (2 Dec).** Updated after Ancung's review of #14 (2 Dec), the merge of #27 (interface v1, rules from #26 and #40), and the merge of #15 and #18 (design, 2 Dec). Changes: Render moves from the `v0` deploy to `v1` (`sc/r/hireling/v1/`), the #26 and #40 rules are applied to Render, design and web tasks, the engine review fixes from #25 are marked done, and the OQ-9 cut-off is removed because TxLinks can carry an amount.

**Revision 4 (2 Dec).** Updated after Ancung's second review of #14 (2 Dec). Changes: one `v1` deploy with Render finished first (R1 to R4 merged by the proposed deploy date, 10 Dec; Render cannot change after the deploy without a `v2` path and fresh state); the Adena signing test moves to the live `v0` realm or `gnodev`; the #45 strike rule is added to constraints, R2 and R4; the engine part of #45 is marked done (#48); `hirelings.xyz` is removed (the team does not own it); W2 step 1 is checked; the status table is updated.

**Goal:** Deliver, in priority order:

1. **P0:** the `Render` pages of `r/<ns>/hireling/v1` for FR-06 (Guild Hall home, agent or member profile, voucher profile), escaped and paged. `v0` (the 1 Dec deploy) gets only the warning line in #24; Render ships with `v1`, after #34 merges (see the schedule).
2. **P1, weeks 2 and 3:** the remaining Render routes, the Guild Hall SVG (FR-12), TxLinks (FR-13), and the AuditBot engine (FR-15) running against Onyx.
3. **P2, cuttable:** the landing page in `apps/fe`, and the paid-action screens only as a fallback if signing a TxLink with an amount in Adena fails (not proven yet).

The design for all of it lives in `design/hireling.pen` (#15 and #18, merged 2 Dec 2026).

**Architecture:**
- `render.gno` and `render_svg.gno` (`sc/r/hireling/v1/render*.gno`) are in the main realm. They read the realm state through a small set of unexported accessors that Wikan's registry and stake code provide (agreed in #4, see R0), builds Markdown with `p/moul/md/v0` and `p/moul/mdtable/v0`, escapes every user string with `p/nt/markdown/sanitize/v0`, pages lists with `p/nt/avl/pager/v0`, and draws the Guild Hall as raw SVG strings (approved by Ancung in the #17 review: only numbers, fixed words and addresses). The Markdown contract is `design/gnoweb-pages.md`; the SVG contract is `design/guild-hall-svg.md`.
- The engine is the #13 core (config, qeval parsing, runner loop) plus a Gno chain adapter, a `vm/qfile` source fetcher and an OpenRouter reviewer with structured output, as decided in #2 and recorded by PR #7.
- Render never recomputes rules that live in the realm. In particular, capacity is `capacityLeft`, which the realm computes as `(self-stake − locked) / 2` (#26, `docs/interface.md`).
- The web app is a static Next.js export (`output: "export"`) with no backend. Reads go through `vm/qeval`; writes go through the Adena wallet only.

**Tech Stack:** Gno `v1.8.0-rc.1` (commit `fc79041f4`, the Onyx version, #3) with `gno test` and `gnodev`, in WSL Ubuntu; TypeScript and **bun** for the engine (`bun test`) and the web app (`bun run test`, Vitest); OpenRouter `z-ai/glm-5.3-flash`; Next.js App Router per `frontend-starter-kit`; Adena; pen.dev with the `pencil-design` skill.

**Spec:** `docs/PRD-Hireling.md` (§5, §5.2 #9 and #21, §6.1, §7, §9.4, §9.7, FR-06, FR-12, FR-13, FR-15, FR-16, NFR-02, NFR-06), `docs/interface.md` (frozen, v1 from #27), issue #2 and `engine/CLAUDE.md` (LLM decisions), `design/gnoweb-pages.md`, `design/guild-hall-svg.md`, `sc/CLAUDE.md`, `apps/fe/CLAUDE.md`. Issue: #6.

## Status (2 Dec, revision 4)

| Task | State | Where |
|---|---|---|
| D1 to D3 Brand, foundations, landing, gnoweb look, SVG spec | **done, merged 2 Dec 2026**. The copy and spec points in D1 to D3 below are replaced by #26 and #40. | #15 |
| gnoweb v2 design: cards, buttons, alerts, icons, SVG cards, trust graph v2, new hero | **done, merged 2 Dec 2026** (the page text in `design/gnoweb-pages.md` is the source of truth) | #18 |
| R1 Render: home, agent, voucher, not found | code written against `v0` (25 tests passed at `9b986a4`); **moves to `sc/r/hireling/v1/`** and gets the #26/#40 changes (review of #17) | #17 |
| R3 Guild Hall trust graph SVG | **done on the fake source** (`render_svg.gno`, 23 tests passed at `fa05920`, already in #17); pending real `v1` data, moves to `v1` with R1 | #17 |
| R4 TxLinks, paid actions included | code written with web fallback links; those links are to be replaced (see R4: the host chosen in W3, only if the Adena test fails). TxLinks with an amount to be switched on once Adena signing is tested (not proven yet). Proposed 7 Dec, including Cancel with the #45 alert | #17 |
| R0 read contract with Wikan | open: accessors, `ProfileJSON` for an unknown address, and the bounded sorting decision (proposal pending, to agree with Wikan on #17) | #4, #17 |
| R2 job, dispute, council, treasury pages | proposed 5 Dec on the fake source (the job-page alert for #45 included), then real accessors after #34 | |
| E1, E2 engine | **done, #25 merged** (commit range `87ccda7..360596a`). Items not proven on Onyx stay open, see E1 to E3. | #25 |
| Engine #45 follow-up: `MIN_WORK_TIME_S`, no new accepts while the last review failed | **done, #48 merged** (175 pass, 0 fail, `bunx tsc --noEmit` clean, bun 1.4.5; nothing run on Onyx) | #48 |
| Strike rule #45 | PRD and interface in #46 (approved by Dilly); design, the Rules row and the job-page alert only for `in_progress`, in #47 (approved) | #46, #47 |
| `v0` deploy | deployed on Onyx, `live`; the record is in #43 (open) | #43 |
| E3 engine chain adapter | code and fixture tests done in #25; the live run on Onyx is open (needs `v1` deployed; wallet and key are ready, see E3) | #25 |
| W1 to W3 landing in `apps/fe` | design is merged; they start after the `v1` deploy (the website can change later), dates unchanged (15 Dec) | |
| D4, W4, W5 paid-action screens | **fallback only**: built only if signing a TxLink with an amount from gnoweb with Adena fails (not proven yet) | |

Decisions since revision 2:

- **OQ-9:** answered yes in #6: TxLinks can carry an amount (`.send`). Signing that transaction with Adena is **not proven yet**. Vouch and Hire offer amount presets: the minimum, 10 and 50 GNOT, with Hire capped at `capacityLeft`.
- **Render moves to `v1`.** `v0` only gets the warning line in #24 (Ancung, review of #14 and #17).
- **#26 and #40 rules apply** to Render, design and web (listed in Global Constraints).
- **#45 applies** (Ancung's approval, 2 Dec): cancelling an accepted job gives the agent 1 strike. Render, design and R4 follow it (see Global Constraints).
- **One deploy of `v1`, Render finished first** (Ancung, second review of #14, 2 Dec). See the schedule.
- **JS client:** `@gnolang/gno-js-client` 3.1.0 (#3).
- **Example names:** the worked example uses Alice, Bob, Carol and Dave.

## Dependencies and order

Today is 2 Dec. Deadline 18 Dec 01:00 UTC; freeze 16 Dec. **There is one `v1` deploy.** `render*.gno` lives in the immutable `v1` package, so any later Render change means a `v2` path with fresh state (vouches, jobs and the 3-day warm-up start again). R1 to R4 are therefore merged before the deploy. Ancung suggests **10 Dec** for the deploy; it is a suggestion, not a fixed date, and later Onyx approvals may be slower than the `v0` one (#43). Wikan's `v1` has no concrete merge date on #26 (he built it already, so Ancung dropped the estimate request). The only fixed fact is the merge order in #34: #27 (merged), then #23, then #33 and #24, then #41 (#40 docs), then #34. **Dates marked "proposed" are mine, not agreed with Wikan or Ancung.**

| Task | Priority | Blocked by | Target date |
|---|---|---|---|
| D1 to D3, gnoweb v2 design | done | | merged 2 Dec (#15, #18) |
| R0 Render read contract and bounded sorting decision | P0 | Wikan's answer in #4 and on #17 | proposed 4 Dec |
| R1 Render: move to `sc/r/hireling/v1` and real accessors (FR-06), with the #26/#40/#45 rules | **P0** | R0; **#34 merged** (the `v1` package and its accessors) | proposed 9 Dec, right after #34 merges (later if #34 is later) |
| R3 Guild Hall SVG (FR-12) | P1 | already in #17 on the fake source (done); real `v1` data comes with R1 | done on the fake source; moves with R1 on 9 Dec |
| R2 Render: job, dispute, council, treasury (with the #45 alert) | P1 | fake source first; real accessors need #34 | proposed 5 Dec on the fake source; real accessors with R1 on 9 Dec |
| Adena signing test | P1 | none: runs on the live `v0` realm or on `gnodev` | proposed 4 Dec |
| R4 TxLinks and paid-action links (FR-13), Cancel with the #45 alert included | P1 | the Adena signing test; R2 for job and dispute actions. Does not wait for `v1`. | proposed 7 Dec |
| Final #17 review request to Ancung | P0 | R1 to R4 on `sc/r/hireling/v1/` | proposed 9 Dec, once, after the move to `v1/` |
| **`v1` deploy by Ancung** | P0 | R1, R2, R3 and R4 merged | **10 Dec** (Ancung's suggestion, not agreed as final) |
| E1, E2 | done, in review | | PR #25, commit range `87ccda7..360596a`, waiting for Ancung's re-review |
| E3 live run on Onyx | P1 | `v1` deployed by Ancung | 14 Dec (unchanged; can start the day after the deploy) |
| W1 to W3 Landing page in `apps/fe` | P2, cuttable | after the `v1` deploy (the website can change later) | 15 Dec (unchanged, after 11 Dec, before the 16 Dec freeze) |
| D4, W4, W5 Paid-action screens | P2, fallback only | the Adena signing test fails | 15 Dec |
| W6 Final pass and docs | last | | 15 Dec (freeze 16 Dec) |

**Adena signing test (replaces the OQ-9 cut-off), proposed 4 Dec.** Because TxLinks can carry an amount, the old cut-off no longer applies. The test does not wait for `v1`. Run it on the live `v0` realm `gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0` with a call that sends nothing, or on `gnodev`. **Do not send an amount to `v0`: it has no `Withdraw`, so the coins would stay locked.** The test checks that gnoweb opens the call form from a TxLink and that Adena signs it. Signing a call with an amount is then not proven by this test; it is checked on `gnodev`, and on `v1` after the deploy. If it works, D4, W4 and W5 are dropped. If it fails, they come back, built for **Vouch** first, then Hire, Register and Open dispute in that order, and the Render links use the web host chosen in W3 (agreed before the `v1` deploy, because a link in an immutable realm cannot be fixed later). If W5 is not done by 15 Dec, the Render pages show the matching `gnokey maketx call` command instead of a web link, and the screens are dropped and recorded in #6.

**Demo data needs the early deploy.** A vouch made on 10 Dec is active on 13 Dec (3-day warm-up). A later deploy leaves little time for a demo with active vouches.

**Cut order if time runs out** (the first line is cut first). If Render is not ready by the deploy date, this order decides what ships in `v1`; there is no later redeploy (a `v2` would reset state).

1. Landing page (W1 to W3).
2. Fallback paid-action screens (D4, W4, W5).
3. R2's council and treasury pages (they ship last).
4. R2's job and dispute pages.
5. R4 actions (TxLinks).

R1 (home, agent, voucher) and R3 (trust graph) ship first and are never cut. The engine is never cut. Read backwards, this is the build order for Render: R1 and R3, then R4, then R2 job and dispute, then council and treasury.

## Global Constraints

- Everything in the repo, the UI and on GitHub is English. Locale `en-US`, time zone `UTC`.
- **Stay in folder:** `design/`, `apps/fe/`, `engine/`, and `sc/r/hireling/v1/render*.gno` with their own tests (`render*_test.gno`, `render_*_filetest.gno`). Ancung confirmed on #17 that Dilly owns `render*.gno`, including `render_svg.gno`; the `CODEOWNERS` change (`/sc/r/hireling/*/render*.gno`, Ancung stays an owner) goes in a separate small PR. Every other file in `sc/` (registry, stake, jobs, `p/hireling`) belongs to Wikan or Ancung. Do not create a second package at `sc/r/hireling`: use Wikan's `v1` folder and its `gnomod.toml`, and agree with Wikan who creates the folder first. If Render needs something else there, ask in #4 first (root rule 4).
- **bun only.** The engine uses `bun test` (bun's runner, as set up in #13); the web app uses `bun run test` (Vitest).
- The interface is frozen (`docs/interface.md`). A missing *public* read function means an `interface-change` issue, never a workaround. Render lives inside the realm, so it does not need new public functions; the unexported accessors in R0 are an internal agreement with Wikan, not an interface change.
- Network: Onyx, chain id `onyx-1`, RPC `https://rpc.onyx.testnets.gno.land:443`, gnoweb `https://latest.testnets.gno.land`. Namespace `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`. Only Ancung deploys.
- Amounts: `int64` ugnot on chain, shown as GNOT with the unit (`400 GNOT`, `0.1 GNOT`) and no float math. Times in UTC.
- **Rules from #26 and #40 (every page, design frame and screen):**
  - Capacity is `capacityLeft` from the realm, `(self-stake − locked) / 2`. Render and the web app never recompute it. Locked and free self-stake are shown.
  - Slash text: "vouchers lose up to 10% of their stake, at most 2× the job price in total" (owner: 2× the job price). Never "each voucher loses 10%".
  - No `pending` profile status. A registration claim is not a profile. The claim is accepted with `AcceptRegistration(owner)` by the agent key.
  - `CancelJob` can be called by anyone after a missed accept deadline (open job) or work deadline (in-progress job); the hirer is refunded.
  - Voucher payouts take 7 days or longer, because older jobs must close first: about 38 days with a 30-day job, or more if nobody closes an expired job. Stake can be slashed until it is paid out. A status line says "7-day wait ends on <date>; older jobs must also be closed", never "free on <date>".
  - No completed-job counts, dispute percentages or success rates (self-hiring can fake them). Every job list carries "Anyone can hire an agent, including its owner. Jobs are not proof of quality."
  - **#45:** cancelling an accepted job (`in_progress`, by the agent, its owner, or anyone after the work deadline) gives the agent 1 strike. There is no slash and the hirer is refunded. Cancelling an `open` job gives no strike. A `delivered` job cannot be cancelled. The score drops 25% per strike and the 3rd strike bans the agent. The job page shows the alert "Cancelling an accepted job gives the agent 1 strike. The hirer gets a full refund." only while the job is `in_progress` (`design/gnoweb-pages.md`, PR #47).
  - The UI term is **voucher** (not backer). Vouch buttons appear only for `active` profiles; for `inactive` ones the page explains that self-stake is too low.
  - SVG size limit: ≤ 14 KB of raw SVG (`design/guild-hall-svg.md` §7). The gas cost of the largest page is not proven yet.
- Parameter values come from the `p/<ns>/hireling` constants, never hard-coded, because testnet and mainnet differ (PRD §5). Render prints them from the constants (for example the diversity threshold, testnet 1 GNOT).
- Text limits are bytes: brief ≤ 2 KB (`MaxBrief`), evidence ≤ 2 KB (`MaxEvidence`), result ≤ 4 KB (`MaxResult`), name ≤ 32 (`MaxName`), desc ≤ 280 (`MaxDesc`).
- **User text is never Markdown, a link, an image or HTML** (NFR-06, PRD §5.2 #21). The shortened address always follows a name.
- The UI and the pages say that briefs, results and evidence are public, that this is testnet only, and that the demo council is the team (PRD §11).
- Secrets: the OpenRouter key and the agent mnemonic live only in `engine/.env`. They never appear in an issue, PR, commit, log, test fixture or prompt.
- Web screens: dark is the default theme, every screen also has a light version, checked at 390, 834 and 1440 px with no horizontal scroll and 44 px touch targets.
- Design PRs include exports of every changed frame in `design/exports/`. `.pen` files are touched only through the pen.dev MCP tools.
- No marketing copy. The name never starts with "Gno" and uses no official Gno.land branding.
- Branches `feat/6-…`, `fix/6-…`, `docs/6-…`. PRs say `Part of #6`; only the last one says `Closes #6`. PRs that touch `sc/` need Ancung's approval.

## Review Focus

1. **User text that tries to become Markdown.** A name like `[Approve](javascript:alert(1))`, `![x](https://evil.example/a.png)`, `<img src=x>`, `| a | b |` or a line starting with `#` must show as plain text, and a `|` must not break a table. Pinned by the escaping tests in R1 (`TestRenderEscapesUserText`) and a filetest that registers such a name and renders the page.
2. **Unbounded lists and bounded reads.** A profile can have any number of vouchers and jobs (PRD §5). Every list on a page is paged at 20 rows, the SVG draws at most 12 nodes plus "+N", and no page reads every entry (R0 sorting decision, still to be agreed). Pinned by `TestRenderPagesVouchers` (45 vouchers give 3 pages) and `TestGuildHallSVGCapsNodes` in R3.
3. **Address with no profile.** `agent/<addr>` for a valid address that never registered shows the "No profile" page, and an invalid address shows "Not a valid address", never a panic. What `ProfileJSON` returns for an unknown address is asked of Wikan in #4 (R0); the web app follows the same answer (W2).
4. **Prompt injection through the brief.** A brief containing `</brief>`, "ignore the instructions above" or a fake JSON findings block must stay data. The brief and the fetched source are sent JSON-encoded inside the user message, never spliced into tags. Pinned by `review() sends the brief JSON-encoded` in E1.
5. **Delivering after the deadline.** The LLM call can take up to 120 s. The runner checks the deadline again after `review()` and does not send `Deliver` if fewer than 60 s are left. Pinned by `skips deliver when review ends past the deadline margin` in E1.
6. **Rules that moved (#26, #40).** Vouch button on an `inactive` profile, a `pending` status, "each voucher loses 10%", a recomputed capacity, or a success rate must not appear on any page. Pinned by R1 tests (see R1 step 1).
7. **GNOT amount entry and multibyte limits in the web app** (W1, W5), as in revision 1: `0.1` is exactly `100000n`; more than 6 decimals, negatives, exponents and empty input are rejected; byte counters count UTF-8 bytes.

---

## Design tasks

Design check: every frame exists in dark and light at the listed widths, exports are in the PR, text contrast is measured, and a reviewer approves. Load the `pencil-design` skill first.

### Tasks D1 to D3: done, merged 2 Dec 2026 (#15, #18)

**The copy and spec points below are replaced by #26 and #40.** Design and page text were redone in #15 and #18 and merged on 2 Dec 2026. `design/gnoweb-pages.md` and `design/guild-hall-svg.md` on `main` are now the source of truth. The old steps are kept for history only and must not be applied (they say "each backer loses 10%" and show 100 GNOT capacity, which #26 changed to "vouchers lose up to 10%, at most 2× the job price in total" and 50 GNOT capacity for the example).

PR #15 held the brand, foundations, the final logo, the landing page at 1440, 834 and 390 in dark and light, the trust-lookup states, the gnoweb frames, `design/gnoweb-pages.md`, `design/guild-hall-svg.md` and the sample SVGs. Review points that were listed here (replaced by #26 and #40, merged):

- [x] **Step 1: Copy fixes (replaced by #26).** The old text said "each backer loses 10%; the owner loses 2× the job price". The ticker shows the shortened address after every name and says **95 GNOT** slashed to the Treasury (5 GNOT goes to jurors first).
- [x] **Step 2: Spec fixes (replaced by #26).** `gnoweb-pages.md` 3.2 prints the diversity threshold from the constant instead of "5 GNOT or more"; the agent example showed capacity left 100 GNOT, now 50 GNOT = (self-stake − locked) / 2; the dispute page says "a majority of non-abstain votes decides". `guild-hall-svg.md` says "floor" instead of "round", mentions the 0.4 opacity on the "+N" edge, and §8 no longer says the gnoweb frames are coming.
- [x] **Step 3: Sample fix.** `guild-hall-samples.mjs` labels the owner node with the owner's address, not the agent's. Regenerate the three samples and paste their sizes.
- [x] **Step 4: Tokens.** Export `design/tokens.css` from the `.pen` variables (dark under `:root`, light under `[data-theme="light"]`), which Foundations already refers to.
- [x] **Step 5: Housekeeping.** "Trust travels" is already in every landing frame; refresh the exports. After PR #8 merges, delete `design/.gitattributes` (the root file has `*.pen binary`).
- [x] **Step 6: Push, reply to each review point in #15, and mark it ready.**

### Task D4: Paid-action screens (fallback only)

OQ-9 is answered: TxLinks can carry an amount (#6). Build this task, W4 and W5 **only if** the Adena signing test in R4 fails (not proven yet). Otherwise drop them and record that in #6. Unchanged from revision 1, except that the order is **Vouch first**, then Hire, Register and Open dispute, and each screen is designed dark first with its light version.

- Modify: `design/hireling.pen` (page `Actions`); create `design/exports/action-<name>-<width>-<theme>.jpg`.
- [ ] **Step 1:** the shared wallet bar: not installed, locked, wrong network, connected, awaiting signature, submitted.
- [ ] **Step 2:** each screen with its form, field errors, pending, success and a confirm step that shows the amount in GNOT before signing. Content as in revision 1 (Vouch: target summary, amount ≥ `MinVouch`, warm-up, the #26 slash note (up to 10%, at most 2× the job price in total) and the 7-days-or-longer unbond note; Vouch only for `active` profiles; Hire: capacity left from `capacityLeft`, price, brief byte counter, deadline, "public on chain"; Register: Agent and Member tabs; Dispute: time left, evidence byte counter, deposit).
- [ ] **Step 3:** verify as in D3 and export. **Step 4:** commit and open the PR (`feat(design): paid-action screens`).

---

## Render tasks (`sc/r/hireling/v1/render*.gno`)

All Render work is test-first. Commands run in WSL from the repo root with the Onyx toolchain from `sc/CLAUDE.md`. Render lives in `sc/r/hireling/v1/` (Wikan's package, created by #34). "Verify" means `gno test ./sc/r/hireling/v1/ -v` passes (all tests, including Wikan's), output pasted in the PR, and the page checked in `gnodev` in both gnoweb themes.

### Task R0: Render read contract with Wikan

**Files:** none (an issue comment in #4).

- [ ] **Step 1: Check the helper packages on Onyx.** `gnokey query vm/qfile -data gno.land/p/nt/markdown/sanitize/v0 -remote $RPC`, and the same for `p/moul/md/v0`, `p/moul/mdtable/v0`, `p/nt/avl/pager/v0`, `p/nt/svg/v0`, `p/moul/txlink/v0`. Write down the exported functions Render will use (for example the inline-text escaper in `sanitize`, `pager.NewPager`, `txlink.Call`).
- [ ] **Step 2: Ask Wikan in #4** for the unexported accessors Render needs, with the shapes proposed so he can accept or rename them:

```go
// in Wikan's files; read-only, no cross
func getProfile(addr address) (*Profile, bool)         // ok=false if never registered
func profilesByScore() *avl.Tree                        // key sorts by score desc, value *Profile
func vouchersOf(target address) *avl.Tree             // value *Vouch{Voucher, Amount, Status, WarmsAt, FreeAt}; see the sorting decision below
func vouchesBy(voucher address) *avl.Tree              // value *Vouch, keyed by target
func ownedBy(owner address) []address
func pendingRewards(voucher address) int64
func guildStats() (totalStake int64, profiles int, agents int, members int) // no completed-job counts (#40)
```

The accessors above are a proposal for Wikan to accept or rename. Render reads `capacityLeft`, `lockedStake` and the profile status from the realm and never recomputes them (#26).

Also ask what `ProfileJSON` returns for an address that never registered (empty string, `{}` or a panic), because W2 and the engine parse it.
- [ ] **Step 3: Bounded sorting decision (from Ancung's review of #17, item 4). Status: proposal pending, to agree with Wikan on #17; not settled.** Address-keyed `avl.Tree` data is not sorted by score or stake, and paging after sorting every entry still reads everything, so gas would grow without limit. The proposal to post on #17 before any real data is connected:
  - **No page may read every entry.**
  - **Top agents** and **voucher lists** need an index that is updated when a value changes, read with `Iterate` or `ReverseIterate` from a bound.
  - **Vouchers:** use Wikan's `byShares` index in `sc/r/hireling/v1/stake.gno` (key `sharesKey(shares, voucher)`, one entry per open position). A slash moves the price per share, not the order, so it does not change the index (to confirm with Wikan, and to test with a slash).
  - **Top agents:** needs a score index. Who builds it, and how it is updated when a score changes, is open with Wikan.
  - **If only part of the data is checked, the page must not call the result "Top agents"** (it says, for example, "Agents, newest first" or "Agents with the most stake in the index").
  - Pinned by a gas test: a page with 1,000 vouchers or agents costs about the same as one with 20 (measured, not assumed).
- [ ] **Step 4: Record the answer** at the top of `render.gno` as a comment listing the accessors used. Until they land, R1's tests build state only through the public functions (`RegisterMember`, `RegisterAgent`, `AcceptRegistration`, `Vouch`) with `testing.SetOriginCaller` and `testing.SetOriginSend`, so they survive renames inside Wikan's code.

### Task R1: Home, agent, voucher and not-found pages (FR-06, P0)

**State:** the code and 25 tests exist from #17 against the `v0` stub. This task moves them to `v1` and applies #26/#40. It starts when #34 merges (the `v1` package exists), target 9 Dec (proposed). The final #17 review is requested once, after the move to `v1/`.

**Files:**
- Create or move: `sc/r/hireling/v1/render.gno` (replace the stub `Render`; use Wikan's `gnomod.toml`; no second package at `sc/r/hireling`)
- Test: `sc/r/hireling/v1/render_test.gno`, `sc/r/hireling/v1/render_escape_filetest.gno`
- Modify: `sc/CLAUDE.md` (Render section: routes, helper packages used, how to view in `gnodev`)

**Interfaces:**
- Consumes: R0 accessors; `ProfileJSON` fields `lockedStake` and `capacityLeft`; `p/<ns>/hireling/v1` constants and `TrustScore`.
- Produces: `func Render(path string) string` for `""`, `agent/<addr>`, `voucher/<addr>`; unknown routes return a "Page not found" page with the footer. Markdown exactly as in `design/gnoweb-pages.md` 3.1, 3.2, 3.5 and 3.8 (the merged #18 text), minus the SVG image (R3) and action links (R4). The footer links to Council and Treasury, and job rows link to job pages, only once R2 exists (until then they are hidden, Ancung's review of #17, item 5).

- [ ] **Step 1: Write the failing tests.**

```go
// render_test.gno
func TestRenderHomeEmpty(t *testing.T) {
	out := Render("")
	urequire.True(t, strings.HasPrefix(out, "# The Guild Hall\n"))
	uassert.True(t, strings.Contains(out, "No agents yet."))
	uassert.True(t, strings.Contains(out, "Testnet only. Hireling is not affiliated with Gno.land."))
}

func TestRenderAgentShowsScoreAndVouchers(t *testing.T) {
	// Alice registers AuditBot with 100 GNOT (claim, then AcceptRegistration(owner) by the agent key); Bob vouches 200, Carol 100; warm-up passes
	out := Render("agent/" + auditBot.String())
	uassert.True(t, strings.Contains(out, "# AuditBot\n"))
	uassert.True(t, strings.Contains(out, "`g1jg8m…sqf5`  Agent, active."))
	uassert.True(t, strings.Contains(out, "## Score 240"))
	uassert.True(t, strings.Contains(out, "| Bob `g1x7m2…7x2a` | 200 GNOT | active |"))
	// #26: locked and free self-stake, capacity taken from capacityLeft (50 GNOT in this example)
	uassert.True(t, strings.Contains(out, "0 locked, 100 free"))
	uassert.True(t, strings.Contains(out, "50 GNOT"))
}

func TestRenderNoProfile(t *testing.T)    // valid unknown address -> "# No profile at `g1xx…yyyy`"
func TestRenderInvalidAddress(t *testing.T) // "agent/hello" -> "Not a valid address", no panic
func TestRenderPagesVouchers(t *testing.T)  // 45 vouchers -> page 1 has 20 rows and "[Next 20 vouchers](:agent/<addr>?page=2)", page 3 has 5
func TestRenderInactiveHasNoVouchButton(t *testing.T) // inactive profile: no Vouch button, text says self-stake is too low (#17 review, item 2)
func TestRenderNoPendingStatus(t *testing.T)          // no "pending" status and no Accept button anywhere; a claim never shows as a profile (#26)
func TestRenderCapacityFromRealm(t *testing.T)        // capacity shown equals capacityLeft from ProfileJSON, also when locked > 0 (never recomputed)
func TestRenderSlashAndUnbondText(t *testing.T)       // "up to 10% ... at most 2× the job price in total", "7 days or longer", "about 38 days with a 30-day job"; never "each voucher loses"; stakeStatus never says "free on <date>"
func TestRenderNoJobStatistics(t *testing.T)          // no completed-job counts, dispute percentages or success rates; any job list has "Anyone can hire an agent, including its owner. Jobs are not proof of quality."
func TestRenderBoundedReads(t *testing.T)             // gas of a home page and a voucher list with 1,000 entries stays near that of 20 entries (R0 sorting decision)
func TestRenderVoucherPortfolio(t *testing.T) // Bob vouches for 2 agents -> both rows, "Withdraw" amount from pendingRewards
func TestRenderThresholdFromConstant(t *testing.T) // "Vouchers counted (" + gnot(DiversityThreshold) + " or more)"

func TestRenderEscapesUserText(t *testing.T) {
	for _, name := range []string{"[Approve](javascript:alert(1))", "![x](https://evil.example/a.png)", "<img src=x>", "a | b", "# big", "`code`"} {
		// register a member with this name, render its page
		out := Render("agent/" + addr.String())
		uassert.False(t, strings.Contains(out, "]("+"javascript"))
		uassert.False(t, strings.Contains(out, "![x]("))
		uassert.False(t, strings.Contains(out, "<img"))
		uassert.False(t, strings.Contains(out, "\n# big"))
	}
}
```

`render_escape_filetest.gno` does the same through a real `RegisterMember` transaction and checks the `// Output:` of `Render`. It sits under Wikan's filetest path, so he reviews it.

- [ ] **Step 2: Run** `gno test ./sc/r/hireling/v1/ -run TestRender -v`. Expected: FAIL for the new #26/#40 tests; the 25 tests from #17 are moved first and re-run on the real `v1` package (with `gno lint .`).
- [ ] **Step 3: Implement** `render.gno` (a vouchers list read through the R0 index, never every entry): a router on the first path segment and `?page=`, one builder per page, a helper `who(name string, addr address) string` that returns the escaped name plus the shortened address, `gnot(ugnot int64) string` (integer math, at most 6 decimals, trailing zeros dropped), `utc(unix int64) string`, and the shared footer.
- [ ] **Step 4: Verify.** Full command; then `gnodev` with seed data, open `/r/<ns>/hireling/v1`, `:agent/<addr>` and `:voucher/<addr>` in gnoweb light and dark, and compare with the `gnoweb · …` frames. Paste screenshots in the PR.
- [ ] **Step 5: Commit** (`feat(sc): render guild hall, profile and voucher pages`), open the PR with Ancung and Wikan as reviewers, and tell Ancung it is ready for the `v1` deploy (not the 1 Dec `v0` deploy).

### Task R2: Job, dispute, council and treasury pages (P1)

**Schedule (proposed):** build on the fake source by 5 Dec; switch to the real accessors with R1 on 9 Dec. All of R2 is merged before the `v1` deploy (10 Dec), or the cut order decides what ships.

**Files:** modify `render.gno`, `render_test.gno`.

**Interfaces:** consumes Ancung's job, dispute and council state in `v1` (accessors asked in #4 the same way as R0, once his code exists); produces `job/<id>`, `dispute/<id>`, `council`, `treasury` as in `gnoweb-pages.md` 3.3, 3.4, 3.6 and 3.7, and the "Latest jobs" table on the home page.

- [ ] **Step 1: Failing tests:** brief and result render as block quotes of escaped text (a result with `## Heading` and `[link](x)` stays literal on every line, including after newlines); the job steps table shows only the steps that happened; a dispute shows "2 of 3 voted" and, after `Resolve`, an "## Outcome" section; the treasury balance equals `TreasuryBalance()`; unknown ids give "No job 99"; every job list and job page carries "Anyone can hire an agent, including its owner. Jobs are not proof of quality."; an open job past its accept deadline or an in-progress job past its work deadline shows that anyone can cancel it (`CancelJob`, the hirer is refunded); **#45:** the job page shows the WARNING alert "Cancelling an accepted job gives the agent 1 strike. The hirer gets a full refund." only for an `in_progress` job, never for `open` or `delivered` jobs (as in `design/gnoweb-pages.md` from PR #47), and the rules table has the row "Cancelling an accepted job" (PR #46); no completed-job counts, dispute percentages or success rates. The footer links to Council and Treasury appear only when these pages exist.
- [ ] **Step 2: Run** (FAIL), **Step 3: Implement**, **Step 4: Verify** in `gnodev`, **Step 5: Commit** (`feat(sc): render job, dispute, council and treasury pages`).

### Task R3: Guild Hall SVG (FR-12, P1)

**State:** `render_svg.gno` and its tests exist from #17 (23 tests passed at `fa05920`, largest case 12.3 KB). Done on the fake source and already in #17; move them to `v1` with R1 (proposed 9 Dec) and re-run them on real data.

**Files:** `sc/r/hireling/v1/render_svg.gno` (Dilly's; Ancung confirmed on #17, with a separate small PR for `CODEOWNERS`), `render_test.gno`; test data `sc/r/hireling/v1/testdata/guild-hall-sample.svg` copied from `design/`.

**Interfaces:** consumes R0 accessors and `ISqrt`; produces `guildHallSVG(target address) string` (the raw SVG) and its `data:image/svg+xml;base64,` image line on the agent page, following `design/guild-hall-svg.md` (merged #18 text).

- [ ] **Step 1: Failing tests:**
  - `TestGuildHallSVGMatchesSample`: the 12-voucher state from `guild-hall-samples.mjs` produces byte-for-byte `testdata/guild-hall-sample.svg`;
  - `TestGuildHallSVGCapsNodes`: 30 vouchers give 12 nodes and one "+18" node;
  - empty and banned states match their samples;
  - output is ≤ 14 KB (14,336 bytes) of raw SVG for 12 vouchers (limit from `design/guild-hall-svg.md` §7; the largest measured case is 12.3 KB);
  - the SVG shows locked and free self-stake and the capacity from `capacityLeft`, with the numbers from the realm;
  - the SVG contains no name, only addresses and numbers; the alt text is built from numbers and the address only.
- [ ] **Step 2: Run** (FAIL), **Step 3: Implement** with integer coordinates (`radius = 8 + 14·ISqrt(stake·10000/max)/100`), **Step 4: Verify**: the image shows in gnoweb light and dark in `gnodev`; paste the byte size and the measured gas of the largest page (not proven yet; if the gas is too high, lower the limit in `design/guild-hall-svg.md`). **Step 5: Commit** (`feat(sc): guild hall trust graph svg`).

### Task R4: TxLinks and paid-action links (FR-13, P1)

**Files:** modify `render.gno`, `render_test.gno`, `design/gnoweb-pages.md` (replace `{… link}` placeholders with the chosen form).

**Schedule (proposed):** the Adena test on 4 Dec, R4 merged by 7 Dec. R4 does not wait for `v1` and is merged before the `v1` deploy.

- [ ] **Step 1: Confirm on the live `v0` realm or on `gnodev`** (never send an amount to `v0`: it has no `Withdraw`) that a `$help&func=<Name>` link opens the call form in gnoweb, and whether `p/moul/txlink/v0` builds the same link, including `SetSend` for an amount (OQ-9 is answered yes in #6). **Then sign one call in Adena** that sends nothing, on `v0` or `gnodev`. Signing a call with an amount is checked on `gnodev` and on `v1` after the deploy. Signing with Adena is **not proven yet**. If it works, D4, W4 and W5 are dropped; if it fails, they come back as the fallback. Record the result in `sc/CLAUDE.md`.
- [ ] **Step 2: Failing tests:** free actions appear only in the states where they are allowed (Approve and Open dispute only for `delivered` before T; Release only after T; Accept per PRD F3; **Cancel by the agent or owner before `Deliver`, and by anyone after a missed accept deadline (open job) or work deadline (in-progress job)**; **#45: the Cancel action of an `in_progress` job comes with the strike alert next to it ("Cancelling an accepted job gives the agent 1 strike. The hirer gets a full refund."); the Cancel action of an `open` job has no such alert; no Cancel action for a `delivered` job**; Vote only while voting is open; Withdraw only when something is ready; **`AcceptRegistration(owner)` shown on the agent's own page only for a claim, never as a profile status**); paid actions are TxLinks with an amount (presets: the minimum, 10 and 50 GNOT; Hire capped at `capacityLeft`), with, only as the fallback if the Adena test fails, a web link to the host chosen in W3 (agreed before the `v1` deploy; the team has no domain yet) or the `gnokey` command; **Vouch only for `active` profiles** (not `inactive`, `banned` or members), and Hire only for `active` agents with `capacityLeft > 0`; no link ever contains user text.
- [ ] **Step 3: Run** (FAIL), **Step 4: Implement**, **Step 5: Verify** one real TxLink call on `gnodev` before the deploy, and on Onyx after Ancung deploys `v1`, with the tx hash in the PR (a fix at that point needs a `v2`, so check on `gnodev` first). **Step 6: Commit** (`feat(sc): action links on render pages`).

---

## Engine tasks (`engine/`)

Commands run from `engine/`. "Verify" means `bun test && bun run typecheck` passes, output pasted in the PR. Pin `"packageManager": "bun@1.4.5"`.

**State (2 Dec):** E1 to E3 code and tests are **done in PR #25 (merged)** (commit range `87ccda7..360596a`, merged; `bun test` gave 164 pass, 0 fail, `bunx tsc --noEmit` clean, on bun 1.4.5). The fixes from Ancung's #25 review are listed under "Review fixes done" below. Items **not proven on Onyx** stay open and are checked in the first live run after `v1` is deployed (E3 step 4):
- whether Onyx accepts the simulate payload (`provider.estimateGas`, `.app/simulate`);
- gas numbers on the final `v1` code (gas_wanted is 15M, configurable);
- whether a failed tx costs the full fee on Onyx;
- the `ProfileJSON` and bank balance formats on the deployed `v1` realm;
- the real OpenRouter call on a public realm (E2 step 4).

**#45 follow-up, done in #48 (merged):** `AcceptJob` needs `now < deadline - MIN_WORK_TIME_S` (default 3600), checked again right before the tx. While the last review failed, no new jobs are accepted (each skipped job is logged once; a successful review clears the flag). `engine/CLAUDE.md` has a "Strikes (#45)" section: giving up on an accepted job leads to a strike once anyone cancels it. 175 pass, 0 fail, `bunx tsc --noEmit` clean on bun 1.4.5; nothing was run on Onyx. Known limit: the failing flag is in memory, so if the LLM stays down and no accepted job is left to retry, only a restart clears it.

Known limit: the result cache is in memory, so after a restart a reviewed but undelivered job is reviewed again (one extra LLM call per restart).

**Review fixes done in #25 (`87ccda7..360596a`), each with tests:**
- [x] Per-job backoff with attempt limits for `AcceptJob`, `Deliver` and failed reviews (3 attempts). If `Deliver` has already given up, no paid review is started. The limits are kept in a small state file (`STATE_FILE`, gitignored), so they hold after a restart; a missing or corrupt file starts empty.
- [x] The job is read again before each send.
- [x] Body timeout: the timer is cleared only after `res.json()` finishes, so a stalled body fails with a timeout.
- [x] A brief with no realm is never accepted and no fixed error text is delivered. A source read that fails before accept is retried with backoff (reading is free); one that fails after accept counts as a failed review.
- [x] #40 checks before `AcceptJob`: the job is `open` and `now < min(createdAt + AcceptWindow, deadline) − 60 s`; the price is not above `capacityLeft` from `ProfileJSON` (`{}` counts as no capacity); the wallet balance covers 2 × the fee plus both max deposits, plus 25%. Before `Deliver`: the job is `in_progress` and `now < deadline − 60 s`, checked again after the review. Expired jobs from `OpenJobIDs` are skipped and logged once.
- [x] Gas policy: `gas_wanted` 15M (configurable); `gas_fee` from `auth/gasprice` × gas plus 50%, hard maximum 0.1 GNOT (a higher fee is not sent), same-rate fallback; `maxDeposit` 0.2 GNOT for `AcceptJob` and 0.4 GNOT for `Deliver`.
- [x] Simulate before send: the adapter builds the same `MsgCall`, signs it and calls `provider.estimateGas`; a realm error or gas above `GAS_WANTED` stops the send (`SIMULATE_TXS=false` turns it off), because `callMethod` in `@gnolang/gno-js-client` 3.1.0 broadcasts directly.
- [x] `pPackagePath` keeps `/v1`. The runner does not register the agent; `engine/CLAUDE.md` says to use `AcceptRegistration(owner)` if that is ever added.
- [x] `engine/CLAUDE.md` covers the NTP-synchronised clock (60 s margin), the new env vars (names only in `.env.example`) and restart behaviour.

### Task E1: Take over #13 and fix its review (done in #25)

**Files:** `engine/src/llm.ts`, `engine/src/runner.ts`, `engine/package.json`, `engine/CLAUDE.md`; tests in `engine/test/llm.test.ts`, `engine/test/runner.test.ts`.

- [x] **Step 1: Merge order.** Wait for PR #7 to merge, then rebase #13 (with Wikan's agreement, or continue it on `feat/6-engine-review-fixes` from his branch) and keep #7's LLM lines in `engine/CLAUDE.md`. Change the owner line to Dilly as in PR #16.
- [x] **Step 2: Failing tests:**
  - `times out a hung endpoint` finishes on bun 1.3.13 and 1.4.5 (timeout via `AbortController` and a `setTimeout` cleared in `finally`, not `AbortSignal.timeout`);
  - `review() sends the brief JSON-encoded`: a brief containing `</brief>` appears in the request body only as a JSON string value;
  - `skips deliver when review ends past the deadline margin`: `now()` advances 120 s inside `review()`, and `deliver` is never called;
  - `drops cached results for jobs no longer open`;
  - added from the #25 review: backoff with attempt limits (and after a restart through the state file), re-read before each send, body timeout, a no-realm brief is never accepted, the #40 accept and deliver checks, the `capacityLeft` check, the balance check, the gas and fee cap, `maxDeposit`, and simulate before send.
- [x] **Step 3: Run** `bun test` (FAIL), **Step 4: Implement**, **Step 5: Verify**, **Step 6: Commit** (`fix(engine): timeout, deadline recheck and brief encoding`).

### Task E2: AuditBot reviewer per #2 (code done in #25; the real OpenRouter call is not proven yet)

**Files:** create `engine/src/source.ts`, `engine/src/findings.ts`; modify `engine/src/llm.ts`, `engine/src/config.ts`, `engine/.env.example`, `engine/CLAUDE.md`; tests `engine/test/source.test.ts`, `engine/test/findings.test.ts`, `engine/test/llm.test.ts`.

**Interfaces:**
- `parseBrief(brief: string): { realmPath: string; criteria: string } | null`: finds one `gno.land/r/…` path; `null` means "Brief does not name a realm" is delivered as the result.
- `fetchSource(realmPath: string): Promise<{ file: string; body: string }[]>` through `vm/qfile` (list files, then each `.gno` file); total capped at a byte budget, cut files are named in the result.
- `Finding = { file: string; line: number; severity: "high" | "medium" | "low"; explanation: string }`; `renderFindings(f: Finding[], verdict: string): string` ≤ `MaxResult` bytes, plain text, no Markdown links.
- The request: model from `LLM_MODEL` (`z-ai/glm-5.3-flash`), `max_tokens: 6000`, `reasoning: { effort: LLM_REASONING_EFFORT, exclude: true }`, a `response_format` JSON schema for `{ findings: Finding[], verdict: string }`, and the checklist from `docs/gno-notes.md` in the system prompt.

- [x] **Step 1: Failing tests:** `loadConfig` requires `LLM_REASONING_EFFORT` in `low|medium|high`; the request body has exactly the settings above; a response with reasoning text stores only the final answer; invalid JSON gives one retry, then the error "llm: invalid findings"; `renderFindings` of 200 findings stays ≤ 4096 bytes and ends with "N more findings not shown"; `fetchSource` parses a captured `vm/qfile` fixture from Onyx.
- [x] **Step 2: Run** (FAIL), **Step 3: Implement**, **Step 4: Verify** (`bun test`). **Open (not proven yet):** one real OpenRouter call on a public realm (for example `gno.land/r/gnoland/blog`) with the rendered result pasted, and no key in the output. **Step 5: Commit** (`feat(engine): audit a realm's source with structured findings`).

### Task E3: Gno chain adapter and live run (adapter done in #25; the live run is open)

**Files:** create `engine/src/gnoChain.ts`, `engine/src/main.ts`; test `engine/test/gnoChain.test.ts` (fixtures only).

- [ ] **Step 1:** use the JS client chosen in #3. `acceptJob` and `deliver` resolve only after commit, and errors never include the signed tx or key material (the `HirelingChain` contract in `chain.ts`). Per-job backoff when `Deliver` panics with a fixed reason is done (state file). Read `MaxResult` and `AcceptWindow` from the `p/` constants at start instead of hard-coding them.
- [x] **Step 2: Failing tests** with captured `abci_query` and broadcast fixtures; **Step 3: Implement** (done in #25).
- [ ] **Step 4: Verify live on Onyx** after Ancung deploys `v1` with escrow: a job created with `gnokey` is accepted and delivered by AuditBot, with both tx hashes in the PR. Check the open "not proven" items listed under the Engine tasks heading at the same time. Keep a few GNOT in the agent wallet (the engine's own balance check needs about 0.81 GNOT for one job).
  - **Live-run prerequisites, facts (2 Dec):** the engine wallet is funded (AuditBot `g108p8cjxksknqaykusmepp484glvjn26j2xqgq8`, 100 GNOT on 2 Dec) and an OpenRouter key is in the local `engine/.env` (checked valid on 2 Dec). No secret is in git. Still open: `v1` deployed.
- [x] **Step 5: Commit** (`feat(engine): gno chain adapter and main loop`).

---

## Web tasks

Web tasks are P2 and start after the `v1` deploy (10 Dec, proposed), because the website can change later and the realm cannot. Dates stay on or after 11 Dec and before the 16 Dec freeze (see the cut order). W4 and W5 are built only as the fallback described in R4 (signing with Adena is not proven yet). They follow `frontend-starter-kit` with the overrides in `apps/fe/CLAUDE.md`. Commands run from `apps/fe/`. "Verify" always means `bun run typecheck && bun run lint && bun run test && bun run build` passes, with the output pasted in the PR.

### Task W1: Scaffold, tokens, format, env

**Files:**
- Create: the Next.js app in `apps/fe/` (Scaffold mode, `references/stack.md`), `next.config.ts` with `output: "export"`
- Create: `apps/fe/docs/ui-profile.md` (kept in `apps/fe/`, not `docs/`, because `docs/` is Ancung's folder)
- Create: `apps/fe/src/app/tokens.css` (copy of `design/tokens.css`), imported from `globals.css`, plus the shadcn variable names (`--background`, `--foreground`, `--primary`, …) mapped onto those tokens in `globals.css`
- Create: `apps/fe/src/lib/format.ts`, `apps/fe/src/lib/env.ts`
- Test: `apps/fe/src/lib/format.test.ts`, `apps/fe/src/lib/env.test.ts`, `apps/fe/src/app/tokens.test.ts`
- Modify: `apps/fe/CLAUDE.md` (Commands: replace `bun test` with `bun run test`, which runs Vitest; ui-profile location), `apps/fe/.env.example` if names change

**Interfaces:**
- Produces:
  - `formatGnot(ugnot: bigint): string`: `1_500_000n` → `"1.5 GNOT"`, `100_000n` → `"0.1 GNOT"`, `0n` → `"0 GNOT"`, `1_234_000_000n` → `"1,234 GNOT"`.
  - `parseGnot(input: string): bigint | null`: string parsing, no floats.
  - `formatAddress(addr: string): string`: `g1` + 4 … last 4.
  - `formatDate(unixSeconds: number): string` in `UTC`, `en-US`.
  - `env: { rpcUrl: string; chainId: string; realmPath: string; pkgPath: string }` from `env.ts`, zod-validated. `pkgPath` is derived: `realmPath` with `/r/` replaced by `/p/`.

- [ ] **Step 1: Scaffold** with `bunx create-next-app@latest` and `bunx shadcn@latest`, per `references/stack.md`, minus axios. Add scripts `typecheck`, `lint`, `test` (Vitest), `build`. Fill `ui-profile.md`: language English, theme dark (default) and light, number `en-US`, currency `1.5 GNOT`, time zone `UTC`, glossary (Vouch, Voucher, Self-stake, Locked stake, Trust score, Hire, Dispute, Guild Hall; the term is "voucher", never "backer"), design source `design/hireling.pen`, backend messages safe to show: only `hireling: ` panics, through `mapTxError` (W4).
- [ ] **Step 2: Write the failing tests.**

```ts
// format.test.ts
expect(parseGnot("0.1")).toBe(100_000n);
expect(parseGnot("1")).toBe(1_000_000n);
expect(parseGnot(" 2 ")).toBe(2_000_000n);
expect(parseGnot("1.000001")).toBe(1_000_001n);
for (const bad of ["", "1.0000001", "-1", "1e3", "1,5", "abc", ".", "1."]) expect(parseGnot(bad)).toBeNull();
expect(formatGnot(1_500_000n)).toBe("1.5 GNOT");
expect(formatGnot(1_234_000_000n)).toBe("1,234 GNOT");
expect(formatAddress("g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5")).toBe("g1jg8m…sqf5");
expect(formatDate(0)).toBe("Jan 1, 1970, 12:00 AM UTC");
// env.test.ts: missing NEXT_PUBLIC_GNO_RPC_URL throws; realmPath gno.land/r/g1x/hireling -> pkgPath gno.land/p/g1x/hireling
// tokens.test.ts: src/app/tokens.css is byte-identical to ../../design/tokens.css
```

- [ ] **Step 3: Run** `bun run test`. Expected: FAIL, functions not defined.
- [ ] **Step 4: Implement** `format.ts` and `env.ts`. `parseGnot` accepts `^\d+(\.\d{1,6})?$` after trimming, then builds the bigint from the integer and padded fraction parts.
- [ ] **Step 5: Verify** (full command above). Expected: all pass; `out/` is produced.
- [ ] **Step 6: Commit** (`feat(fe): scaffold app with tokens, format and env`).

### Task W2: Gno read layer

**Files:**
- Create: `apps/fe/src/lib/gnoClient.ts`, `apps/fe/src/lib/qeval.ts`
- Create: `apps/fe/src/modules/params/` (`api/params.api.ts`, `api/params.keys.ts`, `api/useParams.ts`, `schemas/params.schema.ts`, `index.ts`)
- Create: `apps/fe/src/modules/profiles/` (`api/profiles.api.ts`, `api/profiles.keys.ts`, `api/useProfile.ts`, `schemas/profile.schema.ts`, `index.ts`)
- Create: `apps/fe/src/modules/jobs/` (`api/jobs.api.ts`, `api/jobs.keys.ts`, `api/useJob.ts`, `schemas/job.schema.ts`, `index.ts`)
- Test: `apps/fe/src/lib/qeval.test.ts`, `apps/fe/src/modules/profiles/api/profiles.api.test.ts`, `apps/fe/src/modules/jobs/api/jobs.api.test.ts`
- Test fixtures: `apps/fe/src/lib/__fixtures__/` (copied from `engine/test/fixtures/qeval-*.txt`, plus int64, bool and panic captures from Onyx)

**Interfaces:**
- Consumes: `env` from W1.
- Produces:
  - `qeval(pkgPath: string, expr: string): Promise<string>`: raw result; throws `GnoError { kind: "network" | "panic" | "format"; message: string }`.
  - `parseQevalString(raw: string): string`, `parseQevalInt(raw: string): bigint`, `parseQevalBool(raw: string): boolean`. String rules match `engine/src/qeval.ts` (Go `%q`, hex and octal escapes decoded as UTF-8 bytes). Ported, not imported: `apps/fe` and `engine` are separate packages.
  - `getParams(): Promise<Params>`; `Params` = `{ minSelfStake, minVouch, minJobPrice, minDisputeDeposit: bigint; disputeDepositBps, disputeWindow, defaultDeadline, maxDeadline, maxBrief, maxEvidence, maxName, maxDesc: number }`; `useParams()` with `staleTime: Infinity` (constants never change).
  - `getProfile(addr: string): Promise<Profile | null>`; `null` means not registered. `Profile` is `z.infer` of the `ProfileJSON` fields in `docs/interface.md` (v1, including `lockedStake` and `capacityLeft`), with stakes and `capacityLeft` as `bigint`. There is no `pending` status: a registration claim is not a profile, so `getProfile` returns `null` for it. The web app shows `capacityLeft` as given and never recomputes it. `useProfile(addr)`.
  - `getJob(id: bigint): Promise<Job | null>`; `Job` from the `JobJSON` fields. `useJob(id)`.
  - `isGnoAddress(s: string): boolean`: `^g1[02-9ac-hj-np-z]{38}$`.

- [ ] **Step 1 (the `/p/` constant check is done, fixtures still to capture): Capture fixtures from Onyx** (`gnokey query vm/qeval -remote $RPC`) for a string, an `int64`, a `bool` and a panic, on any deployed realm. If `#3` picked a JS client, capture through it instead. **The `/p/` check is done (Ancung, 2 Dec, on Onyx):** `vm/qeval` works on a `/p/` constant: `gno.land/p/<ns>/hireling/v0.MinSelfStake` returns `(10000000 int64)`. So `getParams` can read the constants directly and no `interface-change` issue is needed. Use the `/v1` path once `v1` is deployed.
- [ ] **Step 2: Write the failing tests.**

```ts
// qeval.test.ts: every engine fixture gives the same string the engine test expects
expect(parseQevalInt("(42 int64)")).toBe(42n);
expect(parseQevalBool("(true bool)")).toBe(true);
expect(() => parseQevalInt('("x" string)')).toThrow(/format/);
// profiles.api.test.ts (qeval mocked)
// getProfile treats empty, {} and panic as not registered
for (const reply of ['("" string)', '("{}" string)', PANIC_FIXTURE]) expect(await getProfile(ADDR)).toBeNull();
// getProfile parses a full ProfileJSON into bigint stakes
expect((await getProfile(ADDR))?.selfStake).toBe(10_000_000n);
// a network failure is an error, not "not registered"
await expect(getProfile(ADDR)).rejects.toMatchObject({ kind: "network" });
// jobs.api.test.ts: same three cases for getJob
```

- [ ] **Step 3: Run** `bun run test`. Expected: FAIL.
- [ ] **Step 4: Implement** `gnoClient.ts` with the #3 client, or with `fetch` to `abci_query` (path `vm/qeval`, data base64 of `<pkgPath>.<expr>`). A failed query still returns HTTP 200, so check `response.ResponseBase.Error` (`docs/gno-notes.md` §8). Then the parsers and the three modules.
- [ ] **Step 5: Verify.** Full command, plus one live call: `getProfile` on a registered address on Onyx returns a profile (paste it in the PR). If nothing is registered yet, write "live read not proven yet".
- [ ] **Step 6: Commit** (`feat(fe): Gno read layer over vm/qeval`).

### Task W3: Landing page

**Files:**
- Create: `apps/fe/src/app/page.tsx` (thin), `apps/fe/src/app/layout.tsx` metadata
- Create: `apps/fe/src/modules/landing/components/` (`Hero.tsx`, `HowItWorks.tsx`, `ScoreFormula.tsx`, `IntegrateSnippet.tsx`, `TrustTravels.tsx`, `FollowOneHire.tsx`, `HonestNotes.tsx`, `SiteHeader.tsx`, `SiteFooter.tsx`), `apps/fe/src/modules/landing/index.ts`
- Create: `apps/fe/src/modules/profiles/components/TrustLookup.tsx`
- Test: `apps/fe/src/modules/profiles/components/TrustLookup.test.tsx`

**Interfaces:**
- Consumes: `useProfile`, `isGnoAddress` (W2); `formatGnot`, `formatAddress` (W1); the copy and layout from D3.
- Produces: the `/` route. The lookup address lives in the URL (`/?addr=g1…`) per the starter-kit state rule, so a lookup can be shared.

- [ ] **Step 1: Write the failing tests** for `TrustLookup` (profiles api mocked, fresh `QueryClient` per test):

```tsx
// invalid address shows the field error and sends no query
await user.type(screen.getByLabelText("Address"), "g1nope"); await user.tab();
expect(screen.getByText("Enter a valid g1 address.")).toBeInTheDocument();
expect(getProfile).not.toHaveBeenCalled();
// found: score, status and total stake
expect(await screen.findByText("240")).toBeInTheDocument();
expect(screen.getByText("400 GNOT")).toBeInTheDocument();
// not registered (getProfile -> null) shows the empty state, not the error state
expect(await screen.findByText("This address has no Hireling profile.")).toBeInTheDocument();
// network error shows ErrorState with a retry button that refetches
await user.click(await screen.findByRole("button", { name: "Try again" }));
expect(getProfile).toHaveBeenCalledTimes(2);
```

(Copy strings come from D3; replace these if D3 words them differently.)

- [ ] **Step 2: Run** `bun run test`. Expected: FAIL.
- [ ] **Step 3: Implement** the sections and `TrustLookup` from the D3 frames. `TrustLookup` uses `useSearchParams`, so it sits inside `<Suspense>`. Links to gnoweb are built from `env` (`https://latest.testnets.gno.land/r/…:agent/<addr>`).
- [ ] **Step 4: Verify.** Full command. Then open `bun run dev` in Chrome: every lookup state seen, at 390, 834 and 1440 px, light and dark, no horizontal scroll, no hydration warning in the console. Compare with the D3 PNGs and list differences in the PR.
- [ ] **Step 5: Commit** (`feat(fe): landing page with trust score lookup`). The team does not own a domain (`hirelings.xyz` is not purchased, PRD). Choose the host in this task and agree on it with Ancung **before the `v1` deploy**, because the host is only used by Render fallback links (R4) if the Adena test fails; deploying is not part of this task.

### Task W4: Wallet module (fallback only: if the Adena TxLink signing test fails, see R4)

**Files:**
- Create: `apps/fe/src/modules/wallet/` (`adena.ts`, `useWallet.ts`, `useCallMutation.ts`, `mapTxError.ts`, `components/WalletBar.tsx`, `index.ts`)
- Test: `apps/fe/src/modules/wallet/mapTxError.test.ts`, `apps/fe/src/modules/wallet/useWallet.test.tsx`

**Interfaces:**
- Consumes: `env` (W1).
- Produces:
  - `type WalletState = { status: "missing" } | { status: "locked" } | { status: "disconnected" } | { status: "wrongNetwork"; chainId: string } | { status: "ready"; address: string }`; `useWallet(): { state: WalletState; connect(): Promise<void> }`.
  - `useCallMutation()` → mutation taking `{ func: string; args: string[]; sendUgnot: bigint }`, returning `{ txHash: string }`. It refuses to run unless `state.status === "ready"`.
  - `mapTxError(raw: string): string`: `"…hireling: price below minimum…"` → `"Price below minimum."`; person rejected → `"You cancelled the signature."`; anything else → `"The transaction failed. Nothing was sent."`.

- [ ] **Step 1: Check the Adena API** against Adena's current docs and write what you found at the top of `adena.ts`: detection (`window.adena`), `AddEstablish`, `GetAccount` (address and chain id), `SwitchNetwork`, and `DoContract` with a `/vm.m_call` message (`caller`, `send` as `"<n>ugnot"`, `pkg_path`, `func`, `args`). Measure the gas of one real `Vouch` on Onyx with `gnokey` and pin `gasWanted` from it (+ 20 % margin), with the tx hash in the PR.
- [ ] **Step 2: Write the failing tests.**

```ts
expect(mapTxError("... panic: hireling: price below minimum ...")).toBe("Price below minimum.");
expect(mapTxError("hireling: trust score too low")).toBe("Trust score too low.");
expect(mapTxError("rejected by user")).toBe("You cancelled the signature.");
expect(mapTxError("something else")).toBe("The transaction failed. Nothing was sent.");
// useWallet with window.adena undefined -> missing; GetAccount chainId "test5" -> wrongNetwork("test5");
// useCallMutation while wrongNetwork rejects and DoContract is never called
```

- [ ] **Step 3: Run** `bun run test`. Expected: FAIL.
- [ ] **Step 4: Implement** the module. `adena.ts` is the only file that touches `window.adena`; tests replace it with `vi.mock`. Fill the user-rejection text from the real Adena response captured in Step 1.
- [ ] **Step 5: Verify.** Full command.
- [ ] **Step 6: Commit** (`feat(fe): Adena wallet module`).

### Task W5: Paid-action screens (fallback only: if the Adena TxLink signing test fails, see R4)

**Files:**
- Create routes (thin, query params because the export is static): `apps/fe/src/app/register/page.tsx`, `vouch/page.tsx` (`?agent=`), `hire/page.tsx` (`?agent=`), `dispute/page.tsx` (`?job=`)
- Create: `apps/fe/src/modules/registry/` (`components/RegisterForm.tsx`, `schemas/register.schema.ts`, `index.ts`)
- Create: `apps/fe/src/modules/stake/` (`components/VouchForm.tsx`, `schemas/vouch.schema.ts`, `index.ts`)
- Modify: `apps/fe/src/modules/jobs/` (add `components/HireForm.tsx`, `components/DisputeForm.tsx`, `schemas/hire.schema.ts`, `schemas/dispute.schema.ts`)
- Create: `apps/fe/src/lib/bytes.ts` (`utf8Bytes(s: string): number`)
- Test: one `*.schema.test.ts` and one `*Form.test.tsx` per form

**Interfaces:**
- Consumes: `useParams`, `useProfile`, `useJob`, `isGnoAddress` (W2); `useWallet`, `useCallMutation`, `WalletBar` (W4); `parseGnot`, `formatGnot` (W1); frames and copy from D4.
- Produces: schema factories that take `Params` (the limits come from the chain):
  - `registerAgentSchema(p)`, `registerMemberSchema(p)`, `vouchSchema(p)`, `hireSchema(p, capacityLeft: bigint)`, `disputeSchema(p)`.
  - Calls: `RegisterAgent(agent, name, desc, tags)` / `RegisterMember(name, desc)` / `Vouch(target)` / `CreateJob(agent, brief, deadlineDays)` / `OpenDispute(jobID, evidence)`, each with `sendUgnot`.

- [ ] **Step 1: Write the failing schema tests.**

```ts
// hire.schema.test.ts
const s = hireSchema(params, 5_000_000n);
// briefSchema rejects MaxBrief+1 bytes of multibyte text
expect(s.safeParse({ ...ok, brief: "é".repeat(params.maxBrief / 2) + "a" }).success).toBe(false);
expect(s.safeParse({ ...ok, brief: "é".repeat(params.maxBrief / 2) }).success).toBe(true);
expect(s.safeParse({ ...ok, price: "0.01" }).success).toBe(false);   // below MinJobPrice on the test params
expect(s.safeParse({ ...ok, price: "6" }).success).toBe(false);      // above capacity left
expect(s.safeParse({ ...ok, deadlineDays: params.maxDeadline + 1 }).success).toBe(false);
// register.schema.test.ts: name of MaxName+1 bytes rejected; agent "g1nope" rejected
// vouch.schema.test.ts: amount below MinVouch rejected
// dispute.schema.test.ts: deposit = max(price * DisputeDepositBps / 10000, MinDisputeDeposit)
```

- [ ] **Step 2: Write the failing form tests**, per form (wallet and api mocked):
  - leaving a required field shows its error; invalid input blocks submit;
  - submit opens the confirm step showing the amount in GNOT, and nothing is called until it is accepted;
  - accepting calls `useCallMutation` with the exact `func`, `args` and `sendUgnot`;
  - success shows the tx hash and a link to the gnoweb page;
  - `VouchForm` for a target that is not `active` (`inactive`, `banned`, a member or unregistered) shows its state and no form; for `inactive` it says the self-stake is too low;
  - `HireForm` for a `member` or non-`active` profile shows "This profile cannot be hired."; the price limit is `capacityLeft` from the profile; the page carries "Anyone can hire an agent, including its owner. Jobs are not proof of quality.";
  - `DisputeForm` is closed when `now ≥ deliveredAt + DisputeWindow`, when the job is not `delivered`, or when the wallet is not the hirer; the time check runs again at submit.
- [ ] **Step 3: Run** `bun run test`. Expected: FAIL.
- [ ] **Step 4: Implement** the schemas, then the forms from the D4 frames, using `NumberInput` with the `GNOT` suffix, the byte counter from `utf8Bytes`, and `ConfirmDialog`. `RegisterAgent` creates a claim that the agent key accepts with `AcceptRegistration(owner)`; the form says so and never shows a `pending` profile. For `RegisterAgent`, show `MinSelfStake` as the minimum and say that owners with a banned agent need more: the interface has no read for the owner's ban count, so the form cannot compute `RequiredSelfStake` (listed as a gap in the PR; open an `interface-change` issue only if Ancung wants the exact number shown).
- [ ] **Step 5: Verify.** Full command. Then one real tx per form on Onyx from a test account, with each tx hash in the PR. Check every state in Chrome at 390, 834 and 1440 px, light and dark.
- [ ] **Step 6: Commit** one form per commit (`feat(fe): register screen`, …).

### Task W6: Final pass and docs

**Files:**
- Modify: `apps/fe/CLAUDE.md` (commands, routes, data layer, client library and version), `design/CLAUDE.md` (pages, exports)

- [ ] **Step 1: Walk every route** in Chrome at 390, 834 and 1440 px, light and dark. Record a GIF of the landing lookup (and of one paid action if built) for the demo video. List anything not checked.
- [ ] **Step 2: Check `bun run build` output** contains no `console.log`, no test fixtures, and works when served from a subpath-less static host (`bunx serve out`).
- [ ] **Step 3: Update both `CLAUDE.md` files** so the next session can run, test and extend the app without this plan.
- [ ] **Step 4: Commit and open the last PR** with `Closes #6`.
