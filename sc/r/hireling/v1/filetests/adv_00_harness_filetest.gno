// PKGPATH: gno.land/r/test/adv_00_harness
package adv_00_harness

import (
	"chain"
	"chain/banker"
	"testing"
	"time"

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
	alice := u("alice")
	bob := u("bob")

	// (h) header: the file only runs as a realm filetest with this PKGPATH.
	if cur.Address() == chain.PackageAddress("gno.land/r/test/adv_00_harness") {
		println("fact h header: ok")
	} else {
		println("fact h header: FAIL")
	}

	// (b) a user realm gives IsUserCall() == true: only then does a paid call pass.
	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	mustPass(cur, "fact b user call", func() { hireling.RegisterMember(cross(cur), "alice", "d") })
	noPay()

	// (c) a code realm gives IsUserCall() == false: the same paid call aborts.
	asCode(cur)
	pay(phl.MinSelfStake)
	mustAbort(cur, "fact c code realm", func() { hireling.RegisterMember(cross(cur), "bob", "d") })
	noPay()

	// (a) and (i) revive returns the abort of a realm call as a string; the
	// closure uses the outer cur.
	as(cur, bob)
	pay(1)
	mustAbort(cur, "fact a revive string", func() { hireling.Withdraw(cross(cur)) })
	noPay()

	// (d) one day of heights is 86400 s; SkipHeights clears the origin send.
	t0 := time.Now().Unix()
	pay(1)
	days(1)
	println("fact d seconds per day:", time.Now().Unix()-t0)
	mustPass(cur, "fact d send cleared", func() { hireling.Withdraw(cross(cur)) })

	// (f) pay() issues the coins to the realm, so its balance rises by the send.
	before := bal(hrl)
	pay(7)
	println("fact f realm balance delta:", bal(hrl)-before)
	noPay()
}

// Output:
// fact h header: ok
// fact b user call: ok
// fact c code realm: ok
// fact a revive string: ok
// fact d seconds per day: 86400
// fact d send cleared: ok
// fact f realm balance delta: 7
