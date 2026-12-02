// PKGPATH: gno.land/r/test/adv_50_guilty_keeps_other_job_lock
package adv_50_guilty_keeps_other_job_lock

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

// Wikan's review of #41. Rule 1: AcceptJob locks 2 x the price and lists the job
// in OpenJobIDs. Rule 2: a disputed job keeps its lock until Resolve. Rule 3:
// Resolve moves the stake and the pools in the same call, so a read right after
// it already shows the new numbers. Rule 4: a guilty verdict slashes only that
// job's lock; free stake and another job's lock stay as they were. The prices
// differ, so a slash of the wrong lock would show.
func main(cur realm) {
	auditbot, dave := u("auditbot"), u("dave")
	setup(cur)
	pa := 5 * phl.MinJobPrice
	pb := 3 * phl.MinJobPrice
	cap0 := prof(auditbot, "capacityLeft")

	// Rule 1: after the first AcceptJob.
	a := mkJob(cur, dave, auditbot, pa, 0)
	expect("lockedStake before AcceptJob", prof(auditbot, "lockedStake"), 0)
	accept(cur, auditbot, a)
	expect("lockedStake after the first AcceptJob", prof(auditbot, "lockedStake"), phl.JobCollateral(pa))
	println("OpenJobIDs after the first AcceptJob:", hireling.OpenJobIDs(auditbot) == strconv.FormatUint(a, 10))
	expect("capacityLeft after the first AcceptJob", prof(auditbot, "capacityLeft"), cap0-phl.JobCollateral(pa)/2)
	b := mkJob(cur, dave, auditbot, pb, 0)
	accept(cur, auditbot, b)
	expect("lockedStake with A and B", prof(auditbot, "lockedStake"), phl.JobCollateral(pa)+phl.JobCollateral(pb))
	println("OpenJobIDs with A and B:", hireling.OpenJobIDs(auditbot) == strconv.FormatUint(a, 10)+","+strconv.FormatUint(b, 10))

	// Rule 2: A is delivered and disputed. It leaves OpenJobIDs (it is not
	// open or in progress), but its lock stays until Resolve.
	deliver(cur, auditbot, a)
	d := openDispute(cur, dave, a, pa)
	println("A status:", status(a))
	println("OpenJobIDs while A is disputed:", hireling.OpenJobIDs(auditbot) == strconv.FormatUint(b, 10))
	expect("lockedStake while A is disputed", prof(auditbot, "lockedStake"), phl.JobCollateral(pa)+phl.JobCollateral(pb))
	vote(cur, j1, d, "yes")
	vote(cur, j2, d, "yes")
	expect("lockedStake with the verdict, before Resolve", prof(auditbot, "lockedStake"), phl.JobCollateral(pa)+phl.JobCollateral(pb))

	stake0 := prof(auditbot, "selfStake")
	free0 := stake0 - prof(auditbot, "lockedStake")
	active0 := prof(auditbot, "activeVouched")
	resolve(cur, d)

	// Rules 3 and 4: read right after Resolve, nothing else called.
	println("A status:", status(a))
	println("B status:", status(b))
	expect("selfStake dropped by A's lock", prof(auditbot, "selfStake"), stake0-phl.JobCollateral(pa))
	expect("lockedStake is B's lock only", prof(auditbot, "lockedStake"), phl.JobCollateral(pb))
	expect("free stake unchanged", prof(auditbot, "selfStake")-prof(auditbot, "lockedStake"), free0)
	// The slash took selfStake below RequiredSelfStake, so the agent is inactive and
	// its capacityLeft is 0 (interface: 0 for a profile that is not active).
	println("status after the slash:", pstat(auditbot))
	expect("capacityLeft of an inactive agent", prof(auditbot, "capacityLeft"), 0)
	voucherCut := active0 * phl.VoucherSlashBps / 10_000
	expect("activeVouched dropped by the voucher slash", prof(auditbot, "activeVouched"), active0-voucherCut)
	println("OpenJobIDs after Resolve:", hireling.OpenJobIDs(auditbot) == strconv.FormatUint(b, 10))

	// B is still in progress and settles on its own lock.
	deliver(cur, auditbot, b)
	approve(cur, dave, b)
	expect("lockedStake after B closes", prof(auditbot, "lockedStake"), 0)
	expect("selfStake after B closes", prof(auditbot, "selfStake"), stake0-phl.JobCollateral(pa))
}

// Output:
// lockedStake before AcceptJob: ok 0
// lockedStake after the first AcceptJob: ok 1000000
// OpenJobIDs after the first AcceptJob: true
// capacityLeft after the first AcceptJob: ok 4500000
// lockedStake with A and B: ok 1600000
// OpenJobIDs with A and B: true
// A status: disputed
// OpenJobIDs while A is disputed: true
// lockedStake while A is disputed: ok 1600000
// lockedStake with the verdict, before Resolve: ok 1600000
// A status: refunded
// B status: in_progress
// selfStake dropped by A's lock: ok 9000000
// lockedStake is B's lock only: ok 600000
// free stake unchanged: ok 8400000
// status after the slash: inactive
// capacityLeft of an inactive agent: ok 0
// activeVouched dropped by the voucher slash: ok 6300000
// OpenJobIDs after Resolve: true
// lockedStake after B closes: ok 0
// selfStake after B closes: ok 9000000
