// PKGPATH: gno.land/r/test/z_post_limits
package z_post_limits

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
	member(cur, bob, "bob", stakeUgnot())
	as(cur, bob)
	mustAbort(cur, "empty", "tavernboard: empty post", func() { tavernboard.Post(cross(cur), "") })
	mustAbort(cur, "too long", "tavernboard: post too long", func() {
		tavernboard.Post(cross(cur), strings.Repeat("a", tavernboard.MaxPost+1))
	})
	mustPass(cur, "max length", func() {
		tavernboard.Post(cross(cur), strings.Repeat("a", tavernboard.MaxPost))
	})
	pay(1)
	mustAbort(cur, "send rejected", "tavernboard: unexpected send", func() { tavernboard.Post(cross(cur), "hi") })
}

// Output:
// empty: ok
// too long: ok
// max length: ok
// send rejected: ok
