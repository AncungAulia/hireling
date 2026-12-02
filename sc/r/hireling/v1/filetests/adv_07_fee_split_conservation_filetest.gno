// PKGPATH: gno.land/r/test/adv_07_fee_split_conservation
package adv_07_fee_split_conservation

import (
	"chain"
	"chain/banker"
	"strconv"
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

// jsonNum returns the raw value of a numeric or string field of a flat JSON object.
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

// jnum parses a numeric field; -1 when it is missing.
func jnum(s, key string) int64 {
	n, err := strconv.ParseInt(jsonNum(s, key), 10, 64)
	if err != nil {
		return -1
	}
	return n
}

// prof is the JSON profile of auditbot.
func prof() string { return hireling.ProfileJSON(u("auditbot")) }

// expect prints "<label>: ok" when got == want, else the mismatch.
func expect(label string, got, want int64) {
	if got == want {
		println(label+": ok", got)
		return
	}
	println(label+": FAIL got", got, "want", want)
}

// setup is S0 steps 1 and 2: alice registers auditbot, auditbot accepts, bob
// vouches 5 x MinVouch and carol 2 x MinVouch, then the warm-up passes and the
// vouches are activated. No council: these files never open a dispute.
func setup(cur realm) {
	setupWarmup(cur)
	days(3)
	as(cur, u("alice"))
	noPay()
	hireling.Activate(cross(cur), u("auditbot"))
}

// setupWarmup is S0 without the warm-up wait.
func setupWarmup(cur realm) {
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
}

// mkJob has hirer create a job for auditbot at price (default deadline).
func mkJob(cur realm, hirer address, price int64) uint64 {
	as(cur, hirer)
	pay(price)
	id := hireling.CreateJob(cross(cur), u("auditbot"), "brief", 0)
	noPay()
	return id
}

// accept has auditbot accept job id.
func accept(cur realm, id uint64) {
	as(cur, u("auditbot"))
	noPay()
	hireling.AcceptJob(cross(cur), id)
}

// deliver has auditbot deliver job id.
func deliver(cur realm, id uint64) {
	as(cur, u("auditbot"))
	noPay()
	hireling.Deliver(cross(cur), id, "result")
}

// withdrawDelta has who withdraw and returns the change of its balance.
func withdrawDelta(cur realm, who address) int64 {
	as(cur, who)
	noPay()
	before := bal(who)
	hireling.Withdraw(cross(cur))
	return bal(who) - before
}

func main(cur realm) {
	alice, auditbot, bob, carol, dave := u("alice"), u("auditbot"), u("bob"), u("carol"), u("dave")

	// Pure split: the three parts always sum to the price.
	prices := []int64{phl.MinJobPrice, phl.MinJobPrice + 1, phl.MinJobPrice*3 + 7, 1_000_000_007}
	for _, p := range prices {
		owner, vouchers, treasury := phl.SplitFee(p)
		if owner+vouchers+treasury == p {
			println("split", p, ": ok", owner, vouchers, treasury)
		} else {
			println("split", p, ": FAIL", owner+vouchers+treasury)
		}
	}

	// Full flow: every ugnot that came in is either still held for a stake or
	// the Treasury, or was paid out.
	setup(cur)
	price := 5 * phl.MinJobPrice
	in := phl.RequiredSelfStake(0) + 7*phl.MinVouch + price
	id := mkJob(cur, dave, price)
	accept(cur, id)
	deliver(cur, id)
	as(cur, dave)
	noPay()
	hireling.Approve(cross(cur), id)

	out := int64(0)
	names := []string{"alice", "auditbot", "bob", "carol", "dave"}
	for i, who := range []address{alice, auditbot, bob, carol, dave} {
		paid := withdrawDelta(cur, who)
		println("paid", names[i]+":", paid)
		out += paid
	}
	js := prof()
	held := jnum(js, "selfStake") + jnum(js, "activeVouched") + hireling.TreasuryBalance()
	println("treasury:", hireling.TreasuryBalance())
	println("paid out in total:", out)
	println("held for stakes and treasury:", held)
	println("realm balance:", bal(hrl))
	expect("in == out + realm balance", in, out+bal(hrl))
	if bal(hrl) >= held {
		println("solvent: ok, slack", bal(hrl)-held)
	} else {
		println("solvent: FAIL short by", held-bal(hrl))
	}
	expect("out <= price", boolInt(out <= price), 1)
}

func boolInt(b bool) int64 {
	if b {
		return 1
	}
	return 0
}

// Output:
// split 100000 : ok 80000 15000 5000
// split 100001 : ok 80001 15000 5000
// split 300007 : ok 240006 45001 15000
// split 1000000007 : ok 800000006 150000001 50000000
// paid alice: 400000
// paid auditbot: 0
// paid bob: 53570
// paid carol: 21428
// paid dave: 0
// treasury: 25000
// paid out in total: 474998
// held for stakes and treasury: 17025000
// realm balance: 17025002
// in == out + realm balance: ok 17500000
// solvent: ok, slack 2
// out <= price: ok 1
