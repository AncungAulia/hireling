package hireling

import (
	"math"
	"strings"
	"testing"
)

func wantAbort(t *testing.T, label string, fn func()) {
	t.Helper()
	m := abortMsg(fn)
	if !strings.HasPrefix(m, "hireling: ") || strings.Contains(m, "not implemented") {
		t.Errorf("%s: panic = %q", label, m)
	}
}

func near(a, b, tol int64) bool {
	d := a - b
	if d < 0 {
		d = -d
	}
	return d <= tol
}

func TestFirstShareIsOneToOne(t *testing.T) {
	var p Pool
	s := p.Deposit(5_000_000)
	if s != 5_000_000 || p.TotalShares != 5_000_000 || p.TotalAmount != 5_000_000 || p.ValueOf(5_000_000) != 5_000_000 {
		t.Fatalf("shares=%d pool=%+v", s, p)
	}
}

func TestValueNeverExceedsDeposit(t *testing.T) {
	var p Pool
	s1 := p.Deposit(MinVouch)
	if p.ValueOf(s1) != MinVouch {
		t.Fatalf("value = %d", p.ValueOf(s1))
	}
	s2 := p.Deposit(MinVouch + 1)
	if p.ValueOf(s1)+p.ValueOf(s2) > 2*MinVouch+1 {
		t.Fatal("value created")
	}
}

func TestRoundingNeverCreatesValue(t *testing.T) {
	var p Pool
	var held []int64
	check := func(step string) {
		var sum int64
		for _, s := range held {
			sum += p.ValueOf(s)
		}
		if sum > p.TotalAmount {
			t.Fatalf("%s: holders hold %d > pool %d", step, sum, p.TotalAmount)
		}
	}
	amts := []int64{1, 3, 7, MinVouch + 1, 999_999_937}
	for round := 0; round < 3; round++ {
		for _, a := range amts {
			held = append(held, p.Deposit(a))
			check("deposit")
		}
		p.Slash(VoucherSlashBps)
		check("slash")
		p.Slash(333)
		check("slash 3.33%")
	}
}

func TestSlashTenPercent(t *testing.T) {
	var p Pool
	a := p.Deposit(500_000_000)
	b := p.Deposit(500_000_000)
	removed := p.Slash(VoucherSlashBps)
	if removed != 100_000_000 || p.TotalAmount != 900_000_000 {
		t.Fatalf("removed=%d amount=%d", removed, p.TotalAmount)
	}
	if !near(p.ValueOf(a), 450_000_000, 1) || !near(p.ValueOf(b), 450_000_000, 1) {
		t.Fatal("holder values wrong")
	}
	if p.TotalShares != 1_000_000_000 {
		t.Fatal("shares changed")
	}
}

func TestSlashTwice(t *testing.T) {
	var p Pool
	p.Deposit(500_000_000)
	p.Deposit(500_000_000)
	r1 := p.Slash(VoucherSlashBps)
	r2 := p.Slash(VoucherSlashBps)
	if !near(p.TotalAmount, 810_000_000, 1) {
		t.Fatalf("amount = %d", p.TotalAmount)
	}
	if r1+r2 != 1_000_000_000-p.TotalAmount {
		t.Fatal("removed does not match drop")
	}
}

func TestDepositAfterSlash(t *testing.T) {
	var p Pool
	p.Deposit(500_000_000)
	p.Deposit(500_000_000)
	p.Slash(VoucherSlashBps)
	if s := p.Deposit(90_000_000); s != 100_000_000 {
		t.Fatalf("minted %d, want 100000000", s)
	}
}

func TestWithdrawAll(t *testing.T) {
	var p Pool
	s := p.Deposit(123_456_789)
	v := p.ValueOf(s)
	if got := p.Withdraw(s); got != v || p.TotalShares != 0 || p.TotalAmount != 0 {
		t.Fatalf("got=%d pool=%+v", got, p)
	}
}

func TestRewardProRata(t *testing.T) {
	var p Pool
	bob := p.Deposit(200 * gnot)
	carol := p.Deposit(100 * gnot)
	p.AddReward(7_500_000)
	if p.AccRewardPerShare != 25_000 {
		t.Fatalf("acc = %d", p.AccRewardPerShare)
	}
	if p.PendingReward(bob, 0) != 5_000_000 || p.PendingReward(carol, 0) != 2_500_000 {
		t.Fatal("pending wrong")
	}
}

func TestRewardNewHolderAfterReward(t *testing.T) {
	var p Pool
	alice := p.Deposit(100_000_000)
	p.AddReward(15_000_000)
	if p.AccRewardPerShare != 150_000 || p.PendingReward(alice, 0) != 15_000_000 {
		t.Fatalf("acc=%d", p.AccRewardPerShare)
	}
	bob := p.Deposit(100_000_000)
	debt := p.RewardDebt(bob)
	if debt != 15_000_000 || p.PendingReward(bob, debt) != 0 {
		t.Fatalf("debt=%d", debt)
	}
	p.AddReward(10_000_000)
	if p.AccRewardPerShare != 200_000 {
		t.Fatalf("acc = %d", p.AccRewardPerShare)
	}
	if p.PendingReward(bob, debt) != 5_000_000 || p.PendingReward(alice, 0) != 20_000_000 {
		t.Fatal("pending wrong")
	}
}

func TestRewardNoOverflow(t *testing.T) {
	var p Pool
	a := p.Deposit(100_000_000)
	b := p.Deposit(100_000_000)
	p.AddReward(15_000_000)
	if p.PendingReward(a, 0) != 7_500_000 || p.PendingReward(b, 0) != 7_500_000 {
		t.Fatal("small reward wrong")
	}
	p.AddReward(9_000_000_000_000)
	if p.AccRewardPerShare <= 0 {
		t.Fatal("acc wrapped")
	}
	sum := p.PendingReward(a, 0) + p.PendingReward(b, 0)
	if sum <= 0 || sum > 9_000_000_000_000+15_000_000 {
		t.Fatalf("sum = %d", sum)
	}
}

func TestPoolLargeNoOverflow(t *testing.T) {
	var p Pool
	p.Deposit(math.MaxInt64 / 2)
	s := p.Deposit(math.MaxInt64 / 4)
	if v := p.ValueOf(s); v <= 0 || v > math.MaxInt64/4 {
		t.Fatalf("value = %d", v)
	}
}

func TestPoolPanics(t *testing.T) {
	var p Pool
	wantAbort(t, "Deposit(0)", func() { p.Deposit(0) })
	p.Deposit(10)
	wantAbort(t, "Withdraw too many", func() { p.Withdraw(p.TotalShares + 1) })
	var empty Pool
	wantAbort(t, "AddReward empty", func() { empty.AddReward(1) })
}
