// Package hireling holds the pure parts of Hireling: parameters, trust-score
// math, share accounting and the fee split. Interface stubs only; see
// docs/interface.md.
package hireling

// Parameters (PRD section 5, testnet demo values). Amounts are ugnot, times are
// seconds, Bps are basis points.
const (
	MinSelfStake       int64 = 10_000_000 // 10 GNOT
	MinVouch           int64 = 1_000_000  // 1 GNOT
	DiversityThreshold int64 = 1_000_000  // 1 GNOT (testnet demo)
	DiversityCap       int   = 5          // vouchers
	MinJobPrice        int64 = 100_000    // 0.1 GNOT (testnet demo)
	DisputeDepositBps  int64 = 1_000      // 10%
	MinDisputeDeposit  int64 = 100_000    // 0.1 GNOT (testnet demo)

	AcceptWindow    int64 = 2 * 86_400  // 2 days
	DefaultDeadline int64 = 7 * 86_400  // 7 days
	MaxDeadline     int64 = 30 * 86_400 // 30 days
	DisputeWindow   int64 = 3 * 86_400  // 3 days
	VoteWindow      int64 = 5 * 86_400  // 5 days
	UnbondDelay     int64 = 7 * 86_400  // 7 days
	VouchWarmup     int64 = 3 * 86_400  // 3 days
	CouncilTimelock int64 = 3 * 86_400  // 3 days

	SlashJobMultiplier int64 = 2     // owner slash = 2 x job price
	VoucherSlashBps    int64 = 1_000 // 10%
	FeeOwnerBps        int64 = 8_000 // 80%
	FeeVoucherBps      int64 = 1_500 // 15%
	FeeTreasuryBps     int64 = 500   // 5%
	StrikeLimit        int   = 3

	MaxBrief    int = 2048
	MaxResult   int = 4096
	MaxEvidence int = 2048
	MaxName     int = 32  // PRD §5.2 #21, NFR-06
	MaxDesc     int = 280 // PRD §5.2 #21, NFR-06
)

const notImplemented = "hireling: not implemented"

func ISqrt(x int64) int64 {
	panic(notImplemented)
}

func TrustScore(totalStakeUgnot int64, diverseVouchers int, strikes int) int64 {
	panic(notImplemented)
}

func RequiredSelfStake(bannedAgents int) int64 {
	panic(notImplemented)
}

func SplitFee(price int64) (owner, vouchers, treasury int64) {
	panic(notImplemented)
}

func DisputeDeposit(price int64) int64 {
	panic(notImplemented)
}

func OwnerSlash(price, selfStake int64) int64 {
	panic(notImplemented)
}

// Pool is a share-based pool (PRD section 9.3).
type Pool struct {
	TotalShares       int64
	TotalAmount       int64
	AccRewardPerShare int64
}

func (p *Pool) Deposit(amount int64) (shares int64) {
	panic(notImplemented)
}

func (p *Pool) Withdraw(shares int64) (amount int64) {
	panic(notImplemented)
}

func (p *Pool) ValueOf(shares int64) int64 {
	panic(notImplemented)
}

func (p *Pool) Slash(bps int64) (removed int64) {
	panic(notImplemented)
}

func (p *Pool) AddReward(amount int64) {
	panic(notImplemented)
}

// RewardDebt returns the reward debt to record for shares at the current
// AccRewardPerShare (issue #19 U6).
func (p *Pool) RewardDebt(shares int64) int64 {
	panic(notImplemented)
}

func (p *Pool) PendingReward(shares, rewardDebt int64) int64 {
	panic(notImplemented)
}
