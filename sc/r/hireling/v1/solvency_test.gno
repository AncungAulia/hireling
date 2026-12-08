package hireling

import (
	"strconv"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
	"gno.land/p/nt/uassert/v0"
)

// The full flow (held equals the bank balance, owed never above it) is the
// filetest adv_53_solvency. These tests cover the bound.

func TestSolvencySumsBalancesAndTreasury(cur realm, t *testing.T) {
	reset(cur)
	resetJobs()
	creditBalance(alice, 300)
	creditBalance(bob, 200)
	addTreasury(50)
	owed, ok := owedTotal(10)
	uassert.True(t, ok)
	uassert.Equal(t, int64(550), owed)
	reset(cur)
}

func TestSolvencyStopsAtTheBound(cur realm, t *testing.T) {
	reset(cur)
	resetJobs()
	creditBalance(alice, 1)
	creditBalance(bob, 1)
	creditBalance(carol, 1)
	_, ok := owedTotal(3)
	uassert.True(t, ok, "3 entries fit in a bound of 3")
	_, ok = owedTotal(2)
	uassert.False(t, ok, "3 entries do not fit in a bound of 2")
	reset(cur)
}

// Gas of one SolvencyJSON at the bound, in the test VM:
//
//	gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGasSolvency'
//
// and read At - Setup from the GAS lines. 400 profiles with 3 positions each
// make exactly maxSolvencyReads (2,000) entries: 400 profiles, 400 stakes and
// 1,200 positions.
//
// Measured on v1.8.0-rc.1, test VM only, not on chain: Setup 4,287,525,238,
// At 4,552,964,963 -> 265M for two calls (one full read, one that stops at the
// bound), so about 133M per call. The query limit is 3,000M
// (vm.DefaultQueryMaxGas).
func gasSolvencySetup(cur realm) {
	reset(cur)
	resetJobs()
	for i := 0; i < 400; i++ {
		a := testAddr("solv-gas-" + strconv.Itoa(i))
		profiles.Set(a.String(), &Profile{Addr: a, Owner: alice, Kind: KindAgent, Name: "Gas",
			Status: StatusActive, Self: phl.Self{Stake: phl.MinSelfStake}})
		st := ensureStake(a)
		for v := 0; v < 3; v++ {
			st.addToPosition(testAddr("solv-gas-v"+strconv.Itoa(v)), phl.MinVouch)
		}
	}
}

func TestGasSolvencySetup(cur realm, t *testing.T) {
	gasSolvencySetup(cur)
	reset(cur)
}

func TestGasSolvencyAt(cur realm, t *testing.T) {
	gasSolvencySetup(cur)
	js := SolvencyJSON()
	uassert.NotEqual(t, "{}", js, "2,000 entries fit in the bound")
	creditBalance(bob, 1)
	uassert.Equal(t, "{}", SolvencyJSON(), "one entry more does not")
	reset(cur)
}
