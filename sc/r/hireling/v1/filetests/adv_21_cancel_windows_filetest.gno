// PKGPATH: gno.land/r/test/adv_21_cancel_windows
package adv_21_cancel_windows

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
	dave, mallory := u("dave"), u("mallory")
	setup(cur)
	price := 5 * phl.MinJobPrice

	// Job X stays open. The accept window is 2 days.
	x := mkJob(cur, dave, price)
	days(1)
	as(cur, dave)
	noPay()
	mustAbort(cur, "hirer cancels open job on day 1", func() { hireling.CancelJob(cross(cur), x) })
	as(cur, mallory)
	mustAbort(cur, "stranger cancels open job on day 1", func() { hireling.CancelJob(cross(cur), x) })
	testing.SkipHeights(int64(day - 1))
	noPay()
	mustAbort(cur, "stranger cancels open job at deadline - 5s", func() { hireling.CancelJob(cross(cur), x) })
	testing.SkipHeights(1)
	noPay()
	mustPass(cur, "stranger cancels open job at deadline", func() { hireling.CancelJob(cross(cur), x) })
	println("X status:", jsonNum(hireling.JobJSON(x), "status"))
	expect("mallory gets nothing", withdrawDelta(cur, mallory), 0)
	expect("dave refund X", withdrawDelta(cur, dave), price)
	expect("strikes after open cancel", jnum(prof(), "strikes"), 0)

	// Job Y is accepted. The work deadline is 7 days after creation.
	y := mkJob(cur, dave, price)
	accept(cur, y)
	expect("lockedStake while Y runs", jnum(prof(), "lockedStake"), phl.JobCollateral(price))
	days(6)
	as(cur, dave)
	noPay()
	mustAbort(cur, "hirer cancels accepted job on day 6", func() { hireling.CancelJob(cross(cur), y) })
	as(cur, mallory)
	mustAbort(cur, "stranger cancels accepted job on day 6", func() { hireling.CancelJob(cross(cur), y) })
	testing.SkipHeights(int64(day - 1))
	noPay()
	mustAbort(cur, "stranger cancels accepted job at deadline - 5s", func() { hireling.CancelJob(cross(cur), y) })
	expect("strikes before cancel", jnum(prof(), "strikes"), 0)
	testing.SkipHeights(1)
	noPay()
	mustPass(cur, "stranger cancels accepted job at deadline", func() { hireling.CancelJob(cross(cur), y) })
	println("Y status:", jsonNum(hireling.JobJSON(y), "status"))
	expect("dave refund Y", withdrawDelta(cur, dave), price)
	expect("lockedStake after cancel", jnum(prof(), "lockedStake"), 0)
	expect("selfStake after cancel", jnum(prof(), "selfStake"), phl.RequiredSelfStake(0))
	// #45: cancelling an accepted job is a strike, even when a stranger does it.
	expect("strikes after accepted cancel", jnum(prof(), "strikes"), 1)
}

// Output:
// hirer cancels open job on day 1: ok
// stranger cancels open job on day 1: ok
// stranger cancels open job at deadline - 5s: ok
// stranger cancels open job at deadline: ok
// X status: "cancelled"
// mallory gets nothing: ok 0
// dave refund X: ok 500000
// strikes after open cancel: ok 0
// lockedStake while Y runs: ok 1000000
// hirer cancels accepted job on day 6: ok
// stranger cancels accepted job on day 6: ok
// stranger cancels accepted job at deadline - 5s: ok
// strikes before cancel: ok 0
// stranger cancels accepted job at deadline: ok
// Y status: "cancelled"
// dave refund Y: ok 500000
// lockedStake after cancel: ok 0
// selfStake after cancel: ok 10000000
// strikes after accepted cancel: ok 1
