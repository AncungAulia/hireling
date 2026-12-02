// PKGPATH: gno.land/r/test/adv_51_council_change_rechecked_at_apply
package adv_51_council_change_rechecked_at_apply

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

// Interface (council): an added member must have no profile and no owner record,
// and ApplyCouncilChange re-checks it, because another change or a registration
// may have happened since the change was queued. Membership is observed through
// CreateJob: a council wallet cannot hire, any other wallet can.
func main(cur realm) {
	auditbot, dave, eve, frank, grace, heidi, mallory := u("auditbot"), u("dave"), u("eve"), u("frank"), u("grace"), u("heidi"), u("mallory")
	setup(cur) // alice owns auditbot and has an owner record

	as(cur, dave)
	pay(phl.MinSelfStake)
	hireling.RegisterMember(cross(cur), "Dave", "a member")
	noPay()

	// Queue time: wallets with a role and no-op changes are rejected.
	as(cur, j1)
	mustAbort(cur, "queue an agent profile", func() { hireling.QueueCouncilChange(cross(cur), auditbot, true) })
	mustAbort(cur, "queue a member profile", func() { hireling.QueueCouncilChange(cross(cur), dave, true) })
	mustAbort(cur, "queue an owner record", func() { hireling.QueueCouncilChange(cross(cur), u("alice"), true) })
	mustAbort(cur, "queue a current member", func() { hireling.QueueCouncilChange(cross(cur), j3, true) })
	mustAbort(cur, "queue removal of a non-member", func() { hireling.QueueCouncilChange(cross(cur), frank, false) })

	// Clean wallets are queued. frank and grace take a role before the timelock
	// ends, which is allowed because they are not council wallets yet.
	fc := hireling.QueueCouncilChange(cross(cur), frank, true)
	gc := hireling.QueueCouncilChange(cross(cur), grace, true)
	hc := hireling.QueueCouncilChange(cross(cur), heidi, true)
	rc1 := hireling.QueueCouncilChange(cross(cur), j3, false)
	rc2 := hireling.QueueCouncilChange(cross(cur), j3, false) // same removal twice
	ec1 := hireling.QueueCouncilChange(cross(cur), eve, true)
	ec2 := hireling.QueueCouncilChange(cross(cur), eve, true) // same addition twice
	as(cur, frank)
	pay(phl.MinSelfStake)
	mustPass(cur, "frank registers as a member while queued", func() {
		hireling.RegisterMember(cross(cur), "Frank", "a member")
	})
	as(cur, grace)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), u("gracebot"), "GraceBot", "a bot", "code")
	as(cur, u("gracebot"))
	noPay()
	mustPass(cur, "grace owns an agent while queued", func() {
		hireling.AcceptRegistration(cross(cur), grace)
	})

	days(3)
	as(cur, mallory)
	noPay()
	mustAbort(cur, "apply: frank has a profile now", func() { hireling.ApplyCouncilChange(cross(cur), fc) })
	mustAbort(cur, "apply: grace has an owner record now", func() { hireling.ApplyCouncilChange(cross(cur), gc) })
	mustPass(cur, "apply: heidi is still clean", func() { hireling.ApplyCouncilChange(cross(cur), hc) })
	mustPass(cur, "apply: remove juror3", func() { hireling.ApplyCouncilChange(cross(cur), rc1) })
	mustAbort(cur, "apply: remove juror3 again", func() { hireling.ApplyCouncilChange(cross(cur), rc2) })
	mustPass(cur, "apply: add eve", func() { hireling.ApplyCouncilChange(cross(cur), ec1) })
	mustAbort(cur, "apply: add eve again", func() { hireling.ApplyCouncilChange(cross(cur), ec2) })

	// Who is on the council now: heidi and eve yes, frank and grace no, j3 no.
	as(cur, heidi)
	pay(P)
	mustAbort(cur, "heidi hires", func() {
		hireling.CreateJob(cross(cur), auditbot, "audit this contract, criteria: no reentrancy", 0)
	})
	as(cur, eve)
	pay(P)
	mustAbort(cur, "eve hires", func() {
		hireling.CreateJob(cross(cur), auditbot, "audit this contract, criteria: no reentrancy", 0)
	})
	hire1 := func(label string, who address) {
		as(cur, who)
		pay(P)
		mustPass(cur, label, func() {
			hireling.CreateJob(cross(cur), auditbot, "audit this contract, criteria: no reentrancy", 0)
		})
	}
	hire1("frank hires", frank)
	hire1("grace hires", grace)
	hire1("removed juror3 hires", j3)
	noPay()
	println("jobs:", hireling.OpenJobIDs(auditbot))
}

// Output:
// queue an agent profile: ok
// queue a member profile: ok
// queue an owner record: ok
// queue a current member: ok
// queue removal of a non-member: ok
// frank registers as a member while queued: ok
// grace owns an agent while queued: ok
// apply: frank has a profile now: ok
// apply: grace has an owner record now: ok
// apply: heidi is still clean: ok
// apply: remove juror3: ok
// apply: remove juror3 again: ok
// apply: add eve: ok
// apply: add eve again: ok
// heidi hires: ok
// eve hires: ok
// frank hires: ok
// grace hires: ok
// removed juror3 hires: ok
// jobs: 1,2,3
