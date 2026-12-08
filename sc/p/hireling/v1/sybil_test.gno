package hireling

import (
	"strconv"
	"testing"
)

// Sybil cost table (issue #29), moved from v0 to v1 (the score constants are
// the same in both). Model, deliberately favourable to the attacker:
// a total stake T is split equally over k wallets, one owner plus k-1 vouchers.
// A voucher counts toward N only when its share is >= DiversityThreshold. The
// owner's MinSelfStake and the vouch warm-up are ignored, so these are upper
// bounds on what an attacker can get. Constants at the time of writing
// (testnet): DiversityThreshold = 1 GNOT, DiversityCap = 5.

type sybilCase struct {
	totalGnot int64
	wallets   int64
	wantN     int   // vouchers counted toward diversity
	want      int64 // expected score, computed by hand below
	wantGain  int64 // percent gain vs one wallet with the same total
}

func sybilCases() []sybilCase {
	// Hand computation, score = floor(sqrt(G) * (10 + N)), strikes 0.
	// sqrt(25)=5, sqrt(100)=10, sqrt(400)=20.
	return []sybilCase{
		// T=25: one wallet 5*10 = 50.
		{25, 1, 0, 50, 0},
		{25, 2, 1, 55, 10},  // 5*11
		{25, 5, 4, 70, 40},  // 5*14
		{25, 25, 5, 75, 50}, // share 1 GNOT = threshold, N=24 capped 5, 5*15
		{25, 400, 0, 50, 0}, // share 0.0625 GNOT < threshold, N=0
		// T=100: one wallet 10*10 = 100.
		{100, 1, 0, 100, 0},
		{100, 2, 1, 110, 10},  // 10*11
		{100, 5, 4, 140, 40},  // 10*14
		{100, 25, 5, 150, 50}, // share 4 GNOT, 10*15
		{100, 400, 0, 100, 0}, // share 0.25 GNOT < threshold
		// T=400: one wallet 20*10 = 200.
		{400, 1, 0, 200, 0},
		{400, 2, 1, 220, 10},   // 20*11
		{400, 5, 4, 280, 40},   // 20*14
		{400, 25, 5, 300, 50},  // 20*15
		{400, 400, 5, 300, 50}, // share exactly 1 GNOT, N=399 capped 5; PRD "4,000" is a per-voucher sqrt sum, not this score
	}
}

func sybilN(totalGnot, wallets int64) int {
	share := totalGnot * gnot / wallets
	if wallets < 2 || share < DiversityThreshold {
		return 0
	}
	n := int(wallets - 1)
	if n > DiversityCap {
		n = DiversityCap
	}
	return n
}

func TestSybilSplitTable(t *testing.T) {
	t.Log("| Scenario | Total GNOT | Wallets | N | Score | Gain vs one wallet |")
	t.Log("|---|---|---|---|---|---|")
	for _, c := range sybilCases() {
		n := sybilN(c.totalGnot, c.wallets)
		if n != c.wantN {
			t.Fatalf("T=%d k=%d: N = %d, want %d", c.totalGnot, c.wallets, n, c.wantN)
		}
		got := TrustScore(c.totalGnot*gnot, n, 0)
		if got != c.want {
			t.Fatalf("T=%d k=%d: score = %d, want %d", c.totalGnot, c.wallets, got, c.want)
		}
		single := TrustScore(c.totalGnot*gnot, 0, 0)
		gain := (got - single) * 100 / single
		if gain != c.wantGain {
			t.Fatalf("T=%d k=%d: gain = %d%%, want %d%%", c.totalGnot, c.wallets, gain, c.wantGain)
		}
		if gain > 50 {
			t.Fatalf("T=%d k=%d: gain %d%% exceeds +50%%", c.totalGnot, c.wallets, gain)
		}
		scenario := "split, voucher shares >= threshold"
		switch {
		case c.wallets == 1:
			scenario = "one wallet"
		case n == 0:
			scenario = "split, shares below threshold"
		}
		t.Log("| " + scenario + " | " + strconv.Itoa(int(c.totalGnot)) + " | " + strconv.Itoa(int(c.wallets)) +
			" | " + strconv.Itoa(n) + " | " + strconv.Itoa(int(got)) + " | +" + strconv.Itoa(int(gain)) + "% |")
	}
}

// A lone owner (N=0, no strikes) needs 25 GNOT for score >= 50, the MinScore
// of the demo consumer realm and of examples/gate: floor(sqrt(25)*10) = 50,
// while 24 GNOT gives floor(sqrt(24)*10) = floor(48.99) = 48. Fractions
// truncate, so 24.999999 GNOT is still 24.
func TestSybilLoneMemberMinScore(t *testing.T) {
	const minScore = int64(50)
	if got := TrustScore(25*gnot, 0, 0); got < minScore || got != 50 {
		t.Fatalf("25 GNOT: score = %d, want 50", got)
	}
	if got := TrustScore(24*gnot, 0, 0); got != 48 {
		t.Fatalf("24 GNOT: score = %d, want 48", got)
	}
	if got := TrustScore(25*gnot-1, 0, 0); got >= minScore {
		t.Fatalf("24.999999 GNOT: score = %d, want < %d", got, minScore)
	}
	// Reaching it through fake vouchers is cheaper in the owner's own stake
	// but costs DiversityCap*DiversityThreshold extra: with N=5, 11 GNOT of
	// total stake gives floor(sqrt(11)*15) = floor(49.74) = 49, 12 gives
	// floor(sqrt(12)*15) = floor(51.96) = 51.
	if got := TrustScore(11*gnot, DiversityCap, 0); got != 49 {
		t.Fatalf("11 GNOT N=5: score = %d, want 49", got)
	}
	if got := TrustScore(12*gnot, DiversityCap, 0); got != 51 {
		t.Fatalf("12 GNOT N=5: score = %d, want 51", got)
	}
}

// Sweep: for every total from 1 to 450 GNOT and every voucher count 0..30
// (each voucher holding the minimum that still counts), the score never
// exceeds 1.5 x the exact one-wallet value, and it only grows with N up to the
// cap.
func TestSybilGainSweep(t *testing.T) {
	maxVoucherStake := int64(DiversityCap) * DiversityThreshold
	var worst int64 // worst gain in basis points of the exact one-wallet value
	for total := int64(1); total <= 450; total++ {
		single := TrustScore(total*gnot, 0, 0)
		capped := TrustScore(total*gnot, DiversityCap, 0)
		// Max gain needs DiversityCap vouchers; one fewer is strictly worse
		// (sqrt(G) >= 1, so each voucher adds at least 1 point).
		if TrustScore(total*gnot, DiversityCap-1, 0) >= capped {
			t.Fatalf("T=%d: cap-1 vouchers reach the cap score", total)
		}
		for v := 0; v <= 30; v++ {
			n := v
			if n > DiversityCap {
				n = DiversityCap
			}
			// Voucher stake needed for N=n is n*DiversityThreshold at least.
			if int64(n)*DiversityThreshold > maxVoucherStake {
				t.Fatalf("voucher stake for n=%d exceeds the cap bound", n)
			}
			got := TrustScore(total*gnot, v, 0)
			// Exact bound with no rounding slack:
			// got <= floor(1.5 * sqrt(G) * 10)  <=>  got^2 <= 225*G
			// (as floor(sqrt(G)*15) when N=5), so 4*got^2 <= 9 * 100 * G.
			if 4*got*got > 900*total {
				t.Fatalf("T=%d v=%d: score %d exceeds +50%% of the exact one-wallet value", total, v, got)
			}
			// Against the floored single score: 1.5*floor(x) loses < 1.5, so
			// 2*got <= 3*single + 3 (rounding slack of 1.5 points).
			if 2*got > 3*single+3 {
				t.Fatalf("T=%d v=%d: score %d vs single %d exceeds +50%% plus rounding", total, v, got, single)
			}
			if v == 0 && got != single {
				t.Fatalf("T=%d: N=0 differs from single", total)
			}
			bp := (got*10000 - single*10000) / single
			if bp > worst {
				worst = bp
			}
		}
	}
	// The floor on a small single score can push the measured gain above 50%
	// (e.g. total 1: single 10, capped 15 = +50%; total 2: 14 vs 21 = +50%).
	// Record the worst case so a change in constants shows up.
	t.Log("worst measured gain vs floored single score (basis points):", worst)
	if worst > 6000 {
		t.Fatalf("worst gain %d bp is more than +60%%", worst)
	}
	// The real cost of the max gain: DiversityCap vouchers, each at least
	// DiversityThreshold.
	t.Log("min voucher stake for max gain (ugnot):", maxVoucherStake)
	if maxVoucherStake != 5*gnot {
		t.Fatalf("min voucher stake = %d, want 5 GNOT with the testnet constants", maxVoucherStake)
	}
}

// TestSybilReadmeNumbers pins the numbers the README quotes, so the README
// cannot drift from the constants.
func TestSybilReadmeNumbers(t *testing.T) {
	cases := []struct {
		label  string
		total  int64
		n      int
		expect int64
	}{
		{"lone owner, 25 GNOT", 25, 0, 50},
		{"owner 10 + 4 vouchers of 1 GNOT", 14, 4, 52},
		{"worst case alone, 15 GNOT", 15, 0, 38},
		{"worst case with 5 vouchers, 15 GNOT", 15, 5, 58},
	}
	for _, c := range cases {
		if got := TrustScore(c.total*gnot, c.n, 0); got != c.expect {
			t.Fatalf("%s: score %d, want %d", c.label, got, c.expect)
		}
	}
	// The worst gain over 1..450 GNOT is +52.63% at 15 GNOT (38 -> 58).
	var worst, at int64
	for total := int64(1); total <= 450; total++ {
		single := TrustScore(total*gnot, 0, 0)
		bp := (TrustScore(total*gnot, DiversityCap, 0) - single) * 10000 / single
		if bp > worst {
			worst, at = bp, total
		}
	}
	if worst != 5263 || at != 15 {
		t.Fatalf("worst gain %d bp at %d GNOT, want 5263 bp at 15 GNOT", worst, at)
	}
	if MinSelfStake != 10*gnot {
		t.Fatalf("MinSelfStake = %d, the README says 10 GNOT", MinSelfStake)
	}
}
