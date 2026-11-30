package hireling

import (
	"chain"
	"chain/banker"
	"math"
	"math/bits"
	"strconv"
	"time"

	"gno.land/p/nt/avl/v0"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0"
)

// maxActivatePerCall bounds the work of one Activate call. The call keeps the
// frozen signature, so callers repeat it until nothing is left to move.
const maxActivatePerCall = 50

// Position is a voucher's position in the Active pool of one target. The
// voucher holds shares; the reward debt follows the MasterChef pattern.
type Position struct {
	Voucher    address
	Shares     int64
	RewardDebt int64
}

// PendingVouch is a vouch still in warm-up. Its shares live in the Inactive
// pool, where it is already slashable but earns nothing and scores nothing.
type PendingVouch struct {
	Voucher address
	Shares  int64
	Since   int64 // Unix seconds
}

// Stake holds the two voucher pools of one target (PRD 9.3). The Inactive pool
// also takes unbonding funds in v1, so one slash cuts warm-up vouches and
// queued unbonds together.
type Stake struct {
	Active    phl.Pool
	Inactive  phl.Pool
	positions avl.Tree // voucher address string -> *Position
	pending   avl.Tree // zero-padded sequence -> *PendingVouch, oldest first
	nextSeq   uint64
}

// getStake returns the pools of target, or nil if nobody ever vouched.
func getStake(target address) *Stake {
	v := stakes.Get(target.String())
	if v == nil {
		return nil
	}
	return v.(*Stake)
}

func ensureStake(target address) *Stake {
	if st := getStake(target); st != nil {
		return st
	}
	st := &Stake{}
	stakes.Set(target.String(), st)
	return st
}

// activeVouchedOf is the value of the Active pool of target.
func activeVouchedOf(target address) int64 {
	st := getStake(target)
	if st == nil {
		return 0
	}
	return st.Active.TotalAmount
}

// diverseVouchersOf is N for the trust score: the number of vouchers whose
// total active stake in target is at least DiversityThreshold (issue #19 U8).
// The count stops at DiversityCap because the score never uses more.
func diverseVouchersOf(target address) int {
	st := getStake(target)
	if st == nil {
		return 0
	}
	n := 0
	st.positions.Iterate("", "", func(key string, value any) bool {
		pos := value.(*Position)
		if st.Active.ValueOf(pos.Shares) >= phl.DiversityThreshold {
			n++
		}
		return n >= phl.DiversityCap
	})
	return n
}

// pendingRewardOf is the reward voucher has earned in target and not yet
// credited.
func pendingRewardOf(target, voucher address) int64 {
	st := getStake(target)
	if st == nil {
		return 0
	}
	v := st.positions.Get(voucher.String())
	if v == nil {
		return 0
	}
	pos := v.(*Position)
	return st.Active.PendingReward(pos.Shares, pos.RewardDebt)
}

// balanceOf is the claimable ugnot credited to who (pull ledger).
func balanceOf(who address) int64 {
	v := balances.Get(who.String())
	if v == nil {
		return 0
	}
	return v.(int64)
}

// Vouch locks the send behind target. It sits in the Inactive pool, slashable
// at once, until VouchWarmup has passed and Activate moves it to the Active
// pool. Only an Active profile that the caller does not own can be vouched.
func Vouch(cur realm, target address) {
	caller := cur.Previous().Address()
	amount := receiveUgnot(cur.Previous().IsUserCall())

	if amount < phl.MinVouch {
		panic("hireling: vouch below minimum")
	}
	p := getProfile(target)
	if p == nil {
		panic("hireling: unknown profile")
	}
	if p.Status != StatusActive {
		panic("hireling: profile is not active")
	}
	if p.Owner == caller || target == caller {
		panic("hireling: owner cannot vouch own profile")
	}

	st := ensureStake(target)
	shares := st.Inactive.Deposit(amount) // aborts on overflow before any other write
	st.pending.Set(seqKey(st.nextSeq), &PendingVouch{
		Voucher: caller,
		Shares:  shares,
		Since:   time.Now().Unix(),
	})
	st.nextSeq++
	chain.Emit("Vouched",
		"target", target.String(),
		"voucher", caller.String(),
		"amount", strconv.FormatInt(amount, 10))
}

// Activate moves every vouch of target that has passed VouchWarmup into the
// Active pool. Anyone may call it; it only ever moves a voucher's own value
// into that voucher's own position.
// At most maxActivatePerCall vouches move per call; call again for the rest.
func Activate(cur realm, target address) {
	rejectSend()
	if getProfile(target) == nil {
		panic("hireling: unknown profile")
	}
	st := getStake(target)
	if st == nil {
		return
	}

	// Entries are in time order, so the first one still warming up (or the cap)
	// ends the scan. Collect first: the tree must not change while it is iterated.
	now := time.Now().Unix()
	var keys []string
	var matured []*PendingVouch
	st.pending.Iterate("", "", func(key string, value any) bool {
		pv := value.(*PendingVouch)
		if now < pv.Since+phl.VouchWarmup || len(keys) >= maxActivatePerCall {
			return true
		}
		keys = append(keys, key)
		matured = append(matured, pv)
		return false
	})

	for i, pv := range matured {
		st.pending.Remove(keys[i])
		value := st.Inactive.Withdraw(pv.Shares) // value after any slash
		if value <= 0 {
			continue
		}
		st.addToPosition(pv.Voucher, value)
		chain.Emit("VouchActivated",
			"target", target.String(),
			"voucher", pv.Voucher.String(),
			"amount", strconv.FormatInt(value, 10))
	}
}

// addToPosition deposits value into the Active pool for voucher. Rewards the
// position has earned so far are credited first, so that raising the share
// count never pays them again or loses them.
func (st *Stake) addToPosition(voucher address, value int64) {
	var pos *Position
	if v := st.positions.Get(voucher.String()); v != nil {
		pos = v.(*Position)
		if reward := st.Active.PendingReward(pos.Shares, pos.RewardDebt); reward > 0 {
			creditBalance(voucher, reward)
		}
	} else {
		pos = &Position{Voucher: voucher}
		st.positions.Set(voucher.String(), pos)
	}
	pos.Shares += st.Active.Deposit(value)
	pos.RewardDebt = st.Active.RewardDebt(pos.Shares)
}

// seqKey is a fixed-width decimal key, so avl order is insertion order.
func seqKey(n uint64) string {
	s := strconv.FormatUint(n, 10)
	for len(s) < 20 {
		s = "0" + s
	}
	return s
}

// Seam functions for job.gno and dispute.gno (issue #19 U9). They are not
// crossing: the caller has already authenticated everything.

// addVoucherReward adds the vouchers' share of a fee to target's Active pool.
// With no active shares it goes to the Treasury instead.
//
// TODO(#12): where the 15% fallback lives is undecided. The plan's reading is
// implemented here, so job.gno can pass the full voucher share unconditionally.
func addVoucherReward(target address, amount int64) {
	if amount < 0 {
		panic("hireling: negative reward")
	}
	if amount == 0 {
		return
	}
	st := getStake(target)
	if st == nil || st.Active.TotalShares == 0 {
		addTreasury(amount)
		return
	}
	st.Active.AddReward(amount)
}

// slashVouchers cuts both pools of target (warm-up vouches and queued unbonds
// included) by VoucherSlashBps and returns the total removed. It does not
// touch the Treasury: the caller routes removed to addTreasury, so the
// Treasury grows by exactly what the pools lost.
func slashVouchers(target address) (removed int64) {
	st := getStake(target)
	if st == nil {
		return 0
	}
	removed = st.Active.Slash(phl.VoucherSlashBps)
	removed += st.Inactive.Slash(phl.VoucherSlashBps)
	return removed
}

// creditBalance adds amount to the claimable balance of who. Withdraw (v1) is
// the only function that pays it out.
func creditBalance(who address, amount int64) {
	if amount < 0 {
		panic("hireling: negative credit")
	}
	if amount == 0 {
		return
	}
	have := balanceOf(who)
	if have > math.MaxInt64-amount {
		panic("hireling: balance overflow")
	}
	balances.Set(who.String(), have+amount)
}

// addTreasury adds amount to the Guild Treasury. Nothing reduces it.
func addTreasury(amount int64) {
	if amount < 0 {
		panic("hireling: negative treasury amount")
	}
	if treasury > math.MaxInt64-amount {
		panic("hireling: treasury overflow")
	}
	treasury += amount
}

// Unbond queue limits. maxWithdrawPerCall bounds the work of one Withdraw;
// maxQueuePerUser bounds how many open entries one address can hold, so a
// slash that walks an owner's queue (slashSelfStake) stays cheap.
const (
	maxWithdrawPerCall = 50
	maxQueuePerUser    = 100
)

// unbondEntry is one queued unbond. A voucher entry holds Shares of the
// target's Inactive pool, so every voucher slash cuts it. An owner entry holds
// Amount ugnot of the owner's own self-stake that left SelfStake at request
// time; only the owner slash (slashSelfStake) touches it.
type unbondEntry struct {
	Target   address
	Owner    bool  // true: owner self-stake; false: voucher funds
	Shares   int64 // voucher entry: Inactive-pool shares
	Amount   int64 // owner entry: ugnot
	UnlockAt int64 // Unix seconds; payable when now >= UnlockAt
}

// unbondQueue is the open entries of one address in request order. The unlock
// time is request time + UnbondDelay, so the order is also the unlock order.
type unbondQueue struct {
	entries avl.Tree // seqKey -> *unbondEntry
	next    uint64
}

// unbonds holds every address's queue. Entries are kept apart from
// Stake.pending so that Activate never moves them.
var unbonds avl.Tree // address string -> *unbondQueue

func getQueue(who address) *unbondQueue {
	v := unbonds.Get(who.String())
	if v == nil {
		return nil
	}
	return v.(*unbondQueue)
}

// enqueueUnbond appends e to the queue of who, which must have room.
func enqueueUnbond(who address, e *unbondEntry) {
	q := getQueue(who)
	if q == nil {
		q = &unbondQueue{}
		unbonds.Set(who.String(), q)
	}
	q.entries.Set(seqKey(q.next), e)
	q.next++
}

func queueFull(who address) bool {
	q := getQueue(who)
	return q != nil && q.entries.Size() >= maxQueuePerUser
}

// RequestUnbond queues amount ugnot of the caller's stake in target for
// withdrawal after UnbondDelay.
//
// A voucher moves value out of target's Active pool (the score drops at once)
// into the Inactive pool, where it stays slashable until Withdraw pays it.
// The owner of target (for a Member, the member itself) takes amount out of
// its self-stake: it leaves SelfStake and capacity at once and is paid by
// Withdraw after the delay, slashable only by the owner slash meanwhile.
// Both abort while a dispute freezes target.
func RequestUnbond(cur realm, target address, amount int64) {
	rejectSend()
	caller := cur.Previous().Address()

	if amount <= 0 {
		panic("hireling: unbond amount must be positive")
	}
	p := getProfile(target)
	if p == nil {
		panic("hireling: unknown profile")
	}
	if isFrozen(target) {
		panic("hireling: stake frozen by dispute")
	}
	if queueFull(caller) {
		panic("hireling: unbond queue full")
	}
	unlockAt := time.Now().Unix() + phl.UnbondDelay

	if caller == p.Owner {
		requestOwnerUnbond(p, amount, unlockAt)
	} else {
		requestVoucherUnbond(caller, p, amount, unlockAt)
	}
	chain.Emit("UnbondRequested",
		"target", target.String(),
		"who", caller.String(),
		"amount", strconv.FormatInt(amount, 10),
		"unlockAt", strconv.FormatInt(unlockAt, 10))
}

func requestVoucherUnbond(voucher address, p *Profile, amount, unlockAt int64) {
	st := getStake(p.Addr)
	if st == nil {
		panic("hireling: no position to unbond")
	}
	v := st.positions.Get(voucher.String())
	if v == nil {
		panic("hireling: no position to unbond")
	}
	pos := v.(*Position)
	if amount > st.Active.ValueOf(pos.Shares) {
		panic("hireling: unbond exceeds position")
	}

	// Checks done. Credit what the position has earned first, because the share
	// count is about to change.
	if reward := st.Active.PendingReward(pos.Shares, pos.RewardDebt); reward > 0 {
		creditBalance(voucher, reward)
	}
	// Burn shares rounded up so the pool never loses value to rounding.
	burn := sharesCeil(amount, st.Active.TotalShares, st.Active.TotalAmount)
	if burn > pos.Shares {
		burn = pos.Shares
	}
	value := st.Active.Withdraw(burn)
	pos.Shares -= burn
	if pos.Shares == 0 {
		st.positions.Remove(voucher.String())
	} else {
		pos.RewardDebt = st.Active.RewardDebt(pos.Shares)
	}
	shares := st.Inactive.Deposit(value)
	enqueueUnbond(voucher, &unbondEntry{Target: p.Addr, Shares: shares, UnlockAt: unlockAt})
}

func requestOwnerUnbond(p *Profile, amount, unlockAt int64) {
	if amount > p.SelfStake {
		panic("hireling: unbond exceeds self-stake")
	}
	left := p.SelfStake - amount
	required := phl.MinSelfStake
	if p.Kind == KindAgent {
		required = phl.RequiredSelfStake(bannedCountOf(p.Owner))
	}
	if left < required {
		// TODO(#12): Pending is not in the decision of U8; it is refused here so
		// AcceptRegistration cannot activate an under-staked agent.
		if activeJobValue(p.Addr) > 0 || p.Status == StatusPending {
			panic("hireling: self-stake would fall below the required minimum")
		}
	}

	p.SelfStake = left
	if left < required && p.Status == StatusActive {
		p.Status = StatusInactive
	}
	enqueueUnbond(p.Owner, &unbondEntry{Target: p.Addr, Owner: true, Amount: amount, UnlockAt: unlockAt})
}

// Withdraw pays the caller everything credited to it (rewards, juror pay) and
// every unbond whose delay has passed, in one send. At most maxWithdrawPerCall
// queue entries are paid per call; call again for the rest. With nothing to
// pay it returns without changing state. All state is updated before the send.
func Withdraw(cur realm) {
	rejectSend()
	caller := cur.Previous().Address()

	total := balanceOf(caller)
	hadBalance := total > 0
	now := time.Now().Unix()

	// Entries are in unlock order, so the first one not yet matured ends the
	// scan. A matured entry whose target is frozen by a dispute is skipped: it
	// stays queued, still slashable, and a later Withdraw pays it once the
	// freeze ends. The scan visits at most maxQueuePerUser entries (the queue
	// cap) and pays at most maxWithdrawPerCall. Collect first: the tree must
	// not change while it is iterated.
	q := getQueue(caller)
	var keys []string
	var matured []*unbondEntry
	if q != nil {
		q.entries.Iterate("", "", func(key string, value any) bool {
			e := value.(*unbondEntry)
			if now < e.UnlockAt || len(keys) >= maxWithdrawPerCall {
				return true
			}
			if isFrozen(e.Target) {
				return false
			}
			keys = append(keys, key)
			matured = append(matured, e)
			return false
		})
	}
	if !hadBalance && len(keys) == 0 {
		return
	}

	for i, e := range matured {
		q.entries.Remove(keys[i])
		var value int64
		if e.Owner {
			value = e.Amount
		} else if st := getStake(e.Target); st != nil {
			value = st.Inactive.Withdraw(e.Shares) // value after any slash
		}
		if total > math.MaxInt64-value {
			panic("hireling: withdraw overflow")
		}
		total += value
	}
	if q != nil && q.entries.Size() == 0 {
		unbonds.Remove(caller.String())
	}
	if hadBalance {
		balances.Remove(caller.String())
	}
	if total == 0 {
		return
	}

	chain.Emit("Withdrawn",
		"who", caller.String(),
		"amount", strconv.FormatInt(total, 10))
	b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
	b.SendCoins(cur.Address(), caller, chain.NewCoins(chain.NewCoin("ugnot", total)))
}

// sharesCeil returns ceil(amount * totalShares / totalAmount) with a 128-bit
// intermediate.
func sharesCeil(amount, totalShares, totalAmount int64) int64 {
	if amount < 0 || totalShares < 0 || totalAmount <= 0 {
		panic("hireling: invalid pool arithmetic")
	}
	hi, lo := bits.Mul64(uint64(amount), uint64(totalShares))
	if hi >= uint64(totalAmount) {
		panic("hireling: pool overflow")
	}
	q, r := bits.Div64(hi, lo, uint64(totalAmount))
	if r != 0 {
		q++
	}
	if q > uint64(math.MaxInt64) {
		panic("hireling: pool overflow")
	}
	return int64(q)
}

// queuedOwnerUnbond is the sum of the owner entries for agent in its owner's
// queue.
func queuedOwnerUnbond(agent address) int64 {
	p := getProfile(agent)
	if p == nil {
		return 0
	}
	q := getQueue(p.Owner)
	if q == nil {
		return 0
	}
	var sum int64
	q.entries.Iterate("", "", func(key string, value any) bool {
		if e := value.(*unbondEntry); e.Owner && e.Target == agent {
			sum += e.Amount
		}
		return false
	})
	return sum
}

// slashableSelfStake is what an owner slash of agent can reach: the live
// self-stake plus the owner's queued unbonds for agent.
//
// TODO(#12): new seam, needs Ancung's OK.
func slashableSelfStake(agent address) int64 {
	p := getProfile(agent)
	if p == nil {
		return 0
	}
	return p.SelfStake + queuedOwnerUnbond(agent)
}

// slashSelfStake removes up to amount from the agent's self-stake, then from
// the owner's queued unbonds for the agent (oldest first), and returns what it
// removed. The caller routes the amount (Treasury, claimant, jurors). It does
// not change the profile status.
//
// TODO(#12): new seam, needs Ancung's OK.
func slashSelfStake(agent address, amount int64) (removed int64) {
	if amount < 0 {
		panic("hireling: negative slash")
	}
	p := getProfile(agent)
	if p == nil || amount == 0 {
		return 0
	}
	removed = amount
	if removed > p.SelfStake {
		removed = p.SelfStake
	}
	p.SelfStake -= removed
	if removed == amount {
		return removed
	}

	q := getQueue(p.Owner)
	if q == nil {
		return removed
	}
	var keys []string
	q.entries.Iterate("", "", func(key string, value any) bool {
		if e := value.(*unbondEntry); e.Owner && e.Target == agent {
			keys = append(keys, key)
		}
		return false
	})
	for _, key := range keys {
		e := q.entries.Get(key).(*unbondEntry)
		take := amount - removed
		if take > e.Amount {
			take = e.Amount
		}
		e.Amount -= take
		removed += take
		if e.Amount == 0 {
			q.entries.Remove(key)
		}
		if removed == amount {
			break
		}
	}
	if q.entries.Size() == 0 {
		unbonds.Remove(p.Owner.String())
	}
	return removed
}
