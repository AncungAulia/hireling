package hireling

import "math"

// SlashVouchers cuts both voucher pools after a guilty verdict (PRD 5.1) and
// returns the total removed:
//
//	cut          = min(floor((A+I) * VoucherSlashBps / 10000), JobCollateral(price))
//	fromActive   = floor(cut * A / (A+I))
//	fromInactive = cut - fromActive
//
// A and I are the pools' TotalAmount. Each part is at most its pool, a pool
// with TotalAmount 0 takes 0, and both empty returns 0. Shares are unchanged.
// It panics if price <= 0 or on overflow, before changing either pool.
func SlashVouchers(active, inactive *Pool, price int64) (removed int64) {
	limit := JobCollateral(price)
	a, i := active.TotalAmount, inactive.TotalAmount
	if a < 0 || i < 0 || a > math.MaxInt64-i {
		panic("hireling: invalid pool amounts")
	}
	total := a + i
	if total == 0 {
		return 0
	}
	cut := mulBps(total, VoucherSlashBps)
	if cut > limit {
		cut = limit
	}
	fromActive := mulDiv(cut, a, total)
	fromInactive := cut - fromActive
	active.cut(fromActive)
	inactive.cut(fromInactive)
	return cut
}
