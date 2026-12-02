// PKGPATH: gno.land/r/test/adv_38_cancel_accepted_strike
package adv_38_cancel_accepted_strike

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
	auditbot, dave, mallory := u("auditbot"), u("dave"), u("mallory")
	setup(cur)
	price := 5 * phl.MinJobPrice
	self := phl.RequiredSelfStake(0)
	lock := phl.JobCollateral(price)

	// checkCancel checks refund, lock and self-stake after a cancelled accepted job.
	checkCancel := func(label string, wantStrikes int64) {
		expect(label+" refund to hirer", withdrawDelta(cur, dave), price)
		expect(label+" lockedStake", jnum(prof(), "lockedStake"), 0)
		expect(label+" selfStake", jnum(prof(), "selfStake"), self)
		expect(label+" strikes", jnum(prof(), "strikes"), wantStrikes)
	}

	// Job X: accepted, then the agent cancels it.
	x := mkJob(cur, dave, price)
	accept(cur, x)
	expect("X lockedStake while running", jnum(prof(), "lockedStake"), lock)
	as(cur, auditbot)
	noPay()
	mustPass(cur, "agent cancels accepted X", func() { hireling.CancelJob(cross(cur), x) })
	println("X status:", jsonNum(hireling.JobJSON(x), "status"))
	checkCancel("X", 1)

	// Job Y: accepted and missed past its work deadline; a stranger cancels.
	y := mkJob(cur, dave, price)
	accept(cur, y)
	days(7)
	as(cur, mallory)
	noPay()
	mustPass(cur, "stranger cancels expired Y", func() { hireling.CancelJob(cross(cur), y) })
	checkCancel("Y", 2)

	// An open job that is cancelled costs no strike.
	z := mkJob(cur, dave, price)
	as(cur, auditbot)
	noPay()
	mustPass(cur, "agent cancels open Z", func() { hireling.CancelJob(cross(cur), z) })
	expect("Z refund to hirer", withdrawDelta(cur, dave), price)
	expect("Z strikes", jnum(prof(), "strikes"), 2)
	println("status after 2 strikes:", jsonNum(prof(), "status"))
	println("score after 2 strikes:", hireling.TrustScore(auditbot))

	// The third accepted-job cancel bans the agent.
	w := mkJob(cur, dave, price)
	accept(cur, w)
	as(cur, auditbot)
	noPay()
	mustPass(cur, "agent cancels accepted W", func() { hireling.CancelJob(cross(cur), w) })
	checkCancel("W", int64(phl.StrikeLimit))
	println("status after 3 strikes:", jsonNum(prof(), "status"))
	println("score after 3 strikes:", hireling.TrustScore(auditbot))
	expect("treasury", hireling.TreasuryBalance(), 0)
}

// Output:
// X lockedStake while running: ok 1000000
// agent cancels accepted X: ok
// X status: "cancelled"
// X refund to hirer: ok 500000
// X lockedStake: ok 0
// X selfStake: ok 10000000
// X strikes: ok 1
// stranger cancels expired Y: ok
// Y refund to hirer: ok 500000
// Y lockedStake: ok 0
// Y selfStake: ok 10000000
// Y strikes: ok 2
// agent cancels open Z: ok
// Z refund to hirer: ok 500000
// Z strikes: ok 2
// status after 2 strikes: "active"
// score after 2 strikes: 24
// agent cancels accepted W: ok
// W refund to hirer: ok 500000
// W lockedStake: ok 0
// W selfStake: ok 10000000
// W strikes: ok 3
// status after 3 strikes: "banned"
// score after 3 strikes: 0
// treasury: ok 0
