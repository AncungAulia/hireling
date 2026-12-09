// PKGPATH: gno.land/r/test/z_gate
package z_gate

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"

	"gno.land/r/example/gate"
	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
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

func main(cur realm) {
	alice := testutils.TestAddress("alice")
	bob := testutils.TestAddress("bob")

	// No profile: score 0, refused.
	println(strings.Contains(gate.Render(""), "Nobody has entered yet."))
	as(cur, alice)
	mustAbort(cur, "stranger refused", "gate: trust score too low", func() { gate.Enter(cross(cur)) })

	// 24 GNOT of self-stake scores 48: still refused.
	as(cur, alice)
	pay(24_000_000)
	hireling.RegisterMember(cross(cur), "Alice", "member")
	noPay()
	println("alice score:", hireling.TrustScore(alice))
	mustAbort(cur, "48 refused", "gate: trust score too low", func() { gate.Enter(cross(cur)) })

	// 25 GNOT scores 50: let in.
	as(cur, bob)
	pay(25_000_000)
	hireling.RegisterMember(cross(cur), "Bob", "member")
	noPay()
	println("bob score:", hireling.TrustScore(bob))
	mustPass(cur, "50 let in", func() { gate.Enter(cross(cur)) })
	println(strings.Contains(gate.Render(""), "Entries: 1. Latest: `"+bob.String()+"` with score 50."))
}

// Output:
// true
// stranger refused: ok
// alice score: 48
// 48 refused: ok
// bob score: 50
// 50 let in: ok
// true
