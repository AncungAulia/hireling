// PKGPATH: gno.land/r/test/adv_31_partial_unbond_rule
package adv_31_partial_unbond_rule

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/p/nt/testutils/v0"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

const day = 17280 // heights per day at 5 s per height (fact d)

var hrl = chain.PackageAddress("gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1")

func as(cur realm, a address) { testing.SetRealm(testing.NewUserRealm(a)) }
func asCode(cur realm)        { testing.SetRealm(testing.NewCodeRealm("gno.land/r/test/attacker")) }
func noPay()                  { testing.SetOriginSend(chain.NewCoins()) }
func pay(amt int64) {
	c := chain.NewCoins(chain.NewCoin("ugnot", amt))
	testing.IssueCoins(hrl, c)
	testing.SetOriginSend(c)
}
func days(n int)            { testing.SkipHeights(int64(n * day)) }
func bal(a address) int64   { return banker.NewReadonlyBanker().GetCoin(a, "ugnot") }
func u(name string) address { return testutils.TestAddress(name) }

// mustAbort prints "<label>: ok" when fn aborts with a "hireling: " message.
// The golden output never holds the message, so it survives wording changes.
func mustAbort(cur realm, label string, fn func()) {
	r := revive(fn)
	if s, ok := r.(string); ok && len(s) > 10 && s[:10] == "hireling: " {
		println(label + ": ok")
		return
	}
	println(label+": FAIL", r)
}

func mustPass(cur realm, label string, fn func()) {
	if r := revive(fn); r != nil {
		println(label+": FAIL", r)
		return
	}
	println(label + ": ok")
}

// noPayout runs fn (an abort is ignored) and checks that who received nothing.
func noPayout(cur realm, label string, who address, fn func()) {
	before := bal(who)
	revive(fn)
	if bal(who) == before {
		println(label + ": ok")
		return
	}
	println(label+": FAIL paid", bal(who)-before)
}

var _ = phl.MinVouch

// setup is S0 steps 1 and 2: alice registers auditbot, auditbot accepts, bob
// vouches 5 x MinVouch and carol 2 x MinVouch, then the warm-up passes and the
// vouches are activated.
func setup(cur realm) {
	alice, auditbot, bob, carol := u("alice"), u("auditbot"), u("bob"), u("carol")
	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), auditbot, "AuditBot", "audits code", "code,review")
	as(cur, auditbot)
	noPay()
	hireling.AcceptRegistration(cross(cur), alice)
	as(cur, bob)
	pay(5 * phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	as(cur, carol)
	pay(2 * phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	days(3)
	as(cur, alice)
	noPay()
	hireling.Activate(cross(cur), auditbot)
}

func main(cur realm) {
	bob, carol, auditbot := u("bob"), u("carol"), u("auditbot")
	setup(cur)

	// carol holds 2 x MinVouch. Leaving MinVouch - 1 is not allowed.
	as(cur, carol)
	noPay()
	mustAbort(cur, "carol leaves less than MinVouch", func() {
		hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch+1)
	})
	mustAbort(cur, "carol unbonds zero", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 0)
	})
	mustAbort(cur, "carol unbonds more than she holds", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 2*phl.MinVouch+1)
	})
	println("score after aborts:", hireling.TrustScore(auditbot))
	mustPass(cur, "carol full exit", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 2*phl.MinVouch)
	})
	println("score after carol exit:", hireling.TrustScore(auditbot))

	// bob holds 5 x MinVouch: leaving exactly MinVouch is allowed, one less is not.
	as(cur, bob)
	mustPass(cur, "bob leaves exactly MinVouch", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 4*phl.MinVouch)
	})
	mustAbort(cur, "bob then leaves MinVouch - 1", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 1)
	})
	mustPass(cur, "bob exits the rest", func() {
		hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	})
}

// Output:
// carol leaves less than MinVouch: ok
// carol unbonds zero: ok
// carol unbonds more than she holds: ok
// score after aborts: 49
// carol full exit: ok
// score after carol exit: 42
// bob leaves exactly MinVouch: ok
// bob then leaves MinVouch - 1: ok
// bob exits the rest: ok
