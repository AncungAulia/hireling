// PKGPATH: gno.land/r/test/z_post_trusted
package z_post_trusted

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"

	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/tavernboard/v1"
)

var hrl = chain.PackageAddress("gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1")

func as(cur realm, a address) { testing.SetRealm(testing.NewUserRealm(a)) }
func noPay()                  { testing.SetOriginSend(chain.NewCoins()) }
func pay(amt int64) {
	c := chain.NewCoins(chain.NewCoin("ugnot", amt))
	testing.IssueCoins(hrl, c)
	testing.SetOriginSend(c)
}

// mustAbort prints "<label>: ok" when fn aborts with exactly want.
func mustAbort(cur realm, label, want string, fn func()) {
	r := revive(fn)
	if s, ok := r.(string); ok && s == want {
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

// member registers addr as a Member with ugnot self-stake.
func member(cur realm, a address, name string, ugnot int64) {
	as(cur, a)
	pay(ugnot)
	hireling.RegisterMember(cross(cur), name, "d")
	noPay()
}

// stakeUgnot is the stake that reaches MinScore with no vouches:
// score = floor(10*sqrt(S)) >= MinScore  <=>  S >= MinScore^2/100 GNOT.
func stakeUgnot() int64 { return (tavernboard.MinScore*tavernboard.MinScore + 99) / 100 * 1_000_000 }

var _ = strings.Repeat
var _ = testutils.TestAddress

func main(cur realm) {
	bob := testutils.TestAddress("bob")
	carol := testutils.TestAddress("carol")

	println("stake GNOT:", stakeUgnot()/1_000_000)
	member(cur, bob, "bob", stakeUgnot())
	println("bob trusted:", hireling.TrustScore(bob) >= tavernboard.MinScore)
	as(cur, bob)
	mustPass(cur, "trusted post", func() { tavernboard.Post(cross(cur), "hello") })

	member(cur, carol, "carol", stakeUgnot()-1_000_000)
	println("carol trusted:", hireling.TrustScore(carol) >= tavernboard.MinScore)
	as(cur, carol)
	mustAbort(cur, "24 GNOT post", "tavernboard: trust score too low", func() {
		tavernboard.Post(cross(cur), "hello")
	})
}

// Output:
// stake GNOT: 25
// bob trusted: true
// trusted post: ok
// carol trusted: false
// 24 GNOT post: ok
