package hireling

import (
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

func TestRegisterAgentCreatesClaimNotProfile(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "AuditBot", "audits code", "code,review")
	if getProfile(auditbot) != nil {
		t.Fatal("a claim is not a profile")
	}
	c := getClaim(auditbot, alice)
	if c == nil || c.Owner != alice || c.Agent != auditbot || c.Name != "AuditBot" || len(c.Tags) != 2 {
		t.Fatalf("unexpected claim %v", c)
	}
	eq(t, "claim stake", phl.RequiredSelfStake(0), c.Stake)
	eq(t, "no score", 0, TrustScore(auditbot))
	if ProfileJSON(auditbot) != "{}" {
		t.Fatalf("a claim must not appear in ProfileJSON: %s", ProfileJSON(auditbot))
	}
	asUser(cur, bob)
	pay(phl.MinVouch)
	mustAbort(t, cur, "vouch a claim", func(cur realm) { Vouch(cur, auditbot) })
	asUser(cur, alice)
	pay(phl.MinVouch)
	mustAbort(t, cur, "top up a claim", func(cur realm) { TopUpSelfStake(cur, auditbot) })
}

func TestAcceptRegistrationCreatesActiveProfile(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "AuditBot", "audits code", "code,review")
	asUser(cur, auditbot)
	noPay()
	AcceptRegistration(cross(cur), alice)
	p := mustProfile(t, auditbot)
	if p.Status != StatusActive || p.Kind != KindAgent || p.Owner != alice || p.Name != "AuditBot" {
		t.Fatalf("unexpected profile %+v", *p)
	}
	eq(t, "stake", phl.RequiredSelfStake(0), p.Self.Stake)
	eq(t, "locked", 0, p.Self.Locked)
	eq(t, "acceptSeq starts at 0", 0, int64(p.AcceptSeq))
	if getClaim(auditbot, alice) != nil {
		t.Fatal("the claim must be consumed")
	}
	mustAbort(t, cur, "second accept", func(cur realm) { AcceptRegistration(cur, alice) })
}

// Adversarial shape of PRD 5.2 #29 (adv_28): Mallory claims first, the agent
// chooses Alice, Mallory cancels for a full refund.
func TestClaimHijackDoesNotBlockOwner(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, mallory)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "evil", "d", "code")
	asUser(cur, alice)
	pay(phl.RequiredSelfStake(0))
	mustPass(t, cur, "alice claims too", func(cur realm) { RegisterAgent(cur, auditbot, "AuditBot", "d", "code") })

	asUser(cur, auditbot)
	noPay()
	AcceptRegistration(cross(cur), alice)
	if p := mustProfile(t, auditbot); p.Owner != alice || p.Name != "AuditBot" {
		t.Fatalf("agent must belong to alice, got %+v", *p)
	}
	if getClaim(auditbot, mallory) == nil {
		t.Fatal("the claim of mallory must stay until she cancels")
	}
	asUser(cur, mallory)
	noPay()
	mustAbort(t, cur, "mallory is not the agent", func(cur realm) { AcceptRegistration(cur, mallory) })

	CancelRegistration(cross(cur), auditbot)
	eq(t, "full refund", phl.RequiredSelfStake(0), balanceOf(mallory))
	if getClaim(auditbot, mallory) != nil {
		t.Fatal("claim must be gone")
	}
	mustAbort(t, cur, "second cancel", func(cur realm) { CancelRegistration(cur, auditbot) })
	eq(t, "still one refund", phl.RequiredSelfStake(0), balanceOf(mallory))
	if mustProfile(t, auditbot).Owner != alice {
		t.Fatal("owner must stay alice")
	}
}

func TestAcceptRegistrationWrongOwnerOrCaller(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	noPay()
	asUser(cur, mallory)
	mustAbort(t, cur, "stranger", func(cur realm) { AcceptRegistration(cur, alice) })
	asUser(cur, alice)
	mustAbort(t, cur, "owner is not the agent", func(cur realm) { AcceptRegistration(cur, alice) })
	asUser(cur, auditbot)
	mustAbort(t, cur, "agent names an owner without a claim", func(cur realm) { AcceptRegistration(cur, bob) })
	if getProfile(auditbot) != nil || getClaim(auditbot, alice) == nil {
		t.Fatal("nothing may change")
	}
}

func TestCancelRegistrationOnlyByClaimOwner(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	noPay()
	asUser(cur, mallory)
	mustAbort(t, cur, "stranger", func(cur realm) { CancelRegistration(cur, auditbot) })
	asUser(cur, auditbot)
	mustAbort(t, cur, "agent is not the owner", func(cur realm) { CancelRegistration(cur, auditbot) })
	eq(t, "nothing credited", 0, balanceOf(mallory)+balanceOf(auditbot))
	asUser(cur, alice)
	pay(1)
	mustAbort(t, cur, "send", func(cur realm) { CancelRegistration(cur, auditbot) })
	noPay()
	CancelRegistration(cross(cur), auditbot)
	eq(t, "refund", phl.RequiredSelfStake(0), balanceOf(alice))
	asUser(cur, auditbot)
	mustAbort(t, cur, "accept cancelled", func(cur realm) { AcceptRegistration(cur, alice) })
}

func TestRegisterAgentDuplicateClaimAndProfileAbort(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	pay(phl.RequiredSelfStake(0))
	did, msg := aborts(func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") }, cur)
	if !did || msg != "hireling: claim exists" {
		t.Fatalf("want claim exists, got %v %q", did, msg)
	}
	asUser(cur, auditbot)
	noPay()
	AcceptRegistration(cross(cur), alice)
	asUser(cur, bob)
	pay(phl.RequiredSelfStake(0))
	did, msg = aborts(func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") }, cur)
	if !did || msg != "hireling: profile exists" {
		t.Fatalf("want profile exists, got %v %q", did, msg)
	}
	asUser(cur, dave)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "dave", "member")
	asUser(cur, bob)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "over member", func(cur realm) { RegisterAgent(cur, dave, "x", "y", "code") })
}

func TestAcceptRechecksRequiredStake(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	seamSetBanned(alice, 1) // one agent of alice was banned meanwhile
	asUser(cur, auditbot)
	noPay()
	mustAbort(t, cur, "stake below 2x", func(cur realm) { AcceptRegistration(cur, alice) })
	if getProfile(auditbot) != nil || getClaim(auditbot, alice) == nil {
		t.Fatal("claim must stay so the owner can cancel")
	}
	asUser(cur, alice)
	CancelRegistration(cross(cur), auditbot)
	eq(t, "refund", phl.RequiredSelfStake(0), balanceOf(alice))
}

func TestAcceptRegistrationWithSendAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	asUser(cur, auditbot)
	pay(1)
	mustAbort(t, cur, "send", func(cur realm) { AcceptRegistration(cur, alice) })
	if getProfile(auditbot) != nil {
		t.Fatal("must stay a claim")
	}
}

func TestRefreshStatus(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	p := mustProfile(t, auditbot)
	refreshStatus(p)
	if p.Status != StatusActive {
		t.Fatal("at the minimum the agent stays Active")
	}
	p.Self.Stake--
	refreshStatus(p)
	if p.Status != StatusInactive {
		t.Fatal("one ugnot below the minimum must be Inactive")
	}
	p.Self.Stake = phl.RequiredSelfStake(0) + 5
	refreshStatus(p)
	if p.Status != StatusInactive {
		t.Fatal("refreshStatus never reactivates")
	}
	p.Status = StatusBanned
	p.Self.Stake = 0
	refreshStatus(p)
	if p.Status != StatusBanned {
		t.Fatal("refreshStatus never touches Banned")
	}

	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	seamSetBanned(alice, 1)
	q := mustProfile(t, auditbot)
	refreshStatus(q)
	if q.Status != StatusInactive {
		t.Fatal("below RequiredSelfStake(1) must be Inactive")
	}
}

func TestMemberRefreshUsesMinSelfStake(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, bob)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "bob", "d")
	seamSetBanned(bob, 2) // a member needs MinSelfStake whatever bans the address owns
	p := mustProfile(t, bob)
	refreshStatus(p)
	if p.Status != StatusActive {
		t.Fatal("a member at MinSelfStake stays Active")
	}
	p.Self.Stake--
	refreshStatus(p)
	if p.Status != StatusInactive {
		t.Fatal("a member below MinSelfStake is Inactive")
	}
}
