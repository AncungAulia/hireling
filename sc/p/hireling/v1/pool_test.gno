package hireling

import (
	"math"
	"strings"
	"testing"
)

// slashBps cuts bps of the pool's amount with the unexported cut, which is what
// SlashVouchers uses. It stands in for the removed Pool.Slash in these tests.
func slashBps(p *Pool, bps int64) int64 {
	removed := mulDiv(p.TotalAmount, bps, 10_000)
	p.cut(removed)
	return removed
}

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
		slashBps(&p, VoucherSlashBps)
		check("slash")
		slashBps(&p, 333)
		check("slash 3.33%")
	}
}

func TestSlashTenPercent(t *testing.T) {
	var p Pool
	a := p.Deposit(500_000_000)
	b := p.Deposit(500_000_000)
	removed := slashBps(&p, VoucherSlashBps)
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
	r1 := slashBps(&p, VoucherSlashBps)
	r2 := slashBps(&p, VoucherSlashBps)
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
	slashBps(&p, VoucherSlashBps)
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

// Reviewer repro: floored reward debt let ten holders be paid 10 for a reward of 1.
func TestRewardDebtRoundsUpNoOverpay(t *testing.T) {
	p := &Pool{}
	p.Deposit(10)
	p.AddReward(9)
	p.Withdraw(10)
	var debts [10]int64
	for i := 0; i < 10; i++ {
		p.Deposit(1)
		debts[i] = p.RewardDebt(1)
	}
	p.AddReward(1)
	var sum int64
	for i := 0; i < 10; i++ {
		sum += p.PendingReward(1, debts[i])
	}
	if sum > 1 {
		t.Fatalf("paid %d for a reward of 1", sum)
	}
}

type position struct {
	shares, debt, rewardsAtEntry int64
}

// Deterministic mix of deposits, withdrawals, slashes and rewards. After each
// step: sum of ValueOf <= TotalAmount, every holder's pending <= rewards added
// since its debt was recorded, and claimed + pending <= all rewards added.
func TestPoolInvariantsMixedOps(t *testing.T) {
	var p Pool
	var held []position
	var totalRewards, claimed int64
	seed := uint64(12345)
	next := func(n uint64) int64 {
		seed = seed*6364136223846793005 + 1442695040888963407
		return int64((seed >> 33) % n)
	}
	check := func(step int) {
		var vals, pend int64
		for _, h := range held {
			vals += p.ValueOf(h.shares)
			pe := p.PendingReward(h.shares, h.debt)
			if pe > totalRewards-h.rewardsAtEntry {
				t.Fatalf("step %d: pending %d > rewards since entry %d", step, pe, totalRewards-h.rewardsAtEntry)
			}
			pend += pe
		}
		if vals > p.TotalAmount {
			t.Fatalf("step %d: values %d > pool %d", step, vals, p.TotalAmount)
		}
		if claimed+pend > totalRewards {
			t.Fatalf("step %d: paid %d > rewards %d", step, claimed+pend, totalRewards)
		}
	}
	for step := 0; step < 600; step++ {
		switch op := next(10); {
		case op < 4:
			amt := 1 + next(50)
			if next(3) == 0 {
				amt = 1 + next(5_000_000)
			}
			if p.TotalShares > 0 && p.TotalAmount > 0 && amt*p.TotalShares/p.TotalAmount == 0 {
				break // would mint 0 shares and panic
			}
			if p.TotalShares > 0 && p.TotalAmount == 0 {
				break
			}
			s := p.Deposit(amt)
			held = append(held, position{s, p.RewardDebt(s), totalRewards})
		case op < 6:
			if len(held) > 0 {
				i := int(next(uint64(len(held))))
				h := held[i]
				claimed += p.PendingReward(h.shares, h.debt)
				p.Withdraw(h.shares)
				held = append(held[:i], held[i+1:]...)
			}
		case op < 7:
			slashBps(&p, 1+next(2000))
		default:
			if p.TotalShares > 0 {
				r := 1 + next(40)
				if next(4) == 0 {
					r = 1 + next(3_000_000)
				}
				p.AddReward(r)
				totalRewards += r
			}
		}
		check(step)
	}
}

// Issue #26: a floored reward index lost 0.8% / 33% / 100% of 100 rewards of
// 15,000 ugnot. With the carried remainder nothing is dropped: it is carried
// and paid out by later rewards.
func TestRewardRemainderNoLoss(t *testing.T) {
	cases := []struct {
		name     string
		amount   int64
		wantPaid int64 // exact paid to the single holder after 100 rewards
	}{
		{"310 GNOT", 310 * gnot, 1_499_780}, // 220 ugnot still carried
		{"10000 GNOT", 10_000 * gnot, 1_500_000},
		{"20000 GNOT", 20_000 * gnot, 1_500_000},
	}
	const rewards, each = 100, int64(15_000)
	total := int64(rewards) * each
	for _, c := range cases {
		var p Pool
		s := p.Deposit(c.amount)
		debt := p.RewardDebt(s)
		for k := 0; k < rewards; k++ {
			p.AddReward(each)
		}
		// Exact identity: nothing is dropped, only carried.
		if p.AccRewardPerShare*p.TotalShares+p.RewardRemainder != total*rewardPrecision {
			t.Fatalf("%s: acc=%d rem=%d", c.name, p.AccRewardPerShare, p.RewardRemainder)
		}
		if p.RewardRemainder < 0 || p.RewardRemainder >= p.TotalShares {
			t.Fatalf("%s: remainder %d out of range", c.name, p.RewardRemainder)
		}
		paid := p.PendingReward(s, debt)
		if paid != c.wantPaid || paid > total {
			t.Fatalf("%s: paid %d, want %d (added %d)", c.name, paid, c.wantPaid, total)
		}
		// What is not paid is the carried remainder plus under 1 ugnot of rounding.
		if total-paid > p.RewardRemainder/rewardPrecision+1 {
			t.Fatalf("%s: undistributed %d, remainder %d", c.name, total-paid, p.RewardRemainder)
		}
	}
}

func TestRewardRemainderValues(t *testing.T) {
	var p Pool
	p.Deposit(3)
	p.AddReward(1) // num = 1_000_000 = 333_333*3 + 1
	if p.AccRewardPerShare != 333_333 || p.RewardRemainder != 1 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	p.AddReward(1) // num = 1_000_001 = 333_333*3 + 2
	if p.AccRewardPerShare != 666_666 || p.RewardRemainder != 2 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	p.AddReward(1) // num = 1_000_002 = 333_334*3 + 0
	if p.AccRewardPerShare != 1_000_000 || p.RewardRemainder != 0 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
}

func TestRewardRemainderZeroAmount(t *testing.T) {
	var p Pool
	p.Deposit(3)
	p.AddReward(0)
	if p.AccRewardPerShare != 0 || p.RewardRemainder != 0 {
		t.Fatal("zero reward changed state")
	}
	p.AddReward(1)
	p.AddReward(0)
	if p.AccRewardPerShare*3+p.RewardRemainder != 1_000_000 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
}

func TestRewardRemainderSharesChange(t *testing.T) {
	var p Pool
	a := p.Deposit(3)
	debtA := p.RewardDebt(a) // 0
	p.AddReward(1)           // num 1_000_000 = 333_333*3 + 1
	b := p.Deposit(7)        // 7 shares, TotalShares 10
	debtB := p.RewardDebt(b) // ceil(7*333_333/1e6) = ceil(2.333331) = 3
	if debtA != 0 || debtB != 3 {
		t.Fatalf("debtA=%d debtB=%d", debtA, debtB)
	}
	p.AddReward(1) // num 1_000_001 = 100_000*10 + 1
	if p.AccRewardPerShare != 433_333 || p.RewardRemainder != 1 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	// A: floor(3*433_333/1e6) = floor(1.299999) = 1. B: floor(7*433_333/1e6) = 3, minus debt 3 = 0.
	if pa, pb := p.PendingReward(a, debtA), p.PendingReward(b, debtB); pa != 1 || pb != 0 {
		t.Fatalf("pending A=%d B=%d, want 1 and 0", pa, pb)
	}
	// Shares shrink: the carried remainder is spread over the new count.
	p.Withdraw(b)
	p.AddReward(2) // num 2_000_001 = 666_667*3 + 0
	if p.RewardRemainder != 0 || p.AccRewardPerShare != 1_100_000 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	// A: floor(3*1_100_000/1e6) = 3. B claimed 0. Total paid 3 <= 4 added.
	if got := p.PendingReward(a, debtA); got != 3 {
		t.Fatalf("A pending %d, want 3", got)
	}
}

func TestRewardRemainderPoolEmptiesKeepsDust(t *testing.T) {
	var p Pool
	s := p.Deposit(3)
	p.AddReward(1) // acc 333_333, rem 1
	p.Withdraw(s)
	if p.TotalShares != 0 || p.RewardRemainder != 1 || p.AccRewardPerShare != 333_333 {
		t.Fatalf("pool=%+v", p)
	}
	wantAbort(t, "AddReward empty", func() { p.AddReward(1) })
	if p.RewardRemainder != 1 || p.AccRewardPerShare != 333_333 {
		t.Fatal("failed AddReward changed the pool")
	}
	n := p.Deposit(5)
	debt := p.RewardDebt(n) // ceil(5*333_333/1e6) = ceil(1.666665) = 2
	if debt != 2 {
		t.Fatalf("debt = %d, want 2", debt)
	}
	p.AddReward(1) // num 1_000_001 = 200_000*5 + 1
	if p.AccRewardPerShare != 533_333 || p.RewardRemainder != 1 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	// floor(5*533_333/1e6) = floor(2.666665) = 2, minus debt 2 = 0. The dust stays.
	if got := p.PendingReward(n, debt); got != 0 {
		t.Fatalf("pending %d, want 0", got)
	}
}

// The carried remainder can exceed TotalShares after a Withdraw. The next
// AddReward still spreads it exactly over the remaining shares.
func TestRewardRemainderAboveSharesAfterWithdraw(t *testing.T) {
	var p Pool
	x := p.Deposit(6)
	y := p.Deposit(1) // TotalShares 7; 1e6 mod 7 = 1
	debtX, debtY := p.RewardDebt(x), p.RewardDebt(y)
	p.AddReward(5) // num 5_000_000 = 714_285*7 + 5
	if p.AccRewardPerShare != 714_285 || p.RewardRemainder != 5 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	// X: floor(6*714_285/1e6) = floor(4.28571) = 4. Y: floor(0.714285) = 0.
	claimedX := p.PendingReward(x, debtX)
	if claimedX != 4 || p.PendingReward(y, debtY) != 0 {
		t.Fatalf("X=%d Y=%d, want 4 and 0", claimedX, p.PendingReward(y, debtY))
	}
	p.Withdraw(x) // TotalShares 1, remainder 5 is now above it
	if p.TotalShares != 1 || p.RewardRemainder != 5 {
		t.Fatalf("pool=%+v", p)
	}
	p.AddReward(1) // num 1_000_005 = 1_000_005*1 + 0
	if p.AccRewardPerShare != 714_285+1_000_005 || p.RewardRemainder != 0 {
		t.Fatalf("acc=%d rem=%d", p.AccRewardPerShare, p.RewardRemainder)
	}
	// Y: floor(1_714_290/1e6) = 1. Total paid 4 + 1 = 5 <= 6 added.
	pendY := p.PendingReward(y, debtY)
	if pendY != 1 || claimedX+pendY > 6 {
		t.Fatalf("Y pending %d, paid %d of 6", pendY, claimedX+pendY)
	}
}

func TestRewardRemainderLargeNoOverflow(t *testing.T) {
	p := Pool{TotalShares: math.MaxInt64 / 2, TotalAmount: math.MaxInt64 / 2}
	p.AddReward(math.MaxInt64 / rewardPrecision)
	if p.RewardRemainder < 0 || p.RewardRemainder >= p.TotalShares {
		t.Fatalf("rem = %d", p.RewardRemainder)
	}
	wantAbort(t, "index overflow", func() {
		q := Pool{TotalShares: 1, TotalAmount: 1}
		q.AddReward(math.MaxInt64)
	})
}

// Rewards across changing share counts never pay out more than was added.
func TestRewardRemainderNeverOverpays(t *testing.T) {
	var p Pool
	type hold struct{ shares, debt int64 }
	var held []hold
	var added, claimed int64
	seed := uint64(2024)
	next := func(n uint64) int64 {
		seed = seed*6364136223846793005 + 1442695040888963407
		return int64((seed >> 33) % n)
	}
	for step := 0; step < 1500; step++ {
		switch op := next(6); {
		case op < 2:
			s := p.Deposit(1 + next(300))
			held = append(held, hold{s, p.RewardDebt(s)})
		case op < 3:
			if len(held) > 0 {
				i := int(next(uint64(len(held))))
				claimed += p.PendingReward(held[i].shares, held[i].debt)
				p.Withdraw(held[i].shares)
				held = append(held[:i], held[i+1:]...)
			}
		default:
			if p.TotalShares > 0 {
				r := 1 + next(50)
				p.AddReward(r)
				added += r
			}
		}
		var pend int64
		for _, x := range held {
			pend += p.PendingReward(x.shares, x.debt)
		}
		if claimed+pend > added {
			t.Fatalf("step %d: paid %d > added %d", step, claimed+pend, added)
		}
		// Right after AddReward the remainder is below TotalShares. A later
		// Withdraw can leave it above; the next AddReward spreads it anyway.
		if p.RewardRemainder < 0 {
			t.Fatalf("step %d: remainder %d", step, p.RewardRemainder)
		}
	}
}
