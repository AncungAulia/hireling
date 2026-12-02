// PKGPATH: gno.land/r/test/adv_23_warmup_vouch_slashable
package adv_23_warmup_vouch_slashable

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
	setupWarmup(cur) // vouches are placed, the warm-up has not passed

	// No score from a warm-up vouch: only the self-stake counts.
	want := phl.TrustScore(phl.RequiredSelfStake(0), 0, 0)
	expect("score without active vouches", hireling.TrustScore(auditbot), want)
	expect("activeVouched", jnum(prof(), "activeVouched"), 0)
	expect("diverseVouchers", jnum(prof(), "diverseVouchers"), 0)
	as(cur, alice)
	noPay()
	hireling.Activate(cross(cur), auditbot) // too early: nothing moves
	expect("activeVouched after early Activate", jnum(prof(), "activeVouched"), 0)

	// No fee for a warm-up vouch: a job approved now pays vouchers nothing.
	price := 5 * phl.MinJobPrice
	_, voucherShare, treasuryShare := phl.SplitFee(price)
	id := mkJob(cur, dave, price)
	accept(cur, id)
	deliver(cur, id)
	as(cur, dave)
	noPay()
	hireling.Approve(cross(cur), id)
	println("job status:", jsonNum(hireling.JobJSON(id), "status"))
	println("voucher share:", voucherShare)
	expect("treasury got both shares", hireling.TreasuryBalance(), voucherShare+treasuryShare)
	expect("bob reward", withdrawDelta(cur, bob), 0)
	expect("carol reward", withdrawDelta(cur, carol), 0)

	// Warm-up ends after the job: the fee is not paid retroactively.
	days(3)
	as(cur, alice)
	noPay()
	hireling.Activate(cross(cur), auditbot)
	expect("activeVouched after Activate", jnum(prof(), "activeVouched"), 7*phl.MinVouch)
	expect("bob late reward", withdrawDelta(cur, bob), 0)
	expect("carol late reward", withdrawDelta(cur, carol), 0)
	expect("treasury unchanged", hireling.TreasuryBalance(), voucherShare+treasuryShare)
}

// Output:
// score without active vouches: ok 31
// activeVouched: ok 0
// diverseVouchers: ok 0
// activeVouched after early Activate: ok 0
// job status: "completed"
// voucher share: 75000
// treasury got both shares: ok 100000
// bob reward: ok 0
// carol reward: ok 0
// activeVouched after Activate: ok 7000000
// bob late reward: ok 0
// carol late reward: ok 0
// treasury unchanged: ok 100000
