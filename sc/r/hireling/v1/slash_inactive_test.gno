package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// Review #34 point 1: a tiny Inactive pool next to a large Active pool must
// survive one guilty-verdict slash, and nothing may abort later. Every call that
// may abort has its own test function, each starting from the same setup.

const (
	gnot         = int64(1_000_000)
	slashedPrice = int64(100_000) // a 0.1 GNOT job
)

// tinyInactiveSetup: auditbot is Active; bob vouched 100 GNOT and mallory 2
// GNOT, both activated; mallory unbonded 1 ugnot, so the Inactive pool holds
// 1 ugnot; then one voucher slash for a 0.1 GNOT job; then 30 days pass.
func tinyInactiveSetup(cur realm, t *testing.T) *Stake {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchAs(cur, bob, auditbot, 100*gnot)
	vouchAs(cur, mallory, auditbot, 2*gnot)
	days(3)
	activateAs(cur, carol, auditbot)
	unbondAs(cur, mallory, auditbot, 1)
	st := getStake(auditbot)
	eq(t, "inactive holds 1 ugnot", 1, st.Inactive.TotalAmount)

	removed := slashVouchers(auditbot, slashedPrice)
	addTreasury(removed) // as the dispute code does
	eq(t, "removed is 200,000", 200_000, removed)
	eq(t, "treasury", 200_000, treasury)
	if st.Inactive.TotalAmount < 1 {
		t.Fatalf("slash emptied the Inactive pool: %d", st.Inactive.TotalAmount)
	}
	days(30)
	noPay()
	return st
}

func TestTinyInactiveSlashPartialUnbondWorks(cur realm, t *testing.T) {
	tinyInactiveSetup(cur, t)
	unbondAs(cur, bob, auditbot, 10*gnot)
}

func TestTinyInactiveSlashBannedFullUnbondAndWithdraw(cur realm, t *testing.T) {
	st := tinyInactiveSetup(cur, t)
	seamSetStatus(auditbot, StatusBanned)
	pos := st.positions.Get(bob.String()).(*Position)
	want := st.Active.ValueOf(pos.Shares)
	eq(t, "bob's value after the slash", 99_803_921, want)
	unbondAs(cur, bob, auditbot, want)
	eq(t, "bob's payout", want, withdrawAs(cur, bob))
}

func TestTinyInactiveSlashNewVouchWorks(cur realm, t *testing.T) {
	tinyInactiveSetup(cur, t)
	vouchAs(cur, carol, auditbot, gnot)
}

func TestTinyInactiveSlashMalloryWithdrawPaysEntry(cur realm, t *testing.T) {
	st := tinyInactiveSetup(cur, t)
	eq(t, "entry value after the slash", 1, st.Inactive.ValueOf(firstEntry(t, mallory).Shares))
	eq(t, "mallory's payout", 1, withdrawAs(cur, mallory))
}
