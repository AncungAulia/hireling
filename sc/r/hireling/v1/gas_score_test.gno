package hireling

import (
	"strconv"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// Gas of TrustScore with many positions below DiversityThreshold (test VM, not
// measured on chain). Measure with
//
//	gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGasScore'
//
// and compare the GAS lines (the one after each PASS line): (AtN - SetupN) /
// scoreCalls is the cost of one TrustScore call. Measured on v1.8.0-rc.1, test
// VM only, not on chain, with 1,000 positions worth 1,000 ugnot each (below
// DiversityThreshold):
//
//	old full scan: Setup1000 3,154,221,939, At1000 3,880,262,538 -> 72.6M per call
//	               Setup1 3,923,924, At1 5,829,383 -> 190.6k per call
//	shares index:  Setup1000 3,626,953,303, At1000 3,631,362,122 -> 441k per call
//	               Setup1 4,032,668, At1 6,010,677 -> 197.8k per call
//
// The cost no longer grows with the number of positions (the 1,000 case only
// pays a deeper tree).
const scoreCalls = 10

func gasScoreSetup(cur realm, n int) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	st := ensureStake(auditbot)
	for i := 0; i < n; i++ {
		// Positions worth less than DiversityThreshold: the old scan walked all.
		st.addToPosition(testAddr("gasv"+strconv.Itoa(i)), 1000)
	}
}

func gasScoreCalls(t *testing.T) {
	want := phl.TrustScore(phl.MinSelfStake+activeVouchedOf(auditbot), 0, 0)
	for i := 0; i < scoreCalls; i++ {
		if got := TrustScore(auditbot); got != want {
			t.Fatalf("score: want %d, got %d", want, got)
		}
	}
}

func TestGasScoreSetup1(cur realm, t *testing.T)    { gasScoreSetup(cur, 1) }
func TestGasScoreSetup1000(cur realm, t *testing.T) { gasScoreSetup(cur, 1000) }

func TestGasScoreAt1(cur realm, t *testing.T) {
	gasScoreSetup(cur, 1)
	gasScoreCalls(t)
}

func TestGasScoreAt1000(cur realm, t *testing.T) {
	gasScoreSetup(cur, 1000)
	gasScoreCalls(t)
}
