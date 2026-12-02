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
- `gno.land/r/<ns>/tavernboard/v0`

Packages are immutable: a fix ships as a new version path (`v1`, …), and the realm and tavernboard are redeployed against it (#19 U1). The current version is `v0` (v1 is not deployed).

`p/hireling/v1` is implemented but not deployed; the current deployed-target version is still `v0`. It is written against the v1 interface in PR #27 (draft, issue #26): `Self` and `JobCollateral` (no `OwnerSlash`), `SlashVouchers` (no exported `Pool.Slash`), `Pool.AddReward` with a carried `RewardRemainder`, `CanExit`, `Tally` and `MinVotes`, plus `MaxWaitingJobs` (20, issue #40). `r/hireling` is not ported to it yet. `p/hireling/v0` is implemented (parameters, `ISqrt`, `TrustScore`, fees, `Pool`). `r/hireling/v0` and `r/tavernboard/v0` are still stubs (bodies panic with `hireling: not implemented`).

## Deployed

Nothing deployed yet. Record each deployment here: package path, version, date, transaction hash.
