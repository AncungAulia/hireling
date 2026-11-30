# CLAUDE.md: scripts/

Setup, deploy and seed scripts. Owner: Wikan. Root rules in `/CLAUDE.md` also apply.

- `setup-wsl.sh` (planned): installs the pinned Gno toolchain in WSL Ubuntu, with the version from `sc/CLAUDE.md`.
- `deploy.sh` (planned): deploys `sc/` packages to Onyx with the team deployer key. Only Ancung runs it against the team namespace.
- `seed.sh` (planned): creates demo profiles, vouches and jobs on testnet.
- `gas-table.sh`: prints a markdown table with the gas, the gas fee in GNOT and the storage deposit of each v1 user action (issue #37). It starts a throwaway `gnodev` chain from `sc/` with a genesis history that has past timestamps (so the 3-day vouch warm-up and the 7-day unbond delay have passed), then measures each call with `gnokey maketx call -simulate only`; nothing is broadcast. It uses only the public gnodev dev key (and accounts derived from it) in a temporary gnokey home, never `~/.config/gno`. The gas price comes from the Onyx query `auth/gasprice` (1 ugnot per 1000 gas when written; it is dynamic). Reads (`TrustScore`, `IsTrusted`, `ProfileJSON` through `vm/qeval`) are queries and cost nothing. Run it in WSL from anywhere: `bash scripts/gas-table.sh`; it needs port 26657 free (`GNODEV_RPC_PORT` to change it). Two runs gave identical numbers (stated tolerance: 1%). Job and dispute actions are added when those realms land.
- Scripts read keys and endpoints from env vars, never from arguments or committed files. They print every transaction hash they produce.
