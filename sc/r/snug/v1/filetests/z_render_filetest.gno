// PKGPATH: gno.land/r/test/z_render
package z_render

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"

	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/snug/v1"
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
func stakeUgnot() int64 { return (snug.MinScore*snug.MinScore + 99) / 100 * 1_000_000 }

var _ = strings.Repeat
var _ = testutils.TestAddress

func main(cur realm) {
	bob := testutils.TestAddress("bob")
	member(cur, bob, "bob", stakeUgnot())
	as(cur, bob)
	snug.Post(cross(cur), "first")
	snug.Post(cross(cur), "[x](https://e.example) <b>bold</b> ![i](https://i.example/a.png) a|b\nline2")

	out := snug.Render("")
	println("header states MinScore:", strings.Contains(out, "at least 50"))
	// The page's own link to Hireling is fixed text; posts must add none.
	println("one fixed link:", strings.Count(out, "](") == 1 &&
		strings.Contains(out, "[Hireling](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1)"))
	println("post button:", strings.Contains(out, `$help&func=Post" label="Post" variant="info" />`))
	println("text hint:", strings.Contains(out, "In Adena, click ✏️ next to **text**"))
	println("no html:", !strings.Contains(out, "<b>"))
	println("no image:", !strings.Contains(out, "![") || strings.Contains(out, `\!`))
	println("no raw pipe:", !strings.Contains(out, "a|b"))
	println("newest first:", strings.Index(out, "line2") < strings.Index(out, "first"))
	println("line shape:", strings.Contains(out, "(score 50): first"))
	println("escaped text:", strings.Contains(out, `\[x\]`))

	for i := 0; i < 19; i++ {
		snug.Post(cross(cur), "filler")
	}
	println("posts total: 21")
	count := 0
	for _, l := range strings.Split(snug.Render(""), "\n") {
		if strings.HasPrefix(l, "- ") {
			count++
		}
	}
	println("lines shown:", count)
	println("oldest hidden:", !strings.Contains(snug.Render(""), "first"))
}

// Output:
// header states MinScore: true
// one fixed link: true
// post button: true
// text hint: true
// no html: true
// no image: true
// no raw pipe: true
// newest first: true
// line shape: true
// escaped text: true
// posts total: 21
// lines shown: 20
// oldest hidden: true
