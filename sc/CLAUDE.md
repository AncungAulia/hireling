# CLAUDE.md: sc/

Gno packages for Hireling. Owners: Wikan (`p/hireling`; `r/hireling` registry, stake, trust; `r/tavernboard`; filetests), Dilly (`r/hireling/render.gno`), Ancung (`r/hireling` jobs, disputes, council; deployer key; final review). Root rules in `/CLAUDE.md` also apply.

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
│   └── render.gno          gnoweb pages + SVG
└── r/tavernboard/        demo consumer realm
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
- `gno.land/r/<ns>/hireling/v1` (not deployed)
- `gno.land/r/<ns>/tavernboard/v0`

Packages are immutable: a fix ships as a new version path (`v1`, …), and the realm and tavernboard are redeployed against it (#19 U1). The current version is `v0` (v1 is not deployed).

**`v0` is a deploy rehearsal: coins sent to `r/hireling/v0` cannot be withdrawn** (`Withdraw` is a stub, and a live package cannot be changed). Use only small amounts of testnet GNOT. `Render` shows this warning at the top of every path, and `render_test.gno` checks it. Withdrawals work in `v1` (#26), whose pages do not show this warning.

`p/hireling/v1` is implemented but not deployed; the current deployed-target version is still `v0`. It is written against the v1 interface in PR #27 (draft, issue #26): `Self` and `JobCollateral` (no `OwnerSlash`), `SlashVouchers` (no exported `Pool.Slash`), `Pool.AddReward` with a carried `RewardRemainder`, `CanExit`, `Tally` and `MinVotes`, plus `MaxWaitingJobs` (20, issue #40). `r/hireling/v1` (issue #26) is ported to it: registry with claims (`RegisterAgent`, `AcceptRegistration(owner)`, `CancelRegistration`), `RequestUnbond` (voucher watermark, owner free stake only, no freeze: it also works during a dispute, issue #40), `Withdraw` (balance, rewards of up to 50 positions, ready entries; bounded per call), `hasStakeIn`, `refreshStatus`, and `ProfileJSON` with `lockedStake`. `job.gno`, `dispute.gno`, `render.gno`, `OpenJobIDs` and `JobJSON` are still stubs in v1. `p/hireling/v0` is implemented (parameters, `ISqrt`, `TrustScore`, fees, `Pool`). In `r/hireling/v0` the registry (`registry.gno`), `Vouch` and `Activate` (`stake.gno`), the Trust API, `ProfileJSON` and `TreasuryBalance` (`trust.gno`) are implemented. `job.gno`, `dispute.gno`, `render.gno`, `RequestUnbond`, `Withdraw`, `OpenJobIDs` and `JobJSON` are still stubs (bodies panic with `hireling: not implemented`), and so is `r/tavernboard/v0`. `Activate` moves at most `maxActivatePerCall` (50) vouches per call; call it again for the rest.

## Seams

Private functions that job and dispute code call (#19 U9). None is crossing: the caller has already authenticated.

- `stake.gno` (Wikan): `addVoucherReward(agent, amount)` adds the voucher share to the Active pool, and sends it to the Treasury when the pool has no shares. `slashVouchers(agent) (removed int64)` (v0) cuts both pools (warm-up vouches and queued unbonds included) by `VoucherSlashBps` and returns the total (v1 takes `price` too, see below); it does not touch the Treasury, so the caller must pass `removed` to `addTreasury`. `creditBalance(who, amount)` adds to the pull ledger that `Withdraw` (v1) pays. `addTreasury(amount)` is the only way the Treasury grows, and nothing reduces it.
- v1 `stake.gno`: `slashVouchers(agent, price) (removed int64)` calls `phl.SlashVouchers` (min of 10% and `JobCollateral(price)`, split pro rata; the caller still routes `removed` to `addTreasury`). `hasStakeIn(target, voucher) bool` is O(1): it counts warm-up vouches, the position and unbond entries until they are paid, so `OpenDispute` can exclude jurors.
- v1 score path: `TrustScore` calls `diverseVouchersOf` (N, capped at `DiversityCap`). Each `Stake` keeps a private index `byShares` of open positions (key `seqKey(shares) + "/" + voucher`, value the voucher address; written only by `Stake.setShares`, which every change of `Position.Shares` goes through). All Active positions share one share price, so `diverseVouchersOf` reads from the largest position and stops at the first one below `DiversityThreshold` or after `DiversityCap` hits: at most `DiversityCap+1` entries, whatever the number of positions (test VM: 72.6M gas per call with 1,000 sub-threshold positions before, 441k after). `RequestUnbond` also burns shares that are left worth 0 after a partial unbond, so a worthless position does not stay open. `RegisterAgent` tags: `""` is no tags; an empty element (`a,,b`, `,a`, `a,`) aborts.
- `registry.gno`: `refreshStatus(p *Profile)` sets Active to Inactive when `p.Self.Stake < requiredStakeOf(p)` (`RequiredSelfStake(bans)` for an agent, `MinSelfStake` for a member), never touches Banned, never reactivates (`TopUpSelfStake` does). Call it after an owner slash.
- `seam_stubs.gno` is gone in v1. There is no freeze and no `ActiveDisputes` field (issue #40, PRD 5.2 #34): `RequestUnbond` works during a dispute, and what protects the stake is that a disputed job stays in `OpenJobs` until `Resolve`, so a voucher is paid only after every job accepted before the request has closed. `activeJobValue` no longer exists.

Who maintains which `Profile` field in v1 (`registry.gno` declares it):

- Wikan: `Self.Stake` (top-up, owner unbond), `Status` except the ban.
- Ancung (`job.gno`): `AcceptSeq` (starts at 0; the first accepted job gets 1), `OpenJobs` (key `seqKey(AcceptSeq)`, 20-digit zero-padded, value is the job; the first key is read as the oldest open job; keep a disputed job in it until `Resolve` closes it, because that is what holds back the vouchers' payout), `WaitingJobs` (jobs not accepted yet, at most `MaxWaitingJobs`; starts at 0), `Self.Locked` (only through `Self.Lock`, `Unlock`, `SlashLocked`). Ancung (`dispute.gno`): `Strikes`, `Status = StatusBanned`, `owners` ban count.

## Realm tests

Unit tests in `sc/r/hireling/v0` and `sc/r/hireling/v1` share helpers in each `testenv_test.gno`. v1 adds test seams for what job and dispute code will do: `seamAcceptJob(agent, price)`, `seamCloseJob(agent, seq, price)`, a dispute simulated as "the job stays open" (`seamAcceptJob` without `seamCloseJob`), and `acceptAs(cur, agent, owner)`.

- Start every test with `reset(cur)` (package state persists between tests) and switch caller with `asUser(cur, addr)` or `asCode(cur)`. `testing.SetRealm` only works from a frame that has `cur`, so every helper that calls it takes `cur` first; `SetOriginCaller` does not change `IsUserCall`.
- `pay(amt)` attaches ugnot like `-send`. `testing.SkipHeights` (5 s per height, `days(n)`) clears the origin send, so call `pay` again after `days()`.
- Assert aborts with `mustAbort(t, cur, label, func(cur realm) { F(cur, ...) })`, which uses `revive`. Closures need the parameter named `cur`.
- Adversarial filetests live in `sc/r/hireling/v1/filetests/adv_NN_<slug>_filetest.gno` and run with the package (`gno test ./r/hireling/v1/ -v`; `-run` does not select them). Each is a self-contained `main` package: first line `// PKGPATH: gno.land/r/test/<name>`, `package <name>`, `func main(cur realm)`, helper block copied from `adv_00_harness_filetest.gno`, golden `// Output:` with one `<label>: ok` line per check. Realm calls use `cross(cur)` with the outer `cur`, also inside `revive` closures.
- Filetests (`r/hireling/v1/filetests/adv_*_filetest.gno`) run inside `gno test ./r/hireling/v1/`. A filetest file name and its package name must be lowercase (`adv_12_dispute_release_boundary_t`): gno rejects an uppercase letter with "invalid file name". They act as the three council jurors seeded at `init` (`g1hfy…` is also the admin) with `testing.SetRealm(testing.NewUserRealm(addr))`; they have no other way into `seedCouncil`. They resolve `p/hireling/v1` from the workspace, so a change to the package shows in them at once.

## Deployed

Nothing deployed yet. Record each deployment here: package path, version, date, transaction hash.
