package hireling

import (
	"strconv"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// indexOrder lists the vouchers of st from the largest position to the
// smallest, as the shares index sees them.
func indexOrder(st *Stake) []address {
	var out []address
	st.byShares.ReverseIterate("", "", func(key string, value any) bool {
		out = append(out, value.(address))
		return false
	})
	return out
}

// checkIndex fails unless the shares index holds exactly one entry for every
// position with shares, under the key built from its current shares.
func checkIndex(t *testing.T, st *Stake) {
	t.Helper()
	open := 0
	st.positions.Iterate("", "", func(key string, value any) bool {
		pos := value.(*Position)
		if pos.Shares <= 0 {
			t.Fatalf("open position of %s without shares", key)
		}
		open++
		if !st.byShares.Has(sharesKey(pos.Shares, pos.Voucher)) {
			t.Fatalf("index misses %s with %d shares", key, pos.Shares)
		}
		return false
	})
	if st.byShares.Size() != open {
		t.Fatalf("index has %d entries, %d positions are open", st.byShares.Size(), open)
	}
}

func wantOrder(t *testing.T, st *Stake, want ...address) {
	t.Helper()
	got := indexOrder(st)
	if len(got) != len(want) {
		t.Fatalf("index order: want %d entries, got %d", len(want), len(got))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("index order at %d: want %s, got %s", i, want[i], got[i])
		}
	}
	checkIndex(t, st)
}

// vouchActivated makes who vouch n*MinVouch in auditbot and activates it.
func vouchActivated(cur realm, who address, n int64) {
	vouchAs(cur, who, auditbot, n*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
}

func TestIndexAfterVouchActivate(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchActivated(cur, bob, 3)
	vouchActivated(cur, carol, 5)
	vouchActivated(cur, dave, 4)
	st := getStake(auditbot)
	wantOrder(t, st, carol, dave, bob)

	// More value in an existing position moves it, and never duplicates it.
	vouchActivated(cur, bob, 4)
	wantOrder(t, st, bob, carol, dave)
}

func TestIndexWarmupVouchIsNotIndexed(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchAs(cur, bob, auditbot, 3*phl.MinVouch)
	st := getStake(auditbot)
	eq(t, "warm-up is not a position", 0, int64(st.byShares.Size()))
	checkIndex(t, st)
}

func TestIndexAfterPartialUnbond(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchActivated(cur, bob, 3)
	vouchActivated(cur, carol, 5)
	vouchActivated(cur, dave, 4)
	unbondAs(cur, carol, auditbot, 3*phl.MinVouch) // carol keeps 2
	wantOrder(t, getStake(auditbot), dave, bob, carol)
}

func TestIndexAfterFullExit(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchActivated(cur, bob, 3)
	vouchActivated(cur, carol, 5)
	vouchActivated(cur, dave, 4)
	unbondAs(cur, dave, auditbot, 4*phl.MinVouch)
	wantOrder(t, getStake(auditbot), carol, bob)
}

func TestIndexUnchangedBySlash(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchActivated(cur, bob, 3)
	vouchActivated(cur, carol, 5)
	vouchActivated(cur, dave, 4)
	st := getStake(auditbot)
	slashVouchers(auditbot, 10*phl.MinVouch)
	wantOrder(t, st, carol, dave, bob)
	addVoucherReward(auditbot, 1_000_000)
	wantOrder(t, st, carol, dave, bob)
}

func TestIndexEqualSharesOrderedByAddress(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	st := ensureStake(auditbot)
	// At price 1 equal deposits give equal shares.
	for _, v := range []address{bob, carol, dave, mallory} {
		st.addToPosition(v, 2*phl.MinVouch)
	}
	first := st.positions.Get(bob.String()).(*Position).Shares
	st.positions.Iterate("", "", func(key string, value any) bool {
		if value.(*Position).Shares != first {
			t.Fatalf("setup: shares differ")
		}
		return false
	})
	checkIndex(t, st)
	order := indexOrder(st)
	eq(t, "all four indexed", 4, int64(len(order)))
	for i := 1; i < len(order); i++ {
		if !(order[i-1].String() > order[i].String()) {
			t.Fatalf("equal shares must be ordered by address, descending: %s before %s", order[i-1], order[i])
		}
	}
}

func TestIndexAfterZeroValueExit(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchActivated(cur, bob, 3)
	vouchActivated(cur, carol, 5)
	st := getStake(auditbot)
	st.Active.TotalAmount = 0
	unbondAs(cur, bob, auditbot, 0)
	wantOrder(t, st, carol)
}

// diverseVouchersScan is the old implementation: walk every position.
func diverseVouchersScan(target address) int {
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

func sameDiverse(t *testing.T, label string) {
	t.Helper()
	want := diverseVouchersScan(auditbot)
	if got := diverseVouchersOf(auditbot); got != want {
		t.Fatalf("%s: want %d, got %d", label, want, got)
	}
}

func TestDiverseVouchersMatchesScan(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	st := ensureStake(auditbot)
	sameDiverse(t, "no positions")
	// A mix well below, just below, at and above the threshold.
	amounts := []int64{
		1000, phl.DiversityThreshold - 1, phl.DiversityThreshold, 3 * phl.DiversityThreshold,
		500_000, phl.DiversityThreshold + 1, 10 * phl.DiversityThreshold, 999, 2 * phl.DiversityThreshold,
	}
	for i, a := range amounts {
		st.addToPosition(testAddr("mix"+strconv.Itoa(i)), a)
		sameDiverse(t, "after position "+strconv.Itoa(i))
	}
	eq(t, "cap reached", int64(phl.DiversityCap), int64(diverseVouchersOf(auditbot)))

	// A reward lifts the share price: positions cross the threshold upwards.
	addVoucherReward(auditbot, 30*phl.DiversityThreshold)
	sameDiverse(t, "after reward")
	// Slashes lower it: positions fall below.
	for i := 0; i < 12; i++ {
		slashVouchers(auditbot, 100*phl.MinVouch)
		sameDiverse(t, "after slash "+strconv.Itoa(i))
	}
}

func TestDiverseVouchersMatchesScanFewPositions(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	st := ensureStake(auditbot)
	for i := 0; i < 3; i++ {
		st.addToPosition(testAddr("few"+strconv.Itoa(i)), 2*phl.DiversityThreshold)
		sameDiverse(t, "few "+strconv.Itoa(i))
	}
	eq(t, "three", 3, int64(diverseVouchersOf(auditbot)))
	slashVouchers(auditbot, 100*phl.MinVouch)
	sameDiverse(t, "slashed")
}

func TestDiverseVouchersMatchesScanAfterUnbond(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	vouchActivated(cur, bob, 3)
	vouchActivated(cur, carol, 5)
	vouchActivated(cur, dave, 2)
	sameDiverse(t, "start")
	unbondAs(cur, bob, auditbot, 2*phl.MinVouch)
	sameDiverse(t, "partial")
	unbondAs(cur, carol, auditbot, 5*phl.MinVouch)
	sameDiverse(t, "full exit")
	eq(t, "bob and dave remain", 2, int64(diverseVouchersOf(auditbot)))
}
