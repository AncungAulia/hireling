// PKGPATH: gno.land/r/test/adv_39_stray_coins
package adv_39_stray_coins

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

func main(cur realm) {
	alice, auditbot, bob, mallory := u("alice"), u("auditbot"), u("bob"), u("mallory")

	// Two claims on auditbot: alice's and mallory's.
	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), auditbot, "AuditBot", "d", "code")
	as(cur, mallory)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), auditbot, "evil", "d", "code")

	// AcceptRegistration and CancelRegistration take no coins.
	as(cur, auditbot)
	pay(1)
	mustAbort(cur, "accept with coins", func() {
		hireling.AcceptRegistration(cross(cur), alice)
	})
	as(cur, mallory)
	pay(1)
	mustAbort(cur, "cancel with coins", func() {
		hireling.CancelRegistration(cross(cur), auditbot)
	})
	as(cur, auditbot)
	noPay()
	mustPass(cur, "accept without coins", func() {
		hireling.AcceptRegistration(cross(cur), alice)
	})
	as(cur, mallory)
	noPay()
	mustPass(cur, "cancel without coins", func() {
		hireling.CancelRegistration(cross(cur), auditbot)
	})

	// Activate and Withdraw take no coins.
	as(cur, bob)
	pay(1)
	mustAbort(cur, "activate with coins", func() {
		hireling.Activate(cross(cur), auditbot)
	})
	mustAbort(cur, "withdraw with coins", func() {
		hireling.Withdraw(cross(cur))
	})
	noPay()
	mustPass(cur, "activate without coins", func() {
		hireling.Activate(cross(cur), auditbot)
	})
	as(cur, mallory)
	before := bal(mallory)
	mustPass(cur, "withdraw without coins", func() { hireling.Withdraw(cross(cur)) })
	println("mallory refund:", bal(mallory)-before)

	// Vouch takes ugnot only, alone or mixed with another denom.
	as(cur, bob)
	other := chain.NewCoins(chain.NewCoin("uatom", phl.MinVouch))
	testing.IssueCoins(hrl, other)
	testing.SetOriginSend(other)
	mustAbort(cur, "vouch with uatom only", func() {
		hireling.Vouch(cross(cur), auditbot)
	})
	mixed := chain.NewCoins(
		chain.NewCoin("ugnot", phl.MinVouch),
		chain.NewCoin("uatom", 1),
	)
	testing.IssueCoins(hrl, mixed)
	testing.SetOriginSend(mixed)
	mustAbort(cur, "vouch with ugnot and uatom", func() {
		hireling.Vouch(cross(cur), auditbot)
	})
	pay(phl.MinVouch)
	mustPass(cur, "vouch with ugnot only", func() {
		hireling.Vouch(cross(cur), auditbot)
	})
	noPay()
}

// Output:
// accept with coins: ok
// cancel with coins: ok
// accept without coins: ok
// cancel without coins: ok
// activate with coins: ok
// withdraw with coins: ok
// activate without coins: ok
// withdraw without coins: ok
// mallory refund: 10000000
// vouch with uatom only: ok
// vouch with ugnot and uatom: ok
// vouch with ugnot only: ok
