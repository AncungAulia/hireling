package hireling

import (
	"strings"
	"testing"
)

func TestSplitFeeExact(t *testing.T) {
	cases := []struct{ price, o, v, tr int64 }{
		{50 * gnot, 40 * gnot, 7_500_000, 2_500_000},
		{1 * gnot, 800_000, 150_000, 50_000},
		{MinJobPrice, 80_000, 15_000, 5_000},
	}
	for _, c := range cases {
		o, v, tr := SplitFee(c.price)
		if o != c.o || v != c.v || tr != c.tr {
			t.Errorf("SplitFee(%d) = (%d,%d,%d), want (%d,%d,%d)", c.price, o, v, tr, c.o, c.v, c.tr)
		}
	}
}

func TestSplitFeeRemainderToOwner(t *testing.T) {
	cases := []struct{ price, o, v, tr int64 }{
		{1, 1, 0, 0},
		{7, 6, 1, 0},
		{99, 81, 14, 4},
		{MinJobPrice + 1, 80_001, 15_000, 5_000},
		{MinJobPrice*3 + 7, 240_006, 45_001, 15_000},
		{1_000_000_007, 800_000_006, 150_000_001, 50_000_000},
	}
	for _, c := range cases {
		o, v, tr := SplitFee(c.price)
		if o != c.o || v != c.v || tr != c.tr {
			t.Errorf("SplitFee(%d) = (%d,%d,%d), want (%d,%d,%d)", c.price, o, v, tr, c.o, c.v, c.tr)
		}
		if o+v+tr != c.price || o < 0 || v < 0 || tr < 0 {
			t.Errorf("SplitFee(%d) parts invalid", c.price)
		}
	}
}

func TestSplitFeeLargeNoOverflow(t *testing.T) {
	price := int64(9_000_000_000_000_000_000)
	o, v, tr := SplitFee(price)
	if o+v+tr != price || o < 0 || v < 0 || tr < 0 {
		t.Fatalf("SplitFee(%d) = (%d,%d,%d)", price, o, v, tr)
	}
}

func TestSplitFeePanics(t *testing.T) {
	for _, p := range []int64{0, -1} {
		p := p
		m := abortMsg(func() { SplitFee(p) })
		if !strings.HasPrefix(m, "hireling: ") || strings.Contains(m, "not implemented") {
			t.Errorf("SplitFee(%d) panic = %q", p, m)
		}
	}
}

func TestDisputeDeposit(t *testing.T) {
	cases := []struct{ price, want int64 }{
		{50 * gnot, 5 * gnot},
		{5 * gnot, 500_000},
		{MinJobPrice, MinDisputeDeposit},
		{999_999, MinDisputeDeposit},
		{10 * MinDisputeDeposit, MinDisputeDeposit},
		{1_000_005, 100_000},
		{1_999_999, 199_999},
	}
	for _, c := range cases {
		if got := DisputeDeposit(c.price); got != c.want {
			t.Errorf("DisputeDeposit(%d) = %d, want %d", c.price, got, c.want)
		}
	}
}

func TestDisputeDepositNonPositivePanics(t *testing.T) {
	for _, price := range []int64{0, -1, -50 * gnot} {
		if m := abortMsg(func() { DisputeDeposit(price) }); m != "hireling: price must be positive" {
			t.Errorf("DisputeDeposit(%d) panic = %q", price, m)
		}
	}
}

// Juror pay comes out of the owner slash on a guilty verdict (r/hireling
// settleGuilty), so the deposit must never exceed the collateral locked for the
// job. The tightest case is MinJobPrice, where MinDisputeDeposit applies.
func TestDisputeDepositWithinCollateral(t *testing.T) {
	for _, price := range []int64{MinJobPrice, MinJobPrice + 1, 2 * MinJobPrice, MinDisputeDeposit, 10 * MinDisputeDeposit, 1_000_000_007} {
		if d, c := DisputeDeposit(price), JobCollateral(price); d > c {
			t.Errorf("price %d: deposit %d above collateral %d", price, d, c)
		}
	}
}
