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
- `setup-wsl.sh`: run `bash scripts/setup-wsl.sh` in WSL Ubuntu. Installs the pinned Gno toolchain. It needs no arguments and no key.
  - **Pin:** `GNO_TAG` and `GNO_COMMIT` are literals in the script, copied from "Stack" in `sc/CLAUDE.md`. Change both together.
  - **Binaries:** downloads `gno_linux_amd64`, `gnokey_linux_amd64` and `gnodev_linux_amd64` from the GitHub release of `gnolang/gno`, checks each against the release `CHECKSUMS.txt` before installing any, and installs them into `~/.local/bin`.
  - **GNOROOT:** an existing `GNOROOT` whose `git rev-parse HEAD` is the pinned commit is reused. Otherwise it makes a shallow clone at the tag in `${HIRELING_GNOROOT:-$HOME/.cache/hireling/gno}` and fails if the commit differs. It never deletes an existing directory.
  - **Checks:** `gno version` must equal the pin; `gnokey --help` and `gnodev --help` must print their usage. It prints the `PATH` and `GNOROOT` lines to add to `~/.bashrc` and never edits it.
  - **Idempotent:** with the right binaries and `GNOROOT` it prints `already installed` and changes nothing. apt runs only for a missing `git`, `curl`, `tar` or `sha256sum`.
  - **Env:** `DRY_RUN=1` prints the commands that change the system. `FORCE=1` skips the WSL check. `HIRELING_TEST_CORRUPT=1` is test only: it damages the downloaded `gno` to prove the checksum check fails.
- `lib.sh`: helpers `log`, `die`, `need`, `run` (prints instead of running when `DRY_RUN=1`). Source it, do not run it.
- `deploy.sh` (planned): deploys `sc/` packages to Onyx with the team deployer key. Only Ancung runs it against the team namespace.
- `seed.sh`: creates the demo profiles, vouches and a job. Run `set -a; . scripts/.env; set +a; bash scripts/seed.sh`; env names are in `scripts/.env.example`, the full list is in the script header.
  - **Steps:** alice `RegisterAgent`, auditbot `AcceptRegistration`, bob and carol `Vouch`, dave `RegisterMember`, then dave `CreateJob` only with `SEED_JOB=1`. `SEED_ACTIVATE=1` runs only `Activate(<auditbot>)`; run it 3 days after the vouches, as a vouch counts only after `VouchWarmup`.
  - **Re-runs:** each step that returns a tx hash is appended to a state file as `<step-name> <tx-hash>` (default `${SEED_STATE:-$HOME/.cache/hireling/seed-<chain>-<realm>.state}`, outside the repo; never written in `DRY_RUN`). A later run prints `skip <step>: done in <hash>` and sends nothing. Step names: `register-agent`, `accept-registration`, `vouch-bob`, `vouch-carol`, `register-member`, `create-job`. `Activate` is not recorded. `SEED_FORCE=<step>[,<step>]` re-runs named steps. The realm has no read API for vouches or claims, so the state file is the only signal for them; for the register steps `ProfileJSON` (via `vm/qeval`) is a second signal that covers a lost state file.
  - **Council wallets only vote:** it dies if a demo key is one of the seeded council addresses (list in the script, copied from `sc/r/hireling/v1/council.gno`) or one in `HIRELING_COUNCIL_EXTRA`.
  - **Output:** each tx hash, then a markdown table `Step | Caller | Call | Tx hash` for the README. The password goes to gnokey on stdin (`-insecure-password-stdin`) and is masked in dry-run output.
  - **Test:** `bash scripts/test/seed-dry-run.sh` (cases fresh, existing, job, activate, rerun, force, record, no-write, council, password; `UPDATE=1` rewrites the goldens). `SEED_FAKE_PROFILES` and `SEED_FAKE_ADDRS` are test only; the tests set `SEED_STATE` to feed a state file. Live run on Onyx: not proven yet.
- Scripts read keys and endpoints from env vars, never from arguments or committed files. They print every transaction hash they produce.
