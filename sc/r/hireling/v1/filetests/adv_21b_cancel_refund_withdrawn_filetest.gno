// PKGPATH: gno.land/r/test/adv_21b_cancel_refund_withdrawn
package adv_21b_cancel_refund_withdrawn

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

var _ = strings.Contains
var _ = strconv.Itoa

// The council is seeded at init with these three addresses. j1 is also the
// council admin (the team deployer). Filetests act as them with as().
const (
	j1 = address("g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj") // admin and juror 1
	j2 = address("g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d") // juror 2
	j3 = address("g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes") // juror 3
)

// P is the standard job price. 10% of the 7 x MinVouch that bob and carol
// vouch is below JobCollateral(P), so the 10% limit binds.
const P = 5 * phl.MinJobPrice

// num reads the integer value of key from a JSON object string.
func num(js, key string) int64 {
	k := `"` + key + `":`
	i := strings.Index(js, k)
	if i < 0 {
		panic("missing key " + key)
	}
	rest := js[i+len(k):]
	end := 0
	for end < len(rest) && ((rest[end] >= '0' && rest[end] <= '9') || rest[end] == '-') {
		end++
	}
	n, err := strconv.ParseInt(rest[:end], 10, 64)
	if err != nil {
		panic("bad number for " + key)
	}
	return n
}

func prof(a address, key string) int64 { return num(hireling.ProfileJSON(a), key) }

// status returns the status string of job id.
func status(id uint64) string {
	js := hireling.JobJSON(id)
	k := `"status":"`
	i := strings.Index(js, k)
	rest := js[i+len(k):]
	return rest[:strings.Index(rest, `"`)]
}

// setupAgent is S0 steps 1 and 2 without the warm-up: owner registers agent
// with RequiredSelfStake(0), the agent accepts, bob vouches 5 x MinVouch and
// carol 2 x MinVouch (both still in warm-up).
func setupAgent(cur realm, owner, agent address) {
	bob, carol := u("bob"), u("carol")
	as(cur, owner)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), agent, "AuditBot", "audits code", "code,review")
	as(cur, agent)
	noPay()
	hireling.AcceptRegistration(cross(cur), owner)
	as(cur, bob)
	pay(5 * phl.MinVouch)
	hireling.Vouch(cross(cur), agent)
	as(cur, carol)
	pay(2 * phl.MinVouch)
	hireling.Vouch(cross(cur), agent)
	noPay()
}

// activate waits out the warm-up and moves the vouches to the active pool.
func activate(cur realm, agent address) {
	days(3)
	as(cur, u("mallory"))
	noPay()
	hireling.Activate(cross(cur), agent)
}

// setup is S0: alice owns auditbot, bob and carol vouch and are active.
func setup(cur realm) {
	setupAgent(cur, u("alice"), u("auditbot"))
	activate(cur, u("auditbot"))
}

// startJob is S1: hirer creates a job at amt, the agent accepts and delivers.
func startJob(cur realm, hirer, agent address, amt int64) uint64 {
	as(cur, hirer)
	pay(amt)
	id := hireling.CreateJob(cross(cur), agent, "audit this contract, criteria: no reentrancy", 0)
	as(cur, agent)
	noPay()
	hireling.AcceptJob(cross(cur), id)
	hireling.Deliver(cross(cur), id, "result: report")
	return id
}

// openDispute sends exactly DisputeDeposit(amt) as the hirer.
func openDispute(cur realm, hirer address, id uint64, amt int64) uint64 {
	as(cur, hirer)
	pay(phl.DisputeDeposit(amt))
	d := hireling.OpenDispute(cross(cur), id, "the report does not match the brief")
	noPay()
	return d
}

func vote(cur realm, juror address, d uint64, choice string) {
	as(cur, juror)
	noPay()
	hireling.Vote(cross(cur), d, choice, "")
}

// resolve is called by mallory: anyone can settle a dispute.
func resolve(cur realm, d uint64) {
	as(cur, u("mallory"))
	noPay()
	hireling.Resolve(cross(cur), d)
}

// withdrawn calls Withdraw as who and returns the ugnot received.
func withdrawn(cur realm, who address) int64 {
	as(cur, who)
	noPay()
	before := bal(who)
	hireling.Withdraw(cross(cur))
	return bal(who) - before
}

// topUp adds amt to the self-stake of agent, as its owner.
func topUp(cur realm, owner, agent address, amt int64) {
	as(cur, owner)
	pay(amt)
	hireling.TopUpSelfStake(cross(cur), agent)
	noPay()
}

// hire is S1 without the delivery: the hirer creates a job at amt and the
// agent accepts it.
func hire(cur realm, hirer, agent address, amt int64) uint64 {
	as(cur, hirer)
	pay(amt)
	id := hireling.CreateJob(cross(cur), agent, "audit this contract, criteria: no reentrancy", 0)
	as(cur, agent)
	noPay()
	hireling.AcceptJob(cross(cur), id)
	return id
}

// expect prints "<label>: ok <got>" when got == want, else the mismatch.
func expect(label string, got, want int64) {
	if got == want {
		println(label+": ok", got)
		return
	}
	println(label+": FAIL got", got, "want", want)
}

// jstr returns the string value of key in a JSON object string.
func jstr(js, key string) string {
	k := `"` + key + `":"`
	i := strings.Index(js, k)
	if i < 0 {
		return "missing"
	}
	rest := js[i+len(k):]
	return rest[:strings.Index(rest, `"`)]
}

// pstat returns the status string of the profile at a.
func pstat(a address) string { return jstr(hireling.ProfileJSON(a), "status") }

// mkJob has hirer create a job for agent at price with the given work
// deadline in days.
func mkJob(cur realm, hirer, agent address, price int64, deadlineDays int) uint64 {
	as(cur, hirer)
	pay(price)
	id := hireling.CreateJob(cross(cur), agent, "audit this contract, criteria: no reentrancy", deadlineDays)
	noPay()
	return id
}

// accept has agent accept job id; deliver has it deliver.
func accept(cur realm, agent address, id uint64) {
	as(cur, agent)
	noPay()
	hireling.AcceptJob(cross(cur), id)
}

func deliver(cur realm, agent address, id uint64) {
	as(cur, agent)
	noPay()
	hireling.Deliver(cross(cur), id, "result: report")
}

// approve has the hirer approve job id.
func approve(cur realm, hirer address, id uint64) {
	as(cur, hirer)
	noPay()
	hireling.Approve(cross(cur), id)
}

// Interface (CancelJob): the agent or its owner can cancel before Deliver,
// anyone else only from the deadline. adv_21 and adv_38 use a stranger and the
// agent key; here the early caller is the owner (alice). The refund goes to the
// pull ledger, so dave's balance only moves with Withdraw, and cancelling an
// accepted job is one strike (#45) while an open one is none.
func main(cur realm) {
	alice, auditbot, dave, mallory := u("alice"), u("auditbot"), u("dave"), u("mallory")
	setup(cur)

	// X is open: nobody but the agent and its owner may cancel it on day 0.
	x := mkJob(cur, dave, auditbot, P, 0)
	as(cur, dave)
	noPay()
	mustAbort(cur, "hirer cancels open job early", func() { hireling.CancelJob(cross(cur), x) })
	as(cur, mallory)
	mustAbort(cur, "stranger cancels open job early", func() { hireling.CancelJob(cross(cur), x) })
	as(cur, alice)
	before := bal(dave)
	mustPass(cur, "owner cancels open job early", func() { hireling.CancelJob(cross(cur), x) })
	expect("dave balance right after the cancel", bal(dave)-before, 0)
	println("X status:", status(x))
	expect("strikes after open cancel", prof(auditbot, "strikes"), 0)
	expect("dave withdraws X", withdrawn(cur, dave), P)

	// Y is accepted: the owner cancels on day 1, long before the deadline.
	y := mkJob(cur, dave, auditbot, P, 0)
	accept(cur, auditbot, y)
	expect("lockedStake while Y runs", prof(auditbot, "lockedStake"), phl.JobCollateral(P))
	days(1)
	as(cur, dave)
	mustAbort(cur, "hirer cancels accepted job early", func() { hireling.CancelJob(cross(cur), y) })
	as(cur, mallory)
	mustAbort(cur, "stranger cancels accepted job early", func() { hireling.CancelJob(cross(cur), y) })
	as(cur, alice)
	before = bal(dave)
	mustPass(cur, "owner cancels accepted job early", func() { hireling.CancelJob(cross(cur), y) })
	expect("dave balance right after the cancel", bal(dave)-before, 0)
	println("Y status:", status(y))
	expect("strikes after accepted cancel", prof(auditbot, "strikes"), 1)
	expect("lockedStake after cancel", prof(auditbot, "lockedStake"), 0)
	expect("selfStake after cancel", prof(auditbot, "selfStake"), phl.RequiredSelfStake(0))
	println("status after one strike:", pstat(auditbot))
	expect("dave withdraws Y", withdrawn(cur, dave), P)
	expect("dave withdraws again", withdrawn(cur, dave), 0)

	// A delivered job cannot be cancelled by anyone, the owner included.
	z := mkJob(cur, dave, auditbot, P, 0)
	accept(cur, auditbot, z)
	deliver(cur, auditbot, z)
	as(cur, alice)
	mustAbort(cur, "owner cancels a delivered job", func() { hireling.CancelJob(cross(cur), z) })
	println("Z status:", status(z))
	expect("strikes after the abort", prof(auditbot, "strikes"), 1)
}

// Output:
// hirer cancels open job early: ok
// stranger cancels open job early: ok
// owner cancels open job early: ok
// dave balance right after the cancel: ok 0
// X status: cancelled
// strikes after open cancel: ok 0
// dave withdraws X: ok 500000
// lockedStake while Y runs: ok 1000000
// hirer cancels accepted job early: ok
// stranger cancels accepted job early: ok
// owner cancels accepted job early: ok
// dave balance right after the cancel: ok 0
// Y status: cancelled
// strikes after accepted cancel: ok 1
// lockedStake after cancel: ok 0
// selfStake after cancel: ok 10000000
// status after one strike: active
// dave withdraws Y: ok 500000
// dave withdraws again: ok 0
// owner cancels a delivered job: ok
// Z status: delivered
// strikes after the abort: ok 1
