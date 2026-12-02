// PKGPATH: gno.land/r/test/adv_25_stake_not_reused
package adv_25_stake_not_reused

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
	alice, auditbot, dave, mallory := u("alice"), u("auditbot"), u("dave"), u("mallory")
	setup(cur)

	// Self-stake is 2 x P. Two jobs at P can be created (CreateJob locks
	// nothing), but one deposit backs one job.
	p := phl.RequiredSelfStake(0) / phl.SlashJobMultiplier
	j1 := mkJob(cur, dave, p)
	j2 := mkJob(cur, mallory, p)
	expect("lockedStake after creates", jnum(prof(), "lockedStake"), 0)

	as(cur, auditbot)
	noPay()
	mustPass(cur, "accept first job", func() { hireling.AcceptJob(cross(cur), j1) })
	expect("lockedStake after first accept", jnum(prof(), "lockedStake"), phl.JobCollateral(p))
	mustAbort(cur, "accept second job", func() { hireling.AcceptJob(cross(cur), j2) })
	expect("lockedStake after second accept", jnum(prof(), "lockedStake"), phl.JobCollateral(p))
	println("second job status:", jsonNum(hireling.JobJSON(j2), "status"))

	// An Inactive agent cannot accept: finish job 1, then the owner takes 1
	// ugnot out, which drops self-stake below the requirement.
	deliver(cur, j1)
	as(cur, dave)
	noPay()
	hireling.Approve(cross(cur), j1)
	as(cur, alice)
	noPay()
	hireling.RequestUnbond(cross(cur), auditbot, 1)
	println("status after unbond:", jsonNum(prof(), "status"))
	as(cur, auditbot)
	noPay()
	mustAbort(cur, "inactive agent accepts", func() { hireling.AcceptJob(cross(cur), j2) })

	// Top up: Active again. A fresh small job is created and kept waiting.
	as(cur, alice)
	pay(1)
	hireling.TopUpSelfStake(cross(cur), auditbot)
	println("status after top-up:", jsonNum(prof(), "status"))
	waiting := mkJob(cur, dave, p)

	// Three accepted-and-cancelled jobs (3 strikes, #45) ban the agent.
	for i := 0; i < phl.StrikeLimit; i++ {
		id := mkJob(cur, dave, phl.MinJobPrice)
		accept(cur, id)
		as(cur, auditbot)
		noPay()
		hireling.CancelJob(cross(cur), id)
	}
	println("status after strikes:", jsonNum(prof(), "status"))
	println("strikes:", jnum(prof(), "strikes"))
	as(cur, auditbot)
	noPay()
	mustAbort(cur, "banned agent accepts", func() { hireling.AcceptJob(cross(cur), waiting) })
	println("waiting job status:", jsonNum(hireling.JobJSON(waiting), "status"))
}

// Output:
// lockedStake after creates: ok 0
// accept first job: ok
// lockedStake after first accept: ok 10000000
// accept second job: ok
// lockedStake after second accept: ok 10000000
// second job status: "open"
// status after unbond: "inactive"
// inactive agent accepts: ok
// status after top-up: "active"
// status after strikes: "banned"
// strikes: 3
// banned agent accepts: ok
// waiting job status: "open"
