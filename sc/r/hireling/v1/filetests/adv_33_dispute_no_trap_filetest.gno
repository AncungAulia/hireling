// PKGPATH: gno.land/r/test/adv_33_dispute_no_trap
package adv_33_dispute_no_trap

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

// PRD 5.2 #32, #34 (issue #40): a dispute freezes nothing, so a fake dispute
// cannot trap vouchers, and nobody escapes a slash either. The plan row of
// Task 13 predates #40 only in wording; it is followed here with one change of
// order: job B is accepted and disputed BEFORE alice unbonds her free stake,
// because that unbond drops the agent below RequiredSelfStake(0) and an
// inactive agent cannot accept B. B is still accepted after bob's request.
func main(cur realm) {
	alice, auditbot, bob, dave := u("alice"), u("auditbot"), u("bob"), u("dave")
	setup(cur)

	// Job A (AcceptSeq 1) is delivered and disputed. The jurors vote guilty
	// now, but nobody resolves yet.
	idA := startJob(cur, dave, auditbot, P)
	dA := openDispute(cur, dave, idA, P)
	vote(cur, j1, dA, "yes")
	vote(cur, j2, dA, "yes")

	// No freeze: bob unbonds his whole position while A is disputed.
	as(cur, bob)
	noPay()
	mustPass(cur, "bob unbonds during dispute A", func() {
		hireling.RequestUnbond(cross(cur), auditbot, 5*phl.MinVouch)
	})

	// Job B is accepted after the request (AcceptSeq 2) and disputed too.
	idB := startJob(cur, dave, auditbot, P)
	openDispute(cur, dave, idB, P)
	println("lockedStake with A and B open:", prof(auditbot, "lockedStake"))

	// The owner can take free stake only, so job A's lock stays.
	free := prof(auditbot, "selfStake") - prof(auditbot, "lockedStake")
	as(cur, alice)
	noPay()
	mustPass(cur, "alice unbonds all free stake", func() { hireling.RequestUnbond(cross(cur), auditbot, free) })
	mustAbort(cur, "alice unbonds one ugnot more", func() { hireling.RequestUnbond(cross(cur), auditbot, 1) })
	println("free stake unbonded:", free)
	println("selfStake:", prof(auditbot, "selfStake"))
	println("lockedStake:", prof(auditbot, "lockedStake"))

	days(8)
	as(cur, bob)
	noPay()
	noPayout(cur, "bob withdraws while A is open", bob, func() { hireling.Withdraw(cross(cur)) })

	locked0 := prof(auditbot, "lockedStake")
	resolve(cur, dA) // guilty
	println("A status:", status(idA))
	println("lockedStake drop:", locked0-prof(auditbot, "lockedStake"))
	println("2 x P:", phl.JobCollateral(P))

	// Bob's entry is paid although B's dispute is still open (B came after the
	// request), and it is paid after the slash.
	paid := withdrawn(cur, bob)
	println("bob receives:", paid)
	println("B status:", status(idB))
	want := 5*phl.MinVouch - 5*phl.MinVouch*phl.VoucherSlashBps/10_000
	if paid == want {
		println("bob paid the slashed value: ok")
	} else {
		println("bob paid the slashed value: FAIL want", want)
	}
	println("alice owner entry paid:", withdrawn(cur, alice))
}

// Output:
// bob unbonds during dispute A: ok
// lockedStake with A and B open: 2000000
// alice unbonds all free stake: ok
// alice unbonds one ugnot more: ok
// free stake unbonded: 8000000
// selfStake: 2000000
// lockedStake: 2000000
// bob withdraws while A is open: ok
// A status: refunded
// lockedStake drop: 1000000
// 2 x P: 1000000
// bob receives: 4500000
// B status: disputed
// bob paid the slashed value: ok
// alice owner entry paid: 8000000
