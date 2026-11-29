package hireling

const notImplemented = "hireling: not implemented"

// ISqrt returns floor(sqrt(x)) with the integer Newton method. It panics on a
// negative input.
func ISqrt(x int64) int64 {
	if x < 0 {
		panic("hireling: negative input")
	}
	if x < 2 {
		return x
	}
	// 2^32 is above sqrt(MaxInt64), so the first guess is never too small and
	// r + x/r cannot overflow.
	r := int64(1) << 32
	for {
		y := (r + x/r) / 2
		if y >= r {
			return r
		}
		r = y
	}
}

func TrustScore(totalStakeUgnot int64, diverseVouchers int, strikes int) int64 {
	panic(notImplemented)
}

func RequiredSelfStake(bannedAgents int) int64 {
	panic(notImplemented)
}
