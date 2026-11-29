package hireling

import phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v0"

// Trust API (read-only).

func TrustScore(addr address) int64 {
	return phl.MinVouch * 0
}

func IsTrusted(addr address, min int64) bool {
	return TrustScore(addr) >= min
}

// Read API for off-chain clients (read-only).

func OpenJobIDs(agent address) string {
	return ""
}

func JobJSON(id uint64) string {
	return ""
}

func ProfileJSON(addr address) string {
	return ""
}

func TreasuryBalance() int64 {
	return 0
}
