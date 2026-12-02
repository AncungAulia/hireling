// PKGPATH: gno.land/r/test/adv_18_treasury_never_decreases
package adv_18_treasury_never_decreases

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

// last is the Treasury value at the previous step.
var last int64

// chk prints "<label>: ok" when the Treasury did not fall since the last step.
func chk(label string) {
	now := hireling.TreasuryBalance()
	if now >= last {
		println(label + ": ok")
	} else {
		println(label+": FAIL treasury fell from", last, "to", now)
	}
	last = now
}

// wd withdraws as who, then checks the Treasury.
func wd(cur realm, label string, who address) {
	as(cur, who)
	noPay()
	hireling.Withdraw(cross(cur))
	chk(label)
}

// hire has dave create a job for auditbot (price P) and checks the Treasury.
func hire(cur realm, label string) uint64 {
	as(cur, u("dave"))
	pay(P)
	id := hireling.CreateJob(cross(cur), u("auditbot"), "audit this contract, criteria: no reentrancy", 0)
	noPay()
	chk(label + " create")
	return id
}

func accept(cur realm, label string, id uint64) {
	as(cur, u("auditbot"))
	noPay()
	hireling.AcceptJob(cross(cur), id)
	chk(label + " accept")
}

func deliver(cur realm, label string, id uint64) {
	as(cur, u("auditbot"))
	noPay()
	hireling.Deliver(cross(cur), id, "result: report")
	chk(label + " deliver")
}

// delivered runs create, accept and deliver.
func delivered(cur realm, label string) uint64 {
	id := hire(cur, label)
	accept(cur, label, id)
	deliver(cur, label, id)
	return id
}

// dispute opens a dispute on job id as dave and checks the Treasury.
func dispute(cur realm, label string, id uint64) uint64 {
	d := openDispute(cur, u("dave"), id, P)
	chk(label + " open dispute")
	return d
}

func cast(cur realm, label string, juror address, d uint64, choice string) {
	vote(cur, juror, d, choice)
	chk(label + " vote")
}

func settle(cur realm, label string, d uint64) {
	resolve(cur, d)
	chk(label + " resolve")
}

// PRD 10 adv_18: no public function lowers the Treasury. It runs S0/S1 through
// every path that moves money and checks the Treasury after each call.
func main(cur realm) {
	alice, bob, carol, dave, mallory := u("alice"), u("bob"), u("carol"), u("dave"), u("mallory")
	auditbot := u("auditbot")

	// S0, checked after every call. The self-stake is 4 x the minimum, so the
	// guilty slash does not make the agent Inactive.
	as(cur, alice)
	pay(4 * phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), auditbot, "AuditBot", "audits code", "code,review")
	chk("register")
	as(cur, auditbot)
	noPay()
	hireling.AcceptRegistration(cross(cur), alice)
	chk("accept registration")
	as(cur, bob)
	pay(5 * phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	chk("vouch bob")
	as(cur, carol)
	pay(2 * phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	noPay()
	chk("vouch carol")
	days(3)
	as(cur, mallory)
	hireling.Activate(cross(cur), auditbot)
	chk("activate")

	// Approve.
	id := delivered(cur, "job1")
	as(cur, dave)
	hireling.Approve(cross(cur), id)
	chk("approve")

	// Guilty dispute.
	id = delivered(cur, "job2")
	d := dispute(cur, "guilty", id)
	cast(cur, "guilty", j1, d, "yes")
	cast(cur, "guilty", j2, d, "yes")
	settle(cur, "guilty", d)
	wd(cur, "guilty withdraw dave", dave)
	wd(cur, "guilty withdraw juror1", j1)
	wd(cur, "guilty withdraw juror2", j2)

	// Not guilty dispute.
	id = delivered(cur, "job3")
	d = dispute(cur, "not guilty", id)
	cast(cur, "not guilty", j1, d, "no")
	cast(cur, "not guilty", j2, d, "no")
	settle(cur, "not guilty", d)
	wd(cur, "not guilty withdraw alice", alice)
	wd(cur, "not guilty withdraw juror1", j1)
	wd(cur, "not guilty withdraw juror2", j2)

	// No verdict: one yes vote, then the vote window ends.
	id = delivered(cur, "job4")
	d = dispute(cur, "no verdict", id)
	cast(cur, "no verdict", j1, d, "yes")
	days(5)
	settle(cur, "no verdict", d)
	wd(cur, "no verdict withdraw dave", dave)
	wd(cur, "no verdict withdraw juror1", j1)

	// Cancel an open job (no strike), then an in-progress one (strike).
	id = hire(cur, "job5")
	as(cur, alice)
	noPay()
	hireling.CancelJob(cross(cur), id)
	chk("cancel open job")
	id = hire(cur, "job6")
	accept(cur, "job6", id)
	as(cur, alice)
	noPay()
	hireling.CancelJob(cross(cur), id)
	chk("cancel in-progress job")
	wd(cur, "cancel withdraw dave", dave)

	// Release after the dispute window.
	id = delivered(cur, "job7")
	days(3)
	as(cur, mallory)
	noPay()
	hireling.Release(cross(cur), id)
	chk("release")

	// Unbond and Withdraw for every party. No job is open, so no watermark waits.
	// Slashes and rewards moved the pool, so each voucher leaves with its whole
	// position: bob holds 5 of 7 shares, carol 2 of 7, and the value of a
	// position is floor(shares x pool / 7 shares).
	pool := prof(auditbot, "activeVouched")
	as(cur, bob)
	noPay()
	hireling.RequestUnbond(cross(cur), auditbot, pool*5/7)
	chk("bob request unbond")
	as(cur, carol)
	hireling.RequestUnbond(cross(cur), auditbot, pool*2/7)
	chk("carol request unbond")
	days(7)
	wd(cur, "withdraw bob", bob)
	wd(cur, "withdraw carol", carol)
	wd(cur, "withdraw alice", alice)
	wd(cur, "withdraw dave", dave)
	wd(cur, "withdraw juror1", j1)
	wd(cur, "withdraw juror2", j2)
	wd(cur, "withdraw juror3", j3)
	wd(cur, "withdraw auditbot", auditbot)
	wd(cur, "withdraw mallory", mallory)

	// Owner unbond: the stake falls below the requirement and the profile goes
	// Inactive; Withdraw pays after the delay; TopUpSelfStake reactivates.
	as(cur, alice)
	noPay()
	hireling.RequestUnbond(cross(cur), auditbot, prof(auditbot, "selfStake")) // all of it, no job is open
	chk("owner request unbond")
	days(7)
	wd(cur, "owner withdraw", alice)
	topUp(cur, alice, auditbot, phl.RequiredSelfStake(0))
	chk("top up self stake")

	// A new vouch and its Activate.
	as(cur, bob)
	pay(phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	noPay()
	chk("vouch again")
	days(3)
	as(cur, mallory)
	hireling.Activate(cross(cur), auditbot)
	chk("activate again")

	// Council change: queue and apply a new wallet.
	as(cur, j1)
	c := hireling.QueueCouncilChange(cross(cur), u("juror4"), true)
	chk("queue council change")
	days(3)
	as(cur, mallory)
	hireling.ApplyCouncilChange(cross(cur), c)
	chk("apply council change")

	println("final treasury:", hireling.TreasuryBalance())
}

// Output:
// register: ok
// accept registration: ok
// vouch bob: ok
// vouch carol: ok
// activate: ok
// job1 create: ok
// job1 accept: ok
// job1 deliver: ok
// approve: ok
// job2 create: ok
// job2 accept: ok
// job2 deliver: ok
// guilty open dispute: ok
// guilty vote: ok
// guilty vote: ok
// guilty resolve: ok
// guilty withdraw dave: ok
// guilty withdraw juror1: ok
// guilty withdraw juror2: ok
// job3 create: ok
// job3 accept: ok
// job3 deliver: ok
// not guilty open dispute: ok
// not guilty vote: ok
// not guilty vote: ok
// not guilty resolve: ok
// not guilty withdraw alice: ok
// not guilty withdraw juror1: ok
// not guilty withdraw juror2: ok
// job4 create: ok
// job4 accept: ok
// job4 deliver: ok
// no verdict open dispute: ok
// no verdict vote: ok
// no verdict resolve: ok
// no verdict withdraw dave: ok
// no verdict withdraw juror1: ok
// job5 create: ok
// cancel open job: ok
// job6 create: ok
// job6 accept: ok
// cancel in-progress job: ok
// cancel withdraw dave: ok
// job7 create: ok
// job7 accept: ok
// job7 deliver: ok
// release: ok
// bob request unbond: ok
// carol request unbond: ok
// withdraw bob: ok
// withdraw carol: ok
// withdraw alice: ok
// withdraw dave: ok
// withdraw juror1: ok
// withdraw juror2: ok
// withdraw juror3: ok
// withdraw auditbot: ok
// withdraw mallory: ok
// owner request unbond: ok
// owner withdraw: ok
// top up self stake: ok
// vouch again: ok
// activate again: ok
// queue council change: ok
// apply council change: ok
// final treasury: 1675000
