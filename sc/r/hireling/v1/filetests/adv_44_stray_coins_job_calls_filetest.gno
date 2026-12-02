// PKGPATH: gno.land/r/test/adv_44_stray_coins_job_calls
package adv_44_stray_coins_job_calls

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

// PRD 5.2 #33: every call that takes no payment rejects attached coins. Each
// call below is first sent with 1 ugnot attached and aborts, then sent without
// coins and succeeds, so the abort is caused by the coins alone.
func main(cur realm) {
	auditbot, bob, dave := u("auditbot"), u("bob"), u("dave")
	eve := u("eve")
	setup(cur)

	a := mkJob(cur, dave, auditbot, P, 0) // accepted, delivered, approved
	b := mkJob(cur, dave, auditbot, P, 0) // accepted, delivered, released
	c := mkJob(cur, dave, auditbot, P, 0) // cancelled while open
	d := mkJob(cur, dave, auditbot, P, 0) // accepted, delivered, disputed

	// AcceptJob.
	as(cur, auditbot)
	pay(1)
	mustAbort(cur, "AcceptJob with coins", func() { hireling.AcceptJob(cross(cur), a) })
	println("A status after the abort:", status(a))
	noPay()
	mustPass(cur, "AcceptJob without coins", func() { hireling.AcceptJob(cross(cur), a) })
	accept(cur, auditbot, b)
	accept(cur, auditbot, d)

	// Deliver.
	as(cur, auditbot)
	pay(1)
	mustAbort(cur, "Deliver with coins", func() { hireling.Deliver(cross(cur), a, "result: report") })
	println("A status after the abort:", status(a))
	noPay()
	mustPass(cur, "Deliver without coins", func() { hireling.Deliver(cross(cur), a, "result: report") })
	deliver(cur, auditbot, b)
	deliver(cur, auditbot, d)

	// Approve.
	as(cur, dave)
	pay(1)
	mustAbort(cur, "Approve with coins", func() { hireling.Approve(cross(cur), a) })
	println("A status after the abort:", status(a))
	noPay()
	mustPass(cur, "Approve without coins", func() { hireling.Approve(cross(cur), a) })

	// Vote and Resolve on the disputed job D. The juror votes are guilty.
	d1 := openDispute(cur, dave, d, P)
	as(cur, j1)
	pay(1)
	mustAbort(cur, "Vote with coins", func() { hireling.Vote(cross(cur), d1, "yes", "") })
	noPay()
	mustPass(cur, "Vote without coins", func() { hireling.Vote(cross(cur), d1, "yes", "") })
	vote(cur, j2, d1, "yes")
	as(cur, u("mallory"))
	pay(1)
	mustAbort(cur, "Resolve with coins", func() { hireling.Resolve(cross(cur), d1) })
	println("D status after the abort:", status(d))
	noPay()
	mustPass(cur, "Resolve without coins", func() { hireling.Resolve(cross(cur), d1) })
	println("D status:", status(d))

	// CancelJob on the open job C.
	as(cur, auditbot)
	pay(1)
	mustAbort(cur, "CancelJob with coins", func() { hireling.CancelJob(cross(cur), c) })
	println("C status after the abort:", status(c))
	noPay()
	mustPass(cur, "CancelJob without coins", func() { hireling.CancelJob(cross(cur), c) })
	println("C status:", status(c))

	// RequestUnbond: bob keeps 4 x MinVouch, which is above MinVouch.
	as(cur, bob)
	pay(1)
	mustAbort(cur, "RequestUnbond with coins", func() {
		hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	})
	noPay()
	mustPass(cur, "RequestUnbond without coins", func() {
		hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	})

	// QueueCouncilChange by the admin, ApplyCouncilChange by anyone.
	as(cur, j1)
	pay(1)
	mustAbort(cur, "QueueCouncilChange with coins", func() {
		hireling.QueueCouncilChange(cross(cur), eve, true)
	})
	noPay()
	var change uint64
	mustPass(cur, "QueueCouncilChange without coins", func() {
		change = hireling.QueueCouncilChange(cross(cur), eve, true)
	})

	// Three days later the timelock is over and job B reaches T.
	days(3)
	as(cur, u("mallory"))
	pay(1)
	mustAbort(cur, "ApplyCouncilChange with coins", func() {
		hireling.ApplyCouncilChange(cross(cur), change)
	})
	mustAbort(cur, "Release with coins", func() { hireling.Release(cross(cur), b) })
	println("B status after the abort:", status(b))
	noPay()
	mustPass(cur, "ApplyCouncilChange without coins", func() {
		hireling.ApplyCouncilChange(cross(cur), change)
	})
	mustPass(cur, "Release without coins", func() { hireling.Release(cross(cur), b) })
	println("B status:", status(b))
}

// Output:
// AcceptJob with coins: ok
// A status after the abort: open
// AcceptJob without coins: ok
// Deliver with coins: ok
// A status after the abort: in_progress
// Deliver without coins: ok
// Approve with coins: ok
// A status after the abort: delivered
// Approve without coins: ok
// Vote with coins: ok
// Vote without coins: ok
// Resolve with coins: ok
// D status after the abort: disputed
// Resolve without coins: ok
// D status: refunded
// CancelJob with coins: ok
// C status after the abort: open
// CancelJob without coins: ok
// C status: cancelled
// RequestUnbond with coins: ok
// RequestUnbond without coins: ok
// QueueCouncilChange with coins: ok
// QueueCouncilChange without coins: ok
// ApplyCouncilChange with coins: ok
// Release with coins: ok
// B status after the abort: delivered
// ApplyCouncilChange without coins: ok
// Release without coins: ok
// B status: completed
