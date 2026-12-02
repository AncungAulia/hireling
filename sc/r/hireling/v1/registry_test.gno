package hireling

import (
	"chain"
	"strings"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

func TestRegisterAgentBelowStakeAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0) - 1)
	mustAbort(t, cur, "below stake", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
	noPay()
	mustAbort(t, cur, "no send", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
	if getProfile(auditbot) != nil {
		t.Fatal("failed registration must not leave a profile")
	}
}

func TestRegisterAgentFromCodeRealmAborts(cur realm, t *testing.T) {
	reset(cur)
	asCode(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "agent", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
	mustAbort(t, cur, "member", func(cur realm) { RegisterMember(cur, "n", "d") })
	if getProfile(auditbot) != nil {
		t.Fatal("no profile expected")
	}
}

func TestRegisterAgentLengths(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "long name", func(cur realm) {
		RegisterAgent(cur, auditbot, strings.Repeat("a", phl.MaxName+1), "d", "code")
	})
	mustAbort(t, cur, "long desc", func(cur realm) {
		RegisterAgent(cur, auditbot, "n", strings.Repeat("a", phl.MaxDesc+1), "code")
	})
	mustPass(t, cur, "max lengths", func(cur realm) {
		RegisterAgent(cur, auditbot, strings.Repeat("a", phl.MaxName), strings.Repeat("b", phl.MaxDesc), "code")
	})
}

func TestRegisterAgentTags(cur realm, t *testing.T) {
	ok := []string{"code,review", "a,b,c,d,e", strings.Repeat("a", 20), "a-1"}
	bad := []string{"a,b,c,d,e,f", strings.Repeat("a", 21), "Code", "a_b", "a b"}
	for _, tags := range ok {
		reset(cur)
		pay(phl.RequiredSelfStake(0))
		tg := tags
		mustPass(t, cur, "ok tags "+tg, func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", tg) })
	}
	for _, tags := range bad {
		reset(cur)
		pay(phl.RequiredSelfStake(0))
		tg := tags
		mustAbort(t, cur, "bad tags "+tg, func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", tg) })
	}
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code,review")
	acceptAs(cur, auditbot, alice)
	tg := mustProfile(t, auditbot).Tags
	if len(tg) != 2 || tg[0] != "code" || tg[1] != "review" {
		t.Fatalf("tags stored wrong: %v", tg)
	}
}

func TestRegisterAgentEmptyTagOK(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustPass(t, cur, "empty list", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "") })
	acceptAs(cur, auditbot, alice)
	if n := len(mustProfile(t, auditbot).Tags); n != 0 {
		t.Fatalf("empty list must store no tags, got %d", n)
	}
}

func TestRegisterAgentTagMiddleEmptyAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "a,,b", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "a,,b") })
}

func TestRegisterAgentTagLeadingCommaAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, ",a", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", ",a") })
}

func TestRegisterAgentTagTrailingCommaAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "a,", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "a,") })
}

func TestRegisterAgentTagOnlyCommaAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, ",", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", ",") })
}

func TestRegisterAgentSelfOwnedAborts(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "self owned", func(cur realm) { RegisterAgent(cur, alice, "n", "d", "code") })
}

func TestRegisterNonUgnotCoinAborts(cur realm, t *testing.T) {
	reset(cur)
	mixed := chain.NewCoins(chain.NewCoin("ugnot", phl.RequiredSelfStake(0)), chain.NewCoin("uatom", 1))
	onlyAtom := chain.NewCoins(chain.NewCoin("uatom", 1))

	payCoins(mixed)
	mustAbort(t, cur, "agent mixed", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
	payCoins(onlyAtom)
	mustAbort(t, cur, "agent atom", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
	payCoins(mixed)
	mustAbort(t, cur, "member mixed", func(cur realm) { RegisterMember(cur, "n", "d") })

	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	asUser(cur, alice)
	payCoins(chain.NewCoins(chain.NewCoin("ugnot", phl.MinVouch), chain.NewCoin("uatom", 1)))
	mustAbort(t, cur, "topup mixed", func(cur realm) { TopUpSelfStake(cur, auditbot) })
	payCoins(onlyAtom)
	mustAbort(t, cur, "topup atom", func(cur realm) { TopUpSelfStake(cur, auditbot) })
	eq(t, "stake unchanged", phl.RequiredSelfStake(0), mustProfile(t, auditbot).Self.Stake)
}

func TestWholeSendBecomesSelfStake(cur realm, t *testing.T) {
	reset(cur)
	pay(phl.RequiredSelfStake(0) + 3*phl.MinVouch)
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	acceptAs(cur, auditbot, alice)
	eq(t, "agent", phl.RequiredSelfStake(0)+3*phl.MinVouch, mustProfile(t, auditbot).Self.Stake)

	asUser(cur, bob)
	pay(phl.MinSelfStake + 7)
	RegisterMember(cross(cur), "bob", "d")
	eq(t, "member", phl.MinSelfStake+7, mustProfile(t, bob).Self.Stake)
}

func TestRegisterMemberTwiceAborts(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, bob)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "bob", "d")
	pay(phl.MinSelfStake)
	mustAbort(t, cur, "second member", func(cur realm) { RegisterMember(cur, "bob2", "d2") })
	eq(t, "unchanged", phl.MinSelfStake, mustProfile(t, bob).Self.Stake)

	// An address that already has an agent profile cannot become a member.
	asUser(cur, alice)
	pay(phl.RequiredSelfStake(0))
	RegisterAgent(cross(cur), auditbot, "n", "d", "code")
	asUser(cur, auditbot)
	noPay()
	AcceptRegistration(cross(cur), alice)
	asUser(cur, auditbot)
	pay(phl.MinSelfStake)
	mustAbort(t, cur, "agent as member", func(cur realm) { RegisterMember(cur, "x", "y") })
}

func TestRegisterMember(cur realm, t *testing.T) {
	reset(cur)
	asUser(cur, bob)
	pay(phl.MinSelfStake - 1)
	mustAbort(t, cur, "below", func(cur realm) { RegisterMember(cur, "bob", "d") })
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "bob", "d")
	p := mustProfile(t, bob)
	if p.Status != StatusActive || p.Kind != KindMember || p.Owner != bob {
		t.Fatalf("unexpected member %+v", *p)
	}
}

func TestTopUp(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	asUser(cur, alice)
	pay(phl.MinVouch)
	TopUpSelfStake(cross(cur), auditbot)
	eq(t, "grew", phl.RequiredSelfStake(0)+phl.MinVouch, mustProfile(t, auditbot).Self.Stake)

	asUser(cur, mallory)
	pay(phl.MinVouch)
	mustAbort(t, cur, "non-owner", func(cur realm) { TopUpSelfStake(cur, auditbot) })
	asUser(cur, alice)
	noPay()
	mustAbort(t, cur, "no send", func(cur realm) { TopUpSelfStake(cur, auditbot) })
	pay(phl.MinVouch)
	mustAbort(t, cur, "unknown target", func(cur realm) { TopUpSelfStake(cur, bob) })
	eq(t, "unchanged", phl.RequiredSelfStake(0)+phl.MinVouch, mustProfile(t, auditbot).Self.Stake)
}

func TestTopUpReactivation(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	seamSetBanned(alice, 1)
	p := mustProfile(t, auditbot)
	p.Status = StatusInactive
	p.Self.Stake = 0
	asUser(cur, alice)

	pay(phl.MinSelfStake)
	TopUpSelfStake(cross(cur), auditbot)
	if p.Status != StatusInactive {
		t.Fatal("must stay Inactive below RequiredSelfStake(1)")
	}
	pay(phl.MinSelfStake - 1)
	TopUpSelfStake(cross(cur), auditbot)
	if p.Status != StatusInactive {
		t.Fatal("must stay Inactive one ugnot below the boundary")
	}
	pay(1)
	TopUpSelfStake(cross(cur), auditbot)
	eq(t, "selfStake", phl.RequiredSelfStake(1), p.Self.Stake)
	if p.Status != StatusActive {
		t.Fatal("must be Active at the inclusive boundary")
	}
}

func TestTopUpBannedAborts(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	seamSetStatus(auditbot, StatusBanned)
	pay(phl.MinVouch)
	mustAbort(t, cur, "banned", func(cur realm) { TopUpSelfStake(cur, auditbot) })
	eq(t, "unchanged", phl.RequiredSelfStake(0), mustProfile(t, auditbot).Self.Stake)
}

func TestBannedOwnerPaysMore(cur realm, t *testing.T) {
	reset(cur)
	seamSetBanned(alice, 1)
	pay(phl.RequiredSelfStake(0))
	mustAbort(t, cur, "1x", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
	pay(phl.RequiredSelfStake(1))
	mustPass(t, cur, "2x", func(cur realm) { RegisterAgent(cur, auditbot, "n", "d", "code") })
}

func TestTopUpFromCodeRealmAborts(cur realm, t *testing.T) {
	reset(cur)
	registerActiveAgent(cur, phl.RequiredSelfStake(0))
	asCode(cur)
	pay(phl.MinVouch)
	mustAbort(t, cur, "code realm", func(cur realm) { TopUpSelfStake(cur, auditbot) })
	eq(t, "unchanged", phl.RequiredSelfStake(0), mustProfile(t, auditbot).Self.Stake)
}
