// PKGPATH: gno.land/r/test/adv_24_diversity_not_pumpable
package adv_24_diversity_not_pumpable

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

// jsonNum returns the raw value of a numeric field of a flat JSON object.
func jsonNum(s, key string) string {
	k := `"` + key + `":`
	i := strings.Index(s, k)
	if i < 0 {
		return "missing"
	}
	rest := s[i+len(k):]
	j := strings.IndexAny(rest, ",}")
	if j < 0 {
		return rest
	}
	return rest[:j]
}

func main(cur realm) {
	alice, auditbot, bob, carol, mallory := u("alice"), u("auditbot"), u("bob"), u("carol"), u("mallory")

	// S0 step 1.
	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), auditbot, "AuditBot", "audits code", "code,review")
	as(cur, auditbot)
	noPay()
	hireling.AcceptRegistration(cross(cur), alice)

	// Below MinVouch is rejected (on testnet DiversityThreshold == MinVouch).
	as(cur, mallory)
	pay(phl.MinVouch - 1)
	mustAbort(cur, "vouch below MinVouch", func() {
		hireling.Vouch(cross(cur), auditbot)
	})

	// The owner cannot vouch for its own agent, so it never counts.
	as(cur, alice)
	pay(phl.DiversityThreshold)
	mustAbort(cur, "owner vouches own agent", func() {
		hireling.Vouch(cross(cur), auditbot)
	})

	// bob vouches DiversityThreshold twice: still one voucher.
	as(cur, bob)
	pay(phl.DiversityThreshold)
	mustPass(cur, "bob vouches", func() { hireling.Vouch(cross(cur), auditbot) })
	pay(phl.DiversityThreshold)
	mustPass(cur, "bob vouches again", func() { hireling.Vouch(cross(cur), auditbot) })

	// Mainnet only: a vouch of at least MinVouch and below DiversityThreshold is
	// accepted but does not count.
	if phl.DiversityThreshold > phl.MinVouch {
		as(cur, carol)
		pay(phl.DiversityThreshold - 1)
		mustPass(cur, "carol vouches below threshold", func() {
			hireling.Vouch(cross(cur), auditbot)
		})
	} else {
		println("adv_24 subthreshold: skipped (testnet)")
	}

	days(3)
	as(cur, alice)
	noPay()
	hireling.Activate(cross(cur), auditbot)

	js := hireling.ProfileJSON(auditbot)
	println("diverseVouchers:", jsonNum(js, "diverseVouchers"))
	println("activeVouched:", jsonNum(js, "activeVouched"))
	println("score:", jsonNum(js, "score"))
}

// Output:
// vouch below MinVouch: ok
// owner vouches own agent: ok
// bob vouches: ok
// bob vouches again: ok
// adv_24 subthreshold: skipped (testnet)
// diverseVouchers: 1
// activeVouched: 2000000
// score: 38
