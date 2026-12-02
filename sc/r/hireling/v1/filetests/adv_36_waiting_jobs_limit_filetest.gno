// PKGPATH: gno.land/r/test/adv_36_waiting_jobs_limit
package adv_36_waiting_jobs_limit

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

	// create tries one more job as hirer and reports pass or abort.
	create := func(label string, hirer address, wantOK bool) uint64 {
		as(cur, hirer)
		pay(phl.MinJobPrice)
		var id uint64
		r := revive(func() { id = hireling.CreateJob(cross(cur), auditbot, "brief", 0) })
		noPay()
		s, isStr := r.(string)
		switch {
		case wantOK && r == nil:
			println(label+": ok", id)
		case !wantOK && isStr && len(s) > 10 && s[:10] == "hireling: ":
			println(label + ": ok")
		default:
			println(label+": FAIL", r)
		}
		return id
	}

	ids := []uint64{}
	for i := 0; i < phl.MaxWaitingJobs; i++ {
		hirer := dave
		if i%2 == 1 {
			hirer = mallory
		}
		ids = append(ids, create("create "+strconv.Itoa(i+1), hirer, true))
	}
	println("waiting jobs:", len(ids), "limit:", phl.MaxWaitingJobs)
	create("create beyond limit", dave, false)

	// Accepting a job frees a place.
	accept(cur, ids[0])
	extra1 := create("create after accept", dave, true)
	create("create beyond limit again", mallory, false)

	// Cancelling an open job frees a place.
	as(cur, auditbot)
	noPay()
	mustPass(cur, "agent cancels an open job", func() { hireling.CancelJob(cross(cur), ids[1]) })
	extra2 := create("create after cancel", dave, true)
	create("create beyond limit a third time", mallory, false)

	// Two days later every waiting job is past its accept deadline, but an
	// expired open job still counts until somebody cancels it.
	days(2)
	create("create with expired jobs", dave, false)
	as(cur, mallory)
	noPay()
	mustPass(cur, "stranger cancels an expired job", func() { hireling.CancelJob(cross(cur), ids[2]) })
	create("create after expired cancel", dave, true)
	create("create beyond limit a fourth time", mallory, false)
	println("accepted job:", jsonNum(hireling.JobJSON(ids[0]), "status"))
	println("extra jobs:", extra1, extra2)
}

// Output:
// create 1: ok 1
// create 2: ok 2
// create 3: ok 3
// create 4: ok 4
// create 5: ok 5
// create 6: ok 6
// create 7: ok 7
// create 8: ok 8
// create 9: ok 9
// create 10: ok 10
// create 11: ok 11
// create 12: ok 12
// create 13: ok 13
// create 14: ok 14
// create 15: ok 15
// create 16: ok 16
// create 17: ok 17
// create 18: ok 18
// create 19: ok 19
// create 20: ok 20
// waiting jobs: 20 limit: 20
// create beyond limit: ok
// create after accept: ok 21
// create beyond limit again: ok
// agent cancels an open job: ok
// create after cancel: ok 22
// create beyond limit a third time: ok
// create with expired jobs: ok
// stranger cancels an expired job: ok
// create after expired cancel: ok 23
// create beyond limit a fourth time: ok
// accepted job: "in_progress"
// extra jobs: 21 22
