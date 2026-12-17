# CLAUDE.md: sc/

Gno packages for Hireling. Owners: Wikan (`p/hireling`; `r/hireling` registry, stake, trust; `r/snug`; filetests), Dilly (`r/hireling/*/render*.gno`), Ancung (`r/hireling` jobs, disputes, council; deployer key; final review). Root rules in `/CLAUDE.md` also apply.

**Update this file in the same PR whenever you change build, test or deploy commands, the toolchain version, the namespace, or a deployed package path.**

## Layout

```
sc/
├── gnowork.toml          workspace, so r/ can import p/ in local tests
├── p/hireling/           pure package: constants, math, share pool
├── r/hireling/           main realm, one file per area:
│   ├── registry.gno        profiles, owners
│   ├── stake.gno           vouch, unbond, withdraw
│   ├── job.gno             escrow lifecycle
│   ├── dispute.gno         disputes, council, timelock
│   ├── trust.gno           Trust API + read API
│   └── render*.gno         gnoweb pages + SVG (Dilly)
├── r/snug/               demo consumer realm "The Snug" (v1, #86)
├── r/tavernboard/        v0 of the demo consumer realm (deployed, immutable)
└── examples/gate/        template realm gated by IsTrusted, deployed by judges under their own address (#92)
```

## Stack

- Toolchain pinned: release binaries `v1.8.0-rc.1`, commit `fc79041f4cd1a7b3ed4b316dc5ac14162eb78730` (matches Onyx `misc/deployments/onyx.gno.land/UPGRADES.md`). `GNOROOT` is a shallow clone of that tag (`~/gno`). Install the `*_linux_amd64` binaries, verified against `CHECKSUMS.txt`, into `~/.local/bin` (WSL Ubuntu).
- `sc/gnowork.toml` is an empty file; without it `gno test` and `gno lint` cannot resolve the local `p/` import from `r/`. Each package has its own `gnomod.toml`.
- Reference: `/docs/gno-notes.md`. Interface: `/docs/interface.md` (frozen).
- Only import packages confirmed deployed on Onyx (list in `gno-notes.md`). `p/nt/commondao` and `p/nt/addrset` are not deployed.

## Conventions

- Every state change goes through a crossing function (`cur realm`). Authenticate with `cur.Previous().Address()`, never an address parameter.
- Validate first, mutate after, and `panic("hireling: …")` to abort. Never rely on returned errors.
- Payment guard: `cur.Previous().IsUserCall()` + `unsafe.OriginSend()`; never `IsUser()`.
- Money leaves only through pull payments (`Withdraw`), never in loops.
- Growing collections use `avl.Tree`, not `map`.
- User text is escaped before rendering: no links, images or HTML from users.
- Parameters are constants in `p/hireling`; there is no setter.

## Commands

Run from `sc/` inside WSL, with `export GNOROOT=$HOME/gno PATH=$HOME/.local/bin:$PATH`. Tests must pass locally before every PR that touches `sc/`; paste the output in the PR.

```sh
gno version          # v1.8.0-rc.1
gno fmt -diff ./...  # no output when formatted
gno lint ./...
gno test ./... -v
gnodev local -no-watch .   # local chain, gnoweb on http://127.0.0.1:8888 (verified to start and serve r/<ns>/hireling/v0)
```

Deploy: Ancung only, with the team key.

## Package paths

Namespace `<ns>` = `g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`.

- `gno.land/p/<ns>/hireling/v0`
- `gno.land/p/<ns>/hireling/v1`
- `gno.land/r/<ns>/hireling/v0`
- `gno.land/r/<ns>/hireling/v1`
- `gno.land/r/<ns>/tavernboard/v0`
- `gno.land/r/<ns>/snug/v1` (it was `tavernboard/v1` until #86)

Packages are immutable: a fix ships as a new version path (`v1`, …), and the realm and the demo consumer realm are redeployed against it (#19 U1). The current version is `v1`, deployed on Onyx on 11 Dec 2026 (see Deployed).

**`v0` is a deploy rehearsal: coins sent to `r/hireling/v0` cannot be withdrawn** (`Withdraw` is a stub, and a live package cannot be changed). Use only small amounts of testnet GNOT. `Render` shows this warning at the top of every path, and `render_test.gno` checks it. Withdrawals work in `v1` (#26), whose pages do not show this warning.

`p/hireling/v1` is implemented but not deployed; the current deployed-target version is still `v0`. It is written against the v1 interface in PR #27 (draft, issue #26): `Self` and `JobCollateral` (no `OwnerSlash`), `SlashVouchers` (no exported `Pool.Slash`), `Pool.AddReward` with a carried `RewardRemainder`, `CanExit`, `Tally` and `MinVotes`, plus `MaxWaitingJobs` (20, issue #40). `r/hireling/v1` (issue #26) is ported to it: registry with claims (`RegisterAgent`, `AcceptRegistration(owner)`, `CancelRegistration`), `RequestUnbond` (voucher watermark, owner free stake only, no freeze: it also works during a dispute, issue #40), `Withdraw` (balance, rewards of up to 50 positions, ready entries; bounded per call), `hasStakeIn`, `refreshStatus`, and `ProfileJSON` with `lockedStake`. `job.gno` is implemented in v1 (#50): job escrow (`CreateJob`, `AcceptJob`, `Deliver`, `Approve`, `Release`, `CancelJob`), `OpenJobIDs` and `JobJSON` (moved here from `trust.gno`), `WaitingJobs`, and `strike(p)`, which both `CancelJob` on an accepted job (#45) and guilty verdicts use. `closeAccepted` is the only code that settles an accepted job's lock and removes it from `OpenJobs`. `council.gno` and `dispute.gno` are implemented in v1 (#52): the council is seeded at `init` with the three team jurors (Ancung, Dilly, Wikan); the admin is the team deployer (unexported `p/nt/ownable/v0`) and queues changes with a 3-day timelock (`QueueCouncilChange`, `ApplyCouncilChange` by anyone after it). `OpenDispute` saves the eligible jurors (council minus agent, owner, hirer and anyone with `hasStakeIn`) in one slice per dispute; `Vote` also rejects a juror who gained stake after that. `Resolve` settles through `closeAccepted` and `strike`. `notImplemented` is gone from `registry.gno`. **Council wallets only vote (#57):** `rejectCouncil` (in `council.gno`) makes `RegisterAgent` (owner and agent), `AcceptRegistration` (agent and owner), `RegisterMember`, `Vouch` and `CreateJob` abort for a council wallet, and `checkCouncilChange` rejects adding a member with a profile or an owner record (at queue and at apply). Tests that need a related juror make the relation first and then call `seedCouncil`. `ledger.gno` keeps two read-only indexes for Render: `openDisputes` (unresolved disputes, key `seqKey(id)`) and `treasuryLog` (one `treasuryEntry{Amount, Kind, JobID, At}` per call that added to the Treasury: `job_completed` from `Approve`/`Release`, `guilty_verdict` or `not_guilty_verdict` from `Resolve`; the entries sum to `TreasuryBalance()`). It also holds the stats counters (#63): `jobCount[status]` (every status change goes through `setJobStatus`), `agentCount`, `memberCount` (incremented in `AcceptRegistration` and `RegisterMember`; their sum equals `profiles.Size()`) and `bannedAgents`. Tests that touch the council must reset it (`disputeSetup`); `TestInitialCouncil` must be the first test that reads it. Render is implemented in v1 (`render*.gno`, see Render below). `p/hireling/v0` is implemented (parameters, `ISqrt`, `TrustScore`, fees, `Pool`). In `r/hireling/v0` the registry (`registry.gno`), `Vouch` and `Activate` (`stake.gno`), the Trust API, `ProfileJSON` and `TreasuryBalance` (`trust.gno`) are implemented. `job.gno`, `dispute.gno`, `render.gno`, `RequestUnbond`, `Withdraw`, `OpenJobIDs` and `JobJSON` are still stubs (bodies panic with `hireling: not implemented`), and so is `r/tavernboard/v0`. `r/tavernboard/v0` stays identical to the deployed stub (#32 was closed). `r/snug/v1` (named `tavernboard/v1` until #86: dozens of hackathon builds use "board" names, one is "TavernBoard") is implemented (`Post`, `Render` with the title "The Snug", the `IsTrusted` gate with `MinScore` 50, `MaxPost` 280, panics prefixed `snug:`; it imports `r/hireling/v1`; since #108 `Render` has a Post button (`p/moul/txlink/v0`), the ✏️ hint for `text` and a link to Hireling, and the gate abort is "snug: trust score too low: <score> of 50; add stake or get vouches on Hireling", keeping the prefix in `docs/interface.md`). Its filetests live in `r/snug/v1/filetests/` and need `// PKGPATH: gno.land/r/test/<name>`, a package name equal to `<name>`, and `func main(cur realm)` calling `F(cross(cur), ...)`. `Activate` moves at most `maxActivatePerCall` (50) vouches per call; call it again for the rest.

**`SolvencyJSON` (#101, `solvency.gno`).** Read-only: `{"held","owed"}`. `held` is the realm's ugnot balance, read at `selfAddr` (set in `init` from `unsafe.CurrentRealm()`, because the function is not crossing and a read at call time would give the caller's realm). `owed` sums the Treasury, claim stakes, profile self-stakes, the escrow of every job in a profile's `OpenJobs` (in_progress, delivered, disputed) and of every `open` job in `liveJobs`, unresolved dispute deposits (`openDisputes`), both voucher pools of every target plus the pending reward of every position, owner unbond entries (voucher entries are Inactive shares, already in the pool), and claimable balances. It reads at most `maxSolvencyReads` (2,000) tree entries and returns `{}` above that, never a partial sum; about 133M gas per call at the bound in the test VM (`TestGasSolvency*`). **Add every new place that holds ugnot to `owedTotal`.** Filetest `adv_53_solvency` walks a full flow and pins `held - owed` after every step (2 ugnot of reward rounding, +1,000 after stray coins); dropping any owed category changes that golden.

## Seams

Private functions that job and dispute code call (#19 U9). None is crossing: the caller has already authenticated.

- `stake.gno` (Wikan): `addVoucherReward(agent, amount)` adds the voucher share to the Active pool, and sends it to the Treasury when the pool has no shares. `slashVouchers(agent) (removed int64)` (v0) cuts both pools (warm-up vouches and queued unbonds included) by `VoucherSlashBps` and returns the total (v1 takes `price` too, see below); it does not touch the Treasury, so the caller must pass `removed` to `addTreasury`. `creditBalance(who, amount)` adds to the pull ledger that `Withdraw` (v1) pays. `addTreasury(amount)` is the only way the Treasury grows, and nothing reduces it.
- v1 `stake.gno`: `slashVouchers(agent, price) (removed int64)` calls `phl.SlashVouchers` (min of 10% and `JobCollateral(price)`, split pro rata; the caller still routes `removed` to `addTreasury`). `hasStakeIn(target, voucher) bool` is O(1): it counts warm-up vouches, the position and unbond entries until they are paid, so `OpenDispute` can exclude jurors.
- v1 score path: `TrustScore` calls `diverseVouchersOf` (N, capped at `DiversityCap`). Each `Stake` keeps a private index `byShares` of open positions (key `seqKey(shares) + "/" + voucher`, value the voucher address; written only by `Stake.setShares`, which every change of `Position.Shares` goes through). All Active positions share one share price, so `diverseVouchersOf` reads from the largest position and stops at the first one below `DiversityThreshold` or after `DiversityCap` hits: at most `DiversityCap+1` entries, whatever the number of positions (test VM: 72.6M gas per call with 1,000 sub-threshold positions before, 441k after). `RequestUnbond` also burns shares that are left worth 0 after a partial unbond, so a worthless position does not stay open. `RegisterAgent` tags: `""` is no tags; an empty element (`a,,b`, `,a`, `a,`) aborts.
- `registry.gno`: `refreshStatus(p *Profile)` sets Active to Inactive when `p.Self.Stake < requiredStakeOf(p)` (`RequiredSelfStake(bans)` for an agent, `MinSelfStake` for a member), never touches Banned, never reactivates (`TopUpSelfStake` does). Call it after an owner slash.
- `seam_stubs.gno` is gone in v1. There is no freeze and no `ActiveDisputes` field (issue #40, PRD 5.2 #34): `RequestUnbond` works during a dispute, and what protects the stake is that a disputed job stays in `OpenJobs` until `Resolve`, so a voucher is paid only after every job accepted before the request has closed. `activeJobValue` no longer exists.

Who maintains which `Profile` field in v1 (`registry.gno` declares it):

- Wikan: `Self.Stake` (top-up, owner unbond), `Status` except the ban.
- Ancung (`job.gno`): `AcceptSeq` (starts at 0; the first accepted job gets 1), `OpenJobs` (key `seqKey(AcceptSeq)`, 20-digit zero-padded, value is the job id (`uint64`); only the keys are read outside `job.gno`; the first key is read as the oldest open job; keep a disputed job in it until `Resolve` closes it, because that is what holds back the vouchers' payout), `WaitingJobs` (jobs not accepted yet, at most `MaxWaitingJobs`; starts at 0), `Self.Locked` (only through `Self.Lock`, `Unlock`, `SlashLocked`). Ancung (`dispute.gno`): `Strikes`, `Status = StatusBanned`, `owners` ban count.

## Realm tests

Unit tests in `sc/r/hireling/v0` and `sc/r/hireling/v1` share helpers in each `testenv_test.gno`. v1 adds test seams for what job and dispute code will do: `seamAcceptJob(agent, price)`, `seamCloseJob(agent, seq, price)`, a dispute simulated as "the job stays open" (`seamAcceptJob` without `seamCloseJob`), and `acceptAs(cur, agent, owner)`.

- Start every test with `reset(cur)` (package state persists between tests) and switch caller with `asUser(cur, addr)` or `asCode(cur)`. `testing.SetRealm` only works from a frame that has `cur`, so every helper that calls it takes `cur` first; `SetOriginCaller` does not change `IsUserCall`.
- `pay(amt)` attaches ugnot like `-send`. `testing.SkipHeights` (5 s per height, `days(n)`) clears the origin send, so call `pay` again after `days()`.
- Assert aborts with `mustAbort(t, cur, label, func(cur realm) { F(cur, ...) })`, which uses `revive`. Closures need the parameter named `cur`.
- Adversarial filetests live in `sc/r/hireling/v1/filetests/adv_NN_<slug>_filetest.gno` and run with the package (`gno test ./r/hireling/v1/ -v`; `-run` does not select them). Each is a self-contained `main` package: first line `// PKGPATH: gno.land/r/test/<name>`, `package <name>`, `func main(cur realm)`, helper block copied from `adv_00_harness_filetest.gno`, golden `// Output:` with one `<label>: ok` line per check. Realm calls use `cross(cur)` with the outer `cur`, also inside `revive` closures.
- Filetests (`r/hireling/v1/filetests/adv_*_filetest.gno`) run inside `gno test ./r/hireling/v1/`. A filetest file name and its package name must be lowercase (`adv_12_dispute_release_boundary_t`): gno rejects an uppercase letter with "invalid file name". They act as the three council jurors seeded at `init` (`g1hfy…` is also the admin) with `testing.SetRealm(testing.NewUserRealm(addr))`; they have no other way into `seedCouncil`. They resolve `p/hireling/v1` from the workspace, so a change to the package shows in them at once.
- Gas checks run in the test VM with `-print-runtime-metrics`: `gas_score_test.gno` (`TrustScore`) and `gas_job_test.gno` (`Approve` and a guilty `Resolve` with 1 and 1,000 active vouchers; the measured gas is `At` minus `Setup`, and the rule from #10 is at most 1.05×). Run them with `gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGas'`.

## v1 local chain check (2 Dec 2026)

`gnodev` with temporary keys, code of #51 and #53 plus `r/tavernboard/v1` from #38 (`41296bc`). **105/105 checks passed** on two chains: chain A with the real council (job flow, rejected calls sent with `-simulate skip`, the 20-job limit, a #45 cancel strike, tavernboard), chain B with the three juror addresses replaced by temporary keys (guilty and not-guilty verdicts, the juror-pay remainder, an owner unbond during a dispute, a ban after 3 strikes). Every node panic line came from an expected `hireling:` or `tavernboard:` rejection. A rejected `AcceptJob` left `JobJSON` and `ProfileJSON` unchanged but cost the full gas fee.

| Call | Gas | Storage deposit (GNOT, 100 ugnot/byte) |
|---|---:|---:|
| Deploy `p/hireling/v1` | 82.3M | 2.00 |
| Deploy `r/hireling/v1` (without Render) | 245–249M | 10.56 |
| Deploy `p/hireling/v1`, without test files (8 Dec, `f2d4bc7`) | 26.7M | 2.00 |
| Deploy `r/hireling/v1` with Render and Top agents, without test files (8 Dec, `f2d4bc7`) | 248.3M | 21.35 |
| Deploy `r/tavernboard/v1`, without test files (8 Dec, `f2d4bc7`) | 23.2M | 0.72 |
| Deploy `p/hireling/v1`, without test files (9 Dec, `f08c182`) | 25.4M | 2.00 |
| Deploy `r/hireling/v1` with Solvency and Render guidance, without test files (9 Dec, `f08c182`) | 257.5M | 21.88 |
| Deploy `r/snug/v1` with the Post button, without test files (9 Dec, `f08c182`) | 24.1M | 0.73 |
| Deploy `r/tavernboard/v1` | 29.3M | 0.72 |
| `CreateJob` | 9.3–14.9M | 0.37–0.57 |
| `AcceptJob` | 8.8–10.1M | 0.10–0.21 |
| `OpenDispute` | 11.6–13.4M | 0.45–0.65 |
| `Vote` | 9.0–9.8M | 0.005–0.037 |
| `Resolve` | 13.7–16.7M | −0.10 to 0.51 |

The 8 Dec deploy rows were measured by real `addpkg` broadcasts on `gnodev staging` (`gnodev local` lazy-loads packages and resets its state when a tx names an unknown path, so a second deploy from the same key fails there with `unauthorized`). **Deploy without the test files:** `gnokey maketx addpkg -pkgdir` uploads `_test.gno` and `filetests/` too, which makes the `r/hireling/v1` tx about 881 KB and fails with `http: request body too large`; the chain stores the same bytes either way. Steps: `/docs/deploy-v1.md`. **Not proven yet:** Onyx, the real juror keys, 3-day activation and 7-day payouts on a running chain.

## `examples/gate` (#92, owner Ancung)

A template, not a team package: it is never deployed to the team namespace. `gnomod.toml` says `gno.land/r/example/gate` so that `gno test` resolves it in this workspace; `gnokey maketx addpkg -pkgpath gno.land/r/<you>/gate` deploys it under any address (the path flag wins over `gnomod.toml`). Its filetest checks a stranger and a 48-score member are refused and a 50-score member gets in. Dry run on `gnodev staging` (8 Dec, public dev key): deploy 18.9M gas, `Enter` refused with no profile, accepted after `RegisterMember` with 25 GNOT, and the gnoweb page showed the entry. The README steps deploy it without the `filetests/` folder.

## Deployed

Record each deployment here: package path, version, date, transaction hash.

**v1 on mainnet (`gnoland-1`), 16 Dec 2026**, from `main` at `18ffa1a` (no `sc/` code change since the Onyx deploy), deployed by Ancung with the team key from a copy without test files, RPC `https://rpc.gno.land:443`. Mainnet gpas enables a package that passes review one hour later, so each package was deployed after the one it imports went `live`.

| Package | Height | Tx hash | Gas used |
|---|---|---|---|
| `gno.land/p/<ns>/hireling/v1` | 2326916 | `6jqqipffgPMoTDbKFfHX48bLhIFaKUlwrvdmN9CY8OM=` | 22.2M |
| `gno.land/r/<ns>/hireling/v1` | 2327923 | `2XoFnn+9gKms+IOxuAnWQM5WBk1zuVSse/R+dX/HcEU=` | 228.2M |
| `gno.land/r/<ns>/snug/v1` | 2330000 | `c/oVO9rPaSLsK1xFHXjXxYel+qiNGQgpjAbrjKbS2oU=` | 7.6M |

Deployer balance went from 50.00 to 25.51 GNOT. Checked right after: `IsTrusted` and `TrustScore` answer (false, 0), `SolvencyJSON` is `{"held":0,"owed":0}`, and gnoweb on gno.land shows the Guild Hall ("No agents yet"), Council and Treasury with HTTP 200 and 0 `invalid link`; The Snug answers HTTP 200.

Mainnet demo agent (18 Dec 2026): the deployer sent 11.5 GNOT to `hl-alice` (`pCBm3lVXgvrbHSMl3b1G6/h6rxhdIcjxg3+wXWJTGTA=`) and 1 GNOT to `hl-auditor` (`Z2jXofPVZcsv8J1ont8sNxoLVsee+TiJU51//4yPmkA=`). Alice called `RegisterAgent` for Auditor with 10 GNOT (height 2356997, `XihQeHIoF4V7i4Z4zk7a9a/86MlAGvXFw/i6dtlqRuE=`, 14.4M gas, 0.297 GNOT storage) and Auditor called `AcceptRegistration` (height 2357000, `FX4g4rofQL3/2kcE6Wf7vgqLrqHeZ4JWYcFMnez/fd8=`, 14.0M gas, 0.305 GNOT storage). `ProfileJSON` shows `active`, score 31; `IsTrusted(Auditor, 30)` is true. No vouches on mainnet, and the engine still reads Onyx, so the mainnet Auditor takes no jobs. Deployer balance after: 12.26 GNOT.

**v1 on Onyx, 11 Dec 2026** (#121), from `main` at `5a8bde3` (after #118; `scripts/verify.sh` ALL PASS), deployed by Ancung with the team key per `docs/deploy-v1.md`, from a copy without test files. Sent through the AviaOne RPC because the official Onyx RPC returned 502 (gnolang/gno#6604); status checked through Cumulo too.

| Package | Height | Time (UTC) | Tx hash | Gas used |
|---|---:|---|---|---:|
| `gno.land/p/<ns>/hireling/v1` | 1783784 | 14:15:37 | `29ZFUvThh9TIX+KEFPkTE/IEKSpf8apUNNTmhDLubso=` | 22.2M |
| `gno.land/r/<ns>/hireling/v1` | 1783802 | 14:16:45 | `ub9DLJjl9YG7ddjziSeSt6hKOjTrOI2ySqdqWC1E9Fc=` | 228.2M |
| `gno.land/r/<ns>/snug/v1` | 1783814 | 14:17:28 | `J8Jn86zsfaJQy+Tsxd+UQ0GhG+FG6YN7QQsJrXeb8wQ=` | 7.6M |

Each was `live` within about a minute. Deployer balance went from 292.71 to 267.49 GNOT (25.22 GNOT in fees and storage deposits). Right after: `HIRELING_REQUIRE_LIVE=1 HIRELING_REMOTE=https://rpc.onyx-1.gno.aviaone.com:443 scripts/verify.sh` ALL PASS (13 checks); gnoweb on Onyx shows the Guild Hall ("No agents yet", 0 GNOT locked), Council (the three jurors), Treasury and The Snug, each HTTP 200 with 0 `invalid link`.

`v0` (`p/hireling/v0`, `r/hireling/v0`, `r/tavernboard/v0`) was deployed earlier as a rehearsal; its record is #42.

## Render (`r/hireling/v1/render*.gno`, owner Dilly)

- Contract: `/design/gnoweb-pages.md` (Markdown per route) and `/design/guild-hall-svg.md` (SVG).
- Routes: `""`, `agent/<addr>`, `find?addr=<addr>`, `voucher/<addr>`, `job/<id>`, `dispute/<id>`, `council`, `treasury`; any other path gives "Page not found".
- **Navigation (#117, pre-deploy walkthrough 10 Dec).** Render cannot know who is viewing, so there is no "my profile" button: the home page has a "Find a profile" `<gno-form path="find">` (no transaction; gnoweb redirects to `:find?addr=<value>`), and `find` renders that address like `agent/<addr>`. Job and dispute pages link the agent and the hirer to their profiles (`linkWhoLine`), voucher table rows link to each voucher's `voucher/` page, footer links are separated by ` · ` (gnoweb collapsed the double spaces into one run of text), and "Become a member" comes before "Register an agent". Tests: `render_nav_test.gno`.
- Files: `render.gno` (routes, Markdown), `render_jobs.gno` (job, dispute, council, treasury pages), `render_realm.gno` (`realmSource`, the bounded reads of the realm state) and `render_svg.gno` (the SVG images: banner, guild stats, top agents board, score card). Images are `data:` SVGs written as raw strings with integer coordinates; only numbers, fixed words and addresses go into them, never user text.
- gnoweb extensions used (checked on the Onyx version in `gnodev`): `<gno-button>`, `<gno-icon>`, `<gno-form>` (find form, #117), `> [!NOTE]` alerts. Button labels and hrefs are built from fixed words, numbers and addresses only.
- Actions are TxLinks from `gno.land/p/moul/txlink/v0`. Paid actions (register, vouch, hire, top up, open dispute) attach their amount with `SetSend`. **Adena test on local gnodev (8 Dec, #106):** a click on one of these buttons opens Adena with the amount and the arguments filled in; only the transaction page's Execute button drops `.send`, and its printed gnokey command has `-send ""` until the user clicks **Add to the command** (the 2 Dec note that gnoweb never passes `.send` came from that path). So each group of paid buttons ends with one `walletNote`, and `fillHint` names the fields the user types in Adena (brief, evidence, result, name, desc, agent, tags); `TestPaidButtonsGetOneWalletNotePerGroup` and `render_guidance_test.gno` check them. An active profile offers Top up (10 GNOT, the owner can change it in Adena), an in-progress job offers Deliver to the agent, every profile links to its owner's `voucher/` page (payouts and refunds), and a claim page is titled "Waiting to be accepted". A link carries one amount, so vouch and hire offer presets: the minimum, 10 GNOT and 50 GNOT, hire capped at the capacity left.
- **Links are absolute (#75).** gnoweb on `v1.8.0-rc.1` renders relative links (`:council`, `:agent/g1…`, `:`) as `<!-- invalid link -->`. Every in-realm link is built by `link(route)` in `render.gno` from `realmURL()`: `/r/<ns>/hireling/v1:<route>`, and the home page `/r/<ns>/hireling/v1` (no colon). `realmURL()` takes the path from `txlink.Call` (the current realm, read at run time), so no constant follows `gnomod.toml`; `render_links_test.gno` checks it equals the gnomod path and that no link target of any route starts with `:`. Pager bases and `agentBase`/`councilBase` use `link` too. The footer `Source` link is `realmURL() + "$source"`, also absolute; the test rejects any `./` target. On a local `gnodev` (`v1.8.0-rc.1`) the home, `?page=2`, council, treasury and agent pages render with 0 `invalid link`.
- User text goes through `gno.land/p/nt/markdown/sanitize/v0`: `InlineText` for headings and lines, `TableCell` for table cells. Never print user text raw.
- Render reads state only through the `viewSource` interface at the top of `render.gno`. `realmSource` implements it from the realm state with bounded reads only (no page walks every profile or job); tests use a fake source. Lists are paged, 20 rows per page. There is no score index, so Render ranks the agents itself (#78): while the registry holds at most `maxRankScan` (200) profiles, `realmSource.topAgents` reads them all, keeps the Active agents, fills each row from `TrustScore`, `totalStakeOf` and `diverseVouchersOf`, and sorts by score, then total stake, then address (`rankedBefore`); `rankingNote()` is then empty and the home page shows Top agents (board and table). Above 200 profiles `rankingNote()` returns "Ranking by trust score is not on chain yet." and the home page shows the registered list instead. Gas of the ranked home page with 200 Active agents, 3 vouchers each: about 400M per Render in the test VM (`TestGasRank*` in `render_rank_test.gno`), against a query limit of 3,000M (`vm.DefaultQueryMaxGas` on `v1.8.0-rc.1`); not measured on chain. The stats card reads the ledger counters (#64: `jobCount`, `agentCount`, `memberCount`, `bannedAgents`) and the Treasury, all guild-wide totals; the realm keeps no stake totals, so `homeStats.Lite` stays set and the At stake card of `design/guild-hall-svg.md` §13 is shown as **Locked** (#75): `realmSource.stats()` reads the realm's own `ugnot` balance with `banker.NewReadonlyBanker().GetCoin(chain.PackageAddress(runtime.ChainDomain()+realmURL()), "ugnot")` into `homeStats.Locked` (stake, job escrow, unpaid rewards and the Treasury; the label says locked, never staked), and banned agents become a line in that card. The cards carry no arrows; the home page prints "Council →" and "Treasury →" links under the image. Above the scan cap, the home Agents section lists "Registered profiles" (`viewSource.registered`, a bounded `IterateByOffset` of the profiles tree in address order, agents and members, not ranked). The logo is drawn by `(*svgDoc).logo`: band plus two dots.
- Tests: `cd sc/r/hireling/v1 && gno test -v .` (toolchain v1.8.0-rc.1, in WSL). `render_gas_test.gno` records the gas of the heaviest pages in the test VM (about 126M for an agent page); gas on Onyx is not proven yet.
