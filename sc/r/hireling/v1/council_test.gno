package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// TestInitialCouncil must stay the first council test: it checks what init
// made, before resetCouncil replaces it. gno test runs tests in file order.
func TestInitialCouncil(cur realm, t *testing.T) {
	eq(t, "three jurors", 3, int64(council.Size()))
	for _, a := range []address{
		"g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj",
		"g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d",
		"g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes",
	} {
		if !a.IsValid() || !council.Has(a) {
			t.Fatalf("missing or invalid juror %s", a)
		}
	}
	if councilAdmin.Owner() != teamDeployer {
		t.Fatalf("admin is %s", councilAdmin.Owner())
	}
}

func queueAs(cur realm, who, member address, add bool) uint64 {
	asUser(cur, who)
	noPay()
	return QueueCouncilChange(cross(cur), member, add)
}

func TestQueueCouncilChangeChecks(cur realm, t *testing.T) {
	disputeSetup(cur)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: only the council admin can do this", func(cur realm) { QueueCouncilChange(cur, mallory, true) })
	asUser(cur, teamDeployer)
	abortsWith(t, cur, "hireling: invalid member address", func(cur realm) { QueueCouncilChange(cur, "nope", true) })
	abortsWith(t, cur, "hireling: already a council member", func(cur realm) { QueueCouncilChange(cur, juror1, true) })
	abortsWith(t, cur, "hireling: not a council member", func(cur realm) { QueueCouncilChange(cur, mallory, false) })
	pay(1)
	abortsWith(t, cur, "hireling: unexpected send", func(cur realm) { QueueCouncilChange(cur, mallory, true) })
	abortsWith(t, cur, "hireling: unexpected send", func(cur realm) { ApplyCouncilChange(cur, 1) })
}

func TestCouncilTimelockBoundary(cur realm, t *testing.T) {
	disputeSetup(cur)
	id := queueAs(cur, teamDeployer, carol, true)
	testing.SkipHeights(3*day - 1)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: council change is still locked", func(cur realm) { ApplyCouncilChange(cur, id) })
	testing.SkipHeights(1)
	ApplyCouncilChange(cross(cur), id) // anyone
	if !council.Has(carol) {
		t.Fatal("carol was not added")
	}
	abortsWith(t, cur, "hireling: unknown council change", func(cur realm) { ApplyCouncilChange(cur, id) })
}

func TestOutdatedCouncilChangeFails(cur realm, t *testing.T) {
	disputeSetup(cur)
	a := queueAs(cur, teamDeployer, carol, true)
	b := queueAs(cur, teamDeployer, carol, true)
	c := queueAs(cur, teamDeployer, juror1, false)
	d := queueAs(cur, teamDeployer, juror1, false)
	days(3)
	asUser(cur, mallory)
	ApplyCouncilChange(cross(cur), a)
	ApplyCouncilChange(cross(cur), c)
	abortsWith(t, cur, "hireling: already a council member", func(cur realm) { ApplyCouncilChange(cur, b) })
	abortsWith(t, cur, "hireling: not a council member", func(cur realm) { ApplyCouncilChange(cur, d) })
}

func TestCouncilChangeDoesNotAffectOpenDispute(cur realm, t *testing.T) {
	disputeSetup(cur)
	add := queueAs(cur, teamDeployer, carol, true)
	remove := queueAs(cur, teamDeployer, juror1, false)
	days(3)
	_, did := openDispute(cur, phl.MinVouch)
	asUser(cur, mallory)
	ApplyCouncilChange(cross(cur), add)
	ApplyCouncilChange(cross(cur), remove)
	asUser(cur, carol)
	abortsWith(t, cur, "hireling: not an eligible juror", func(cur realm) { Vote(cur, did, "yes", "") })
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	resolveAs(cur, did)
	if mustDispute(did).Outcome != phl.Guilty {
		t.Fatal("want guilty")
	}
}
