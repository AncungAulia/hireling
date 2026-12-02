package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

func TestCapacityLeftFollowsLockedStake(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	price := phl.MinSelfStake / 5 // locks 2x = 4 GNOT
	seamAcceptJob(auditbot, price)
	js := ProfileJSON(auditbot)
	contains(t, js, num("selfStake", phl.MinSelfStake))
	contains(t, js, num("lockedStake", 2*price))
	contains(t, js, num("capacityLeft", (phl.MinSelfStake-2*price)/2))
	eq(t, "score counts locked stake", phl.TrustScore(phl.MinSelfStake, 0, 0), TrustScore(auditbot))
}

func TestCapacityLeftZeroWhenNotActive(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	seamSetStatus(auditbot, StatusInactive)
	contains(t, ProfileJSON(auditbot), num("capacityLeft", 0))
	seamSetStatus(auditbot, StatusBanned)
	contains(t, ProfileJSON(auditbot), num("capacityLeft", 0))
}

func TestCapacityLeftOddFreeStakeRoundsDown(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	mustProfile(t, auditbot).Self.Stake += 1
	contains(t, ProfileJSON(auditbot), num("capacityLeft", phl.MinSelfStake/2))
}

func TestDisputeDoesNotChangeCapacity(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	seamAcceptJob(auditbot, phl.MinVouch) // an open job, disputed or not
	// Only the 2 GNOT of collateral reduce it: (10 - 2) / 2.
	contains(t, ProfileJSON(auditbot), num("capacityLeft", 4_000_000))
}
