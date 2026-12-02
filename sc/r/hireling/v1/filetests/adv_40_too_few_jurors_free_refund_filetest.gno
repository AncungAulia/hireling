// PKGPATH: gno.land/r/test/adv_40_too_few_jurors_free_refund
package adv_40_too_few_jurors_free_refund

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

// aborted runs fn and reports whether it aborted with a "hireling: " message.
func aborted(fn func()) bool {
	r := revive(fn)
	s, ok := r.(string)
	return ok && len(s) > 10 && s[:10] == "hireling: "
}

// ACCEPTED RISK (PRD 5.2 #38, accepted risk C10 and the fallback of 5.1): with
// fewer than MinVotes eligible jurors a dispute ends at once with a full
// refund and no slash. Council wallets only vote (#57): a council wallet cannot
// register, vouch or hire, and a new member must have no profile and no owner
// record. So the too-few-jurors case is reachable only when the admin adds
// wallets that ALREADY had roles (stake or jobs from before joining stay; the
// admin is trusted to add clean wallets), or removes jurors. Here bob (voucher)
// and dave (hirer) joined after acting, and j2 and j3 were removed, which leaves
// j1 as the only eligible juror. A hirer then opens a dispute and calls Resolve
// in the same block: the hirer keeps the delivered result AND gets the price
// and deposit back. This file records the CURRENT behaviour. It is not a bug
// report; if the behaviour changes on purpose, update the golden output.
//
// The last block checks the #57 guards. They hold only once #57 is merged, so
// the block prints a value instead of failing: "aborted=false" means the guard
// is absent. The golden output matches the tree WITHOUT #57; after #57 lands,
// the three aborted= lines become true.
func main(cur realm) {
	auditbot, bob, dave, mallory, alice := u("auditbot"), u("bob"), u("dave"), u("mallory"), u("alice")

	setup(cur) // alice owns auditbot, bob and carol vouch, all active

	// dave hires BEFORE he joins the council; the agent accepts and does not
	// deliver yet.
	id := hire(cur, dave, auditbot, P)

	self0 := prof(auditbot, "selfStake")
	active0 := prof(auditbot, "activeVouched")
	treasury0 := hireling.TreasuryBalance()

	as(cur, j1)
	c1 := hireling.QueueCouncilChange(cross(cur), bob, true)
	c2 := hireling.QueueCouncilChange(cross(cur), dave, true)
	c3 := hireling.QueueCouncilChange(cross(cur), j2, false)
	c4 := hireling.QueueCouncilChange(cross(cur), j3, false)
	days(3)
	as(cur, mallory)
	noPay()
	hireling.ApplyCouncilChange(cross(cur), c1)
	hireling.ApplyCouncilChange(cross(cur), c2)
	hireling.ApplyCouncilChange(cross(cur), c3)
	hireling.ApplyCouncilChange(cross(cur), c4)
	println("council: j1, bob, dave")

	as(cur, auditbot)
	hireling.Deliver(cross(cur), id, "result: report")
	d := openDispute(cur, dave, id, P)

	// The only eligible juror is j1: bob has stake and dave is the hirer.
	as(cur, j1)
	mustAbort(cur, "lone juror votes", func() { hireling.Vote(cross(cur), d, "yes", "") })
	as(cur, mallory)
	mustPass(cur, "resolve in the same block", func() { hireling.Resolve(cross(cur), d) })

	println("job status:", status(id))
	println("hirer refund (price + deposit):", withdrawn(cur, dave))
	println("expected refund:", P+phl.DisputeDeposit(P))
	println("strikes:", prof(auditbot, "strikes"))
	println("selfStake change:", prof(auditbot, "selfStake")-self0)
	println("lockedStake:", prof(auditbot, "lockedStake"))
	println("activeVouched change:", prof(auditbot, "activeVouched")-active0)
	println("treasury change:", hireling.TreasuryBalance()-treasury0)
	println("juror1 pay:", withdrawn(cur, j1))
	println("owner keeps no fee:", withdrawn(cur, alice))
	if strings.Contains(hireling.JobJSON(id), `"result":"result: report"`) {
		println("JobJSON still holds the result: ok")
	} else {
		println("JobJSON still holds the result: FAIL")
	}

	// Guards of #57. Each call would succeed on a tree without the guard.
	as(cur, dave)
	pay(P)
	hires := aborted(func() { hireling.CreateJob(cross(cur), auditbot, "audit this contract again", 0) })
	println("dave hires after joining: aborted=" + strconv.FormatBool(hires))
	as(cur, bob)
	pay(phl.MinVouch)
	vouches := aborted(func() { hireling.Vouch(cross(cur), auditbot) })
	println("bob vouches after joining: aborted=" + strconv.FormatBool(vouches))
	noPay()
	as(cur, j1)
	queues := aborted(func() { hireling.QueueCouncilChange(cross(cur), alice, true) })
	println("queue owner alice: aborted=" + strconv.FormatBool(queues))
}

// Output:
// council: j1, bob, dave
// lone juror votes: ok
// resolve in the same block: ok
// job status: refunded
// hirer refund (price + deposit): 600000
// expected refund: 600000
// strikes: 0
// selfStake change: 0
// lockedStake: 0
// activeVouched change: 0
// treasury change: 0
// juror1 pay: 0
// owner keeps no fee: 0
// JobJSON still holds the result: ok
// dave hires after joining: aborted=false
// bob vouches after joining: aborted=false
// queue owner alice: aborted=false
