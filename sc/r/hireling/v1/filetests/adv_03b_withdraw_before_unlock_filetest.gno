// PKGPATH: gno.land/r/test/adv_03b_withdraw_before_unlock
package adv_03b_withdraw_before_unlock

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
	bob, auditbot := u("bob"), u("auditbot")
	setup(cur)

	// No accepted job. bob unbonds MinVouch and keeps 4 x MinVouch.
	as(cur, bob)
	noPay()
	mustPass(cur, "bob requests unbond", func() {
		hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	})

	// One block before unlockAt (7 days after the request).
	testing.SkipHeights(int64(7*day - 1))
	noPay()
	noPayout(cur, "withdraw before unlock", bob, func() { hireling.Withdraw(cross(cur)) })

	// now == unlockAt: the boundary is inclusive.
	testing.SkipHeights(1)
	noPay()
	before := bal(bob)
	mustPass(cur, "withdraw at unlock", func() { hireling.Withdraw(cross(cur)) })
	println("paid at unlock:", bal(bob)-before)
	before = bal(bob)
	mustPass(cur, "withdraw again", func() { hireling.Withdraw(cross(cur)) })
	println("paid twice:", bal(bob)-before)
}

// Output:
// bob requests unbond: ok
// withdraw before unlock: ok
// withdraw at unlock: ok
// paid at unlock: 1000000
// withdraw again: ok
// paid twice: 0
