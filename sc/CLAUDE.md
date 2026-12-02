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
- `gno.land/r/<ns>/hireling/v0`
- `gno.land/r/<ns>/tavernboard/v0`

Packages are immutable: a fix ships as a new version path (`v1`, …), and the realm and tavernboard are redeployed against it (#19 U1). The current version is `v0`, live on Onyx (see "Deployed").

**`v0` is a deploy rehearsal: coins sent to `r/hireling/v0` cannot be withdrawn** (`Withdraw` is a stub, and a live package cannot be changed). Use only small amounts of testnet GNOT. `Render` shows this warning at the top of every path, and `render_test.gno` checks it. Withdrawals are planned for `v1` (#26).

`p/hireling/v0` is implemented (parameters, `ISqrt`, `TrustScore`, fees, `Pool`). In `r/hireling/v0` the registry (`registry.gno`), `Vouch` and `Activate` (`stake.gno`), the Trust API, `ProfileJSON` and `TreasuryBalance` (`trust.gno`) are implemented. `job.gno`, `dispute.gno`, `render.gno`, `RequestUnbond`, `Withdraw`, `OpenJobIDs` and `JobJSON` are still stubs (bodies panic with `hireling: not implemented`), and so is `r/tavernboard/v0`. `Activate` moves at most `maxActivatePerCall` (50) vouches per call; call it again for the rest.

## Seams

Private functions that job and dispute code call (#19 U9). None is crossing: the caller has already authenticated.

- `stake.gno` (Wikan): `addVoucherReward(agent, amount)` adds the voucher share to the Active pool, and sends it to the Treasury when the pool has no shares. `slashVouchers(agent) (removed int64)` cuts both pools (warm-up vouches and queued unbonds included) by `VoucherSlashBps` and returns the total; it does not touch the Treasury, so the caller must pass `removed` to `addTreasury`. `creditBalance(who, amount)` adds to the pull ledger that `Withdraw` (v1) pays. `addTreasury(amount)` is the only way the Treasury grows, and nothing reduces it.
- `seam_stubs.gno` (stubs until Ancung's files land): `isFrozen(agent) bool` (moves to `dispute.gno`) and `activeJobValue(agent) int64` (moves to `job.gno`). Delete each stub when the real function arrives.

## Realm tests

Unit tests in `sc/r/hireling/v0` share helpers in `testenv_test.gno`.

- Start every test with `reset(cur)` (package state persists between tests) and switch caller with `asUser(cur, addr)` or `asCode(cur)`. `testing.SetRealm` only works from a frame that has `cur`, so every helper that calls it takes `cur` first; `SetOriginCaller` does not change `IsUserCall`.
- `pay(amt)` attaches ugnot like `-send`. `testing.SkipHeights` (5 s per height, `days(n)`) clears the origin send, so call `pay` again after `days()`.
- Assert aborts with `mustAbort(t, cur, label, func(cur realm) { F(cur, ...) })`, which uses `revive`. Closures need the parameter named `cur`.

## Deployed

Record each deployment here: package path, version, date, transaction hash.

### `v0` on Onyx (`onyx-1`), 2 Dec 2026

Deployed by Ancung from `main` at `7bbf705` (#23, #24), in this order. Each package was `live` before the next was sent.

| Package | Height | Gas used | Storage deposit | Transaction hash |
|---|---:|---:|---:|---|
| `gno.land/p/<ns>/hireling/v0` | 1563189 | 35,788,359 | 1.3677 GNOT | `HzfHtwtS3408placSJ6l0PC55sJ8iKKamNUN5WRgx7I=` |
| `gno.land/r/<ns>/hireling/v0` | 1563266 | 73,723,392 | 5.2858 GNOT | `FYmmBrTpoax059reR0qqB+vE/fxnwtqLtMnsl58gukQ=` |
| `gno.land/r/<ns>/tavernboard/v0` | 1563302 | 3,312,301 | 0.2991 GNOT | `w9/VilTpm+Mk38BGc6KfbUKKgcwAP2rSAiNUc8D3kMM=` |

- Total cost 7.29 GNOT (gas fees 0.34 GNOT, deposits 6.95 GNOT), measured from the deployer balance (300 → 292.7074 GNOT).
- **Onyx approval, as seen this time:** `addpkg` returns `OK!` and leaves the package `inert` ("waiting for a package approver to enable it") until an approver enables it; `vm/qpkgmeta_json` then reports `live`. The storage deposit is taken when the transaction is sent, not at approval. `p/hireling/v0` was sent at 03:12:50 UTC and was `live` by 03:16 UTC; the other two were `live` within minutes. Later approvals may take longer.
- Checked on Onyx after deployment: `p/hireling/v0.TrustScore(10000000, 0, 0)` = 31, `r/hireling/v0.TrustScore(<ns>)` = 0, `Render("")` of `r/hireling/v0` starts with the v0 warning, `r/tavernboard/v0` renders its stub page.
- gnoweb: <https://latest.testnets.gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0> (redirects to `onyx.testnets.gno.land`) and `…/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/tavernboard/v0`.
