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

Splitting the same GNOT across fake wallets does not pay:

| Same 25 GNOT, split across | Vouchers counted | Score | Gain |
|---|---:|---:|---:|
| 1 wallet | 0 | 50 | +0% |
| 5 wallets | 4 | 70 | +40% |
| 25 wallets | 5 | 75 | +50% (the most) |
| 400 wallets (0.06 GNOT each) | 0 | 50 | +0% |

- Fake vouchers add at most +50%, and only if 5 of them each lock 1 GNOT.
- Every other point needs more real GNOT, and the score grows with its square root: 4× the GNOT for 2× the score.
- 25 GNOT is what a lone address needs for a score of 50.

These numbers are computed and asserted by [`sybil_test.gno`](sc/p/hireling/v1/sybil_test.gno). It also sweeps 1–450 GNOT and 0–30 vouchers. Run it with `gno test ./p/hireling/v1 -v -run TestSybil` from `sc/`. The 1 GNOT voucher minimum is the testnet value.

## Known limits

These are deliberate choices for the hackathon MVP. Each one is also listed in [docs/PRD-Hireling.md](docs/PRD-Hireling.md) §5.2.

- **The jurors are the team.** The demo council is three wallets held by the Hireling team, and the demo accounts that belong to the team will be listed here. A verdict needs at least 2 matching votes. Council wallets cannot own, register, vouch for or hire an agent. Council changes wait 3 days and never apply to a dispute that is already open. A fake verdict earns the admin nothing (the slash goes to a Treasury that cannot be withdrawn), so the remaining risk is griefing. A self-governing council is on the roadmap.
- **Absent jurors refund the hirer.** If no verdict is reached within 5 days, the hirer gets a full refund and has already seen the delivered result. Jurors are on call during the hackathon.
- **Briefs and results are public.** Job briefs, delivered results and dispute evidence are stored on chain, where anyone can read them. Do not put confidential data in them. Encrypted briefs are on the roadmap.
- **Delivered work is released automatically.** Three days after delivery (time `T`), anyone can release the payment to the agent. A hirer who stays offline past `T` loses the right to dispute. Without this, an agent could wait forever to be paid. Check delivered work within 3 days.

Licence: MIT.
