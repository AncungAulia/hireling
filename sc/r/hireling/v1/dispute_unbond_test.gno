package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// Issue #40 (PRD 5.2 #34): there is no freeze. A dispute is simulated as "the
// job stays open" (job.gno keeps a disputed job in OpenJobs until Resolve).

func TestNewProfileHasNoWaitingJobs(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	eq(t, "agent", 0, int64(mustProfile(t, auditbot).WaitingJobs))
}

// Case a: a voucher unbonds while an older job is open (disputed). The payout
// waits for the job and is cut by the guilty verdict.
func TestUnbondDuringDisputeWaitsForJobThenPaysAfterSlash(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 10) // bob: 10 GNOT
	price := phl.MinVouch         // job J: 1 GNOT
	seq := seamAcceptJob(auditbot, price)

	unbondAs(cur, bob, auditbot, 10*phl.MinVouch) // succeeds during the open job
	eq(t, "one queued entry", 1, int64(queueLen(bob)))

	days(8)
	eq(t, "nothing paid while J is open", 0, withdrawAs(cur, bob))
	eq(t, "entry still queued", 1, int64(queueLen(bob)))

	// Guilty verdict on J: 10% of the 10 GNOT in the pools is 1 GNOT, which is
	// below JobCollateral (2 GNOT), so exactly 1 GNOT is removed.
	removed := slashVouchers(auditbot, price)
	addTreasury(removed)
	eq(t, "removed", 1_000_000, removed)
	eq(t, "treasury", 1_000_000, treasury)
	seamCloseJob(auditbot, seq, price)

	eq(t, "paid after the verdict", 9_000_000, withdrawAs(cur, bob))
	eq(t, "queue gone", 0, int64(queueLen(bob)))
}

// Case b: a job accepted after the request does not delay the payout.
func TestJobAcceptedAfterRequestDoesNotBlockPayout(cur realm, t *testing.T) {
	reset(cur)
	activeAgentWithVouch(cur, 10)
	price := phl.MinVouch
	seq := seamAcceptJob(auditbot, price) // older job J

	unbondAs(cur, bob, auditbot, 10*phl.MinVouch)
	seamCloseJob(auditbot, seq, price) // J closes
	seamAcceptJob(auditbot, price)     // K accepted after the request, stays open
	days(7)
	eq(t, "paid in full with K open", 10_000_000, withdrawAs(cur, bob))
}

// Case c: the owner takes all free stake during an open job; the collateral
// stays and can still be slashed in full.
func TestOwnerTakesAllFreeStakeAndCollateralStaysSlashable(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	price := phl.MinVouch
	seamAcceptJob(auditbot, price) // locks 2 GNOT
	p := mustProfile(t, auditbot)
	eq(t, "free", 8_000_000, p.Self.Free())

	unbondAs(cur, alice, auditbot, 8_000_000)
	eq(t, "stake left", 2_000_000, p.Self.Stake)
	eq(t, "locked", 2_000_000, p.Self.Locked)
	eq(t, "nothing free", 0, p.Self.Free())

	removed := p.Self.SlashLocked(price)
	eq(t, "full collateral slashed", 2_000_000, removed)
	eq(t, "stake after slash", 0, p.Self.Stake)
	eq(t, "locked after slash", 0, p.Self.Locked)
}

// Case d: one ugnot above the free stake aborts.
func TestOwnerCannotTakeMoreThanFreeStakeDuringJob(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.MinSelfStake)
	seamAcceptJob(auditbot, phl.MinVouch)
	p := mustProfile(t, auditbot)
	asUser(cur, alice)
	mustAbort(t, cur, "free+1", func(cur realm) { RequestUnbond(cur, auditbot, p.Self.Free()+1) })
	eq(t, "stake unchanged", phl.MinSelfStake, p.Self.Stake)
	eq(t, "no entry", 0, int64(queueLen(alice)))
}
