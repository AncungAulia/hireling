package hireling

import (
	"math"
	"testing"
)

func TestJobCollateral(t *testing.T) {
	cases := []struct{ price, want int64 }{
		{1, SlashJobMultiplier},
		{MinJobPrice, SlashJobMultiplier * MinJobPrice},
		{5 * gnot, 10 * gnot},
		{math.MaxInt64 / SlashJobMultiplier, math.MaxInt64 / SlashJobMultiplier * SlashJobMultiplier},
	}
	for _, c := range cases {
		if got := JobCollateral(c.price); got != c.want {
			t.Errorf("JobCollateral(%d) = %d, want %d", c.price, got, c.want)
		}
	}
	if JobCollateral(7*gnot) != 14*gnot {
		t.Error("7 GNOT job must need 14 GNOT")
	}
}

func TestJobCollateralPanics(t *testing.T) {
	wantAbort(t, "0", func() { JobCollateral(0) })
	wantAbort(t, "-1", func() { JobCollateral(-1) })
	wantAbort(t, "overflow", func() { JobCollateral(math.MaxInt64/SlashJobMultiplier + 1) })
	wantAbort(t, "max", func() { JobCollateral(math.MaxInt64) })
}

func inv(t *testing.T, label string, s *Self) {
	t.Helper()
	if s.Locked < 0 || s.Locked > s.Stake {
		t.Fatalf("%s: invariant broken: %+v", label, *s)
	}
}

func TestSelfTopUpFree(t *testing.T) {
	var s Self
	if s.Free() != 0 {
		t.Fatal("empty self has free stake")
	}
	s.TopUp(10 * gnot)
	s.TopUp(5 * gnot)
	if s.Stake != 15*gnot || s.Locked != 0 || s.Free() != 15*gnot {
		t.Fatalf("%+v", s)
	}
}

func TestSelfLockUnlock(t *testing.T) {
	s := Self{Stake: 10 * gnot}
	s.Lock(3 * gnot) // collateral 6
	if s.Locked != 6*gnot || s.Free() != 4*gnot || s.Stake != 10*gnot {
		t.Fatalf("%+v", s)
	}
	s.Lock(2 * gnot) // collateral 4, exactly the free amount
	if s.Locked != 10*gnot || s.Free() != 0 {
		t.Fatalf("%+v", s)
	}
	wantAbort(t, "lock beyond free", func() { s.Lock(MinJobPrice) })
	s.Unlock(3 * gnot)
	if s.Locked != 4*gnot || s.Free() != 6*gnot || s.Stake != 10*gnot {
		t.Fatalf("%+v", s)
	}
	inv(t, "unlock", &s)
}

func TestSelfLockFailureChangesNothing(t *testing.T) {
	s := Self{Stake: 5 * gnot, Locked: 4 * gnot}
	before := s
	wantAbort(t, "lock", func() { s.Lock(gnot) })
	if s != before {
		t.Fatalf("state changed: %+v", s)
	}
}

func TestSelfSlashLocked(t *testing.T) {
	s := Self{Stake: 20 * gnot}
	s.Lock(5 * gnot)
	s.Lock(2 * gnot)
	if got := s.SlashLocked(5 * gnot); got != 10*gnot {
		t.Fatalf("removed %d", got)
	}
	if s.Stake != 10*gnot || s.Locked != 4*gnot || s.Free() != 6*gnot {
		t.Fatalf("%+v", s)
	}
	inv(t, "slash", &s)
	if got := s.SlashLocked(2 * gnot); got != 4*gnot || s.Stake != 6*gnot || s.Locked != 0 {
		t.Fatalf("removed=%d %+v", got, s)
	}
}

func TestSelfTakeFree(t *testing.T) {
	s := Self{Stake: 10 * gnot, Locked: 6 * gnot}
	s.TakeFree(4 * gnot)
	if s.Stake != 6*gnot || s.Locked != 6*gnot || s.Free() != 0 {
		t.Fatalf("%+v", s)
	}
	wantAbort(t, "take 1 over free", func() { s.TakeFree(1) })
	inv(t, "take", &s)
}

func TestSelfPanics(t *testing.T) {
	s := Self{Stake: 10 * gnot, Locked: 2 * gnot}
	before := s
	wantAbort(t, "TopUp 0", func() { s.TopUp(0) })
	wantAbort(t, "TopUp -1", func() { s.TopUp(-1) })
	wantAbort(t, "TopUp overflow", func() { s.TopUp(math.MaxInt64) })
	wantAbort(t, "Lock 0", func() { s.Lock(0) })
	wantAbort(t, "Lock -1", func() { s.Lock(-1) })
	wantAbort(t, "Lock overflow", func() { s.Lock(math.MaxInt64) })
	wantAbort(t, "Unlock 0", func() { s.Unlock(0) })
	wantAbort(t, "Unlock more than locked", func() { s.Unlock(2 * gnot) }) // collateral 4 > 2
	wantAbort(t, "Slash 0", func() { s.SlashLocked(0) })
	wantAbort(t, "Slash more than locked", func() { s.SlashLocked(2 * gnot) })
	wantAbort(t, "TakeFree 0", func() { s.TakeFree(0) })
	wantAbort(t, "TakeFree -1", func() { s.TakeFree(-1) })
	wantAbort(t, "TakeFree too much", func() { s.TakeFree(8*gnot + 1) })
	if s != before {
		t.Fatalf("a failed call changed state: %+v", s)
	}
	bad := Self{Stake: 1, Locked: 2}
	wantAbort(t, "broken invariant", func() { bad.TopUp(1) })
	neg := Self{Stake: 1, Locked: -1}
	wantAbort(t, "negative locked", func() { neg.Free() })
}

// Deterministic mix: the invariant 0 <= Locked <= Stake holds after every call,
// and conservation holds (stake in = stake left + slashed + taken).
func TestSelfInvariantMixed(t *testing.T) {
	var s Self
	var in, slashed, taken int64
	var open []int64 // prices of locked jobs
	seed := uint64(99)
	next := func(n uint64) int64 {
		seed = seed*6364136223846793005 + 1442695040888963407
		return int64((seed >> 33) % n)
	}
	for step := 0; step < 800; step++ {
		switch next(5) {
		case 0:
			a := 1 + next(20*uint64(gnot))
			s.TopUp(a)
			in += a
		case 1:
			p := 1 + next(5*uint64(gnot))
			if s.Free() >= JobCollateral(p) {
				s.Lock(p)
				open = append(open, p)
			}
		case 2:
			if len(open) > 0 {
				i := int(next(uint64(len(open))))
				s.Unlock(open[i])
				open = append(open[:i], open[i+1:]...)
			}
		case 3:
			if len(open) > 0 {
				i := int(next(uint64(len(open))))
				slashed += s.SlashLocked(open[i])
				open = append(open[:i], open[i+1:]...)
			}
		default:
			if s.Free() > 0 {
				a := 1 + next(uint64(s.Free()))
				s.TakeFree(a)
				taken += a
			}
		}
		inv(t, "mixed", &s)
		if in != s.Stake+slashed+taken {
			t.Fatalf("step %d: conservation: in=%d stake=%d slashed=%d taken=%d", step, in, s.Stake, slashed, taken)
		}
	}
}
