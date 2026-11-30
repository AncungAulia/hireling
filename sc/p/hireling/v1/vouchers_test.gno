package hireling

import (
	"math"
	"testing"
)

func poolWith(amount int64) *Pool {
	p := &Pool{}
	if amount > 0 {
		p.Deposit(amount)
	}
	return p
}

func TestSlashVouchersTenPercentNoCap(t *testing.T) {
	// PRD example: 10% of 300 GNOT is 30; 2 x price (50 GNOT job = 100) does not cap it.
	a, i := poolWith(200*gnot), poolWith(100*gnot)
	if got := SlashVouchers(a, i, 50*gnot); got != 30*gnot {
		t.Fatalf("removed %d", got)
	}
	if a.TotalAmount != 180*gnot || i.TotalAmount != 90*gnot {
		t.Fatalf("active=%d inactive=%d", a.TotalAmount, i.TotalAmount)
	}
	if a.TotalShares != 200*gnot || i.TotalShares != 100*gnot {
		t.Fatal("shares changed")
	}
}

func TestSlashVouchersTestnetJob(t *testing.T) {
	// Testnet: 0.1 GNOT job, 7 GNOT vouched, cut = min(0.7, 0.2) = 0.2 GNOT.
	a := poolWith(7 * gnot)
	i := poolWith(0)
	if got := SlashVouchers(a, i, MinJobPrice); got != 200_000 {
		t.Fatalf("removed %d, want 200000", got)
	}
	if a.TotalAmount != 7*gnot-200_000 {
		t.Fatalf("active = %d", a.TotalAmount)
	}
}

func TestSlashVouchersProRata(t *testing.T) {
	a, i := poolWith(3*gnot), poolWith(1*gnot)
	// total 4 GNOT, 10% = 0.4 GNOT; collateral of a 10 GNOT job is 20.
	if got := SlashVouchers(a, i, 10*gnot); got != 400_000 {
		t.Fatalf("removed %d", got)
	}
	if a.TotalAmount != 3*gnot-300_000 || i.TotalAmount != 1*gnot-100_000 {
		t.Fatalf("active=%d inactive=%d", a.TotalAmount, i.TotalAmount)
	}
}

func TestSlashVouchersRoundingRemainderToInactive(t *testing.T) {
	a, i := poolWith(1), poolWith(2) // total 3: floor(0.3) = 0
	if got := SlashVouchers(a, i, 1); got != 0 {
		t.Fatalf("removed %d", got)
	}
	a, i = poolWith(7), poolWith(3) // total 10: cut 1; fromActive floor(7/10) = 0, inactive 1
	if got := SlashVouchers(a, i, 5); got != 1 || a.TotalAmount != 7 || i.TotalAmount != 2 {
		t.Fatalf("removed=%d a=%d i=%d", got, a.TotalAmount, i.TotalAmount)
	}
}

func TestSlashVouchersEmptyPools(t *testing.T) {
	a, i := poolWith(0), poolWith(0)
	if got := SlashVouchers(a, i, 5*gnot); got != 0 {
		t.Fatalf("removed %d", got)
	}
	a, i = poolWith(10*gnot), poolWith(0)
	if got := SlashVouchers(a, i, 50*gnot); got != gnot || a.TotalAmount != 9*gnot || i.TotalAmount != 0 {
		t.Fatalf("removed=%d a=%d i=%d", got, a.TotalAmount, i.TotalAmount)
	}
	a, i = poolWith(0), poolWith(10*gnot)
	if got := SlashVouchers(a, i, 50*gnot); got != gnot || a.TotalAmount != 0 || i.TotalAmount != 9*gnot {
		t.Fatalf("removed=%d a=%d i=%d", got, a.TotalAmount, i.TotalAmount)
	}
}

func TestSlashVouchersFullySlashedPoolTakesZero(t *testing.T) {
	// Shares exist but TotalAmount is 0: that pool takes 0.
	a := &Pool{TotalShares: 5 * gnot, TotalAmount: 0}
	i := poolWith(10 * gnot)
	if got := SlashVouchers(a, i, 50*gnot); got != gnot || a.TotalAmount != 0 || i.TotalAmount != 9*gnot {
		t.Fatalf("removed=%d a=%d i=%d", got, a.TotalAmount, i.TotalAmount)
	}
}

func TestSlashVouchersPanics(t *testing.T) {
	a, i := poolWith(gnot), poolWith(gnot)
	wantAbort(t, "price 0", func() { SlashVouchers(a, i, 0) })
	wantAbort(t, "price -1", func() { SlashVouchers(a, i, -1) })
	wantAbort(t, "price overflow", func() { SlashVouchers(a, i, math.MaxInt64) })
	if a.TotalAmount != gnot || i.TotalAmount != gnot {
		t.Fatal("failed call changed pools")
	}
}

func TestSlashVouchersHugePools(t *testing.T) {
	a := &Pool{TotalShares: math.MaxInt64 / 2, TotalAmount: math.MaxInt64 / 2}
	i := &Pool{TotalShares: math.MaxInt64 / 2, TotalAmount: math.MaxInt64 / 2}
	price := int64(math.MaxInt64 / 4)
	// A = I = 4611686018427387903, total = 9223372036854775806.
	// 10%: total/10000 = 922337203685477, remainder 5806, so
	// 922337203685477*1000 + 5806*1000/10000 = 922337203685477000 + 580
	// = 922337203685477580. The cap is 2 x 2305843009213693951 =
	// 4611686018427387902, so the 10% applies. A is exactly half of the total,
	// so each pool gives 461168601842738790.
	got := SlashVouchers(a, i, price)
	if got != 922337203685477580 {
		t.Fatalf("removed %d, want 922337203685477580", got)
	}
	const half = int64(461168601842738790)
	if a.TotalAmount != math.MaxInt64/2-half || i.TotalAmount != math.MaxInt64/2-half {
		t.Fatalf("active=%d inactive=%d, each should drop by %d", a.TotalAmount, i.TotalAmount, half)
	}
}

// Conservation, cap and bounds over many inputs.
func TestSlashVouchersConservation(t *testing.T) {
	seed := uint64(7)
	next := func(n uint64) int64 {
		seed = seed*6364136223846793005 + 1442695040888963407
		return int64((seed >> 33) % n)
	}
	for k := 0; k < 2000; k++ {
		a := &Pool{TotalShares: 1 + next(1_000_000), TotalAmount: next(100 * uint64(gnot))}
		i := &Pool{TotalShares: 1 + next(1_000_000), TotalAmount: next(100 * uint64(gnot))}
		if next(5) == 0 {
			a.TotalAmount = next(20)
		}
		if next(5) == 0 {
			i.TotalAmount = next(20)
		}
		price := 1 + next(30*uint64(gnot))
		ba, bi := a.TotalAmount, i.TotalAmount
		got := SlashVouchers(a, i, price)
		if got < 0 || got > JobCollateral(price) {
			t.Fatalf("removed %d over the cap %d", got, JobCollateral(price))
		}
		if got > mulBps(ba+bi, VoucherSlashBps) {
			t.Fatalf("removed %d over 10%% of %d", got, ba+bi)
		}
		if a.TotalAmount < 0 || i.TotalAmount < 0 {
			t.Fatal("pool negative")
		}
		if (ba-a.TotalAmount)+(bi-i.TotalAmount) != got {
			t.Fatalf("pools dropped %d, removed %d", (ba-a.TotalAmount)+(bi-i.TotalAmount), got)
		}
		if (ba == 0 && a.TotalAmount != 0) || (bi == 0 && i.TotalAmount != 0) {
			t.Fatal("empty pool changed")
		}
	}
}
