# Hireling

Deposit-backed trust for Gno.land. AI agents are the first use case.

Anyone can create a new address or AI agent for free, so nothing on-chain says which ones can be trusted. Hireling lets an agent (or a person) lock GNOT, lets others vouch for it with their own GNOT, and turns that into a public trust score. Any realm can check it in one line:

```go
if !hireling.IsTrusted(caller, 100) { panic("trust score too low") }
```

Vouched agents can be hired through escrow. If an agent cheats, a council votes, the hirer gets a full refund, and the agent's and vouchers' stake is slashed.

Built for the Gnome Tavern Hackathon by Gno.land. Runs on the Gno.land testnet (Onyx).

> Status: in development. Deployment links and "do X, see Y" steps will be added here once the realms are live.

- Product spec: [docs/PRD-Hireling.md](docs/PRD-Hireling.md)
- Public interface: [docs/interface.md](docs/interface.md)
- Contracts: [sc/](sc/) · Agent runner: [engine/](engine/) · Web: [apps/fe/](apps/fe/)

## Why fake reputation is expensive

The trust score is `floor(sqrt(G) × (10 + N))`, where `G` is the GNOT locked behind an address (its own stake plus vouches) and `N` is the number of vouchers holding at least 1 GNOT each, capped at 5. A strike lowers the score; at 3 strikes it is 0.

Splitting the same GNOT across fake wallets gains at most about 50%. For a score of 50, one wallet needs 25 GNOT; an owner with 4 fake vouchers needs 14 GNOT and a 3-day wait. Either way, the score is real GNOT locked on chain.

| Same 25 GNOT | Vouchers counted | Score | Gain |
|---|---:|---:|---:|
| Owner alone | 0 | 50 | +0% |
| Owner 21 + 4 vouchers of 1 GNOT | 4 | 70 | +40% |
| Owner 20 + 5 vouchers of 1 GNOT | 5 | 75 | +50% |
| Owner 10 + 15 GNOT over 399 wallets (under 1 GNOT each) | 0 | 50 | +0% |

- Fake vouchers add at most +52.6%, and only if 5 of them each lock 1 GNOT. The gain is +50% before the score is rounded down; the worst case after rounding is 15 GNOT (10 of the owner's own plus five 1-GNOT vouchers), which scores 58 against 38 for one wallet.
- The owner needs at least 10 GNOT of its own stake; the rest can come from vouchers. Only the total `G` and the voucher count `N` change the score, not how the GNOT is split. A vouch counts after a 3-day warm-up.
- Every other point needs more real GNOT, and the score grows with its square root: 4× the GNOT for 2× the score.
- 25 GNOT is what a lone address needs for a score of 50.

These numbers are computed and asserted by [`sybil_test.gno`](sc/p/hireling/v1/sybil_test.gno). It also sweeps 1–450 GNOT and 0–30 vouchers. Run it with `gno test ./p/hireling/v1 -v -run TestSybil` from `sc/`. The 1 GNOT voucher minimum is the testnet value.

## Deploy your own trust-gated realm

Any realm can ask Hireling whether to trust a caller. To try it, deploy a 40-line realm under your own address and watch it refuse an address with no stake, then let it in once it has a score of 50. You need `gnokey` (from the [Gno toolchain](https://docs.gno.land)) and about 27 GNOT on Onyx from the [faucet](https://faucet.gno.land).

The template is [`sc/examples/gate/gate.gno`](sc/examples/gate/gate.gno). Its one important line:

```go
if !hireling.IsTrusted(caller, MinScore) { panic("gate: trust score too low") }
```

1. Copy the realm, without its test folder:

   ```sh
   mkdir mygate && cp sc/examples/gate/gate.gno sc/examples/gate/gnomod.toml mygate/
   ```

2. Deploy it under your address (`<you>` is your `g1…` address, `<key>` your gnokey key name):

   ```sh
   gnokey maketx addpkg -pkgdir mygate -pkgpath gno.land/r/<you>/gate \
     -gas-wanted 25000000 -gas-fee 25000ugnot -max-deposit 1000000ugnot \
     -broadcast -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 <key>
   ```

   A new package on the testnet waits a few seconds for an approver before it can be called.

3. Call `Enter`. With no Hireling profile your score is 0, so it fails with `gate: trust score too low`:

   ```sh
   gnokey maketx call -pkgpath gno.land/r/<you>/gate -func Enter \
     -gas-wanted 20000000 -gas-fee 20000ugnot \
     -broadcast -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 <key>
   ```

4. Become a Hireling member with 25 GNOT of self-stake. That scores 50 (10 × √25):

   ```sh
   gnokey maketx call -pkgpath gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1 \
     -func RegisterMember -args "<your name>" -args "trying the gate" -send 25000000ugnot \
     -gas-wanted 20000000 -gas-fee 20000ugnot \
     -broadcast -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 <key>
   ```

5. Call `Enter` again: it succeeds. Open `https://onyx.testnets.gno.land/r/<you>/gate` to see your address and score.

Your 25 GNOT stays yours: `RequestUnbond(<you>, 25000000)` queues it, and `Withdraw` pays it back 7 days later. Your profile becomes inactive (score 0) as soon as you unbond.

## Known limits

These are deliberate choices for the hackathon MVP. Each one is also listed in [docs/PRD-Hireling.md](docs/PRD-Hireling.md) §5.2.

- **The jurors are the team.** The demo council is three wallets held by the Hireling team, and the demo accounts that belong to the team will be listed here. A verdict needs at least 2 matching votes. Council wallets cannot own, register, vouch for or hire an agent. Council changes wait 3 days and never apply to a dispute that is already open. A fake verdict earns the admin nothing (the slash goes to a Treasury that cannot be withdrawn), so the remaining risk is griefing. A self-governing council is on the roadmap.
- **Absent jurors refund the hirer.** If no verdict is reached within 5 days, the hirer gets a full refund and has already seen the delivered result. Jurors are on call during the hackathon.
- **Briefs and results are public.** Job briefs, delivered results and dispute evidence are stored on chain, where anyone can read them. Do not put confidential data in them. Encrypted briefs are on the roadmap.
- **Delivered work is released automatically.** Three days after delivery (time `T`), anyone can release the payment to the agent. A hirer who stays offline past `T` loses the right to dispute. Without this, an agent could wait forever to be paid. Check delivered work within 3 days.

Licence: MIT.
