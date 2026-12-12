# Deploy v1 to Onyx: checklist

Who: Ancung only, with the team deployer key (`g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj`). Nobody else deploys to the team namespace. Run everything in WSL with the toolchain of `sc/CLAUDE.md`.

Packages, in this order (each one imports the one before):

1. `gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1`
2. `gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1`
3. `gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/snug/v1`

Packages are immutable. A mistake after step 2 means a new version path (`v2`) and a new deploy.

## Measured cost (9 Dec 2026, `main` at `f08c182`)

Measured on a throwaway `gnodev local` chain with the public dev key, by real `addpkg` broadcasts of the non-test files. Not measured on Onyx.

| Package | Files, bytes | Gas used | Storage | Storage deposit (100 ugnot/byte) |
|---|---|---:|---:|---:|
| `p/hireling/v1` | 9, 15,419 | 25.4M | 19,973 bytes | 2.00 GNOT |
| `r/hireling/v1` | 13, 174,987 | 257.5M | 218,830 bytes | 21.88 GNOT |
| `r/snug/v1` | 1, 3,984 | 24.1M | 7,329 bytes | 0.73 GNOT |

- Total storage deposit: about **24.6 GNOT**. Gas fees: about **0.37 GNOT** with the gas wanted below. Deployer balance on 8 Dec: 292.7 GNOT.
- Since the 8 Dec measurement, #102 (`solvency.gno`, the 13th file) and #110 (Render guidance) added 7.5 KB to `r/hireling/v1` (+0.53 GNOT deposit), and #111 (Post button, Hireling link) 1.1 KB to `r/snug/v1`.
- Onyx limits on 8 Dec (`/consensus_params`): `MaxTxBytes` 1,000,000 (the signed `r/hireling/v1` tx is about 185 KB), `MaxGas` per block 3,000,000,000. Gas price `auth/gasprice`: 1 ugnot per 1000 gas.
- The fee is paid in full whatever the gas used, so gas wanted is about 1.2 × the measured gas, not more.

## 1. Before the deploy

- [ ] Every PR that changes `sc/` and must ship is merged, in particular the Render ones (Render cannot change after the deploy). Check `gh pr list`.
- [ ] `git checkout main && git pull`, then `scripts/verify.sh` with `HIRELING_NO_LIVE=1`: `ALL PASS`. Note the commit hash: it is the deployed code.
- [ ] `gno version` prints `v1.8.0-rc.1`.
- [ ] Nothing is at the three paths yet: `gnokey query vm/qpkgmeta_json -data "<path>" -remote https://rpc.onyx.testnets.gno.land:443` gives `"status":"absent"` for each.
- [ ] Deployer balance is above 30 GNOT: `gnokey query bank/balances/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj -remote https://rpc.onyx.testnets.gno.land:443`.
- [ ] The gas price is still 1 ugnot per 1000 gas (`gnokey query auth/gasprice -remote …`). If it rose, raise each `-gas-fee` below by the same factor.
- [ ] Deploy in the morning, not near a deadline: a new package waits for an approver (see `docs/gno-notes.md`, "Package approval").

## 2. Deploy

**Deploy from a copy without the tests, never from the `sc/` folders.** `gnokey maketx addpkg -pkgdir` uploads every `.gno` file of the folder, `_test.gno` files and the `filetests/` folder included. For `r/hireling/v1` that is a tx of about 881 KB, and its RPC request goes over the node's 1 MB body limit: on a local node the call fails with `http: request body too large`. Without the tests the tx is about 185 KB. The chain does not store test files either way (same storage bytes with and without them, measured on `p/hireling/v1`), so leaving them out changes nothing on chain.

**If the official RPC answers 502 or times out** (it goes down several times a day, gnolang/gno#6604): use a third-party Onyx RPC for `R`. The v1 deploy on 11 Dec went through `https://rpc.onyx-1.gno.aviaone.com:443`, with status checked through `https://gno.rpc.testnet.cumulo.me:443`. First check that both report network `onyx-1` and the same block hash at one height. The tx is signed locally, so the RPC cannot change it; confirm the result through the second RPC. `scripts/verify.sh` takes `HIRELING_REMOTE=<rpc>`.

In WSL, from the repo root. `<key>` is the name of the deployer key in your local keybase; type the passphrase when gnokey asks.

```sh
R=https://rpc.onyx.testnets.gno.land:443
NS=g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj
D=$(mktemp -d)
for pkg in p/hireling/v1 r/hireling/v1 r/snug/v1; do
  mkdir -p "$D/$pkg"
  cp "sc/$pkg/gnomod.toml" "$D/$pkg/"
  find "sc/$pkg" -maxdepth 1 -name '*.gno' ! -name '*_test.gno' -exec cp {} "$D/$pkg/" \;
done
for pkg in p/hireling/v1 r/hireling/v1 r/snug/v1; do echo "$pkg: $(ls "$D/$pkg" | grep -c ".gno$") .gno"; done   # p 9, r/hireling 13, r/snug 1
cd "$D"

gnokey maketx addpkg -pkgdir p/hireling/v1 -pkgpath gno.land/p/$NS/hireling/v1 \
  -gas-wanted 32000000 -gas-fee 32000ugnot -max-deposit 2500000ugnot \
  -broadcast -chainid onyx-1 -remote $R <key>
```

- [ ] `OK!`. Copy the `TX HASH`.
- [ ] Wait until `vm/qpkgmeta_json` for that path says `"status":"live"`. Still `inert` after a minute: look the path up on https://gpas.latest.testnets.gno.land and ask on Discord. Do not go on while it is inert, because the next package imports it.

```sh
gnokey maketx addpkg -pkgdir r/hireling/v1 -pkgpath gno.land/r/$NS/hireling/v1 \
  -gas-wanted 310000000 -gas-fee 310000ugnot -max-deposit 25000000ugnot \
  -broadcast -chainid onyx-1 -remote $R <key>
```

- [ ] `OK!`, copy the `TX HASH`, wait for `"status":"live"`.

```sh
gnokey maketx addpkg -pkgdir r/snug/v1 -pkgpath gno.land/r/$NS/snug/v1 \
  -gas-wanted 29000000 -gas-fee 29000ugnot -max-deposit 1000000ugnot \
  -broadcast -chainid onyx-1 -remote $R <key>
```

- [ ] `OK!`, copy the `TX HASH`, wait for `"status":"live"`.

If a call fails, read the error before trying again: a failed tx in a block still costs its fee. `insufficient`/`out of gas` means raise the gas wanted for that package only. `request body too large` means test files were uploaded: deploy from the copy above.

Afterwards: `cd - && rm -rf "$D"`.

## 3. Right after the deploy

- [ ] `scripts/verify.sh` with `HIRELING_REQUIRE_LIVE=1`: `ALL PASS` (both v1 realms answer `Render("")`).
- [ ] Open https://onyx.testnets.gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1. The Guild Hall shows, "No agents yet" under Top agents, the Locked card shows 0. Click Council, Treasury and the footer links: no page says "invalid link" (view the page source if unsure).
- [ ] Council page lists the three jurors (Ancung, Dilly, Wikan).

Not proven before this step: gnoweb on Onyx renders the same as local `gnodev`, and `runtime.ChainDomain()` returns `gno.land` on Onyx (the Locked card reads the realm balance through it; after the seed it must show a non-zero value).

## 4. Demo data

Demo keys only (`KEY_ALICE`, `KEY_AUDITBOT`, `KEY_BOB`, `KEY_CAROL`, `KEY_DAVE` in `scripts/.env`), never the deployer key and never a council wallet (`seed.sh` checks this).

- [ ] Fund the demo keys (faucet, or a plain transfer). Needed per key, sends plus fees and deposits: alice about 12 GNOT, auditbot 1, bob 21, carol 11, dave 13.
- [ ] `set -a; . scripts/.env; set +a; SEED_JOB=1 bash scripts/seed.sh`. Keep the printed tx table.
- [ ] The Locked card now shows the seeded total (10 + 20 + 10 + 10 + 1 = 51 GNOT with the defaults). If it still shows 0, `runtime.ChainDomain()` differs on Onyx: open an issue.
- [ ] **3 days later:** `SEED_ACTIVATE=1 bash scripts/seed.sh`. Vouches count only after the warm-up and `Activate`; until then the agent has 0 vouchers counted. Record the demo video after this step.

## 5. Record

- [ ] `sc/CLAUDE.md`, "Deployed": each path, `v1`, the date, the tx hash, the commit hash. Mark `r/hireling/v1` and `r/snug/v1` as deployed in "Package paths".
- [ ] `README.md`: the live links and the "do X, see Y" steps.
- [ ] `apps/fe` env on Vercel already points at `gno.land/r/<ns>/hireling/v1`; check the landing reads live data.
- [ ] The engine (`engine/.env`, Dilly) points at the deployed realm.
