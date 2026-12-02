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
- `seed.sh` (planned): creates demo profiles, vouches and jobs on testnet.
- Scripts read keys and endpoints from env vars, never from arguments or committed files. They print every transaction hash they produce.
