// PKGPATH: gno.land/r/test/adv_22_related_juror_cannot_vote
package adv_22_related_juror_cannot_vote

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

// PRD 5.2 #12: the electorate is the council minus the agent, its owner, the
// hirer and anyone with stake in the agent. Council wallets only vote (#38,
// issue #57): a wallet that is already the voucher or the hirer may be added,
// but it cannot vouch, hire or register after it joins. So bob (voucher) and
// dave (hirer) act BEFORE their council change is queued. An owner cannot join
// the council at all, which is checked below. The council is j1, j2, j3
// (seeded) plus bob and dave, 5 members, added after the timelock. j2 is
// removed later, which does not touch the dispute that is already open.
func main(cur realm) {
	auditbot, bob, dave, mallory := u("auditbot"), u("bob"), u("dave"), u("mallory")
	setup(cur) // bob vouches here

	id := hire(cur, dave, auditbot, P) // dave hires here

	as(cur, j1)
	c1 := hireling.QueueCouncilChange(cross(cur), bob, true)
	c2 := hireling.QueueCouncilChange(cross(cur), dave, true)
	days(3)
	as(cur, mallory)
	noPay()
	hireling.ApplyCouncilChange(cross(cur), c1)
	hireling.ApplyCouncilChange(cross(cur), c2)
	println("council size: 5")

	// alice owns auditbot, so she has an owner record and cannot join (#59).
	as(cur, j1)
	mustAbort(cur, "owner joins the council", func() {
		hireling.QueueCouncilChange(cross(cur), u("alice"), true)
	})

	as(cur, auditbot)
	hireling.Deliver(cross(cur), id, "result: report")
	d := openDispute(cur, dave, id, P) // electorate: j1, j2, j3

	as(cur, bob)
	mustAbort(cur, "voucher on the council votes", func() { hireling.Vote(cross(cur), d, "yes", "") })
	as(cur, dave)
	mustAbort(cur, "hirer on the council votes", func() { hireling.Vote(cross(cur), d, "yes", "") })
	as(cur, j1)
	mustPass(cur, "unrelated juror votes", func() { hireling.Vote(cross(cur), d, "yes", "") })

	// A juror who vouches after the dispute opened keeps the seat but cannot
	// vote. A council member cannot vouch, so j2 leaves the council first. The
	// removal does not change the saved electorate.
	as(cur, j1)
	c3 := hireling.QueueCouncilChange(cross(cur), j2, false)
	days(3)
	as(cur, mallory)
	noPay()
	hireling.ApplyCouncilChange(cross(cur), c3)
	as(cur, j2)
	pay(phl.MinVouch)
	mustPass(cur, "juror2 vouches after the dispute opened", func() { hireling.Vouch(cross(cur), auditbot) })
	noPay()
	mustAbort(cur, "juror2 votes after vouching", func() { hireling.Vote(cross(cur), d, "yes", "") })

	// Three eligible jurors: two yes votes are a majority. With any related
	// member in the electorate they would not be.
	as(cur, j3)
	mustPass(cur, "juror3 votes", func() { hireling.Vote(cross(cur), d, "yes", "") })
	as(cur, mallory)
	mustPass(cur, "resolve with two of three eligible jurors", func() { hireling.Resolve(cross(cur), d) })
	println("job status:", status(id))
}

// Output:
// council size: 5
// owner joins the council: ok
// voucher on the council votes: ok
// hirer on the council votes: ok
// unrelated juror votes: ok
// juror2 vouches after the dispute opened: ok
// juror2 votes after vouching: ok
// juror3 votes: ok
// resolve with two of three eligible jurors: ok
// job status: refunded
