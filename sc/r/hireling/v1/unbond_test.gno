package hireling

import (
	"chain"
	"chain/banker"
	"strconv"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// bal is the ugnot bank balance of a.
func bal(a address) int64 { return banker.NewReadonlyBanker().GetCoin(a, "ugnot") }

// unbondAs makes who request an unbond of amount from target.
func unbondAs(cur realm, who, target address, amount int64) {
	asUser(cur, who)
	noPay()
	RequestUnbond(cross(cur), target, amount)
}

// withdrawAs makes who call Withdraw and returns the bank balance change.
func withdrawAs(cur realm, who address) int64 {
	asUser(cur, who)
	noPay()
	before := bal(who)
	Withdraw(cross(cur))
	return bal(who) - before
}

// activeAgentWithVouch registers auditbot (self-stake MinSelfStake) and has
// bob vouch n*MinVouch, activated.
func activeAgentWithVouch(cur realm, n int64) {
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchAs(cur, bob, auditbot, n*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
}

// registerSecondAgent registers agent for owner with MinSelfStake.
func registerSecondAgent(cur realm, owner, agent address) {
	asUser(cur, owner)
	pay(phl.MinSelfStake)
	RegisterAgent(cross(cur), agent, "second", "d", "code")
	acceptAs(cur, agent, owner)
}

func queueLen(who address) int {
	q := getQueue(who)
	if q == nil {
		return 0
	}
	return q.entries.Size()
}

// firstEntry returns the oldest queue entry of who.
func firstEntry(t *testing.T, who address) *Unbond {
	t.Helper()
	q := getQueue(who)
	if q == nil || q.entries.Size() == 0 {
		t.Fatalf("no queue entry for %s", who)
	}
	_, v := q.entries.GetByIndex(0)
	return v.(*Unbond)
}

func TestVoucherUnbondQueuesAndDropsScore(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	before := TrustScore(auditbot)

	unbondAs(cur, bob, auditbot, phl.MinVouch)
	st := getStake(auditbot)
	eq(t, "active", 4*phl.MinVouch, activeVouchedOf(auditbot))
	eq(t, "queued in inactive", phl.MinVouch, st.Inactive.TotalAmount)
	eq(t, "bob queue", 1, int64(queueLen(bob)))
	e := firstEntry(t, bob)
	if e.Owner || e.Who != bob || e.Agent != auditbot {
		t.Fatalf("unexpected entry %+v", *e)
	}
	eq(t, "watermark is AcceptSeq (no job yet)", 0, int64(e.Watermark))
	eq(t, "score recomputed", phl.TrustScore(phl.MinSelfStake+4*phl.MinVouch, 1, 0), TrustScore(auditbot))
	if TrustScore(auditbot) >= before {
		t.Fatalf("score did not drop: %d -> %d", before, TrustScore(auditbot))
	}
	eq(t, "nothing paid yet", 0, balanceOf(bob))
}

func TestVoucherUnbondWholePositionRemovesIt(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	st := getStake(auditbot)
	eq(t, "no positions", 0, int64(st.positions.Size()))
	eq(t, "active empty", 0, st.Active.TotalAmount)
	eq(t, "active shares empty", 0, st.Active.TotalShares)
	eq(t, "inactive", 3*phl.MinVouch, st.Inactive.TotalAmount)
	eq(t, "no voucher index", 0, int64(vouchedBy.Size()))
}

func TestUnbondCreditsRewardAndKeepsValueConsistent(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 10)
	addVoucherReward(auditbot, 3_000_000)
	eq(t, "slash", phl.MinVouch, slashVouchers(auditbot, phl.MinVouch)) // share price is now 0.9
	st := getStake(auditbot)
	totalBefore := st.Active.TotalAmount + st.Inactive.TotalAmount
	reward := pendingRewardOf(auditbot, bob)
	eq(t, "reward", 3_000_000, reward)

	amount := int64(2_345_679)
	unbondAs(cur, bob, auditbot, amount)
	eq(t, "reward credited", reward, balanceOf(bob))
	eq(t, "no reward left", 0, pendingRewardOf(auditbot, bob))
	eq(t, "value conserved", totalBefore, st.Active.TotalAmount+st.Inactive.TotalAmount)
	eq(t, "queued value is the request", amount, st.Inactive.TotalAmount)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	eq(t, "no double credit", reward, balanceOf(bob))
}

func TestUnbondMoreThanOwnedAborts(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	asUser(cur, bob)
	mustAbort(t, cur, "too much", func(cur realm) { RequestUnbond(cur, auditbot, 2*phl.MinVouch+1) })
	eq(t, "unchanged", 2*phl.MinVouch, activeVouchedOf(auditbot))
	eq(t, "no entry", 0, int64(queueLen(bob)))
	mustAbort(t, cur, "zero", func(cur realm) { RequestUnbond(cur, auditbot, 0) })
	mustAbort(t, cur, "negative", func(cur realm) { RequestUnbond(cur, auditbot, -1) })
}

func TestUnbondByStrangerAborts(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	asUser(cur, mallory)
	mustAbort(t, cur, "no position", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	mustAbort(t, cur, "unknown target", func(cur realm) { RequestUnbond(cur, dave, 1) })
	asUser(cur, auditbot)
	mustAbort(t, cur, "agent itself", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
}

func TestUnbondAndWithdrawWithSendAbort(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	asUser(cur, bob)
	pay(1)
	mustAbort(t, cur, "unbond", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	mustAbort(t, cur, "withdraw", func(cur realm) { Withdraw(cur) })
	payCoins(chain.NewCoins(chain.NewCoin("uatom", 1)))
	mustAbort(t, cur, "withdraw atom", func(cur realm) { Withdraw(cur) })
	eq(t, "no entry", 0, int64(queueLen(bob)))
}

func TestPartialUnbondRule(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	asUser(cur, bob)
	mustAbort(t, cur, "leaves 0.5", func(cur realm) { RequestUnbond(cur, auditbot, 2*phl.MinVouch+phl.MinVouch/2) })
	mustAbort(t, cur, "leaves one ugnot under", func(cur realm) { RequestUnbond(cur, auditbot, 2*phl.MinVouch+1) })
	eq(t, "nothing moved", 3*phl.MinVouch, activeVouchedOf(auditbot))
	eq(t, "no entry", 0, int64(queueLen(bob)))
	mustPass(t, cur, "leaves exactly MinVouch", func(cur realm) { RequestUnbond(cur, auditbot, 2*phl.MinVouch) })
	eq(t, "left", phl.MinVouch, activeVouchedOf(auditbot))
	mustAbort(t, cur, "any partial of the last MinVouch", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	mustPass(t, cur, "full exit", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	eq(t, "position gone", 0, int64(getStake(auditbot).positions.Size()))
}

func TestFullExitAfterSlashBelowMinVouch(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 1)
	eq(t, "slash", phl.MinVouch/10, slashVouchers(auditbot, phl.MinVouch))
	value := activeVouchedOf(auditbot)
	eq(t, "position below MinVouch", phl.MinVouch-phl.MinVouch/10, value)
	asUser(cur, bob)
	mustAbort(t, cur, "partial", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	mustPass(t, cur, "full exit", func(cur realm) { RequestUnbond(cur, auditbot, value) })
	eq(t, "inactive holds it", value, getStake(auditbot).Inactive.TotalAmount)
	days(7)
	eq(t, "paid after the delay", value, withdrawAs(cur, bob))
}

func TestWithdrawBeforeUnlockAndBoundary(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	eq(t, "immediately", 0, withdrawAs(cur, bob))
	testing.SkipHeights(int64(7*day - 1))
	eq(t, "one block early", 0, withdrawAs(cur, bob))
	eq(t, "entry stays", 1, int64(queueLen(bob)))
	testing.SkipHeights(1)
	eq(t, "exactly at unlockAt", 3*phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "queue empty", 0, int64(queueLen(bob)))
	eq(t, "inactive empty", 0, getStake(auditbot).Inactive.TotalAmount)
	eq(t, "nothing twice", 0, withdrawAs(cur, bob))
}

func TestWithdrawNothingToPay(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, mallory)
	noPay()
	mustPass(t, cur, "empty", func(cur realm) { Withdraw(cur) })
	eq(t, "no balance", 0, bal(mallory))
}

func TestWithdrawPaysBalanceAndUnbondTogether(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	creditBalance(bob, 777)
	pay(777) // fund the realm for the credited ledger entry
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	days(7)
	eq(t, "both in one send", 3*phl.MinVouch+777, withdrawAs(cur, bob))
	eq(t, "ledger cleared", 0, balanceOf(bob))
}

func TestWithdrawBalanceBeforeUnlock(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	creditBalance(bob, 500)
	pay(500)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	eq(t, "only the balance", 500, withdrawAs(cur, bob))
	eq(t, "entry stays", 1, int64(queueLen(bob)))
}

func TestWithdrawPaysPositionRewards(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 10)
	registerSecondAgent(cur, carol, dave)
	vouchAs(cur, bob, dave, 4*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, dave)
	addVoucherReward(auditbot, 1_000_000)
	addVoucherReward(dave, 600_000)
	pay(1_600_000) // the realm holds the rewards
	eq(t, "paid from both positions", 1_600_000, withdrawAs(cur, bob))
	eq(t, "nothing left a", 0, pendingRewardOf(auditbot, bob))
	eq(t, "nothing left b", 0, pendingRewardOf(dave, bob))
	eq(t, "not twice", 0, withdrawAs(cur, bob))
	addVoucherReward(auditbot, 500_000)
	pay(500_000)
	eq(t, "new reward", 500_000, withdrawAs(cur, bob))
}

func TestVoucherUnbondEntryIsSlashed(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 10)
	unbondAs(cur, bob, auditbot, 5*phl.MinVouch)
	// 10% of 10 MinVouch is 1 MinVouch, split 5:5 between the pools.
	eq(t, "removed", phl.MinVouch, slashVouchers(auditbot, 10*phl.MinVouch))
	days(7)
	eq(t, "queued part was cut", 5*phl.MinVouch-phl.MinVouch/2, withdrawAs(cur, bob))
}

func TestSlashCapsAtTwiceThePrice(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 100)
	// price 0.1 MinVouch: cap 0.2 MinVouch, far below 10% of 100 MinVouch.
	eq(t, "removed", phl.MinVouch/5, slashVouchers(auditbot, phl.MinVouch/10))
}

func TestVoucherWatermarkWaitsForOldJobs(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	price := phl.MinSelfStake / 10
	seq := seamAcceptJob(auditbot, price) // job 1 accepted before the request
	eq(t, "first sequence", 1, int64(seq))
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	eq(t, "watermark", 1, int64(firstEntry(t, bob).Watermark))
	seamAcceptJob(auditbot, price) // job 2, accepted after the request, never blocks

	days(7)
	eq(t, "7 days passed, job 1 open", 0, withdrawAs(cur, bob))
	eq(t, "entry stays", 1, int64(queueLen(bob)))
	days(30)
	eq(t, "still blocked", 0, withdrawAs(cur, bob))

	seamCloseJob(auditbot, 1, price)
	eq(t, "job 2 is above the watermark", 3*phl.MinVouch, withdrawAs(cur, bob))
}

func TestVoucherWatermarkZeroNeverBlocks(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	seamAcceptJob(auditbot, phl.MinSelfStake/10) // accepted after the request
	days(7)
	eq(t, "paid", 3*phl.MinVouch, withdrawAs(cur, bob))
}

func TestBanRemovesDelayNotWatermark(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	price := phl.MinSelfStake / 10
	seamAcceptJob(auditbot, price)
	unbondAs(cur, bob, auditbot, 2*phl.MinVouch)
	seamSetStatus(auditbot, StatusBanned)
	eq(t, "banned but job 1 open", 0, withdrawAs(cur, bob))
	seamCloseJob(auditbot, 1, price)
	eq(t, "banned and job closed: no 7-day wait", 2*phl.MinVouch, withdrawAs(cur, bob))
}

func TestBanWithoutOpenJobsPaysAtOnce(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	eq(t, "before the ban", 0, withdrawAs(cur, bob))
	seamSetStatus(auditbot, StatusBanned)
	eq(t, "after the ban", 3*phl.MinVouch, withdrawAs(cur, bob))
}

func TestBlockedEntryDoesNotBlockReadyOne(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	registerSecondAgent(cur, carol, dave)
	vouchAs(cur, bob, dave, 2*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, dave)
	price := phl.MinSelfStake / 10
	seamAcceptJob(auditbot, price) // blocks the first entry only
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	unbondAs(cur, bob, dave, 2*phl.MinVouch)
	days(7)
	eq(t, "only the unblocked entry is paid", 2*phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "blocked entry stays", 1, int64(queueLen(bob)))
	if firstEntry(t, bob).Agent != auditbot {
		t.Fatal("the remaining entry must be the blocked one")
	}
	seamCloseJob(auditbot, 1, price)
	eq(t, "paid after close", 3*phl.MinVouch, withdrawAs(cur, bob))
}

func TestWithdrawIsBoundedPerCall(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 200)
	total := maxWithdrawPerCall + 10
	for i := 0; i < total; i++ {
		unbondAs(cur, bob, auditbot, phl.MinVouch)
	}
	days(7)
	eq(t, "first call pays the cap", int64(maxWithdrawPerCall)*phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "rest queued", 10, int64(queueLen(bob)))
	eq(t, "second call pays the rest", 10*phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "queue gone", 0, int64(queueLen(bob)))
}

func TestUnbondQueueIsCappedAndBlockedScanStaysBounded(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 300)
	seamAcceptJob(auditbot, phl.MinSelfStake/10) // blocks every entry below
	for i := 0; i < maxQueuePerUser; i++ {
		unbondAs(cur, bob, auditbot, phl.MinVouch)
	}
	asUser(cur, bob)
	mustAbort(t, cur, "queue full", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	eq(t, "queue at the cap", int64(maxQueuePerUser), int64(queueLen(bob)))
	days(7)
	eq(t, "blocked entries, nothing paid", 0, withdrawAs(cur, bob))
	eq(t, "all entries stay", int64(maxQueuePerUser), int64(queueLen(bob)))
}

func TestFreezeWhileDisputesActive(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	p := mustProfile(t, auditbot)
	p.ActiveDisputes = 2
	asUser(cur, bob)
	mustAbort(t, cur, "voucher, two disputes", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	asUser(cur, alice)
	mustAbort(t, cur, "owner, two disputes", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	p.ActiveDisputes = 1 // one of the two resolved
	asUser(cur, bob)
	mustAbort(t, cur, "voucher, one dispute left", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	asUser(cur, alice)
	mustAbort(t, cur, "owner, one dispute left", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	eq(t, "nothing moved", 5*phl.MinVouch, activeVouchedOf(auditbot))
	eq(t, "stake unchanged", phl.MinSelfStake, p.Self.Stake)
	p.ActiveDisputes = 0
	asUser(cur, bob)
	mustPass(t, cur, "voucher after all disputes", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
}

func TestFreezeDoesNotBlockWithdrawOfQueuedEntries(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	days(7)
	mustProfile(t, auditbot).ActiveDisputes = 1
	// Only open jobs older than the request block a payout (a disputed job
	// stays in OpenJobs); the freeze alone does not.
	eq(t, "paid", 3*phl.MinVouch, withdrawAs(cur, bob))
}

func TestOwnerUnbondFreeStakeOnly(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake+4*phl.MinVouch)
	price := phl.MinVouch
	seamAcceptJob(auditbot, price) // locks 2 MinVouch
	p := mustProfile(t, auditbot)
	free := phl.MinSelfStake + 2*phl.MinVouch
	eq(t, "free", free, p.Self.Free())
	asUser(cur, alice)
	mustAbort(t, cur, "above free", func(cur realm) { RequestUnbond(cur, auditbot, free+1) })
	eq(t, "stake unchanged", phl.MinSelfStake+4*phl.MinVouch, p.Self.Stake)
	mustPass(t, cur, "all free stake", func(cur realm) { RequestUnbond(cur, auditbot, free) })
	eq(t, "stake", 2*phl.MinVouch, p.Self.Stake)
	eq(t, "locked", 2*phl.MinVouch, p.Self.Locked)
	if p.Status != StatusInactive {
		t.Fatal("below the required stake the agent is Inactive")
	}
	e := firstEntry(t, alice)
	if !e.Owner || e.Amount != free {
		t.Fatalf("unexpected entry %+v", *e)
	}
	// The owner entry is not slashable and ignores open jobs.
	eq(t, "no voucher slash touches it", 0, slashVouchers(auditbot, phl.MinVouch))
	days(7)
	eq(t, "paid in full with the job still open", free, withdrawAs(cur, alice))
	eq(t, "locked stake stays", 2*phl.MinVouch, p.Self.Stake)
}

// PRD section 10: with self-stake 10, accept a job at 5; a second job at 5
// fails and unbonding 1 ugnot fails.
func TestOwnerCannotUnbondLockedStake(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	seamAcceptJob(auditbot, phl.MinSelfStake/2)
	p := mustProfile(t, auditbot)
	eq(t, "nothing free", 0, p.Self.Free())
	mustAbort(t, cur, "second job", func(cur realm) { p.Self.Lock(phl.MinSelfStake / 2) })
	asUser(cur, alice)
	mustAbort(t, cur, "unbond 1 ugnot", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	eq(t, "no entry", 0, int64(queueLen(alice)))
	eq(t, "still active", int64(StatusActive), int64(p.Status))
}

func TestOwnerUnbondAboveMinimumKeepsActiveAndBannedStaysBanned(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake+5)
	unbondAs(cur, alice, auditbot, 5)
	p := mustProfile(t, auditbot)
	if p.Status != StatusActive {
		t.Fatal("at the minimum the agent stays Active")
	}
	unbondAs(cur, alice, auditbot, 1)
	if p.Status != StatusInactive {
		t.Fatal("one ugnot below the minimum must be Inactive")
	}
	seamSetStatus(auditbot, StatusBanned)
	unbondAs(cur, alice, auditbot, 10)
	if p.Status != StatusBanned {
		t.Fatal("an owner unbond never changes Banned")
	}
	days(7)
	eq(t, "free stake is paid after a ban", 16, withdrawAs(cur, alice))
}

func TestOwnerUnbondRespectsBanCount(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	seamSetBanned(alice, 1) // the bar is now twice the minimum
	unbondAs(cur, alice, auditbot, 1)
	if mustProfile(t, auditbot).Status != StatusInactive {
		t.Fatal("below RequiredSelfStake(1) must be Inactive")
	}
	asUser(cur, alice)
	pay(phl.RequiredSelfStake(1))
	TopUpSelfStake(cross(cur), auditbot)
	if mustProfile(t, auditbot).Status != StatusActive {
		t.Fatal("top-up above the bar reactivates")
	}
}

func TestMemberSelfStakeUnbond(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, bob)
	pay(phl.MinSelfStake + 3)
	RegisterMember(cross(cur), "bob", "d")
	unbondAs(cur, bob, bob, 4)
	p := mustProfile(t, bob)
	if p.Status != StatusInactive {
		t.Fatal("member below MinSelfStake is Inactive")
	}
	eq(t, "stake", phl.MinSelfStake-1, p.Self.Stake)
	days(7)
	eq(t, "paid", 4, withdrawAs(cur, bob))
}

func TestUnbondFromCodeRealmStillAuthenticatesCaller(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	asCode(cur)
	mustAbort(t, cur, "code realm has no position", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
}

func TestHarvestCursorCoversMoreThanOneCall(cur realm, t *testing.T) {
	reset(cur)
	n := maxWithdrawPerCall + 2
	reward := int64(1000)
	for i := 0; i < n; i++ {
		agent := testAddr("agent" + strconv.Itoa(i))
		registerSecondAgent(cur, carol, agent)
		vouchAs(cur, bob, agent, phl.MinVouch)
	}
	days(3)
	for i := 0; i < n; i++ {
		agent := testAddr("agent" + strconv.Itoa(i))
		activateAs(cur, mallory, agent)
		addVoucherReward(agent, reward)
	}
	pay(int64(n) * reward)
	first := withdrawAs(cur, bob)
	eq(t, "first call settles the cap", int64(maxWithdrawPerCall)*reward, first)
	second := withdrawAs(cur, bob)
	eq(t, "second call settles the rest", 2*reward, second)
	eq(t, "third call has nothing", 0, withdrawAs(cur, bob))
}

func TestZeroValuePositionCanExit(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	addVoucherReward(auditbot, 2_000_000)
	st := getStake(auditbot)
	shares := st.Active.TotalShares
	st.Active.TotalAmount = 0 // slashes have eaten the whole pool value
	eq(t, "position value", 0, st.Active.ValueOf(shares))

	asUser(cur, bob)
	mustAbort(t, cur, "negative", func(cur realm) { RequestUnbond(cur, auditbot, -1) })
	asUser(cur, mallory)
	mustAbort(t, cur, "no position", func(cur realm) { RequestUnbond(cur, auditbot, 0) })
	asUser(cur, alice)
	mustAbort(t, cur, "owner, zero", func(cur realm) { RequestUnbond(cur, auditbot, 0) })
	eq(t, "still a unit", 1, stakeCount(auditbot, bob))

	unbondAs(cur, bob, auditbot, 0)
	eq(t, "pool shares burned", 0, st.Active.TotalShares)
	eq(t, "no position", 0, int64(st.positions.Size()))
	eq(t, "no queue entry", 0, int64(queueLen(bob)))
	// floor(3e6 * floor(2e6*1e6/3e6) / 1e6) = 1,999,998; the 2 ugnot stay as dust.
	eq(t, "pending reward credited", 1_999_998, balanceOf(bob))
	if hasStakeIn(auditbot, bob) {
		t.Fatal("hasStakeIn must be false after the exit")
	}
	eq(t, "no voucher index", 0, int64(vouchedBy.Size()))
	asUser(cur, bob)
	mustAbort(t, cur, "second exit", func(cur realm) { RequestUnbond(cur, auditbot, 0) })
}

func TestZeroAmountAbortsWhenValueIsPositive(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	asUser(cur, bob)
	mustAbort(t, cur, "zero on a live position", func(cur realm) { RequestUnbond(cur, auditbot, 0) })
	eq(t, "unchanged", 3*phl.MinVouch, activeVouchedOf(auditbot))
}

func TestPartialUnbondBurnsWorthlessLeftover(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	st := getStake(auditbot)
	// Slashes left a price of 0.4 ugnot per share: bob holds 5 of 100 shares,
	// worth 2. Unbonding 1 burns 3 shares and leaves 2, which are worth 0.
	pos := st.positions.Get(bob.String()).(*Position)
	st.setShares(pos, 5)
	pos.RewardDebt = st.Active.RewardDebt(5)
	st.Active.TotalShares = 100
	st.Active.TotalAmount = 40
	eq(t, "position value", 2, st.Active.ValueOf(5))

	unbondAs(cur, bob, auditbot, 1)
	eq(t, "position closed", 0, int64(st.positions.Size()))
	eq(t, "all five shares burned", 95, st.Active.TotalShares)
	eq(t, "only the unbond entry counts", 1, stakeCount(auditbot, bob))
	eq(t, "one queue entry", 1, int64(queueLen(bob)))
	eq(t, "no voucher index", 0, int64(vouchedBy.Size()))
	checkIndex(t, st)
	if !hasStakeIn(auditbot, bob) {
		t.Fatal("the unbond entry is still stake")
	}
}
