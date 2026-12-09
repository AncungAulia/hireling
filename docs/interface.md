# Hireling public interface (frozen)

This file is the contract between workstreams. `sc/` implements it; filetests, `engine/` and `apps/fe` are written against it. It changes only through an issue labelled `interface-change`, approved by Ancung, in its own PR.

Behaviour, numbers and edge cases are defined in [`PRD-Hireling.md`](PRD-Hireling.md); section references below point there.

> Status: **target interface for `v1`** (issues #26 and #40). Signatures follow interrealm v2 (`cur realm`) as described in `gno-notes.md`. Some of these changes have not been compiled in the realm yet; fix any syntax issue through an `interface-change` PR.
>
> **`v0` is a deploy rehearsal and differs.** Its interface is this file at commit `5e2d1a2`. It has no working jobs, disputes, `RequestUnbond` or `Withdraw`, so coins sent to it cannot be withdrawn. Do not build new features against `v0`.

## Conventions

- Package paths are versioned, because deployed packages are immutable: `gno.land/p/<ns>/hireling/v1`, `gno.land/r/<ns>/hireling/v1`, `gno.land/r/<ns>/snug/v1`, where `<ns>` is the team deployer address. A fix ships as a new version path (`v2`, …) and the realm and The Snug (`snug`) are redeployed against it; `sc/CLAUDE.md` names the current version (#19).
- Every state-changing function is a **crossing function** (`cur realm` first). Callers use `cross(cur)` from another realm; users call it with `gnokey maketx call`.
- Payments arrive with `-send` (ugnot only). The realm validates them with `IsUserCall()` + `OriginSend`. Functions that take no payment reject attached coins.
- All failures **panic** with a message starting with `hireling: ` (for example `hireling: price below minimum`). Returned errors are never used, because they do not revert state.
- Arguments are primitives only (`string`, `int`, `int64`, `uint64`, `bool`, `address`), so every function can be called from `gnokey` and TxLinks. Lists are comma-separated strings.
- Amounts are `int64` in ugnot. Times are Unix seconds.
- Read-only functions (no `cur realm`) are safe to call from other realms and through `vm/qeval`.

## `p/<ns>/hireling` (pure package)

Constants (PRD §5): `MinSelfStake`, `MinVouch`, `DiversityThreshold`, `DiversityCap`, `MinJobPrice`, `DisputeDepositBps`, `MinDisputeDeposit`, `AcceptWindow`, `DefaultDeadline`, `MaxDeadline`, `DisputeWindow`, `VoteWindow`, `UnbondDelay`, `VouchWarmup`, `SlashJobMultiplier`, `VoucherSlashBps` (the 10% limit), `MinVotes` (2), `FeeOwnerBps`, `FeeVoucherBps`, `FeeTreasuryBps`, `StrikeLimit`, `CouncilTimelock`, `MaxBrief`, `MaxResult`, `MaxEvidence`, `MaxName`, `MaxDesc`, `MaxWaitingJobs` (20).

```go
func ISqrt(x int64) int64
func TrustScore(totalStakeUgnot int64, diverseVouchers int, strikes int) int64   // PRD §6.1
func RequiredSelfStake(bannedAgents int) int64                                    // MinSelfStake × (1 + bannedAgents)
func SplitFee(price int64) (owner, vouchers, treasury int64)                      // sums exactly to price
func DisputeDeposit(price int64) int64                                            // max(10% of price, MinDisputeDeposit)
func JobCollateral(price int64) int64                                             // SlashJobMultiplier × price; panics if price <= 0 or on overflow

// An owner's self-stake. Invariant: 0 <= Locked <= Stake. Invalid amounts panic.
type Self struct{ Stake, Locked int64 }
func (s *Self) Free() int64                              // Stake - Locked
func (s *Self) TopUp(amount int64)
func (s *Self) Lock(price int64)                         // AcceptJob; panics if Free() < JobCollateral(price)
func (s *Self) Unlock(price int64)                       // accepted job closed without a guilty verdict
func (s *Self) SlashLocked(price int64) (removed int64)  // guilty verdict; removes exactly JobCollateral(price)
func (s *Self) TakeFree(amount int64)                    // owner unbond; panics if amount > Free()

// Share-based pool (PRD §9.3). O(1) per operation.
type Pool struct { /* TotalShares, TotalAmount, AccRewardPerShare, and the carried reward remainder */ }
func (p *Pool) Deposit(amount int64) (shares int64)
func (p *Pool) Withdraw(shares int64) (amount int64)
func (p *Pool) ValueOf(shares int64) int64
func (p *Pool) AddReward(amount int64)                       // carries the division remainder into the next call
func (p *Pool) PendingReward(shares, rewardDebt int64) int64
func (p *Pool) RewardDebt(shares int64) int64                // debt to store for a holder of `shares` now (#19)

// Cuts min(10% of both pools, 2 × price), pro rata, and returns the total removed.
func SlashVouchers(active, inactive *Pool, price int64) (removed int64)

// True when now >= unlockAt and no open job has a sequence number <= watermark.
// After a ban, the realm passes unlockAt = 0 for vouchers.
func CanExit(now, unlockAt int64, watermark uint64, hasOpen bool, oldestOpen uint64) bool

type Outcome int // Undecided, Guilty, NotGuilty
// PRD §9.5: a majority of (eligible - abstain), with at least MinVotes matching votes.
func Tally(eligible, yes, no, abstain int) Outcome
```

## `r/<ns>/hireling` (main realm)

### Registry (PRD F1, F1b)

```go
func RegisterAgent(cur realm, agent address, name, desc, tags string)  // owner; -send self-stake ≥ RequiredSelfStake; creates a claim keyed by agent + owner; rejects council wallets
func CancelRegistration(cur realm, agent address)                      // the claim's owner; refunds the claim to their claimable balance
func AcceptRegistration(cur realm, owner address)                      // the agent key; turns that owner's claim into an Active profile; rejects council wallets
func RegisterMember(cur realm, name, desc string)                      // -send self-stake ≥ MinSelfStake; rejects council wallets
func TopUpSelfStake(cur realm, target address)                         // owner; -send amount
```

### Stake (PRD F2)

```go
func Vouch(cur realm, target address)                       // -send ≥ MinVouch; inactive until VouchWarmup has passed; rejects council wallets
func Activate(cur realm, target address)                    // anyone; moves warmed-up vouches to the active pool
func RequestUnbond(cur realm, target address, amount int64) // voucher: leaves 0 or ≥ MinVouch; owner: free self-stake only; also works during a dispute
func Withdraw(cur realm)                                    // pays out unbonds that are ready (PRD F2) + pending rewards + claimable balance
```

### Jobs (PRD F3)

```go
func CreateJob(cur realm, agent address, brief string, deadlineDays int) uint64 // -send price ≤ capacityLeft; hirer is not the agent or owner; at most MaxWaitingJobs open jobs; locks nothing; returns job id; rejects council wallets
func AcceptJob(cur realm, id uint64)        // agent key, profile Active, before the accept deadline; locks JobCollateral(price)
func Deliver(cur realm, id uint64, result string) // agent key, before the work deadline; result ≤ MaxResult
func Approve(cur realm, id uint64)          // hirer
func Release(cur realm, id uint64)          // anyone, only when now ≥ T (DeliveredAt + DisputeWindow)
func CancelJob(cur realm, id uint64)        // agent/owner before Deliver; anyone from the accept deadline (open job) or work deadline (in_progress job); the hirer is refunded; an in_progress job also gives the agent 1 strike (no slash, lock released)
```

- **Work deadline:** `CreatedAt + deadlineDays`. `deadlineDays` is 0 to 30, and 0 means 7 (`DefaultDeadline`).
- **Accept deadline:** `min(CreatedAt + AcceptWindow, work deadline)`. Accepting or delivering needs `now <` its deadline. Anyone can cancel once `now >=` that deadline.
- **Waiting jobs:** every job with status `open` counts toward `MaxWaitingJobs`, even after it expires. Accepting or cancelling it frees its place.
- **Text:** the brief, result and evidence cannot be empty or contain only whitespace.

### Disputes and council (PRD F4, §9.5)

```go
func OpenDispute(cur realm, jobID uint64, evidence string) uint64 // hirer, only when now < T; -send DisputeDeposit(price)
func Vote(cur realm, disputeID uint64, choice, reason string)     // choice: "yes" (guilty) | "no" | "abstain"; reason may be empty, ≤ MaxDesc
func Resolve(cur realm, disputeID uint64)                         // anyone, once there is a verdict, after VoteWindow, or if < MinVotes jurors are eligible

func QueueCouncilChange(cur realm, member address, add bool) uint64 // admin; takes effect after CouncilTimelock; an added member must have no profile and no owner record
func ApplyCouncilChange(cur realm, changeID uint64)                 // anyone, after the timelock; re-checks an added member
```

The first admin is the team deployer address. If juror pay cannot be split evenly, the remainder goes to the Treasury.

### Trust API (read-only, PRD F5)

```go
func TrustScore(addr address) int64
func IsTrusted(addr address, min int64) bool // true when TrustScore(addr) >= min
```

### Read API for off-chain clients (read-only, for `engine` and `apps/fe` via `vm/qeval`)

```go
func OpenJobIDs(agent address) string // comma-separated ids of jobs in Open or InProgress for this agent
func JobJSON(id uint64) string         // {"id","agent","hirer","price","brief","result","status","createdAt","acceptedAt","deadline","deliveredAt","disputeId"}
func ProfileJSON(addr address) string  // {"addr","owner","kind","name","desc","status","selfStake","lockedStake","activeVouched","diverseVouchers","strikes","score","capacityLeft"}
func TreasuryBalance() int64
func SolvencyJSON() string             // P2, may not ship: {"held","owed"}. Do not depend on it
```

`OpenJobIDs` can return up to `MaxWaitingJobs` `open` jobs (expired ones included) and every `in_progress` job. Clients must check each job's status and deadlines.

`capacityLeft = (selfStake - lockedStake) / 2`, the highest job price an `active` agent can accept now. It is `0` for members and for profiles that are not `active`. A dispute does not change it.

A claim is not a profile, so it does not appear in `ProfileJSON` (`{}` if the address has no profile).

Status strings: profiles `active|inactive|banned`; jobs `open|in_progress|delivered|disputed|completed|cancelled|refunded`.

### Render routes (PRD §9.4)

`""` (home page), `agent/<addr>`, `job/<id>`, `dispute/<id>`, `voucher/<addr>`, `council`, `treasury`.

### Events (`chain.Emit`)

`AgentRegistered` (claim created), `RegistrationAccepted`, `RegistrationCancelled`, `MemberRegistered`, `SelfStakeToppedUp`, `Vouched`, `VouchActivated`, `UnbondRequested`, `Withdrawn`, `JobCreated`, `JobAccepted`, `JobDelivered`, `JobApproved`, `JobReleased`, `JobCancelled`, `DisputeOpened`, `Voted`, `DisputeResolved`, `Slashed`, `Struck`, `Banned`, `CouncilChangeQueued`, `CouncilChangeApplied`.

## `r/<ns>/snug` (demo consumer)

```go
func Post(cur realm, text string) // unless hireling.IsTrusted(caller, MinScore), panics with a message that starts with "snug: trust score too low" (then ": <score> of <MinScore>; add stake or get vouches on Hireling", #112)
func Render(path string) string
```
