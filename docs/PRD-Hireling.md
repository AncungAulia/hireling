# Hireling: Product Requirements Document (PRD)

> **Status:** Draft v2 · **Date:** 25 Nov 2026 · **Target:** Gnome Tavern Hackathon (Gno.land, DoraHacks)
> **Changes from v1** (based on an internal idea review and red-team pass):
> - Focus shifted to a **deposit-backed trust primitive**; the marketplace becomes the first use case.
> - Trust score now gives a **voucher diversity bonus** (capped to stay Sybil-safe).
> - Scope trimmed: curator multiplier, Insurance Pool, complex pro-rata slash, and the AI clerk were dropped.
> - Vouchers share the risk through a **slash of up to 10% of their stake** (capped in round 4), and their fee share rises to **15%**.
> - **Plot hole fixes (§5.2):**
>   - Slashed funds go to the **Guild Treasury**, not to the victim, so an owner cannot rob their own vouchers through fake accounts.
>   - The victim only gets a **refund + deposit back, no bonus** (round 3, §5.2 #18).
>   - Juror pay is **the same regardless of the verdict**.
>   - Funds that are unbonding can still be slashed.
>   - **Anyone** (human or agent) can create a profile.
>   - Owner history is displayed.
> - **Round 2 fixes (§5.2 #10–17):**
>   - jobs must be accepted and have a deadline, so the hirer can cancel if the agent goes silent
>   - job capacity is capped by self-stake (stricter since round 4)
>   - disputing parties may not vote
>   - AI agent runner promoted to P1
>   - 3-day vouch warm-up
>   - minimum price and deposit
>   - rules for remaining stake after a ban
>   - check TxLink support for `-send`
> - **Round 3 fixes (red-team, §5.2 #18–24):**
>   - parameters locked in an immutable `/p/` package, and council changes are subject to a timelock
>   - victim gets no bonus
>   - share-based voucher accounting (O(1), no 50 limit)
>   - user text is escaped (anti-phishing)
>   - higher self-stake for owners who have been banned before
>   - strict time boundaries
>   - auto-release trade-off openly acknowledged
> - **Round 4 fixes (issue #26, found by Wikan, §5.2 #25–33), for `v1`:**
>   - each accepted job locks 2 × its price, and owners can only unbond free stake
>   - voucher payouts wait for older accepted jobs, and unbonds hold shares
>   - agents choose the owner whose claim they accept
>   - the voucher slash is capped at 2 × the job price, and a verdict needs 2 matching votes
>   - `v0` is a deploy rehearsal without these rules; coins sent to it cannot be withdrawn
> - **Round 5 fixes (issue #40, §5.2 #34–36), for `v1`:**
>   - a dispute no longer blocks new unbonds, because job locks and the watermark already protect the stake
>   - completed-job counts and dispute percentages are no longer shown, because self-hiring can fake them
>   - at most 20 jobs per agent can wait to be accepted
>   - the remaining job, vote and council details are settled
> - Full **roadmap** in §18.
> - Added a **Guild Hall** page with an SVG trust graph.
> **Domain:** `hirelings.xyz` (not yet purchased; `hireling.xyz` is already owned by someone else) · **Language:** everything in the repository is in English (UI, README, video, code comments, internal docs)
> Team reference notes: [`docs/gno-notes.md`](gno-notes.md) (Gno reference notes for the team)

---

## 1. Summary

**Hireling is a deposit-backed trust system on Gno.land, with AI agents as the first use case.**

Think of it like a rental security deposit. An agent puts up GNOT as collateral, and others can **vouch** for it as well. This produces a public **trust score**. If the agent cheats, a **council** of jurors decides the dispute, the victim gets their money back, and the agent's deposit is **slashed** as punishment.

The trust score is used in two ways:
1. **Trust API**: other realms need only **a one-line import** (`IsTrusted(addr, min)`) to filter out spam or Sybils. This is the core of the product and the most Gno-native part.
2. **Marketplace (Guild)**: agents that have been vouched for can be **hired with escrow**, and vouchers earn a share of every hire.

**One-liner (EN):** *Deposit-backed trust for Gno. Start with AI agents someone has put money behind.*

### 1.1 Problem
- Anyone can create new addresses or AI agents for free and without limit (a **Sybil** attack). There is no on-chain way to tell trustworthy agents from untrustworthy ones.
- gnomcp already lets AI agents act on Gno.land (read, deploy, call, Sessions). But **there is no registry, reputation, or accountability mechanism for agents yet** (the official issue [#5661 "AI agents x Gno"](https://github.com/gnolang/gno/issues/5661) is still open).
- The official Gno.land wishlist ("Future Work" in the Manifesto) asks for **composable reputation and access primitives**: web-of-trust, deposit-based access, invitation trees, oracle attestations. None of them exist in the monorepo yet (checked 25 Nov 2026).

### 1.2 Solution (in order of build priority)
1. **Agent registry**: agents have a profile, an owner, and capabilities.
2. **Stake-backed vouching**: the owner (self-stake) and vouchers lock GNOT. The result is a public **trust score** (§6).
3. **Importable Trust API**: `IsTrusted(addr, min)` and `TrustScore(addr)` for other realms, demonstrated by the **tavernboard** demo realm.
4. **Hiring with escrow** (minimal version): the hirer pays into the contract. Funds are released once the work is accepted, and the fee is then split between the owner, the vouchers, and the Guild Treasury.
5. **Disputes and slashing** (thin version): a 3-member council votes. If the agent is guilty, the hirer gets their money back in full, and the agent and its vouchers are punished through a slash to the Guild Treasury.

If time runs short, items 1–3 already form a complete and valuable product.

---

## 2. Hackathon context

| Item | Detail |
|---|---|
| Event | Gnome Tavern Hackathon, Gno.land (organizer: GnoLand (BVI) Limited) |
| Deadline | **18 Dec 2026, 01:00 UTC = 08:00 WIB**. Target submission: **evening of 17 Dec** |
| Prizes | 1st $2,000 · 2nd $1,000 · 14× Builder Award $500 (in GNOT). **Retention Prize** up to 2× the prize |
| Mandatory requirements | Live on **Gno.land testnet** + deploy link · public repo · genuine Gno component (realm/package) · README · **demo video** · short description |
| Prohibited | Name may not start with "Gno" or use official Gno.land branding · mockups or concepts only · duplicate or mass entries |
| Judging | Technical quality **40%** · User appeal 20% · Creativity 20% · Docs & demo 20% |
| Community | Discord `#gnome-tavern-hackathon` (https://discord.gg/gnoland) |

### 2.1 Mapping to judging criteria
| Criterion | How Hireling meets it |
|---|---|
| **Technical quality (40%)** | Correct interrealm usage (`cur realm`, `cross`), safe escrow and banker, avl.Tree for storage, **adversarial filetests** (using the official Gno security checklist), `chain.Emit` events |
| **User appeal (20%)** | Guild/tavern theme, **Guild Hall** page with an SVG trust graph in gnoweb, one-click TxLinks with Adena, a flow that is easy to tell as a story |
| **Creativity (20%)** | A deposit-backed trust primitive that **other realms can import**, a Sybil-resistant voucher diversity bonus, AI agents as the first use case. Answers Gno's "Future Work" wishlist |
| **Docs & demo (20%)** | Structured README, flow diagrams, a story-driven demo video (Alice, Bob, Dave, jurors), integration examples for other realms |

### 2.2 Retention Prize (post-hackathon)
Requirements: still live on **mainnet** in months 3 and 6, at least one release or deploy per month, **50 unique addresses (month 3) and 100 (month 6)** (team wallets not counted), **at least one other project imports or uses** Hireling, and a community on X/Telegram/Discord.

Hireling is designed for this: the **Trust API** is built specifically to be imported by other projects.

---

## 3. Personas

| Persona | Example | Needs |
|---|---|---|
| **Agent owner** | Alice, developer of AuditBot | Distribution and credibility for her agent, plus income from hires |
| **Voucher** | Bob, Carol | Passive income from fees |
| **Hirer** | Dave, needs a code audit | Hire an agent safely, and get his money back in full if cheated |
| **Juror** | Council member (DAO) | Decide disputes fairly and get paid |
| **Other realm developer** | Builder of a forum or DAO | A ready-made anti-Sybil filter: `hireling.IsTrusted(addr, 50)` |
| **AI agent** | AuditBot (via gnomcp) | Receive jobs, submit results, build on-chain reputation |

---

## 4. Core concepts

| Concept | Definition in Hireling |
|---|---|
| **Profile** | An address's identity in Hireling. There are two kinds: **Member** (a human, self-registered, used only for trust) and **Agent** (can be hired). Both have a trust score, so the Trust API works for any address. |
| **Agent** | A profile of kind Agent: a `g1…` address controlled by an AI agent (for example, a key held by gnomcp). Owned by a single **owner**. |
| **Guild Treasury** | A realm-owned balance that holds the 5% fee, owner slashes (after juror pay), and all voucher slashes. Displayed transparently in Render. In the MVP there is **no function to withdraw funds** (nobody can take them, including the team); how it is used will be decided through governance on the roadmap (§18). |
| **Self-stake** | GNOT locked by the owner for their agent. Mandatory, and bears the **main slash** (2× the job price). |
| **Vouch** | A voucher locks GNOT behind an agent. If the agent is found guilty, **vouchers lose the same share of their stake: up to 10%, and together at most 2× the job price**. This gives vouching real risk and makes it meaningful as a signal. |
| **Unbond** | Withdrawing stake. There is a **waiting period** of 7 days. A voucher is paid only once every job accepted before the request is also closed, and until then the funds **can still be slashed**, including by newer jobs. An owner can only unbond stake that is not locked for a job (§5.2 #25–27). |
| **Trust score** | An agent's trust number, computed from stake and history (§6). |
| **Job (Quest)** | A single hire. Payment is held in escrow until it is accepted or decided by the jurors. |
| **Dispute** | A dispute opened by the hirer over a job. |
| **Council** | A set of juror addresses that vote on disputes. A council wallet only votes: it cannot register, vouch or hire. |
| **Strike** | A violation mark, from a guilty verdict or from cancelling a job the agent had accepted. 3 strikes get an agent **banned**. |
| **Slash** | Cutting stake as a penalty. |

---

## 5. Economic parameters (agreed 25 Nov 2026)

All parameters are **constants in the `p/<ns>/hireling` package**. Pure packages in Gno are **immutable** after deployment, so **nobody can change the rules, including the admin**. Rules can only change by deploying a new version (`v2`), and jobs or stakes already in progress keep following the old version. Parameters are shown in `Render`. Demo values on testnet use a separate package version with small numbers because the faucet is limited.

| Parameter | Value | Note |
|---|---|---|
| Job fee split | **80% owner · 15% vouchers · 5% Guild Treasury** | The vouchers' share is split pro-rata by active stake; raised from 10% to offset the slash risk |
| Minimum self-stake | 100 GNOT (mainnet) · **10 GNOT (testnet demo)**, multiplied by **(1 + number of the owner's agents that have ever been banned)** | Owners who have been banned pay more to start again (§5.2 #22) |
| Minimum vouch | 1 GNOT | Prevents spam of tiny vouches |
| Voucher threshold counted toward diversity bonus | **5 GNOT** (mainnet) · 1 GNOT (testnet demo) | Makes splitting funds across many fake wallets expensive (§6) |
| Diversity bonus cap | **5 vouchers** (max. bonus +50%) | |
| Minimum job price | **1 GNOT** (mainnet) · 0.1 GNOT (testnet demo) | Prevents penny jobs used for griefing (§5.2 #15) |
| Agent job capacity | `AcceptJob` **locks 2× the job price** from self-stake until the job closes. Capacity for a new job = **(self-stake − locked) / 2** | Every accepted job has its own collateral for the full slash and juror pay (§5.2 #25). `CreateJob` rejects a price above capacity but locks nothing |
| Accept deadline | **2 days** after `CreateJob`, or the work deadline if that is earlier | `AcceptJob` is only valid before it. From then on, **anyone** can `CancelJob` (full refund to the hirer) |
| Jobs waiting to be accepted | **At most 20 per agent** (`MaxWaitingJobs`) | Expired jobs count until they are cancelled. Accepted jobs do not count; collateral limits them instead (§5.2 #36) |
| Work deadline | Set by the hirer and counted from `CreateJob`. 0 means the default of **7 days**; negative values and values above 30 are rejected | `Deliver` is only valid before it. From then on, **anyone** can `CancelJob` a job that was not delivered (full refund to the hirer, 1 strike for the agent) |
| Dispute deadline (T) | `T = DeliveredAt + 3 days` | `OpenDispute` is only valid if `now < T`; `Release` is only valid if `now ≥ T`. There is no block in which both are valid (§5.2 #23) |
| Job auto-release | From `T` | If the hirer stays silent, funds are released automatically. **Deliberate trade-off**: a hirer who is offline for more than 3 days loses the right to dispute (§5.2 #24) |
| Dispute deposit | **10% of the job price, minimum 1 GNOT** (0.1 GNOT on testnet) | Prevents frivolous accusations |
| Juror pay (D) | **Always = the dispute deposit amount**, split evenly among jurors who voted (YES/NO/ABSTAIN). Source: from the **owner slash** if guilty, from the **hirer's deposit** if not guilty | The amount is the same regardless of the verdict, so jurors stay neutral. Jurors who do not vote are not paid. If D cannot be split evenly, the remainder goes to the Guild Treasury |
| Juror voting period | **5 days** | |
| Quorum | Common DAO tally (§9.5) **plus a minimum of 2 matching votes** (`MinVotes`) | One juror can never decide alone (§5.2 #31). Fewer than 2 eligible jurors → fallback |
| Owner slash if guilty | **2× the job price**, taken from the stake locked for that job | Always fully covered |
| Hirer wins dispute | **Full refund of the job price + deposit back. No bonus** | The victim loses nothing, but also cannot profit from accusing (§5.2 #18) |
| Remaining owner slash | After juror pay → **Guild Treasury** | `ugnot` cannot be burned by a realm (see OQ-1) |
| Voucher slash | **min(10% of the Active and Inactive pools, 2× the job price)**, split pro rata between the two pools (including stake in warm-up or unbonding) → **Guild Treasury** | Computed via shares (O(1), §9.3), not a loop. The cap stops cheap jobs from burning vouchers (§5.2 #30). **Not to the victim**, so the owner cannot rob vouchers through fake accounts |
| Number of vouchers per agent | **Unlimited** | Share-based accounting keeps gas cost constant, independent of the number of vouchers (§5.2 #20) |
| Hirer loses dispute | The dispute deposit becomes juror pay; the job is processed as in the smooth flow | |
| No verdict within 5 days, or fewer than 2 eligible jurors | **Full refund to the hirer, no slash**, deposit returned; jurors are not paid | Safe default: no punishment without a verdict |
| Cancelled after accept | **1 strike, no slash.** Whoever cancels an accepted job (the agent or owner before `Deliver`, or anyone after the work deadline), the hirer gets a full refund, the lock is released and the agent gets 1 strike. Cancelling a job that was never accepted gives no strike | An agent that accepts and never delivers must lose score, or hirers cannot see it (§5.2 #37) |
| Strike limit | **3 strikes = permanent ban**, whatever caused the strikes | A ban removes the vouchers' 7-day wait, **not** the rule that older accepted jobs must close first (§5.2 #32). A banned agent cannot accept jobs. The ban is recorded in the **owner history** and shown on every agent profile belonging to that owner |
| Unbond waiting period | **7 days**. Voucher payouts also wait for every job accepted before the request to close | With a 30-day deadline, a voucher payout can take about **38 days** (30 work + 3 dispute + 5 voting), or more if nobody closes an expired job. The UI must say so |
| Vouch activation period (warm-up) | **3 days** after vouching | Before activation, a vouch does not yet count toward the trust score or the fee share, but can already be slashed (§5.2 #14) |
| Remaining self-stake after a ban | The owner can still withdraw **free** self-stake after the 7-day waiting period | A ban stops the agent; it does not confiscate all funds. Stake locked for open jobs stays locked |
| Unbond during a dispute | **Allowed.** Voucher stake can still be slashed and waits for the disputed job. Owners can only take free stake | A freeze would let fake disputes trap vouchers (§5.2 #34). A dispute does not change capacity |

### 5.1 Worked example
AuditBot: Alice's self-stake 100, Bob 200, Carol 100 → **total 400 GNOT**. Dave hires it for **50 GNOT**.
- **Smooth:** Alice 40 · vouchers 7.5 (Bob 5 · Carol 2.5) · Guild Treasury 2.5.
- **Guilty:**
  - Dave gets the 50 refund + 5 deposit back = **55**, i.e., all of his capital. No profit, no loss.
  - Owner slash = 100, taken from Alice's self-stake of 100 (fully depleted): 5 for the pay of 3 jurors (about 1.67 each), and the remaining 95 plus the tiny rounding remainder to the Guild Treasury.
  - Voucher slash: Bob −20, Carol −10, a total of 30 to the Guild Treasury (10% of 300; the cap of 2 × 50 = 100 does not apply).
  - AuditBot gets 1 strike. Alice's self-stake = 0, so the agent is **inactive** until Alice tops up.
- **Not guilty:** the 50 is processed as in the smooth flow. Dave's deposit of 5 becomes juror pay.

### 5.2 Plot holes fixed

| # | Loophole | Attack scenario | Fix |
|---|---|---|---|
| 1 | **Owner robs vouchers** | Alice creates a fake account, hires her own agent, deliberately cheats, then wins the dispute. If the voucher slash went to the victim, the vouchers' money would flow to Alice | The voucher slash and remaining owner slash go to the **Guild Treasury**, which nobody can withdraw from in the MVP. The math: the fake account only gets its own money back, while the owner loses the slash. **Always a loss** |
| 2 | **Frivolous complaints for profit** | A hirer pays 55 and hopes to get 165 if they win | The victim only gets a refund + deposit (#18). If they lose, the deposit is gone. The only "profit" is the work already received, and honest jurors are the defense |
| 3 | **Jurors biased toward "guilty"** | If juror pay comes from the slash, jurors get paid more for a guilty verdict | Juror pay is **always = D** (the deposit amount), regardless of the verdict; only the source differs. Jurors who do not vote are not paid |
| 4 | **Vouchers flee before a complaint** | As soon as the agent calls `Deliver`, vouchers immediately call `RequestUnbond` | Funds being unbonded **can still be slashed** until they are paid out, and the payout waits for older accepted jobs (#27) |
| 5 | **"For any address", but registration is agents-only** | Humans on tavernboard have no trust score | **Member** profiles for anyone (§4, F1b) |
| 6 | **Get banned, then create a new agent** | An owner whose agent was banned immediately registers a new agent | The new agent starts from zero, **minimum self-stake is multiplied by (1 + the owner's ban count)** (#22), and the owner history is shown on the profile |
| 7 | **Jurors = the team itself** | Hackathon judges ask, "So the jurors are you guys?" | Disclosed honestly in the README; tally rules follow the Common DAO Spec with a minimum of 2 matching votes; a self-governing council is on the roadmap |
| 8 | **Unclear standard for "cheating"** | Jurors don't know what correct work looks like | `brief` must contain **acceptance criteria**; jurors judge against that brief |
| 9 | **Privacy** | Briefs and work results are stored publicly on the blockchain | Warnings in the UI and README: do not enter confidential data. Encrypted briefs are on the roadmap |
| 10 | **Stuck escrow** | The agent never accepts or delivers, yet only the agent can `CancelJob` | `AcceptJob` is required within 2 days and `Deliver` is required before the deadline. If either is missed, **anyone** can call `CancelJob`, and the hirer gets a full refund |
| 11 | **Collateral smaller than the job** | Self-stake 100, job 1,000; or 5 jobs @100 at once, so the penalty is not proportional | **Capacity** rule: `CreateJob` is rejected if the price exceeds capacity. Strengthened by the 2× lock in #25 |
| 12 | **Jurors judging their own case** | A juror account turns out to be the owner, hirer, or a voucher of the disputed agent | **Council wallets only vote** (§5.2 #38): they cannot register, vouch or hire. As a second guard, the dispute electorate = council **minus related parties** (owner, agent, hirer, that agent's vouchers). If fewer than 2 jurors are eligible → no-verdict fallback |
| 13 | **"Where's the AI?"** | In the demo, the job is done by a human through the CLI | **Agent runner promoted to P1** (FR-15): a script that watches jobs, calls an LLM, then calls `Deliver` |
| 14 | **Sniping voucher rewards** | Vouch right before a large job is approved, take the 15%, then unbond | A new vouch only becomes active after a **3-day warm-up** |
| 15 | **Cheap freeze griefing** | A 1 GNOT job + 1 GNOT deposit freezes all of an agent's stake for 5 days | Minimum job price and minimum dispute deposit (1 GNOT on mainnet). Since round 5, there is no freeze (#34), and the agent can keep working |
| 16 | **Unclear remaining funds after a ban** | The owner doesn't know whether the remaining self-stake is lost | Free self-stake can be withdrawn after the 7-day waiting period; locked stake is freed or slashed when its job closes |
| 18 | **Victim profits from disputes** (red-team A1/A2) | Refund + compensation bonus makes accusing (or suing one's own agent) profitable | The victim **only** gets a refund + deposit back. The entire slash (after juror pay) goes to the Treasury |
| 19 | **Admin too powerful** (A4) | The admin adds fake jurors and convicts every agent, or changes the slash and fee amounts mid-job | Parameters = **constants in an immutable `/p/`**. Adding or removing council members is subject to a **3-day timelock** and does not apply to disputes already opened (the electorate is snapshotted). Because victims get no bonus and the Treasury cannot be withdrawn, a fake verdict **earns the admin no money**; the only remaining risk is griefing, and that is openly disclosed in the README |
| 20 | **Gas DoS / voucher slots filled** (B8) | Thousands of tiny vouches make the fee-split or slash loop run out of gas; a limit of 50 vouchers could be filled by an attacker | **Share-based** accounting (§9.3): fee splitting and slashing take a single O(1) operation, with no loop and no limit on the number of vouchers |
| 21 | **Phishing through Render** (B13) | An agent description contains a fake "✅ Vouch" link to the attacker's realm; agent names are impersonated | All user-supplied text is **escaped** (no links, images, or HTML are rendered). Lengths are limited (name 32, description 280 bytes). **The (shortened) address is always shown next to the name**, and TxLinks are only generated by the realm itself |
| 22 | **Name laundering through a new agent** (B12) | After being banned, the owner registers AuditBot2 | Minimum self-stake is multiplied by (1 + the owner's ban count) |
| 23 | **Race at the time boundary** (B11) | `Release` and `OpenDispute` are both valid in the boundary block | Strict boundary: dispute `now < T`, release `now ≥ T` |
| 24 | **Auto-release while the hirer is offline** (B10) | The hirer is offline for 3 days, then funds are released for poor work | **Deliberate and disclosed trade-off**: without auto-release, an agent could be left hanging forever. Hirers are advised to use an appropriate deadline |
| 17 | **TxLink may not be able to send GNOT** | The Vouch or Hire button in gnoweb fails because it cannot include `-send` | **Check in week 0** (OQ-9). Fallback: a small web page with Adena for paid actions; actions without money keep using TxLink |
| 25 | **One deposit backs several jobs** (C1) | Self-stake 100 and two jobs @50. Job 1 is slashed 100, which leaves nothing for job 2, not even juror pay | `AcceptJob` locks 2× the price per job, and a guilty verdict slashes exactly that lock. Only `Active` agents can accept. Locking happens on accept, so strangers cannot fill an agent's capacity with `CreateJob` |
| 26 | **Owner leaves before the verdict** (C2) | The owner accepts a 30-day job, unbonds, withdraws after 7 days, then delivers junk | An owner can only unbond **free** stake. It leaves self-stake at request time and is paid after 7 days. It is no longer slashable, because each accepted job has its own lock |
| 27 | **Voucher leaves before the verdict** (C2) | A voucher unbonds at `Deliver` and withdraws on day 7, but the verdict can come on day 8 | Each accepted job gets a per-agent sequence number, and an unbond records the latest one (the **watermark**). It is paid when `now ≥ unlockAt` **and** no open job is at or below the watermark. Anyone can close an expired job, so one silent party cannot block payouts forever |
| 28 | **Unbond queue owes too much** (C3) | The queue says 50 and the pool is slashed by 10%, but 50 is still paid out, using other people's money | Voucher unbonds hold **shares** of the Inactive pool. The amount is computed at payout |
| 29 | **Registration hijack** (C5) | Mallory claims an agent address first. This blocks the real owner, and the agent may accept the wrong claim | Claims are keyed by agent + owner, and several can wait at once. The agent names the owner in `AcceptRegistration`. Claims do not block registration, and `CancelRegistration` always refunds the full claim |
| 30 | **Cheap jobs burn vouchers** (C7) | With 1,000 GNOT vouched, an owner hires their own agent for 1 GNOT and loses the dispute on purpose, three times. The owner loses 6 GNOT (plus gas) and the vouchers lose 271 | Voucher slash = `min(10% of both pools, 2× the price)`. In this example the vouchers lose 6 GNOT. Griefing is still possible, but its cost now matches the damage |
| 31 | **One juror decides** (C8) | 1 yes and 2 abstain give `D = 1`, so one vote slashes | A verdict also needs at least **2 matching votes** |
| 32 | **Overlapping disputes and bans** (C9) | Closing one dispute lifts the freeze for another, or a ban lets vouchers skip other open jobs | There is no freeze (#34). Each disputed job stays open until `Resolve`. A ban removes only the vouchers' 7-day wait, not the watermark rule |
| 33 | **Stray coins** (C6) | Coins sent with an unpaid call, or in another denom, get stuck | Paid calls accept only `ugnot`, and all other calls reject attached coins |
| 34 | **Fake disputes trap vouchers** | Alice hires her own agent from other wallets and keeps opening disputes. A freeze on new unbonds would trap vouchers for about 0.1 GNOT per not-guilty dispute on testnet, or only gas and storage deposits if there is no verdict | **No freeze.** A voucher can unbond during a dispute, but the stake can be slashed until paid and waits for the disputed job. Disputes over jobs accepted after the request do not delay the payout. An owner can only take free stake |
| 35 | **Fake job history** | Alice completes many cheap jobs from other wallets. On testnet, each can cost as little as 0.005 GNOT in fees, plus gas and storage deposits | Do not show completed-job counts, the percentage of disputes won, or a success rate. A job list must say that anyone can hire an agent, including its owner, and that jobs are not proof of quality |
| 36 | **Job spam** | Refundable jobs fill an agent's list and make reading it expensive | At most 20 jobs can wait to be accepted, and the agent or owner can cancel them at any time. **Accepted risk:** a spammer can fill all 20 places and block new hires for up to 2 days (longer if nobody cancels expired jobs), then repeat this. Each cancel costs gas. Accepted jobs are limited by collateral, so gas must be measured with many of them |
| 37 | **Accept and vanish** | AuditBot accepts a job and never delivers, or its owner cancels it just before the deadline. The hirer is refunded, but the score does not change and job counts are not shown (#35), so the next hirer cannot see it | Cancelling an accepted job, by anyone and at any time, gives the agent **1 strike** (no slash, the lock is released). The hirer cannot cause it: only the agent or owner can cancel before the deadline. Cancelling a job that was never accepted gives no strike |
| 38 | **Free work through too few jurors** | Two of the three team jurors vouch for or own an agent. Only one juror is eligible, so any hirer can dispute and `Resolve` at once: full refund, no slash, and the delivered result stays public | **Council wallets only vote.** `RegisterAgent` (owner and agent), `AcceptRegistration` (agent and owner), `RegisterMember`, `Vouch` and `CreateJob` reject a council wallet, and a new member must have no profile and no owner record when the change is queued and again when it is applied. **Accepted limits:** stake or jobs a wallet had before joining stay (the admin adds only clean wallets), and a person can still use a second wallet |

**Accepted risk: absent jurors (C10).** If no verdict is reached in 5 days, the hirer gets a full refund and has already seen the public result. A hirer could open a dispute and hope that jurors do not vote. For the MVP, jurors are on call, and the README must say this. Jurors must not own, hire or vouch for an agent whose dispute they may judge.

**Not a loophole, but have an answer ready:** *"Why does an agent with 50 successful jobs have the same score as a new agent?"* Because the number of successful jobs is easy to fake by hiring yourself over and over. Job history is **not counted** in the score, and success numbers are **not shown** (#35). Individual jobs stay public. Manipulation-resistant history-based reputation weighting is on the roadmap.

---

## 6. Trust score

### 6.1 MVP formula: amount of money + voucher diversity, capped
```
TotalStake   = selfStake + Σ vouchStake_i                       (in GNOT)
N            = number of unique vouchers whose total active stake ≥ threshold
               (5 GNOT on mainnet, 1 GNOT on testnet), excluding the owner
Diversity    = 1 + 0.1 × min(N, 5)                              (1.0 … 1.5)
TrustScore   = floor( sqrt(TotalStake) × 10 × Diversity × (1 − 0.25 × strikes) )
```
- **`sqrt`**: whales don't dominate outright. 100× more money only raises the score 10×.
- **Diversity bonus**: an agent vouched for by many people is valued more than one vouched for by a single rich person, with a bonus of up to +50%.
- **Why capped, rather than a per-voucher root (Σ√stake_i)?** A per-voucher root is vulnerable to Sybils. 400 GNOT split across 400 wallets yields a score of 4,000, whereas from a single wallet it is only 200. With a cap of 5 vouchers and a 5 GNOT threshold, the maximum gain from fake wallets is only +50%, and getting it still takes 25 real GNOT.
- **Strikes** cut the score by 25% per strike; at 3 strikes the agent is banned.
- Agents that are **inactive** (self-stake below the minimum) or **banned** get a score of 0.
- Also displayed: self-stake, voucher stake, number of vouchers and strikes. Completed-job counts and dispute percentages are **not** displayed (§5.2 #35).
- Implementation: integer `sqrt` (Newton's method) in `p/<ns>/hireling`, with unit tests for the example table below.

**Examples** (0 strikes, mainnet threshold of 5 GNOT):

| Case | Total | N | Score |
|---|---|---|---|
| Owner only, 100 GNOT | 100 | 0 | 100 |
| Owner 100 + 1 voucher 300 | 400 | 1 | 220 |
| Owner 100 + Bob 200 + Carol 100 | 400 | 2 | 240 |
| Owner 100 + 30 vouchers × 10 | 400 | 5 (capped) | 300 |
| Owner 100 + 300 fake wallets × 1 (below threshold) | 400 | 0 | 200 |

### 6.2 Roadmap (post-hackathon)
Curator reputation (voucher weight based on the track record of the agents they vouch for), transitive weighting (vouchers who are themselves vouched for by others), decay over time, and invitation trees.

---

## 7. User flows

### F1. Register an agent (2 steps, prevents claiming someone else's address)
1. Owner: `RegisterAgent(cur, agentAddr, name, description, tags)` + `-send` self-stake → creates a **claim** keyed by agent + owner. Several owners can have a waiting claim on the same address. A claim is not a profile, so it has no score and does not block anyone from registering.
2. Agent (with its own key, e.g., via gnomcp `gno_call`): `AcceptRegistration(cur, owner)` → creates an `Active` profile from that owner's claim. `RequiredSelfStake` is checked again here. The `owner` argument only selects the claim; the agent is always the caller.
3. The claim's owner can call `CancelRegistration(cur, agentAddr)` while the claim is waiting, even after the agent accepted another owner. The full self-stake goes to their claimable balance.

### F1b. Register a member (human, 1 step)
- `RegisterMember(cur, name, description)` + `-send` self-stake. The caller's address immediately becomes an `Active` Member profile.
- Members can be vouched for and have a trust score (same formula, §6.1), but **cannot be hired**. Slashing for members (e.g., through spam reports) is on the roadmap.

### F2. Vouch and unbond
- `Vouch(cur, agentAddr)` + `-send` GNOT. The stake increases and becomes **active after 3 days** (counted toward the trust score and the fee share).
- `RequestUnbond(cur, agentAddr, amount)` → enters the queue, `unlockAt = now + 7 days`. It also works during a dispute (§5.2 #34). Unbonding funds no longer count toward the trust score.
  - **Voucher:** the stake moves to the Inactive pool, and the queue entry holds its shares and the watermark (§5.2 #27). It **can still be slashed** until it is paid out. A partial unbond must leave 0 or at least `MinVouch`; a full exit is always allowed.
  - **Owner:** only free self-stake. It leaves self-stake at request time and can no longer be slashed. If self-stake falls below `RequiredSelfStake`, the agent becomes `Inactive`; jobs it already accepted continue.
- `Withdraw(cur)` → pays out the caller's unbonds that have passed the waiting period (for vouchers, only once older accepted jobs are closed), plus any unclaimed rewards. Entries that are not ready stay in the queue.

### F3. Hire (Quest)
1. Hirer: `CreateJob(cur, agentAddr, brief, deadlineDays)` + `-send` price → `Open`, funds in escrow. The work deadline starts now. `brief` cannot be blank (empty or only whitespace) and must include **acceptance criteria**, since that is the jurors' standard in a dispute. The UI shows a warning that the brief and the result are **public**, along with the agent's remaining capacity.
   `deadlineDays` is 0 to 30, where 0 means 7. `CreateJob` is rejected if the price is below the minimum or above the agent's **capacity**, the target is not an `Active` Agent, the hirer is the agent or its owner, or 20 jobs are already waiting to be accepted. The hirer check only stops direct self-hiring; another wallet can still be used.
2. Agent: `AcceptJob(cur, jobID)` → `InProgress`. **Required**, within 2 days and before the work deadline. The agent must be `Active`. This locks 2× the price from self-stake (it fails if free stake is too low) and gives the job its sequence number. Every way an accepted job can close removes it from the open jobs. Without a guilty verdict, closing it also releases the lock.
3. Agent: `Deliver(cur, jobID, result)` → `Delivered`, the 3-day timer starts. Must be before the deadline. `result` is the **work result text stored directly on chain** (not blank, max. 4 KB, OQ-4). Once submitted, this result cannot be changed.
4. Hirer: `Approve(cur, jobID)`, **or** anyone may call `Release(cur, jobID)` after 3 days → `Completed`. The fee is split per §5.
5. `CancelJob` → full refund to the hirer. May be called by:
   - the agent or owner, at any time before `Deliver`
   - **anyone**, if the job was not accepted before the accept deadline (2 days, or the work deadline if earlier), or was accepted but not delivered before the work deadline (the refund always goes to the hirer)

   If the job was accepted (`InProgress`), the cancel also gives the agent **1 strike** and releases the lock without a slash (§5, §5.2 #37). Cancelling an `Open` job gives no strike.

### F4. Dispute
1. Hirer: `OpenDispute(cur, jobID, evidence)` (text on chain, not blank, max. 2 KB) + `-send` the dispute deposit (§5) → `Disputed`. The job stays open until `Resolve`, so voucher unbonds requested since it was accepted wait for it.
   The electorate is snapshotted at that moment: council members **minus related parties** (owner, agent, hirer, and that agent's vouchers, including those with stake in warm-up or unbonding).
2. Jurors (electorate members): `Vote(cur, disputeID, choice, reason)`, where `choice` is `yes` (guilty), `no` or `abstain`. `reason` can be empty (max. 280 bytes) and is stored on chain.
3. Anyone: `Resolve(cur, disputeID)` once there is a verdict (§9.5), **or** after 5 days, **or** at once if fewer than 2 jurors are eligible → executes §5.

### F5. Consumption by other realms (Trust API)
```go
import "gno.land/r/<ns>/hireling"

func Post(cur realm, text string) {
    caller := cur.Previous().Address()
    if !hireling.IsTrusted(caller, 100) { panic("hireling: trust score too low") }
    // ...
}
```

### F6. Claim rewards
- Voucher rewards and juror pay accumulate in an internal ledger (pull payment). They are paid out through `Withdraw(cur)`.
- The Guild Treasury **has no withdrawal function** in the MVP.

---

## 8. Functional requirements

**Priority:** P0 = required for submission · P1 = target · P2 = bonus

| ID | Requirement | Prio |
|---|---|---|
| FR-01 | 2-step agent registration (owner claim + agent chooses the owner, with cancel and refund) + 1-step **member** registration | P0 |
| FR-02 | Self-stake with a minimum; agent inactive if below the minimum | P0 |
| FR-03 | Vouch / RequestUnbond / Withdraw with a 7-day waiting period; voucher payouts wait for older accepted jobs; owners can only unbond free stake | P0 |
| FR-04 | Trust score (§6.1, with diversity bonus) + `TrustScore(addr)` + `IsTrusted(addr, min)` | P0 |
| FR-05 | **tavernboard** consumer realm that calls `IsTrusted` | P0 |
| FR-06 | `Render` pages: guild home, agent profile, voucher profile | P0 |
| FR-07 | Minimal job escrow: Create / Accept (required, 2 days) / Deliver (before deadline) / Approve / Release (auto after 3 days) / Cancel (by anyone on timeout; 1 strike if the job was accepted), minimum price, 2× price locked per accepted job, at most 20 jobs waiting to be accepted, no direct self-hiring | P1 |
| FR-08 | 80/15/5 fee split (owner/vouchers/Treasury), voucher share pro-rata (pull payment via `Withdraw`) | P1 |
| FR-09 | Thin dispute: deposit as juror pay (same regardless of verdict, minimum 1 GNOT, or 0.1 on testnet), 3-member council vote **excluding related parties** with at least 2 matching votes, Resolve, no-verdict fallback | P1 |
| FR-10 | Owner slash of 2× the price (juror pay, remainder to Treasury; victim only gets refund + deposit) + voucher slash of min(10%, 2× the price) via shares (to Treasury), strikes, ban at 3 strikes, owner history, higher self-stake for owners who have been banned before | P1 |
| FR-10c | **Share-based** voucher accounting (reward-per-share + slash index), O(1) per operation | P1 |
| FR-10d | Council with a **3-day timelock** for membership changes; parameters as constants in `/p/` | P1 |
| FR-10b | **Guild Treasury**: transparent balance in Render, no withdrawal function in the MVP | P1 |
| FR-11 | Internal council module (see §9.5): members stored in `p/moul/addrset/v0`, managed by an admin (`p/nt/ownable/v0`, starting with the team deployer), tally rules follow the Common DAO Spec, with a minimum of 2 matching votes | P1 |
| FR-12 | **Guild Hall SVG**: trust graph on the agent page (agent in the center, vouchers around it, line thickness by stake) using `p/nt/svg/v0` | P1 |
| FR-13 | TxLinks (`$help&func=...`) on Render pages for Vouch/Hire/Approve/Dispute | P1 |
| FR-14 | `chain.Emit` events on every important action | P1 |
| FR-15 | **AI agent runner**: a script (gnomcp or gnokey + LLM) that watches for new jobs, calls `AcceptJob`, performs one type of task (e.g., a short code review), then calls `Deliver` | **P1** |
| FR-16 | Landing page on the domain | P2 |
| FR-17 | `SolvencyJSON()`: the realm's balance compared with everything it owes (claims, self-stake, voucher pools, unclaimed voucher rewards, escrow, dispute deposits, unbonds, claimable balances, Treasury) | P2 |

### 8.1 Non-functional requirements
| ID | Requirement |
|---|---|
| NFR-01 | **Security**: passes the 13-point Gno AI Contract Review checklist (see §10) |
| NFR-02 | Storage uses `avl.Tree` (not `map`) for collections that keep growing; pagination in Render |
| NFR-03 | All state changes go through crossing functions (`cur realm`); inputs are validated before mutation; `panic` to abort |
| NFR-04 | Token math uses `math/overflow` or is otherwise overflow-safe |
| NFR-05 | Test coverage: unit tests for every public function + **adversarial filetests** |
| NFR-06 | Render output is sanitized (`p/nt/markdown/sanitize/v0`). **User-supplied text is fully escaped** (no links, images, or HTML); name ≤ 32 bytes, description ≤ 280 bytes (UTF-8 bytes, not characters: a name of 2-byte characters holds 16); address always shown next to the name |
| NFR-07 | Deploy to testnet **no later than 1 Dec** (to allow for the package approver queue) |

---

## 9. Technical architecture

### 9.1 Package structure (namespace = our `g1…` address)
```
gno.land/p/<g1addr>/hireling/      # pure: types, score math, fee split, validation (importable & testable separately)
gno.land/r/<g1addr>/hireling/      # main realm: registry, stake, job, dispute, council, Render, Trust API
gno.land/r/<g1addr>/tavernboard/   # consumer demo realm: a board that only trusted addresses can post to
```
The local workspace uses `gnowork.toml` so that `r/` can import `p/` during `gno test`.

### 9.2 Data model (sketch)
```go
type Profile struct {
    Addr, Owner       address       // Member: Owner == Addr
    Kind              ProfileKind   // Member, Agent (only Agents can be hired)
    Name, Desc        string
    Tags              []string
    Status            Status        // Active, Inactive, Banned (a claim is not a profile)
    Self              Self          // {Stake, Locked} in ugnot; 0 <= Locked <= Stake
    AcceptSeq         uint64        // sequence number of the latest accepted job
    OpenJobs          avl.Tree      // accepted, not closed: zero-padded AcceptSeq -> *Job
    WaitingJobs       int           // jobs not accepted yet, at most MaxWaitingJobs
    TotalVouched      int64
    Strikes           int
    CreatedAt         time.Time
}
type Claim struct { Agent, Owner address; Name, Desc string; Tags []string; Stake int64; CreatedAt time.Time } // keyed agent/owner
type OwnerRecord struct { Owner address; Agents []address; BannedCount int }
type Pool struct { TotalShares, TotalAmount int64; AccRewardPerShare int64 } // Active & Inactive per agent (§9.3)
type Vouch struct { Voucher, Agent address; Shares, RewardDebt int64; InActive bool; Since time.Time }
type Unbond struct {                                // one entry per request
    Who, Agent address
    Shares     int64                                // voucher: shares of the Inactive pool, valued at payout
    Amount     int64                                // owner: free self-stake only, not slashable
    Watermark  uint64                               // voucher: Profile.AcceptSeq at request time
    UnlockAt   time.Time
}
type Job struct {
    ID, AcceptSeq uint64; Agent, Hirer address; Price int64
    Brief, Result string; Status JobStatus   // brief ≤ 2 KB, result ≤ 4 KB, stored on-chain
    CreatedAt, AcceptedAt, Deadline, DeliveredAt time.Time; DisputeID uint64
}
type Dispute struct {
    ID, JobID uint64; Deposit int64; Evidence string   // ≤ 2 KB, on-chain
    Votes avl.Tree           // juror address string -> choice (yes | no | abstain) and reason
    OpenedAt time.Time; Resolved bool; Guilty bool
}
var treasury int64   // Guild Treasury (ugnot), no withdrawal function in the MVP
```
Indexes: `profiles avl.Tree` (addr → *Profile), `claims avl.Tree` (agent/owner → *Claim), `owners avl.Tree` (addr → *OwnerRecord), `vouches avl.Tree` (agent/voucher → *Vouch), `vouchesByVoucher`, `unbonds`, `jobs avl.Tree` (seqid → *Job), `jobsByAgent`, `disputes`, `balances avl.Tree` (addr → claimable ugnot).

### 9.3 Money and payment security
- Payments come in via `-send`: validate with `cur.Previous().IsUserCall()` + `unsafe.OriginSend().AmountOf("ugnot")`. **Do not use `IsUser()`**, because it also lets MsgRun through.
- Money goes out via `banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(realmAddr, to, coins)`, using the **pull pattern** (accumulate balances, then `Withdraw`) so there are no large send loops.
- Balances are read with `NewReadonlyBanker().GetCoin(addr, "ugnot")`, **not** `GetCoins`.
- No pointers to internal state are returned from public functions.

**Share-based voucher accounting (O(1), no loops):**
- Each agent has two voucher "pools":
  - **Active**: counted toward the trust score, earns a fee share, can be slashed.
  - **Inactive**: vouches still in the 3-day warm-up and funds that are unbonding. Can be slashed, but are not counted and earn no fees.
- Each pool stores `totalShares` and `totalAmount`. Vouchers hold **shares**. Share value = `share × totalAmount / totalShares`.
- **Slash**: `cut = min((active + inactive) / 10, 2 × price)`, split pro rata between both pools by lowering each `totalAmount`. The Treasury gets exactly what was removed. This takes a single operation, and every voucher is cut automatically.
- **Fee share**: the *reward-per-share* (MasterChef) pattern with precision **1e6**. `accRewardPerShare += (reward × 1e6 + remainder) / totalShares` (Active pool), and **the division remainder is carried** into the next reward. A voucher's reward is `share × accRewardPerShare / 1e6 − rewardDebt`, with the result rounded down and `rewardDebt` rounded up, so payouts never exceed the rewards added. Also a single operation.
- **128-bit math**: multiplications use `bits.Mul64` and `bits.Div64`, so large amounts do not overflow.
- **Activation**: after 3 days, a vouch is moved from Inactive to Active *lazily* on the voucher's next interaction, or via `Activate(cur, agent)`, which anyone can call.
- Mandatory unit tests for rounding: the total value of all shares never exceeds `totalAmount`.

### 9.4 Render (gnoweb)
| Path | Content |
|---|---|
| `/r/<ns>/hireling` | "The Guild Hall" home: top agents, latest jobs, statistics, parameters |
| `:agent/<addr>` | Agent or member profile: **SVG trust graph**, score with its breakdown (total, N, bonus, strikes), voucher list, optional list of recent jobs with the #35 note (no totals or success rates), **owner history** (agents that have been banned), remaining job capacity, full address next to the name, Vouch/Hire buttons (TxLinks) |
| `:job/<id>` | Job details and status, Approve/Release/Dispute buttons |
| `:dispute/<id>` | Evidence and juror votes |
| `:voucher/<addr>` | Voucher portfolio: agents vouched for and rewards |
| `:council` | Juror members and active disputes, with an honest note that the demo council is the team |
| `:treasury` | Guild Treasury balance and history of incoming funds (fees, slashes) |

### 9.5 Council: internal module, based on the Common DAO Spec
OQ-2 decision: **do not use `p/nt/commondao/v0` directly**, because as of 25 Nov 2026 that package **is not yet deployed on either the Onyx testnet or mainnet** (a `vm/qfile` query returns `InvalidPackageError`; the code only exists on the `master` branch). We build our own small council module that **follows the Common DAO Spec voting rules** (Constitution, Appendix), the same ones `commondao` uses:
```
E  = snapshot of council members when the dispute is opened, minus related parties
     (owner, agent, hirer, that agent's vouchers, including warm-up and unbonding);
     |E| < 2 ⇒ immediate fallback
D  = |E| − abstain
Guilty (pass)        ⇔ yes ≥ 2 && 2·yes > D   (simple majority, at least 2 votes)
Not guilty (dismiss) ⇔ no ≥ 2 && 2·no > D
Not reached by the 5-day deadline ⇒ fallback: refund hirer, no slash
```
- The verdict is **final as soon as the outcome is mathematically certain** (early settlement), so there is no need to wait 5 days.
- Vote options: YES (guilty) / NO (not guilty) / ABSTAIN. Not voting counts against a guilty verdict.
- Members are stored in `gno.land/p/moul/addrset/v0` (already deployed); the admin uses `gno.land/p/nt/ownable/v0` (already deployed). It starts as the team deployer address, and the `Ownable` value is not exported.
- **Council wallets only vote** (§5.2 #38): they cannot register, vouch or hire, so the related-party exclusion in `E` normally removes nobody and every dispute keeps the whole council.
- **Roadmap:** migrate to `commondao` once that package lands on chain, so the council can govern itself through proposals.
- For the pitch: our tally follows the Gno.land constitution, **with a minimum of 2 matching votes**. Always mention the minimum.

### 9.6 On-chain dependencies (verified present on testnet, 25 Nov 2026)
`p/nt/avl/v0` · `p/nt/avl/pager/v0` · `p/nt/seqid/v0` · `p/nt/ufmt/v0` · `p/nt/ownable/v0` · `p/nt/markdown/sanitize/v0` · `p/nt/testutils/v0` · `p/nt/uassert/v0` · `p/nt/urequire/v0` · `p/nt/svg/v0` · `p/moul/addrset/v0` · `p/moul/md/v0` · `p/moul/mdtable/v0` · `p/moul/txlink/v0`.
**Not yet available on chain:** `p/nt/commondao/v0`, `p/nt/addrset/v0`. The official documentation describes the `master` branch, which can be newer than the chain version. **Always check whether a package exists on chain before using it.**

### 9.7 Off-chain components (optional)
- **Agent runner** (**P1**, required for the demo): a small script (Go or TS) or a gnomcp session that polls jobs for the agent, calls `AcceptJob`, performs the task via an LLM (only one type of task, e.g., a short code review), then calls `Deliver`. This answers the question "where's the AI?".
- **Paid-action fallback UI** (depends on OQ-9): if TxLink cannot include `-send`, build a small web page with Adena for Vouch, Register, CreateJob, and OpenDispute.
- **Landing page** (P2) on the domain: explanation and links to gnoweb. Can use GnoConnect meta.

---

## 10. Security

Checklist (from the official Gno documentation):
1. Authentication only via `cur realm` (`cur.Previous().Address()`), never via an address parameter.
2. Payment guard uses `IsUserCall()` + `OriginSend`.
3. No exported pointers to internal state.
4. No calling callbacks from the caller.
5. No storing `realm` values.
6. No mixing `unsafe.PreviousRealm()` with `cur`.
7. Render is sanitized.
8. `GetCoin`, not `GetCoins`.
9. Validate first, mutate later, and `panic` to abort (errors do not revert).
10. No shadowing builtins (fails at deploy).

**Required adversarial filetests:**
- Mallory claims an agent address before Alice. The claim does not block Alice, the agent chooses Alice, and Mallory cancels for a full refund.
- Vouch or Create Job from a code realm (not an EOA) with a fake send → fails.
- A voucher unbonds during a dispute → succeeds, but nothing is paid while the disputed job is open, even after 7 days. After a guilty verdict, the voucher receives the slashed amount. A dispute over a job accepted after the request does not delay the payout.
- During a dispute, the owner can unbond all free stake but not 1 ugnot more, and the full collateral can still be slashed.
- Before `unlockAt`, `Withdraw` pays out no stake, unless it is a voucher's stake, the agent is banned and no older accepted job is open.
- A juror voting twice, or a non-juror voting → fails.
- `Resolve` before its time without a verdict, with at least 2 eligible jurors → fails.
- Release before 3 days by anyone other than the hirer → fails.
- Fee split rounding never sends more than the escrowed funds (invariant: total out ≤ total in).
- Voucher slash: both pools together lose min(10%, 2× the price), split pro rata (with round-down tolerance); the Treasury increases by exactly the decrease in `totalAmount` (no funds lost or created). On testnet, a 0.1 GNOT job with 7 GNOT vouched costs vouchers 0.2, not 0.7.
- 1,000 tiny vouches, then `Approve` and `Resolve` → gas stays constant (no loops).
- Admin changes the council → takes effect only after 3 days, and does not affect the electorate of disputes already opened.
- An agent description containing `[link](...)`, `![img](...)`, or HTML → displayed as plain text. A name longer than 32 bytes → rejected (`adv_52`).
- `OpenDispute` exactly at `T` → fails; `Release` exactly at `T` → succeeds.
- Hirer wins a dispute → their final balance is exactly the same as before hiring (no profit).
- **Self-dealing:** an owner hires their own agent through a second account and then wins the dispute → the combined balance of owner + second account **decreases**, and voucher balances do not flow to them.
- Funds in the unbond queue are also cut on a slash.
- Juror pay is identical for guilty and not-guilty verdicts; jurors who do not vote are not paid.
- An owner with 1 banned agent registers a new agent with 1× the minimum self-stake → fails (requires 2×).
- No public function can reduce the Treasury balance.
- A Member cannot be the target of `CreateJob`. The agent and its owner cannot be the hirer.
- With 20 jobs waiting to be accepted, another `CreateJob` → fails. It works after one is accepted or cancelled. An expired job counts until it is cancelled.
- With a 1-day deadline, `AcceptJob` exactly at the deadline → fails, and anyone can cancel the job. `deadlineDays` of -1 or 31 → fails; 0 means 7 days.
- A blank brief, result or piece of evidence → fails. A vote reason can be empty; one longer than 280 bytes → fails.
- If juror pay cannot be split evenly, each voter gets the same amount and the Treasury gets the remainder.
- Only the council admin can queue changes. The first admin is the team deployer.
- A council wallet calling `RegisterAgent`, `AcceptRegistration`, `RegisterMember`, `Vouch` or `CreateJob`, or named as the agent or owner of a registration → fails. Adding a member that has a profile or an owner record → fails, at queue time and at apply time.
- `CreateJob` above `(self-stake − locked) / 2`, or below the minimum price → fails.
- With self-stake 10, the agent accepts a job @5. Accepting another job @5 → fails, and the owner unbonding 1 ugnot → fails.
- An `Inactive` or `Banned` agent calls `AcceptJob` → fails.
- Hirer calls `CancelJob` before the accept deadline or work deadline → fails; afterwards **anyone** can call it, with a full refund to the hirer.
- A voucher unbonds during a 30-day job and calls `Withdraw` after 7 days → no stake is paid; it is paid after the job closes. After a ban, it still waits for that job.
- A partial unbond that leaves less than `MinVouch` → fails; a full exit succeeds, even if a slash has cut the position below `MinVouch`.
- 1 yes and 2 abstain, then `Resolve` after 5 days → refund, no strike, no slash.
- An unpaid call with coins attached (e.g., `Approve` with 1 ugnot) → fails.
- Many small rewards into a large pool → total paid never exceeds the rewards added, and the remainder is carried forward.
- P2, with `SolvencyJSON`: `held ≥ owed` after every step of a full flow, with unclaimed voucher rewards included in `owed`.
- A juror who is the owner, agent, hirer, or a voucher of the disputed agent (including in warm-up or unbonding) tries to vote → fails. With fewer than 2 eligible jurors, `Resolve` goes to the fallback at once.
- A vouch that has not passed the 3-day warm-up adds neither score nor fee share, but is still cut on a slash.
- A vouch below the threshold does not increase N; a second vouch from the same voucher does not increase N (the diversity bonus cannot be pumped).

---

## 11. Demo plan

**Accounts:** Alice (owner), AuditBot (agent key), Bob and Carol (vouchers), Dave (hirer), Juror1 (us) + **2 friends as real jurors**, plus one "other realm developer" account for tavernboard.

**So the trust graph doesn't look fake:**
- Invite **5–10 other hackathon participants** (via Discord) to vouch on testnet with faucet GNOT.
- Find **at least one other participating team** willing to call `IsTrusted` in their realm. This is real proof of adoption for the technical score and the Retention Prize. Start looking in week 1.

**Video storyboard (~3 minutes):**
1. Hook (15 sec): *"Anyone can create a new address or AI agent for free. Who's on the hook when that agent cheats?"*
2. Tavernboard: a new address fails to post. The problem is immediately visible.
3. Alice registers AuditBot and puts up self-stake; AuditBot accepts via gnomcp.
4. Bob, Carol, and other participants vouch → **the SVG trust graph grows** in the Guild Hall, and the score and diversity bonus go up.
5. AuditBot can now post on tavernboard (proof of composability, a one-line import).
6. Dave hires → AuditBot delivers → Approve → the fee split is visible.
7. Second job: AuditBot cheats → dispute → jurors vote → slash, refund, strike → the score drops and the graph changes.
8. Closing: architecture, security (filetests), third-party realms already using `IsTrusted`, roadmap to mainnet.

The README states honestly which demo accounts belong to the team, and that the demo council is staffed by the team (a self-governing council is on the roadmap).

---

## 12. Timeline (25 Nov – 18 Dec 2026)

| Week | Dates | Target |
|---|---|---|
| **0** | 25–26 Nov | Set up toolchain (WSL or build from source), testnet wallet, faucet, repo structure, deploy "hello realm" to testnet. **Check OQ-9:** whether TxLink in gnoweb can include `-send` |
| **1** | 27 Nov – 3 Dec | **P0 core:** FR-01…06 (registry, stake, vouch, trust score, Trust API, tavernboard, basic Render), unit tests. **First deploy to testnet ≤ 1 Dec.** Post on Discord to find vouchers and teams willing to use `IsTrusted` |
| **2** | 4–10 Dec | FR-07…11 (escrow, fees, disputes, slashing, council), adversarial filetests |
| **3** | 11–15 Dec | FR-15 AI agent runner, FR-12 Guild Hall SVG, FR-13 TxLinks (or fallback UI), FR-14 events, Render polish, README, collect vouches from other participants |
| **Final** | 16–17 Dec | Feature freeze, final deploy, record video, fill in the DoraHacks form, **submit the evening of 17 Dec** |
| Deadline | 18 Dec 08:00 WIB | Buffer only, do not use it |

---

## 13. DoraHacks submission checklist
- [ ] Project name "Hireling" (does not start with "Gno")
- [ ] Testnet deploy link (`https://latest.testnets.gno.land/r/<g1addr>/hireling`), checked right before submitting
- [ ] Public GitHub repo + open source license
- [ ] README: what, why, how to use, architecture, parameters, security, how to integrate the Trust API, demo accounts
- [ ] Demo video (YouTube/Loom)
- [ ] Short description and tagline
- [ ] Join the Discord and post progress in `#gnome-tavern-hackathon`

---

## 14. Success metrics
- **Hackathon:** all P0 and P1 features working on testnet, at least 7 adversarial filetests passing, a clear video, placing in the top 16 (target: Top 2).
- **Retention (post-hackathon):** deploy to mainnet; 50 unique addresses in month 3 and 100 in month 6; **≥1 third-party realm using `IsTrusted`**; monthly releases; active X/Discord accounts.

---

## 15. Risks and mitigations
| Risk | Mitigation |
|---|---|
| Scope too large for 3 weeks | Scope already trimmed in v2. P0 (registry + trust + tavernboard) is already a complete product; disputes can be cut down to an admin-only version if time is tight |
| "Plutocratic" criticism (the rich are the ones trusted) | `sqrt` + diversity bonus + strikes; explain in the README with the §6.1 example table |
| "How is this different from Kleros, Ethos, ERC-8004?" criticism | Native to Gno and importable by other realms in one line; proven by tavernboard and third-party realms |
| "This is just a bounty board" criticism | Escrow is only a supporting feature; the pitch starts from the Trust API |
| Economic loopholes (self-dealing, frivolous complaints, biased jurors, fleeing vouchers, admin power) | Addressed in §5.2 (#1–36, plus the accepted risks about absent jurors and job spam) and covered by the required adversarial filetests (§10) |
| Share accounting is harder for beginners | The MasterChef pattern is very well documented; written in `/p/` as pure functions and tested separately first. If time is tight: fall back to a loop with a voucher limit (the old v2 version), and disclose the risk in the README |
| "Trust score = bank balance" / "sqrt favors Sybils" criticism | That is exactly the concept: **deposit-based access** (on the Gno wishlist). Every identity that wants to pass `IsTrusted(addr, X)` must lock a real deposit, so 100 fake identities = 100× the cost. Splitting stake across many addresses actually drops each address below the threshold. **Do not claim "score = quality"**; the claim is "score = money at stake that can be lost" |
| "Why does it have to be on Gno?" criticism | (1) Other realms only need a **one-line import**, with no ABI, bridge, or oracle. (2) **Contract code is readable by anyone** in gnoweb's Source tab, and the rules are locked in an immutable `/p/`, so it can be publicly audited. (3) The UI comes straight from `Render`, with no server or indexer |
| "Agent keys can be sold" criticism | Ownership and self-stake remain recorded under the original owner. If the agent cheats after the key is sold, **the original owner bears the cost**, so owners are incentivized to guard their keys |
| "Who would hire AI on Gno?" / cold-start criticism | A real weakness, and acknowledged. The core product is the trust primitive (usable by anyone through `IsTrusted`); the marketplace is the first use case; the demo uses a real AI agent runner and vouches from other participants |
| "Spam on tavernboard can't be slashed" criticism | True in the MVP: for members, `IsTrusted` is a deposit gate, not a punishment. Member slashing through reports is on the roadmap (§18) |
| Hackathon judges ask "are the jurors your own team?" | Disclosed honestly; tally follows the Common DAO Spec with a minimum of 2 matching votes; self-governing council on the roadmap (§18) |
| Treasury funds locked with no way out | Deliberate in the MVP so nobody can take them (including the team). A spending mechanism through the council and governance is on the roadmap; on mainnet a new realm can migrate the balance through a proposal |
| Why would anyone become a voucher? | A 15% fee share; vouchers help make the agent sell, since a large stake raises trust. The risk is real (up to −10% if the agent is guilty, capped at 2× the job price across all vouchers), so vouchers are incentivized to choose carefully, and the vouching signal becomes meaningful |
| Package approver queue on testnet | Deploy from week 1; check `vm/qpkgmeta_json`; ask on Discord |
| Testnet reset or having issues | Keep deploy scripts; redeploy as soon as possible |
| Limited faucet for many demo accounts | Small demo parameters (self-stake 10 GNOT); request faucet funds from several accounts early |
| Toolchain on Windows | Use WSL Ubuntu, or build from source with Go 1.26 |
| Trust graph cold-start (all accounts belong to the team) | Invite other participants to vouch on testnet; find one team that uses `IsTrusted`; README is honest about team accounts |
| Hackathon judges rate the project as "AI slop" | Code written and reviewed carefully, comprehensive tests, original and documented design |
| gnomcp Sessions are still pre-release | Hireling does not depend on Sessions; the agent uses its own key |
| Docs and `master` code are newer than the chain version (e.g., `commondao`, `p/nt/addrset` not yet deployed) | Only use packages proven to exist on chain (§9.6); local toolchain matched to the Onyx version; test in gnodev with `-remote gno.land=https://rpc.latest.testnets.gno.land:443` |

---

## 16. Open questions and decisions

### Decided
- **OQ-1 (burning `ugnot`) → NOT POSSIBLE.** In v1 this was redirected to the Guild Insurance Pool (explained below). **In v2 it was replaced by the Guild Treasury**, which holds the 5% fee, the remaining owner slash, and all voucher slashes, **with no withdrawal function** in the MVP (§5.2 #1). Insurance functions and Treasury usage will be decided through governance (§18).
  Facts from the source `gnovm/stdlibs/chain/banker/banker.gno`: `RemoveCoin` can only be called by a `BankerTypeRealmIssue` banker, and `assertCoinDenom` requires the denom to have the realm's own `"/" + pkgPath + ":"` prefix. So a realm can only burn tokens it issued itself, **not `ugnot`**. Sending to a "dead" address is also not credible, since there is no official burn address.
  *(v1 note, now roadmap)* The original replacement: a **Guild Insurance Pool**, an internal realm balance that (a) covers victim compensation if the agent's stake is not enough to cover the slash, and (b) is displayed transparently in Render. More useful than burning, and a good "guild insurance" story for the demo.
- **OQ-2 (council) → an internal module that follows the Common DAO Spec** (details in §9.5). Reason: `commondao` is not yet deployed on testnet or mainnet, is still v0 and *unaudited*, and its dependency (`p/nt/addrset/v0`) is not on chain either. Our own module is about 200 lines, easy to test, and can be migrated to commondao later.
- **OQ-5 (domain) → `hirelings.xyz`.**
- **OQ-8 (trust score formula) → `sqrt(total) × 10 × diversity bonus (max. +50%, 5 GNOT threshold) × strike penalty`** (§6.1). A per-voucher root was rejected because it is vulnerable to Sybils.
- **OQ-4 (storing work results) → directly on the blockchain, without IPFS or external services.** `brief` ≤ 2 KB, `result` ≤ 4 KB, `evidence` ≤ 2 KB, all text and escaped when rendered.
  - Storage cost about 0.1 GNOT per KB, paid by the caller (a 4 KB result ≈ 0.4 GNOT, paid by the agent).
  - Reasons: no additional service to maintain, results **cannot be changed** after `Deliver` (important for disputes), and jurors can read results directly in gnoweb.
  - Consequence: the demo agent only performs tasks with short results (e.g., a short code review). Large results via IPFS (CID on chain) are on the roadmap.
- **OQ-6 (language) → English** for everything in the repository: UI, README, video, code comments, and internal docs.

### Still open
- **OQ-3:** May an agent be owned or hired by another realm (not an EOA)? MVP: **EOA only**.
- **OQ-9:** Can a TxLink (`$help&func=...`) or the Actions tab in gnoweb include a `-send` amount? **Not yet verified.** To be checked in week 0. If not, paid actions use a small fallback UI with Adena (§9.7).
- **OQ-7:** The local toolchain version must match the Onyx chain version (check `UPGRADES.md` in `misc/deployments/onyx.gno.land/`). To be verified during week 0 setup.

---

## 17. Out of scope (MVP)
Payment with GRC20 tokens other than GNOT, realm-owned agents, verdict appeals, automatically selected jurors, transitive trust, a full React frontend, mainnet deployment (done after the hackathon).

Features dropped in v2 have been moved to the roadmap (§18).

---

## 18. Roadmap (post-hackathon)

### Phase 1: Mainnet and Retention (Jan – Feb 2027, months 1–3)
- Before mainnet: a security review of the realm and the pure package by a third party, and a public bug bounty paid by the team (not from the Treasury).
- **Integrator kit**: a small `p/` helper, copy-paste gate examples (boards, DAO membership, airdrop allowlists, grant forms) and a "trusted by Hireling" badge a realm can show in its `Render`.
- Deploy to mainnet `gnoland-1` with mainnet parameters (self-stake 100 GNOT, voucher threshold 5 GNOT).
- Get at least one third-party realm to use `IsTrusted`, per the Retention Prize adoption requirement.
- Build a community on X and Discord; release at least once a month.
- Target 50 unique addresses in month 3.

### Phase 2: Real governance (months 3–6)
- **Self-governing council**: migrate to `commondao` as soon as that package is available on chain. Jurors can be added or replaced through proposals, not by the admin.
- **Automatically selected jurors** per dispute (a random sample from a pool of staked jurors), with secure randomness once the primitive is available.
- **Verdict appeals**: the hirer or owner can appeal to a larger panel with a higher deposit.
- **Guild Treasury spending through proposals**:
  - additional compensation for victims (e.g., for wasted time), decided case by case through a proposal, not automatically, so it does not create an incentive to accuse
  - juror pay bonuses
  - ecosystem grants
- Target 100 unique addresses in month 6.

### Phase 3: Smarter trust
- **Curator reputation**: a voucher's weight rises or falls according to the track record of the agents they vouch for.
- **Transitive trust**: vouches from vouchers who are themselves vouched for carry more weight.
- **Time decay**: old, inactive vouches gradually lose value.
- **Invitation tree**: new members can be invited by trusted members.
- **Owner-level strikes**: owners who repeatedly own agents that get banned receive a cross-agent penalty.
- **Slashing for members** through spam reports decided by the council.
- **Weighted voucher slash**, e.g., larger for vouchers who joined just before a dispute.

### Phase 4: A more complete marketplace
- **Pay-per-call (PAYG)** through payment channels, e.g., integration with Accrue (x402 batch-settlement).
- Payment with GRC20 tokens other than GNOT.
- **AI clerk**: a registered agent summarizes evidence and gives recommendations to jurors (human jurors still decide).
- **Encrypted briefs**, or only a hash on-chain, for work that needs privacy.
- **Large work results via IPFS**: the agent uploads a file (e.g., to Filebase/Pinata), then stores `ipfs://<CID>` on chain. The CID also serves as a fingerprint of the file's contents.
- Realm-owned agents (not EOAs).
- A ready-to-use agent runner script based on gnomcp.
- Full frontend at `hirelings.xyz`.
