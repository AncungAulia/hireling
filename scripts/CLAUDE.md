# CLAUDE.md: scripts/

Setup, deploy and seed scripts. Owner: Wikan. Root rules in `/CLAUDE.md` also apply.

- `verify.sh`: run from the repo root in WSL, no arguments, no key. Checks the toolchain against the version pinned in `sc/CLAUDE.md`, `gno fmt`, `gno lint`, `gno test` per package under `sc/`, and (online) that each deployed realm answers `Render("")` through `vm/qeval`. Prints `PASS`/`FAIL`/`SKIP` per check and ends with `ALL PASS (n checks, m skipped)` or `FAILED (…)`, exit 1 on failure. A realm that is not deployed or not approved yet is `SKIP`, never a pass. Env: `HIRELING_LIVE` (realm paths, default the team `v1` realms), `HIRELING_REMOTE` (default Onyx RPC), `HIRELING_NO_LIVE=1` (offline).
- `setup-wsl.sh` (planned): installs the pinned Gno toolchain in WSL Ubuntu, with the version from `sc/CLAUDE.md`.
- `deploy.sh` (planned): deploys `sc/` packages to Onyx with the team deployer key. Only Ancung runs it against the team namespace.
- `seed.sh` (planned): creates demo profiles, vouches and jobs on testnet.
- Scripts read keys and endpoints from env vars, never from arguments or committed files. They print every transaction hash they produce.
