package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

const onlyVote = "hireling: council members only vote"

// #57: a council wallet cannot register, vouch or hire, so a juror is never
// related to an agent on chain.
func TestCouncilWalletCannotTakeOtherRoles(cur realm, t *testing.T) {
	disputeSetup(cur) // juror1..3 are the council; auditbot is owned by alice
	asUser(cur, juror1)
	pay(phl.MinSelfStake)
	abortsWith(t, cur, onlyVote, func(cur realm) { RegisterAgent(cur, carol, "Bot", "d", "") })
	abortsWith(t, cur, onlyVote, func(cur realm) { RegisterMember(cur, "Juror", "d") })
	pay(phl.MinVouch)
	abortsWith(t, cur, onlyVote, func(cur realm) { Vouch(cur, auditbot) })
	abortsWith(t, cur, onlyVote, func(cur realm) { CreateJob(cur, auditbot, "audit this realm", 7) })

	asUser(cur, carol)
	pay(phl.MinSelfStake)
	abortsWith(t, cur, onlyVote, func(cur realm) { RegisterAgent(cur, juror2, "Bot", "d", "") })
}

// A claim made before a wallet joined the council cannot be accepted once it
// has joined, on either side.
func TestCouncilWalletCannotAcceptClaim(cur realm, t *testing.T) {
	disputeSetup(cur)
	asUser(cur, carol)
	pay(phl.MinSelfStake)
	RegisterAgent(cross(cur), bob, "Bot", "d", "") // claim: agent bob, owner carol
	asUser(cur, dave)
	pay(phl.MinSelfStake)
	RegisterAgent(cross(cur), mallory, "Bot", "d", "") // claim: agent mallory, owner dave
	noPay()
	seedCouncil(bob, dave)

	asUser(cur, bob)
	abortsWith(t, cur, onlyVote, func(cur realm) { AcceptRegistration(cur, carol) })
	asUser(cur, mallory)
	abortsWith(t, cur, onlyVote, func(cur realm) { AcceptRegistration(cur, dave) })
}

func TestNewMemberMustHaveNoOtherRoles(cur realm, t *testing.T) {
	disputeSetup(cur)
	const want = "hireling: new member has other roles"
	asUser(cur, teamDeployer)
	noPay()
	abortsWith(t, cur, want, func(cur realm) { QueueCouncilChange(cur, auditbot, true) }) // a profile
	abortsWith(t, cur, want, func(cur realm) { QueueCouncilChange(cur, alice, true) })    // an owner record

	// Clean when queued, registered during the timelock: rejected at apply.
	id := queueAs(cur, teamDeployer, carol, true)
	asUser(cur, carol)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "Carol", "d")
	noPay()
	days(3)
	asUser(cur, mallory)
	abortsWith(t, cur, want, func(cur realm) { ApplyCouncilChange(cur, id) })

	// A clean wallet joins.
	ok := queueAs(cur, teamDeployer, mallory, true)
	days(3)
	asUser(cur, dave)
	ApplyCouncilChange(cross(cur), ok)
	if !council.Has(mallory) {
		t.Fatal("clean member was not added")
	}
}
