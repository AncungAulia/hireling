package hireling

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
