package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// checkJobCounts compares jobCount with a scan of every job (#63).
func checkJobCounts(t *testing.T, label string) {
	t.Helper()
	var scan [JobRefunded + 1]int
	jobs.Iterate("", "", func(_ string, v any) bool {
		scan[v.(*Job).Status]++
		return false
	})
	total := 0
	for s := JobOpen; s <= JobRefunded; s++ {
		if jobCount[s] != scan[s] {
			t.Fatalf("%s: %s count %d, scan %d", label, s.String(), jobCount[s], scan[s])
		}
		total += jobCount[s]
	}
	eq(t, label+": total", int64(jobs.Size()), int64(total))
}

func TestJobCountsFollowEveryTransition(cur realm, t *testing.T) {
	disputeSetup(cur)
	price := phl.MinVouch

	hire(cur, dave, price, 7) // stays open
	checkJobCounts(t, "open")

	inProgress := hire(cur, dave, price, 7)
	acceptJobAs(cur, inProgress) // stays in progress
	checkJobCounts(t, "in progress")

	deliveredJob(cur, price) // stays delivered
	checkJobCounts(t, "delivered")

	approved := deliveredJob(cur, price)
	asUser(cur, dave)
	Approve(cross(cur), approved)
	checkJobCounts(t, "approved")

	cancelledOpen := hire(cur, dave, price, 7)
	asUser(cur, auditbot) // the hirer may cancel only after the accept deadline
	CancelJob(cross(cur), cancelledOpen)
	checkJobCounts(t, "cancelled open")

	cancelledAccepted := hire(cur, dave, price, 7)
	acceptJobAs(cur, cancelledAccepted)
	asUser(cur, auditbot)
	CancelJob(cross(cur), cancelledAccepted)
	checkJobCounts(t, "cancelled accepted")

	openDispute(cur, price) // stays disputed
	checkJobCounts(t, "disputed")

	guiltyVerdict(cur, price)
	checkJobCounts(t, "guilty")

	_, notGuilty := openDispute(cur, price)
	voteAs(cur, juror1, notGuilty, "no")
	voteAs(cur, juror2, notGuilty, "no")
	resolveAs(cur, notGuilty)
	checkJobCounts(t, "not guilty")

	_, noVerdict := openDispute(cur, price)
	released := deliveredJob(cur, price)
	days(10)
	resolveAs(cur, noVerdict)
	checkJobCounts(t, "no verdict")
	asUser(cur, mallory)
	Release(cross(cur), released)
	checkJobCounts(t, "released")

	for s := JobOpen; s <= JobRefunded; s++ {
		if jobCount[s] == 0 {
			t.Fatalf("status %s never reached", s.String())
		}
	}
}

func TestProfileCounts(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake) // auditbot, an agent
	asUser(cur, carol)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "Carol", "d")
	noPay()
	eq(t, "agents", 1, int64(agentCount))
	eq(t, "members", 1, int64(memberCount))
	eq(t, "agents + members", int64(profiles.Size()), int64(agentCount+memberCount))

	for i := 0; i < phl.StrikeLimit; i++ {
		id := hire(cur, dave, phl.MinVouch, 7)
		acceptJobAs(cur, id)
		asUser(cur, auditbot)
		CancelJob(cross(cur), id)
	}
	eq(t, "banned agents", 1, int64(bannedAgents))
	eq(t, "a ban keeps the agent count", 1, int64(agentCount))
}
