# CLAUDE.md: scripts/

Setup, deploy and seed scripts. Owner: Wikan. Root rules in `/CLAUDE.md` also apply.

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
  - **Skips:** it queries `ProfileJSON` through `vm/qeval` before each register step and skips the step when the profile exists.
  - **Council wallets only vote:** it dies if a demo key is one of the seeded council addresses (list in the script, copied from `sc/r/hireling/v1/council.gno`) or one in `HIRELING_COUNCIL_EXTRA`.
  - **Output:** each tx hash, then a markdown table `Step | Caller | Call | Tx hash` for the README. The password goes to gnokey on stdin (`-insecure-password-stdin`) and is masked in dry-run output.
  - **Test:** `bash scripts/test/seed-dry-run.sh` (cases fresh, existing, job, activate, council, password; `UPDATE=1` rewrites the goldens). `SEED_FAKE_PROFILES` and `SEED_FAKE_ADDRS` are test only. Live run on Onyx: not proven yet.
- Scripts read keys and endpoints from env vars, never from arguments or committed files. They print every transaction hash they produce.
