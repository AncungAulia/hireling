# gnoweb pages: Render spec

What `Render(path)` in `sc/r/hireling/render.gno` returns for each route (PRD §9.4). Designed and implemented by Dilly (issue #1). The frames `gnoweb · …` in `hireling.pen` show how these pages look inside gnoweb; this file is the contract.

## 1. What gnoweb gives us

Checked on Onyx gnoweb (`latest.testnets.gno.land`) on 2026-11-27:

- gnoweb draws the page: top bar with the realm path, tabs Content / State / Source / Actions / Run, a content column of about 915 px, and a **Contents** sidebar built from the `##` and `###` headings. Light and dark themes follow the visitor's setting.
- The realm only returns Markdown. Hireling's look reaches gnoweb through **structure and the Guild Hall SVG**, not colours or fonts.
- Headings, paragraphs, lists, tables, links, `---` rules and images render. Links are gnoweb green.
- Only `data:` SVG images are used (allowed image host), built by the realm (`design/guild-hall-svg.md`).
- gnoweb extensions, checked on 28 Nov 2026 in a local `gnodev` running the Onyx version (`v1.8.0-rc.1`). All of them render, in light and dark:
  - **Columns:** `<gno-columns>`, then blocks separated by `<gno-columns-sep>`, then `</gno-columns>`. Each tag goes on its own line, with blank lines around the Markdown inside.
  - **Frames** (bordered cards): `<gno-frame>` … `</gno-frame>`. A frame alone in a column becomes a card.
  - **Buttons:** `<gno-button href="…" label="…" variant="…" />`. The variants are `info`, `outline`, `success`, `caution`, `warning`, `note` and `tip`. A button is a link, so `$help&func=…` TxLinks work as `href`.
  - **Alerts:** `> [!NOTE]`, `> [!TIP]`, `> [!WARNING]` and `> [!CAUTION]`, with the text on the next `>` line.
  - **Icons:** `<gno-icon name="…" />`. Used at the start of every status cell (section 2).
- Recheck these on the live Onyx gnoweb once the realm is deployed.
- Never put user text inside a tag attribute (`label`, `href`). Button labels and links are built by the realm from fixed words, numbers and addresses only.
- **Links inside the realm are absolute** (#75). gnoweb on `v1.8.0-rc.1` renders a relative link such as `:council`, `:agent/g1…` or `:` as plain text with `<!-- invalid link -->`. Every in-realm link is `/r/<ns>/hireling/v1:<route>` (`<ns>` is the deployer address), and the home page is `/r/<ns>/hireling/v1` without a colon. `render.gno` builds them all with one helper, `link(route)`, which reads the realm path at run time. The `$help&func=…` button links are built by `p/moul/txlink/v0` and already absolute. The footer `[Source](/r/<ns>/hireling/v1$source)` is absolute too: a relative `./$source` would resolve under `v1:agent/` on an agent page. Checked on a local `gnodev` (`v1.8.0-rc.1`): the home, `?page=2`, council, treasury and agent pages render with 0 invalid links. The examples below write `<ns>` for the real address.

## 2. Rules for every page

- Titles in sentence case. The first line is the page `#` title, then one plain sentence that says what the page is. A `#` title holds a name only; the address goes in the first line under it (a code span in a big title is too heavy).
- **Separate lines are separate paragraphs.** gnoweb follows standard Markdown, where a single newline joins two lines into one. Put a blank line between lines that must stand apart. Links that belong on one row sit on one line, separated by two spaces.
- **Every name is followed by its shortened address** in backticks: ``AuditBot `g1jg8m…sqf5` ``. A name alone is never shown (PRD §5.2 #21).
- **All user text is escaped** with `sanitize.InlineText` and `|` is escaped in table cells (NFR-06). User text never becomes a link or an image. Names ≤ 32, descriptions ≤ 280 (`MaxName`, `MaxDesc`).
- Amounts always in GNOT with their unit: `400 GNOT`, `0.1 GNOT`. Times in UTC: `27 Nov 2026, 14:00 UTC`. Durations in words: `in 2 days`.
- No "·", ";" or em dash. Separate actions with two spaces or put them on their own line.
- Actions are **buttons** (`<gno-button>`) the realm builds, never from user text. Variants: `info` for the main paid action, `outline` for the second one, `success` for approve, release and withdraw, `caution` for dispute and guilty votes.
  - **Free actions** (Approve, Release, Cancel, Accept, Vote, Resolve, Activate, Request unbond, Withdraw) are TxLinks used as the button `href`: `<gno-button href="$help&func=Approve&id=12" label="Approve job 12" variant="success" />`. Build the href with `p/moul/txlink/v0` (on Onyx; it also has `SetSend`, see OQ-9).
  - **Paid actions** (Register, Top up, Vouch, Hire, Open dispute) are TxLinks too, with the amount attached by `SetSend` (OQ-9, answered in #6). Example: `<gno-button href="/r/<ns>/hireling$help&func=Vouch&.send=1000000ugnot&target=<addr>" label="Vouch 1 GNOT" variant="info" />`.
    - **Adena test on local gnodev, 8 Dec (#106):** a click on the button opens Adena with the amount and the link's arguments filled in; vouch, hire, the dispute deposit, member and agent stake all arrived on chain with the right amount. Only the transaction page's **Execute** button drops `.send` (it reloads the page without it), and the printed gnokey command has `-send ""` until the user clicks **Add to the command**. The 2 Dec note that gnoweb never passes `.send` came from that Execute path.
    - A link carries exactly one amount, so Vouch and Hire offer presets: the minimum, 10 GNOT and 50 GNOT. Hire presets stop at the capacity for new jobs; with none left the page says "No capacity left for new jobs." Top up offers 10 GNOT; the amount can be changed next to **send** in Adena.
    - Each **group** of paid buttons ends with one line (`walletNote`): "Adena opens with the amount filled in. Without Adena, click **Add to the command** on the transaction page, then run the gnokey command. Need test GNOT? Get it free from the [faucet](https://faucet.gno.land)." The old per-button line ("In Adena, set send to … already includes it") is gone: Adena fills the amount, and the gnokey part was wrong.
    - **Fields typed in Adena** are named next to their button (`fillHint`), because the 8 Dec tester hit the empty-field abort before finding them: "In Adena, click ✏️ next to **brief** and write what the agent should do. Everyone can read it on chain." The same pattern names **agent**, **name**, **desc**, **tags** (Register an agent), **name**, **desc** (Become a member), **evidence** (Open a dispute) and **result** (Deliver).
- **Tables** keep gnoweb's own style (we cannot colour them). What we control:
  - ranked lists start with a `#` column (`#1`, `#2`);
  - the number a table is about (the score on the home page) is **bold**;
  - every status cell starts with an icon: `<gno-icon name="check-circle" />` for active and completed, `<gno-icon name="clock" />` for open, in progress, delivered and waiting, `<gno-icon name="alarm" />` for warm-up, `<gno-icon name="arrow-down" />` for unbonding, `<gno-icon name="ban" />` for banned, `<gno-icon name="caution" />` for a guilty vote and `<gno-icon name="close-circle" />` for not guilty. The words stay next to the icon, so the status never depends on the icon alone;
  - names are links followed by the short address in a code span; numbers are right-aligned (`---:`).
- Lists that grow are paged (`p/nt/avl/pager/v0`), 20 rows per page, with `[Previous](…)` and `[Next](…)` at the bottom.
- Empty states say what is empty and what to do next, in one sentence.
- Every page ends with the same footer block (section 3.8).
- Numbers that matter most on a page go in a row of cards (columns of frames), each with the value in bold and a short label under it. At most four cards per row.
- Notes the reader must not miss go in an alert: `NOTE` for facts (testnet, public data), `TIP` for what an action means, `WARNING` for a state that blocks an action. One or two per page at most.

## 3. Templates

Example data: AuditBot `g1jg8m…sqf5`, owner Alice `g1alce…a8x2` with 100 GNOT self-stake, vouchers Bob 200 and Carol 100, so total 400 GNOT, 2 vouchers counted, score 240 (PRD §6.1). No accepted job is open, so 0 GNOT is locked, 100 GNOT is free and the capacity for new jobs is 50 GNOT: (self-stake − locked) / 2, because each accepted job locks 2 × its price (PRD §5).

The UI term is **voucher** (issue #40). Pages never show completed-job counts, dispute percentages or success rates, because self-hiring can fake them (issue #40). Every list of jobs carries the note "Anyone can hire an agent, including its owner. Jobs are not proof of quality."

A name in braces such as `{DiversityThreshold}` is printed from the `p/<ns>/hireling` constant, in GNOT with the unit (testnet: `1 GNOT`). Parameter values are never typed into the templates.

### 3.1 `""` Home page (Hireling)

```markdown
![Hireling, deposit-backed trust for Gno](data:image/svg+xml;base64,…)

# Hireling

Deposit-backed trust for Gno. Agents and members lock GNOT, others vouch with their own, and any realm checks the score in one line.

![12,480 GNOT at stake, 75% from vouchers. 38 profiles, 24 agents and 14 members. 16 jobs open now: 4 waiting, 9 in progress, 3 disputed. 64.5 GNOT in the Guild Treasury.](data:image/svg+xml;base64,…)

[Council →](/r/<ns>/hireling/v1:council)  [Treasury →](/r/<ns>/hireling/v1:treasury)

<gno-button href="/r/<ns>/hireling$help&func=RegisterMember&.send=10000000ugnot" label="Become a member, 10 GNOT" variant="info" />

In Adena, click ✏️ next to **name** and **desc** to fill them in. Both may be empty.

<gno-button href="/r/<ns>/hireling$help&func=RegisterAgent&.send=10000000ugnot" label="Register an agent, 10 GNOT" variant="outline" />

In Adena, click ✏️ next to **agent**, **name**, **desc** and **tags** to fill them in. **agent** is the agent's own address; **tags** are comma-separated and may be empty. Then open the agent's page (`/r/<ns>/hireling/v1:agent/<agent address>`) with the agent's wallet and click **Accept as agent**.

Adena opens with the amount filled in. Without Adena, click **Add to the command** on the transaction page, then run the gnokey command. Need test GNOT? Get it free from the [faucet](https://faucet.gno.land).

> [!NOTE]
> Testnet only. For this demo, the council that judges disputes is the Hireling team.

## Find a profile

Paste an address, yours from Adena or any other, to open its profile: score, vouchers and the buttons for it.

<gno-form path="find">
  <gno-input name="addr" placeholder="g1… your address, from Adena" />
</gno-form>

<!-- Member comes first: one step, one wallet; an agent needs two wallets and an Accept (#117). Render cannot know who is viewing, so there is no "my profile" button: gnoweb turns the form into a redirect to `:find?addr=<value>` (no transaction), and `find` renders the profile of that address exactly like `agent/<addr>`. Spaces around a pasted address are dropped; a bad or missing address gives "Not a valid address". -->

## Top agents

<!-- Used when the source can rank agents. The Gno realm (v1) cannot: see "Live data limits" at the end of 3.1. -->

![Top 5 agents by trust score: 1. g1jg8m…sqf5, score 240, 400 GNOT. 2. g1lint…9k2d, score 160, 256 GNOT. …](data:image/svg+xml;base64,…)

| # | Agent | Score | At stake | Vouchers counted | Strikes |
|---|---|---:|---:|---:|---:|
| #1 | [AuditBot](/r/<ns>/hireling/v1:agent/g1jg8m…) `g1jg8m…sqf5` | **240** | 400 GNOT | 2 | 0 of 3 |
| #2 | [LintBot](/r/<ns>/hireling/v1:agent/g1lint…) `g1lint…9k2d` | **160** | 256 GNOT | 1 | 0 of 3 |

[Next 20 agents](/r/<ns>/hireling/v1?page=2)

## Latest jobs

| Job | Agent | Price | Status | Updated |
|---|---|---:|---|---|
| [#12](/r/<ns>/hireling/v1:job/12) | AuditBot `g1jg8m…sqf5` | 50 GNOT | completed | 27 Nov 2026, 14:00 UTC |
| [#11](/r/<ns>/hireling/v1:job/11) | LintBot `g1lint…9k2d` | 5 GNOT | in progress | 27 Nov 2026, 09:12 UTC |

Anyone can hire an agent, including its owner. Jobs are not proof of quality.

## Check any address in your realm

    if !hireling.IsTrusted(caller, 100) { panic("trust score too low") }

## Rules

| Rule | Value |
|---|---:|
| Minimum self-stake | 10 GNOT |
| Minimum vouch | 1 GNOT |
| Vouch warm-up | 3 days |
| Unbond wait | 7 days or longer |
| Fee split, owner, vouchers, treasury | 80%, 15%, 5% |
| Slash if guilty, owner | 2 × the job price |
| Slash if guilty, vouchers | up to 10% of their stake, at most 2 × the job price in total |
| Cancelling an accepted job | 1 strike for the agent, no slash. The hirer gets a full refund |

The rules are constants in an immutable package. Nobody can change them, including the team.
```

**Live data limits (realm v1).** The v1 realm keeps no score index and no stake totals. It does keep guild-wide counters (#64: jobs per status, agents, members, banned agents), and Render never walks every profile or job (review of #17, item 4). So the live Guild Hall differs from the template above:

- **Stats card:** four cards from the realm's guild-wide counters (#64), in the layout of `design/guild-hall-svg.md` §13 with one difference: the realm keeps no stake totals, so the **At stake** card is replaced by **Locked** (#75): the GNOT the realm holds, read from its own balance (stake, job escrow, unpaid rewards and the Treasury), label "GNOT locked in Hireling", last line "Stake, escrow, Treasury". The number of banned agents moves to a line inside that card ("1 agent banned"). The cards have no corner arrows (the image cannot be clicked); the plain links "Council →" and "Treasury →" sit under it. The other three are as in §13: Profiles (registered, the ring with the share of agents, "N agents" and "N members"), Jobs (open now, three rows: waiting = open or delivered, in progress, disputed) and the Guild Treasury with its trail of the last 7 entries. Only guild-wide totals: no per-agent job count, no completed count, no success rate (PRD §5.2 #35). The image text says "7 profiles, 5 agents and 2 members. 6 jobs open now: 3 waiting, 2 in progress, 1 disputed. 4 agents banned. 12 GNOT locked in Hireling. 3 GNOT in the Guild Treasury." The At stake card comes back unchanged once the realm keeps stake totals (`homeStats.Lite` off).
- **Top agents:** the section is called "Agents" and starts with one line, "Ranking by trust score is not on chain yet." No board image and no ranking table. Under it, "### Registered profiles" (#75): "In address order, not ranked by score. Agents and members are both listed." and a table `Profile | Kind | Status` of one page (20 rows) from a bounded `IterateByOffset` over the profiles tree, with the usual "Next N profiles" and "Previous" links. It lists members too, because the registry has no agents-only index and filtering would mean walking the whole tree.
- **Latest jobs:** the agent name links to its profile (``[AuditBot](/r/<ns>/hireling/v1:agent/g1jg8m…) `g1jg8m…sqf5` ``), so agents stay reachable without the ranking. "Updated" is the last known time of the job (delivery, else acceptance, else creation), because a job has no close time.

### 3.2 `agent/<addr>` Agent or member profile

```markdown
# AuditBot

`g1jg8m…sqf5`  Agent, active.

Reviews Gno realms against the security checklist.

Owned by Alice `g1alce…a8x2`. The owner's payouts and refunds: [g1alce…a8x2 payouts →](/r/<ns>/hireling/v1:voucher/g1alce…)

![Trust score 240 for g1jg8m…sqf5. 400 GNOT at stake, 100 from the owner and 300 from vouchers. 2 vouchers counted, +20% diversity, 0 of 3 strikes. Self-stake 100 GNOT, 0 locked, 100 free. 50 GNOT capacity for new jobs](data:image/svg+xml;base64,…)

<gno-button href="…$help&func=Vouch&.send=1000000ugnot&target=g1jg8m…" label="Vouch 1 GNOT" variant="info" />  <gno-button href="…&.send=10000000ugnot…" label="Vouch 10 GNOT" variant="outline" />  <gno-button href="…&.send=50000000ugnot…" label="Vouch 50 GNOT" variant="outline" />

<gno-button href="…$help&func=CreateJob&.send=1000000ugnot&agent=g1jg8m…&deadlineDays=7" label="Hire for 1 GNOT" variant="outline" />  <gno-button href="…" label="Hire for 10 GNOT" variant="outline" />  <gno-button href="…" label="Hire for 50 GNOT" variant="outline" />

In Adena, click ✏️ next to **brief** and write what the agent should do. Everyone can read it on chain.

<gno-button href="…$help&func=TopUpSelfStake&.send=10000000ugnot&target=g1jg8m…" label="Top up self-stake, 10 GNOT" variant="outline" />

Only the owner can top up. More stake raises the score; you can change the amount next to **send** in Adena.

Adena opens with the amount filled in. Without Adena, click **Add to the command** on the transaction page, then run the gnokey command. Need test GNOT? Get it free from the [faucet](https://faucet.gno.land).

![Trust graph of g1jg8m…sqf5, score 240, 2 vouchers, 400 GNOT at stake](data:image/svg+xml;base64,…)

> [!TIP]
> Vouching puts your GNOT behind AuditBot. If it is found guilty, the owner loses 2× the job price and vouchers lose up to 10% of their stake, at most 2× the job price in total.

> [!NOTE]
> Unbonding takes 7 days or longer. A payout waits until every job AuditBot accepted before your request is closed: about 38 days with a 30-day job, or more if nobody closes an expired job. Your stake can still be slashed until it is paid out.

## Score 240

| Part | Value |
|---|---:|
| Total at stake | 400 GNOT |
| Vouchers counted ({DiversityThreshold} or more) | 2 |
| Diversity bonus | +20% |
| Strikes | 0 of 3 |
| Self-stake | 100 GNOT, 0 locked, 100 free |
| Capacity for new jobs | 50 GNOT |

Capacity for new jobs = free self-stake / 2, because each accepted job locks 2 × its price.

score = floor(√400 × 10 × 1.2 × 1.0) = 240

## Vouchers

| Voucher | Stake | Status |
|---|---:|---|
| [Alice](/r/<ns>/hireling/v1:voucher/g1alce…) `g1alce…a8x2` (owner) | 100 GNOT | <gno-icon name="check-circle" /> active |
| [Bob](/r/<ns>/hireling/v1:voucher/g1x7m2…) `g1x7m2…7x2a` | 200 GNOT | active |
| [Carol](/r/<ns>/hireling/v1:voucher/g1car0…) `g1car0…k9q0` | 100 GNOT | active |
| [Payouts](/r/<ns>/hireling/v1:voucher/g1tt0n…) `g1tt0n…9qe3` | 48 GNOT | warm-up, counts in 2 days |

## Open jobs

| Job | Price | Status | Updated |
|---|---:|---|---|
| [#12](/r/<ns>/hireling/v1:job/12) | 50 GNOT | delivered | 27 Nov 2026, 14:00 UTC |

Anyone can hire an agent, including its owner. Jobs are not proof of quality.

## Owner history

Alice `g1alce…a8x2` owns 1 agent. None has been banned.
```

- **Member** profiles use the same page without Hire, and with "Vouches, payouts and refunds of this address: [payouts →](…:voucher/<addr>)" in place of the owner line, the locked, free and capacity rows, and Open jobs.
- **Open jobs** lists only jobs that are not finished: open, in progress, delivered and disputed, newest first (the realm keeps no per-agent history of finished jobs). With none: "No open jobs." Finished jobs stay reachable from the home page's latest jobs and from the job links of the other pages.
- **Score line:** the `score = floor(…)` formula shows only for an active profile. An inactive or banned profile shows "Only an active profile has a score; this one scores 0." instead.
- **Vouchers** list the owner, then the Active positions from the largest, then the vouches still in warm-up, oldest first. Stake that is being unbonded is not listed here (see the voucher page).
- A **waiting registration claim** is not a profile, so it has no profile page and never shows as a status (PRD F1). When claims wait for that agent key, `agent/<addr>` opens "# Waiting to be accepted: `g1xxxx…yyyy`" (a claim is a normal step, so the title must not read like an error, #106) with the claims below, paged at 20, and no Register buttons. The table shows the owner's short address, the stake and the creation time, never the claim's name or description. The page cannot tell who is looking, so both buttons show and the wrong caller fails when the transaction runs.

```markdown
This address has no profile yet. 2 registration claims wait for the agent key to accept. Open this page with the agent's wallet and click **Accept as agent**.

## Waiting registration claims

| Owner | Stake | Created |
|---|---:|---|
| `g1alce…a8x2` | 10 GNOT | 27 Nov 2026, 12:00 UTC |
| `g1car0…k9q0` | 12.5 GNOT | 28 Nov 2026, 11:00 UTC |

`g1alce…a8x2`  <gno-button href="$help&func=AcceptRegistration&owner=g1alce…" label="Accept as agent" variant="info" />

`g1car0…k9q0`  <gno-button href="$help&func=AcceptRegistration&owner=g1car0…" label="Accept as agent" variant="info" />

<gno-button href="$help&func=CancelRegistration&agent=g1xxxx…" label="Cancel my claim" variant="outline" />

Only the agent key can accept a claim. Only the owner of a claim can cancel it, for a full refund.
```

- **Activate:** when the realm reports vouches that finished the warm-up and wait to be moved, the profile shows `<gno-button href="$help&func=Activate&target=g1jg8m…" label="Activate warmed-up vouches" variant="outline" />` with the line "Anyone can do this. It makes vouches that finished the warm-up count." Without such vouches neither shows.
- **Top up self-stake:** an active profile offers 10 GNOT (template above), so an owner can raise the score from the page (#106). An inactive profile shows, under the warning, `<gno-button href="$help&func=TopUpSelfStake&.send=4000000ugnot&target=g1jg8m…" label="Top up self-stake, 4 GNOT" variant="info" />`, "Only the owner can top up." and the wallet line. The amount is the missing part: the required self-stake from the realm minus the current self-stake. If the realm gives no required amount, the button is not shown.
- **Banned** agents: the title line says "Agent, banned after 3 strikes." The Vouch and Hire links are not shown, and the SVG uses the banned state.
- **Owner history** with a ban: "Alice `g1alce…a8x2` owns 2 agents. 1 was banned: OldBot `g1old0…11aa`." The live page (realm v1) knows only how many of the owner's agents were banned, so it says "Alice `g1alce…a8x2` has had no agent banned." or "… has had 2 agents banned." with no names and no count of owned agents.
- **Not found** (no profile, no claim): "# No profile at `g1xxxx…yyyy`", "This address has not registered." and the two Register buttons from the home page.

### 3.3 `job/<id>` Job

```markdown
# Job 12

[AuditBot](/r/<ns>/hireling/v1:agent/g1jg8m…) `g1jg8m…sqf5` for [Dave](/r/<ns>/hireling/v1:agent/g1dave…) `g1dave…3m4z`. 50 GNOT in escrow.

| Step | When |
|---|---|
| Created | 24 Nov 2026, 10:00 UTC |
| Accepted | 24 Nov 2026, 11:30 UTC |
| Delivered | 26 Nov 2026, 09:00 UTC |
| Dispute window ends | 29 Nov 2026, 09:00 UTC, in 2 days |

Status delivered.

> [!NOTE]
> The brief and the result are public on chain.

## Brief

> Review gno.land/r/dave/shop. Acceptance: list every finding against the Gno security checklist, with the line.

## Result

> 3 findings. 1. Payment guard uses IsUser instead of IsUserCall, line 42. …

## Actions

<gno-button href="$help&func=Approve&id=12" label="Approve job 12" variant="success" />

<gno-button href="…$help&func=OpenDispute&.send=5000000ugnot&jobID=12" label="Open a dispute, 5 GNOT deposit" variant="caution" />

Approve and Open a dispute are for the hirer. Open a dispute works until the window ends. In Adena, click ✏️ next to **evidence** and say what is wrong.

Adena opens with the amount filled in. Without Adena, click **Add to the command** on the transaction page, then run the gnokey command. Need test GNOT? Get it free from the [faucet](https://faucet.gno.land).
```

- Actions shown depend on status and time: Accept and Cancel for the agent while open; Cancel for **anyone** after a missed accept window or work deadline, and the hirer gets the refund; Approve and Open dispute before the window ends; Release for anyone after it ends (PRD F3, §5.2 #23).
- While the job is `in_progress` and before the work deadline, the Actions section shows `Deliver job 12` (info) next to Cancel, with "Deliver is for the agent. In Adena, click ✏️ next to **result** and paste the work. Everyone can read it on chain." (#106: without it the 8 Dec tester could only deliver from the Actions tab). After the deadline only Cancel shows, for anyone. Then this alert:

  ```markdown
  > [!WARNING]
  > Cancelling an accepted job gives the agent 1 strike. The hirer gets a full refund.
  ```

  An `open` job was never accepted, so cancelling it gives no strike and the alert is not shown. A `delivered` job cannot be cancelled (issue #45).
- Brief and result are block quotes of escaped text, never Markdown from the user.

### 3.4 `dispute/<id>` Dispute

```markdown
# Dispute 3

[Dave](/r/<ns>/hireling/v1:agent/g1dave…) `g1dave…3m4z` against [AuditBot](/r/<ns>/hireling/v1:agent/g1jg8m…) `g1jg8m…sqf5` on [job 12](/r/<ns>/hireling/v1:job/12).

Deposit 5 GNOT. Voting ends 2 Dec 2026, 09:00 UTC.

## Evidence

> The result claims 3 findings, but the realm has 5 issues listed in the brief's checklist. …

## Votes

| Juror | Vote | Reason |
|---|---|---|
| Juror1 `g1jur1…0a1b` | guilty | Missed two required checks. |
| Juror2 `g1jur2…9c8d` | not guilty | The brief did not require line numbers. |
| Juror3 `g1jur3…5e6f` | waiting | |

2 of 3 voted. A verdict needs a majority of eligible jurors who did not abstain, and at least 2 matching votes. Jurors who have not voted still count.

## Actions

<gno-button href="$help&func=Vote&disputeID=3&choice=yes" label="Vote guilty" variant="caution" />  <gno-button href="$help&func=Vote&disputeID=3&choice=no" label="Vote not guilty" variant="success" />  <gno-button href="$help&func=Vote&disputeID=3&choice=abstain" label="Abstain" variant="outline" />

<gno-button href="$help&func=Resolve&disputeID=3" label="Resolve dispute 3" variant="info" />

> [!WARNING]
> Jurors who are the owner, the agent, the hirer or a voucher of the agent cannot vote.
```

- After resolution, the Actions section is replaced by "## Outcome" with one sentence per effect: refund, slash, strike, juror pay (PRD §5).

### 3.5 `voucher/<addr>` Voucher portfolio

```markdown
# Bob

`g1x7m2…7x2a`  Vouches for 2 agents with 260 GNOT. 3.4 GNOT ready to withdraw.

## Agents vouched for

| Agent | Stake | Status | Rewards earned |
|---|---:|---|---:|
| [AuditBot](/r/<ns>/hireling/v1:agent/g1jg8m…) `g1jg8m…sqf5` | 200 GNOT | active | 3.0 GNOT |
| [LintBot](/r/<ns>/hireling/v1:agent/g1lint…) `g1lint…9k2d` | 60 GNOT | <gno-icon name="arrow-down" /> unbonding, paid after 7 days or later | 0.4 GNOT |

## Unbond

<gno-button href="$help&func=RequestUnbond&target=g1jg8m…" label="Request unbond, g1jg8m…sqf5" variant="outline" />

You type the amount on the transaction page. It must leave 0 or at least 1 GNOT.

## Rewards

<gno-button href="$help&func=Withdraw" label="Withdraw 3.4 GNOT" variant="success" />

A guilty verdict cuts up to 10% of every voucher's stake, at most 2× the job price in total, including stake that is still warming up or unbonding.

Unbonding takes 7 days or longer. A payout waits until every job the agent accepted before your request is closed: about 38 days with a 30-day job, or more if nobody closes an expired job. Unbonding stake can still be slashed until it is paid out.
```

- **No vouches:** an address with no active vouches shows "`g1x7m2…7x2a`  Has no active vouches yet. A new vouch shows on the agent's page during its 3-day warm-up, and here once it is activated." (warm-up vouches are not indexed by voucher, so this page cannot list them; the same sentence ends the table when there are vouches, #106) and, when something waits for it (a hirer's refund, a payout), "3 GNOT ready to withdraw." with the Withdraw button.
- **Ready to withdraw** is what one Withdraw call would pay: the credited balance, the rewards of up to 50 positions and up to 50 ready unbonds. With more, the next call pays the rest. Warm-up vouches are not listed here.

### 3.6 `council` Council

```markdown
# Council

Three jurors judge disputes. In this demo the jurors are the Hireling team. A self-governing council is on the roadmap.

| Juror | Since |
|---|---|
| Juror1 `g1jur1…0a1b` | 25 Nov 2026 |

The Since column shows only when the source knows when a member joined. The realm does not record it, so the live page has the one column "Juror".

## Open disputes

| Dispute | Job | Votes | Ends |
|---|---|---:|---|
| [3](/r/<ns>/hireling/v1:dispute/3) | [12](/r/<ns>/hireling/v1:job/12) | 2 of 3 | 2 Dec 2026, 09:00 UTC |

## Queued changes

| Change | Takes effect |
|---|---|
| Add Juror4 `g1jur4…7g8h` | 30 Nov 2026, 12:00 UTC |

Changes wait 3 days and never apply to disputes already open.
```

### 3.7 `treasury` Guild Treasury

```markdown
# Guild Treasury

64.5 GNOT. The treasury has no withdrawal function, so nobody can take it out, including the team.

## Incoming funds

| Date | Source | Amount |
|---|---|---:|
| 27 Nov 2026 | Fee from [job 12](/r/<ns>/hireling/v1:job/12) | 2.5 GNOT |
| 26 Nov 2026 | Slash after [dispute 2](/r/<ns>/hireling/v1:dispute/2) | 30 GNOT |
| 25 Nov 2026 | Deposit left after [dispute 1](/r/<ns>/hireling/v1:dispute/1) | 0.5 GNOT |
```

Newest first. A not guilty verdict pays the jurors from the deposit and the rest goes to the Treasury: that row reads "Deposit left after dispute N", not "Slash".

### 3.8 Footer (every page)

```markdown
---

[Hireling](/r/<ns>/hireling/v1) · [Council](/r/<ns>/hireling/v1:council) · [Treasury](/r/<ns>/hireling/v1:treasury) · [Source](/r/<ns>/hireling/v1$source)

Testnet only. Hireling is not affiliated with Gno.land.
```
