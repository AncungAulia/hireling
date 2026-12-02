# CLAUDE.md: scripts/

Setup, deploy and seed scripts. Owner: Wikan. Root rules in `/CLAUDE.md` also apply.

- `verify.sh`: run from the repo root in WSL, no arguments, no key.
  - **Checks:** the toolchain is exactly the version pinned in `sc/CLAUDE.md`; `gno fmt`; `gno lint`; `gno test` per package under `sc/` (no packages found is a `FAIL`); and, online, each realm's status from `vm/qpkgmeta_json`. A `live` realm must answer `Render("")` through `vm/qeval`.
  - **Output:** `PASS`/`FAIL`/`SKIP` per check, then `ALL PASS (n checks, m skipped)` or `FAILED (…)`, with exit 1 on failure.
  - **Realm status:** `absent` or `inert` is a `SKIP` that names the status, never a pass. A connection error or any other answer is a `FAIL`.
  - **Env:**
    - `HIRELING_LIVE`: realm paths, default the team `v1` realms.
    - `HIRELING_REMOTE`: default Onyx RPC.
    - `HIRELING_NO_LIVE=1`: offline.
    - `HIRELING_REQUIRE_LIVE=1`: every realm must be `live` and answer. A status other than `live`, a missing `gnokey`, an empty list or `HIRELING_NO_LIVE=1` fails. Use this mode in the README and the submission.
  - **Limit:** a live `Render("")` shows that the realm answers, not that the deployed code matches this repo.
- `setup-wsl.sh` (planned): installs the pinned Gno toolchain in WSL Ubuntu, with the version from `sc/CLAUDE.md`.
- `deploy.sh` (planned): deploys `sc/` packages to Onyx with the team deployer key. Only Ancung runs it against the team namespace.
- `seed.sh` (planned): creates demo profiles, vouches and jobs on testnet.
- Scripts read keys and endpoints from env vars, never from arguments or committed files. They print every transaction hash they produce.
