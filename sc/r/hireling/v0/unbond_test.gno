package hireling

import (
	"chain"
	"chain/banker"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0"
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

func queueLen(who address) int {
	q := getQueue(who)
	if q == nil {
		return 0
	}
	return q.entries.Size()
}

func TestUnbondQueuesAndRemovesFromScore(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	before := TrustScore(auditbot)

	unbondAs(cur, bob, auditbot, phl.MinVouch)
	st := getStake(auditbot)
	if !near(activeVouchedOf(auditbot), 4*phl.MinVouch, 1) {
		t.Fatalf("active vouched %d", activeVouchedOf(auditbot))
	}
	eq(t, "queued in inactive", phl.MinVouch, st.Inactive.TotalAmount)
	eq(t, "bob queue", 1, int64(queueLen(bob)))
	want := phl.TrustScore(phl.MinSelfStake+activeVouchedOf(auditbot), diverseVouchersOf(auditbot), 0)
	eq(t, "score recomputed", want, TrustScore(auditbot))
	if TrustScore(auditbot) >= before {
		t.Fatalf("score did not drop: %d -> %d", before, TrustScore(auditbot))
	}
	eq(t, "nothing paid yet", 0, balanceOf(bob))
}

func TestUnbondWholePositionRemovesIt(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	st := getStake(auditbot)
	eq(t, "no positions", 0, int64(st.positions.Size()))
	eq(t, "active empty", 0, st.Active.TotalAmount)
	eq(t, "active shares empty", 0, st.Active.TotalShares)
	eq(t, "inactive", 3*phl.MinVouch, st.Inactive.TotalAmount)
}

func TestUnbondCreditsRewardAndKeepsValueConsistent(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 10)
	addVoucherReward(auditbot, 3_000_000)
	slashVouchers(auditbot) // share price is now below 1
	st := getStake(auditbot)
	totalBefore := st.Active.TotalAmount + st.Inactive.TotalAmount
	reward := pendingRewardOf(auditbot, bob)

	amount := int64(2_345_679)
	unbondAs(cur, bob, auditbot, amount)
	eq(t, "reward credited", reward, balanceOf(bob))
	eq(t, "no reward left", 0, pendingRewardOf(auditbot, bob))
	eq(t, "value conserved", totalBefore, st.Active.TotalAmount+st.Inactive.TotalAmount)
	eq(t, "queued value is exactly the request", amount, st.Inactive.TotalAmount)
	// A second unbond must not pay the same reward again.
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
}

func TestUnbondZeroAborts(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	asUser(cur, bob)
	mustAbort(t, cur, "zero", func(cur realm) { RequestUnbond(cur, auditbot, 0) })
	mustAbort(t, cur, "negative", func(cur realm) { RequestUnbond(cur, auditbot, -1) })
}

func TestUnbondByStrangerAborts(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	asUser(cur, mallory)
	mustAbort(t, cur, "stranger", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	mustAbort(t, cur, "unknown target", func(cur realm) { RequestUnbond(cur, dave, 1) })
	// A voucher of one agent cannot touch another position.
	asUser(cur, carol)
	mustAbort(t, cur, "no position", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
	asUser(cur, auditbot)
	mustAbort(t, cur, "agent itself", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
}

func TestUnbondAndWithdrawWithSendAbort(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	asUser(cur, bob)
	pay(1)
	mustAbort(t, cur, "unbond send", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	eq(t, "no entry", 0, int64(queueLen(bob)))
	mustAbort(t, cur, "withdraw send", func(cur realm) { Withdraw(cur) })
}

func TestWithdrawBeforeUnlock(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	days(6)
	eq(t, "nothing yet", 0, withdrawAs(cur, bob))
	eq(t, "entry kept", 1, int64(queueLen(bob)))
	days(1)
	hrlBefore := bal(hrl)
	eq(t, "paid", phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "realm balance fell by the payout", phl.MinVouch, hrlBefore-bal(hrl))
	eq(t, "queue empty", 0, int64(queueLen(bob)))
	eq(t, "inactive empty", 0, getStake(auditbot).Inactive.TotalAmount)
	eq(t, "inactive shares empty", 0, getStake(auditbot).Inactive.TotalShares)
	eq(t, "second call pays nothing", 0, withdrawAs(cur, bob))
}

func TestWithdrawBoundaryInclusive(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	testing.SkipHeights(int64(7*day) - 1)
	eq(t, "one block early", 0, withdrawAs(cur, bob))
	testing.SkipHeights(1)
	eq(t, "exactly at unlockAt", phl.MinVouch, withdrawAs(cur, bob))
}

func TestWithdrawNothingToPay(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	eq(t, "nothing", 0, withdrawAs(cur, dave))
	eq(t, "no queue created", 0, int64(unbonds.Size()))
	eq(t, "no balance created", 0, int64(balances.Size()))
}

func TestWithdrawPaysRewardAndUnbondTogether(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	testing.IssueCoins(hrl, chain.NewCoins(chain.NewCoin("ugnot", 7_000)))
	creditBalance(bob, 7_000)
	days(7)
	eq(t, "reward + unbond", phl.MinVouch+7_000, withdrawAs(cur, bob))
	eq(t, "ledger cleared", 0, balanceOf(bob))
	eq(t, "second call", 0, withdrawAs(cur, bob))
}

func TestWithdrawOnlyBalanceBeforeUnlock(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	testing.IssueCoins(hrl, chain.NewCoins(chain.NewCoin("ugnot", 500)))
	creditBalance(bob, 500)
	eq(t, "balance only", 500, withdrawAs(cur, bob))
	eq(t, "entry kept", 1, int64(queueLen(bob)))
}

func TestUnbondQueueIsSlashed(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	st := getStake(auditbot)
	activeBefore := st.Active.TotalAmount
	removed := slashVouchers(auditbot)
	cutQueued := phl.MinVouch * phl.VoucherSlashBps / 10_000
	cutActive := activeBefore * phl.VoucherSlashBps / 10_000
	eq(t, "removed from both", cutQueued+cutActive, removed)
	days(7)
	eq(t, "payout is the reduced value", phl.MinVouch-cutQueued, withdrawAs(cur, bob))
}

func TestUnbondDoesNotMoveOwnerOrOthers(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	vouchAs(cur, carol, auditbot, 2*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	carolShares := getStake(auditbot).positions.Get(carol.String()).(*Position).Shares
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	eq(t, "carol untouched", carolShares, getStake(auditbot).positions.Get(carol.String()).(*Position).Shares)
	eq(t, "self-stake untouched", phl.MinSelfStake, mustProfile(t, auditbot).SelfStake)
}

func TestActivateNeverTouchesQueue(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	unbondAs(cur, bob, auditbot, phl.MinVouch)
	vouchAs(cur, carol, auditbot, phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	st := getStake(auditbot)
	eq(t, "carol activated", 5*phl.MinVouch, activeVouchedOf(auditbot)) // 4 + 1
	eq(t, "queued stays inactive", phl.MinVouch, st.Inactive.TotalAmount)
	eq(t, "entry kept", 1, int64(queueLen(bob)))
	days(4)
	eq(t, "still paid in full", phl.MinVouch, withdrawAs(cur, bob))
}

func TestWithdrawIsBoundedPerCall(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 60)
	n := maxWithdrawPerCall + 1
	for i := 0; i < n; i++ {
		unbondAs(cur, bob, auditbot, phl.MinVouch)
	}
	eq(t, "queued", int64(n), int64(queueLen(bob)))
	days(7)
	eq(t, "first call pays the cap", int64(maxWithdrawPerCall)*phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "one left", 1, int64(queueLen(bob)))
	eq(t, "second call pays the rest", phl.MinVouch, withdrawAs(cur, bob))
	eq(t, "queue gone", 0, int64(unbonds.Size()))
}

func TestUnbondQueueIsCapped(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, maxQueuePerUser+5)
	for i := 0; i < maxQueuePerUser; i++ {
		unbondAs(cur, bob, auditbot, phl.MinVouch)
	}
	asUser(cur, bob)
	mustAbort(t, cur, "queue full", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
	eq(t, "cap held", int64(maxQueuePerUser), int64(queueLen(bob)))
}

func TestOwnerSelfStakeUnbond(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake+phl.MinVouch)
	vouchAs(cur, bob, auditbot, 5*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	scoreBefore := TrustScore(auditbot)

	unbondAs(cur, alice, auditbot, phl.MinVouch)
	p := mustProfile(t, auditbot)
	eq(t, "selfStake falls at request time", phl.MinSelfStake, p.SelfStake)
	eq(t, "capacity falls", phl.MinSelfStake, capacityLeft(p))
	eq(t, "still active", int64(StatusActive), int64(p.Status))
	eq(t, "score recomputed", phl.TrustScore(phl.MinSelfStake+5*phl.MinVouch, diverseVouchersOf(auditbot), 0), TrustScore(auditbot))
	if TrustScore(auditbot) >= scoreBefore {
		t.Fatalf("score did not drop")
	}
	eq(t, "not in the voucher pool", 0, getStake(auditbot).Inactive.TotalAmount)
	days(7)
	hrlBefore := bal(hrl)
	eq(t, "owner paid", phl.MinVouch, withdrawAs(cur, alice))
	eq(t, "realm paid", phl.MinVouch, hrlBefore-bal(hrl))
	eq(t, "agent key cannot withdraw it", 0, withdrawAs(cur, auditbot))
}

func TestMemberSelfStakeUnbond(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, carol)
	pay(phl.MinSelfStake + phl.MinVouch)
	RegisterMember(cross(cur), "Carol", "member")
	noPay()
	unbondAs(cur, carol, carol, phl.MinVouch)
	eq(t, "member selfStake", phl.MinSelfStake, mustProfile(t, carol).SelfStake)
	eq(t, "still active", int64(StatusActive), int64(mustProfile(t, carol).Status))
	asUser(cur, carol)
	mustAbort(t, cur, "exceeds", func(cur realm) { RequestUnbond(cur, carol, phl.MinSelfStake+1) })
	days(7)
	eq(t, "paid", phl.MinVouch, withdrawAs(cur, carol))
}

func TestOwnerUnbondBelowRequiredWithoutJobs(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	unbondAs(cur, alice, auditbot, phl.MinSelfStake)
	p := mustProfile(t, auditbot)
	eq(t, "selfStake", 0, p.SelfStake)
	eq(t, "inactive", int64(StatusInactive), int64(p.Status))
	eq(t, "score 0", 0, TrustScore(auditbot))
	days(7)
	eq(t, "paid in full", phl.MinSelfStake, withdrawAs(cur, alice))
}

func TestOwnerUnbondRespectsBanCount(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	seamSetBanned(alice, 1) // required becomes 2 x MinSelfStake
	unbondAs(cur, alice, auditbot, 1)
	eq(t, "inactive because below the raised minimum", int64(StatusInactive), int64(mustProfile(t, auditbot).Status))
}

func TestOwnerUnbondPendingBelowRequiredAborts(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, alice)
	pay(phl.MinSelfStake + phl.MinVouch)
	RegisterAgent(cross(cur), auditbot, "AuditBot", "d", "")
	noPay()
	mustAbort(t, cur, "pending below min", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch+1) })
	unbondAs(cur, alice, auditbot, phl.MinVouch) // the excess is fine
	eq(t, "selfStake", phl.MinSelfStake, mustProfile(t, auditbot).SelfStake)
}

func TestOwnerSelfStakeUnbondIsSlashable(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake+2*phl.MinVouch)
	vouchAs(cur, bob, auditbot, 5*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	unbondAs(cur, alice, auditbot, 2*phl.MinVouch)
	eq(t, "slashable", phl.MinSelfStake+2*phl.MinVouch, slashableSelfStake(auditbot))

	// The voucher slash does not reach the owner's queued amount.
	slashVouchers(auditbot)
	eq(t, "queued unchanged by voucher slash", 2*phl.MinVouch, queuedOwnerUnbond(auditbot))

	// The owner slash takes the live self-stake first, then the queue.
	removed := slashSelfStake(auditbot, phl.MinSelfStake+phl.MinVouch)
	eq(t, "removed", phl.MinSelfStake+phl.MinVouch, removed)
	eq(t, "selfStake emptied", 0, mustProfile(t, auditbot).SelfStake)
	eq(t, "queue reduced", phl.MinVouch, queuedOwnerUnbond(auditbot))
	days(7)
	eq(t, "payout is the reduced value", phl.MinVouch, withdrawAs(cur, alice))

	// Asking for more than exists removes only what is there.
	eq(t, "nothing left", 0, slashSelfStake(auditbot, 5))
	eq(t, "unknown agent", 0, slashSelfStake(dave, 5))
	eq(t, "no queue left", 0, int64(queueLen(alice)))
}

func TestSlashSelfStakeEmptiesEntries(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake+2*phl.MinVouch)
	unbondAs(cur, alice, auditbot, phl.MinVouch)
	unbondAs(cur, alice, auditbot, phl.MinVouch)
	eq(t, "takes all", phl.MinSelfStake+2*phl.MinVouch, slashSelfStake(auditbot, 100*phl.MinSelfStake))
	eq(t, "queue empty", 0, int64(queueLen(alice)))
	eq(t, "nothing to pay", 0, withdrawAs(cur, alice))
}

func TestUnbondFromCodeRealmStillAuthenticatesCaller(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 2)
	asCode(cur) // a contract has no position
	mustAbort(t, cur, "code realm", func(cur realm) { RequestUnbond(cur, auditbot, 1) })
}

// The frozen-target rules (RequestUnbond aborts, Withdraw skips a matured
// entry whose target isFrozen) cannot be unit-tested here: isFrozen is a stub
// in seam_stubs.gno that always returns false. Filetest adv_03a covers them
// once Ancung's dispute.gno replaces the stub.
