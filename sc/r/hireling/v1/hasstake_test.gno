package hireling

import (
	"chain"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// stakeCount is the raw open-entry counter of voucher in target.
func stakeCount(target, voucher address) int64 {
	v := stakeIn.Get(stakeInKey(target, voucher))
	if v == nil {
		return 0
	}
	return v.(int64)
}

func TestHasStakeInWarmupActivePosition(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	if hasStakeIn(auditbot, bob) {
		t.Fatal("no stake yet")
	}
	vouchAs(cur, bob, auditbot, 4*phl.MinVouch)
	if !hasStakeIn(auditbot, bob) {
		t.Fatal("a warm-up vouch is stake")
	}
	eq(t, "warm-up entry", 1, stakeCount(auditbot, bob))
	if hasStakeIn(auditbot, carol) || hasStakeIn(auditbot, alice) || hasStakeIn(bob, auditbot) {
		t.Fatal("only bob has stake in auditbot")
	}

	days(3)
	activateAs(cur, mallory, auditbot)
	if !hasStakeIn(auditbot, bob) {
		t.Fatal("the active position is stake")
	}
	eq(t, "position replaces the warm-up entry", 1, stakeCount(auditbot, bob))
	if hasStakeIn(auditbot, mallory) {
		t.Fatal("the caller of Activate gets nothing")
	}

	// A second vouch: position plus a new warm-up entry, then back to one.
	vouchAs(cur, bob, auditbot, phl.MinVouch)
	eq(t, "position and warm-up", 2, stakeCount(auditbot, bob))
	days(3)
	activateAs(cur, mallory, auditbot)
	eq(t, "merged into the position", 1, stakeCount(auditbot, bob))
}

func TestHasStakeInUnbondTransitions(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 5)
	eq(t, "position", 1, stakeCount(auditbot, bob))

	unbondAs(cur, bob, auditbot, phl.MinVouch) // partial
	eq(t, "position and entry", 2, stakeCount(auditbot, bob))
	unbondAs(cur, bob, auditbot, phl.MinVouch) // second partial
	eq(t, "position and two entries", 3, stakeCount(auditbot, bob))
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch) // full exit of the rest
	eq(t, "three entries, position closed", 3, stakeCount(auditbot, bob))
	if !hasStakeIn(auditbot, bob) {
		t.Fatal("unbonding funds are stake")
	}

	days(7)
	withdrawAs(cur, bob)
	eq(t, "all paid", 0, stakeCount(auditbot, bob))
	if hasStakeIn(auditbot, bob) {
		t.Fatal("nothing left")
	}
	eq(t, "counter tree is empty", 0, int64(stakeIn.Size()))
}

func TestHasStakeInEntryStaysUntilPaid(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	seamAcceptJob(auditbot, phl.MinSelfStake/10)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	days(30)
	eq(t, "blocked by the open job: nothing paid", 0, withdrawAs(cur, bob))
	if !hasStakeIn(auditbot, bob) {
		t.Fatal("an unpaid entry still counts after the delay")
	}
	seamCloseJob(auditbot, 1, phl.MinSelfStake/10)
	eq(t, "paid", 3*phl.MinVouch, withdrawAs(cur, bob))
	if hasStakeIn(auditbot, bob) {
		t.Fatal("paid out")
	}
}

func TestHasStakeInWarmupValueRoundsToZero(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchAs(cur, bob, auditbot, phl.MinVouch)
	getStake(auditbot).Inactive.TotalAmount = 0 // the pool lost everything
	days(3)
	activateAs(cur, mallory, auditbot)
	eq(t, "no position", 0, int64(getStake(auditbot).positions.Size()))
	eq(t, "the warm-up entry is gone even at value 0", 0, stakeCount(auditbot, bob))
	if hasStakeIn(auditbot, bob) {
		t.Fatal("removed entry must not count")
	}
}

func TestHasStakeInEntryValueRoundsToZero(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	unbondAs(cur, bob, auditbot, 3*phl.MinVouch)
	getStake(auditbot).Inactive.TotalAmount = 0
	days(7)
	eq(t, "paid 0", 0, withdrawAs(cur, bob))
	eq(t, "entry removed", 0, int64(queueLen(bob)))
	eq(t, "counter 0", 0, stakeCount(auditbot, bob))
}

func TestHasStakeInPerTargetAndVoucher(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	registerSecondAgent(cur, carol, dave)
	vouchAs(cur, bob, auditbot, phl.MinVouch)
	vouchAs(cur, mallory, dave, phl.MinVouch)
	if !hasStakeIn(auditbot, bob) || !hasStakeIn(dave, mallory) {
		t.Fatal("missing stake")
	}
	if hasStakeIn(dave, bob) || hasStakeIn(auditbot, mallory) {
		t.Fatal("stake leaked across targets")
	}
}

func TestStrayCoinsRejectedOnUnpaidCalls(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 3)
	atom := chain.NewCoins(chain.NewCoin("uatom", 1))
	mixed := chain.NewCoins(chain.NewCoin("ugnot", 1), chain.NewCoin("uatom", 1))
	for _, c := range []chain.Coins{atom, mixed, chain.NewCoins(chain.NewCoin("ugnot", 1))} {
		asUser(cur, bob)
		payCoins(c)
		mustAbort(t, cur, "RequestUnbond", func(cur realm) { RequestUnbond(cur, auditbot, phl.MinVouch) })
		payCoins(c)
		mustAbort(t, cur, "Withdraw", func(cur realm) { Withdraw(cur) })
		payCoins(c)
		mustAbort(t, cur, "Activate", func(cur realm) { Activate(cur, auditbot) })
		payCoins(c)
		mustAbort(t, cur, "CancelRegistration", func(cur realm) { CancelRegistration(cur, auditbot) })
		payCoins(c)
		mustAbort(t, cur, "AcceptRegistration", func(cur realm) { AcceptRegistration(cur, alice) })
	}
	eq(t, "nothing moved", 3*phl.MinVouch, activeVouchedOf(auditbot))
	eq(t, "no entry", 0, int64(queueLen(bob)))
}

// Gas for hasStakeIn does not grow with the number of vouches. Measure with
//
//	gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGas'
//
// and compare the GAS lines: (AtN - SetupN) / gasCalls is the cost of one
// iteration (two hasStakeIn calls). Measured on v1.8.0-rc.1: Setup1 2,593,257,
// At1 5,838,833 (32,456 per iteration); Setup1000 994,931,338, At1000
// 998,198,551 (32,672 per iteration). One call costs about 16.3k gas with 1 vouch
// or with 1,000 vouches: the cost does not grow with the number of vouches.
const gasCalls = 100

func gasSetup(cur realm, n int) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	for i := 0; i < n; i++ {
		vouchAs(cur, bob, auditbot, phl.MinVouch)
	}
}

func gasCalls100(t *testing.T) {
	for i := 0; i < gasCalls; i++ {
		if !hasStakeIn(auditbot, bob) {
			t.Fatal("bob must have stake")
		}
		if hasStakeIn(auditbot, carol) {
			t.Fatal("carol must not")
		}
	}
}

func TestGasSetup1(cur realm, t *testing.T)    { gasSetup(cur, 1) }
func TestGasSetup1000(cur realm, t *testing.T) { gasSetup(cur, 1000) }

func TestGasHasStakeInAt1(cur realm, t *testing.T) {
	gasSetup(cur, 1)
	gasCalls100(t)
}

func TestGasHasStakeInAt1000(cur realm, t *testing.T) {
	gasSetup(cur, 1000)
	eq(t, "counter after 1000 warm-up vouches", 1000, stakeCount(auditbot, bob))
	gasCalls100(t)
}
