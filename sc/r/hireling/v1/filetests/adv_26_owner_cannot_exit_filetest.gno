// PKGPATH: gno.land/r/test/adv_26_owner_cannot_exit
package adv_26_owner_cannot_exit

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
	alice, auditbot, dave := u("alice"), u("auditbot"), u("dave")
	setup(cur)

	// Self-stake is exactly 2 x P, so one accepted job locks all of it.
	p := phl.RequiredSelfStake(0) / phl.SlashJobMultiplier
	id := mkJob(cur, dave, p)
	accept(cur, id)
	expect("selfStake", jnum(prof(), "selfStake"), phl.JobCollateral(p))
	expect("lockedStake", jnum(prof(), "lockedStake"), phl.JobCollateral(p))
	expect("capacityLeft", jnum(prof(), "capacityLeft"), 0)

	// The owner has no free stake: even 1 ugnot cannot leave.
	as(cur, alice)
	noPay()
	mustAbort(cur, "owner unbonds locked stake", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 1)
	})
	expect("selfStake after abort", jnum(prof(), "selfStake"), phl.JobCollateral(p))

	// The hirer approves: the lock is released and 1 ugnot becomes free.
	deliver(cur, id)
	as(cur, dave)
	noPay()
	hireling.Approve(cross(cur), id)
	expect("lockedStake after approve", jnum(prof(), "lockedStake"), 0)

	as(cur, alice)
	noPay()
	mustPass(cur, "owner unbonds free stake", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 1)
	})
	println("selfStake after unbond:", jnum(prof(), "selfStake"))
	println("required:", phl.RequiredSelfStake(0))
	println("status:", jsonNum(prof(), "status"))
	println("capacityLeft:", jnum(prof(), "capacityLeft"))
}

// Output:
// selfStake: ok 10000000
// lockedStake: ok 10000000
// capacityLeft: ok 0
// owner unbonds locked stake: ok
// selfStake after abort: ok 10000000
// lockedStake after approve: ok 0
// owner unbonds free stake: ok
// selfStake after unbond: 9999999
// required: 10000000
// status: "inactive"
// capacityLeft: 0
