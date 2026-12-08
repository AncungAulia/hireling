// PKGPATH: gno.land/r/test/adv_01_claim_not_blocking
package adv_01_claim_not_blocking

import (
	"chain"
	"chain/banker"
	"strings"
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
	alice, auditbot, mallory := u("alice"), u("auditbot"), u("mallory")

	// mallory claims auditbot first, then alice: a claim blocks nobody.
	as(cur, mallory)
	pay(phl.RequiredSelfStake(0))
	mustPass(cur, "mallory claims first", func() {
		hireling.RegisterAgent(cross(cur), auditbot, "evil", "d", "code")
	})
	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	mustPass(cur, "alice claims second", func() {
		hireling.RegisterAgent(cross(cur), auditbot, "AuditBot", "d", "code")
	})
	noPay()
	println("claim is a profile:", hireling.ProfileJSON(auditbot) != "{}")

	// mallory is not the agent, so she cannot accept anything.
	as(cur, mallory)
	mustAbort(cur, "mallory accepts as agent", func() {
		hireling.AcceptRegistration(cross(cur), mallory)
	})

	// the agent key chooses alice.
	as(cur, auditbot)
	mustPass(cur, "agent accepts alice", func() {
		hireling.AcceptRegistration(cross(cur), alice)
	})
	if strings.Contains(hireling.ProfileJSON(auditbot), `"owner":"`+alice.String()+`"`) {
		println("owner is alice: ok")
	} else {
		println("owner is alice: FAIL", hireling.ProfileJSON(auditbot))
	}

	// mallory takes her stake back: exactly her claim, once.
	as(cur, mallory)
	mustPass(cur, "mallory cancels", func() {
		hireling.CancelRegistration(cross(cur), auditbot)
	})
	before := bal(mallory)
	mustPass(cur, "mallory withdraws", func() { hireling.Withdraw(cross(cur)) })
	println("mallory refund:", bal(mallory)-before)
	mustAbort(cur, "second cancel", func() {
		hireling.CancelRegistration(cross(cur), auditbot)
	})
	before = bal(mallory)
	mustPass(cur, "second withdraw", func() { hireling.Withdraw(cross(cur)) })
	println("second refund:", bal(mallory)-before)
}

// Output:
// mallory claims first: ok
// alice claims second: ok
// claim is a profile: false
// mallory accepts as agent: ok
// agent accepts alice: ok
// owner is alice: ok
// mallory cancels: ok
// mallory withdraws: ok
// mallory refund: 10000000
// second cancel: ok
// second withdraw: ok
// second refund: 0
