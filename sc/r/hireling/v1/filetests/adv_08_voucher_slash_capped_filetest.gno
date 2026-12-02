// PKGPATH: gno.land/r/test/adv_08_voucher_slash_capped
package adv_08_voucher_slash_capped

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

// PRD 5.2 #30: the vouchers lose min(10% of both pools, 2 x price). Two runs
// with the same 7 x MinVouch vouched. The Treasury gains exactly the voucher
// drop plus (owner slash - juror pay).
func run(cur realm, label string, owner, agent address, amt int64) {
	dave := u("dave")
	id := startJob(cur, dave, agent, amt)
	d := openDispute(cur, dave, id, amt)
	vote(cur, j1, d, "yes")
	vote(cur, j2, d, "yes")

	active0 := prof(agent, "activeVouched")
	self0 := prof(agent, "selfStake")
	treasury0 := hireling.TreasuryBalance()
	resolve(cur, d)

	drop := active0 - prof(agent, "activeVouched")
	ownerSlash := self0 - prof(agent, "selfStake")
	jurorPay := withdrawn(cur, j1) + withdrawn(cur, j2)
	gain := hireling.TreasuryBalance() - treasury0

	want := active0 * phl.VoucherSlashBps / 10_000 // 10% of the pools
	if limit := phl.JobCollateral(amt); want > limit {
		want = limit
	}
	println(label, "pools before:", active0)
	println(label, "voucher drop:", drop)
	if drop == want {
		println(label, "drop == min(10%, 2 x price): ok")
	} else {
		println(label, "drop == min(10%, 2 x price): FAIL want", want)
	}
	println(label, "owner slash:", ownerSlash)
	println(label, "juror pay:", jurorPay)
	println(label, "treasury gain:", gain)
	if gain == drop+(ownerSlash-jurorPay) {
		println(label, "treasury == drop + (slash - pay): ok")
	} else {
		println(label, "treasury == drop + (slash - pay): FAIL")
	}
	println(label, "pools after:", prof(agent, "activeVouched"))
}

func main(cur realm) {
	alice := u("alice")
	setup(cur) // auditbot, owned by alice

	// Run 1: P = 5 x MinJobPrice. 10% of the pools is below 2 x P, so 10% binds.
	run(cur, "run1", alice, u("auditbot"), P)

	// Run 2: P = MinJobPrice. 2 x P is below 10% of the pools, so the cap binds.
	setupAgent(cur, alice, u("bot2"))
	activate(cur, u("bot2"))
	run(cur, "run2", alice, u("bot2"), phl.MinJobPrice)
}

// Output:
// run1 pools before: 7000000
// run1 voucher drop: 700000
// run1 drop == min(10%, 2 x price): ok
// run1 owner slash: 1000000
// run1 juror pay: 100000
// run1 treasury gain: 1600000
// run1 treasury == drop + (slash - pay): ok
// run1 pools after: 6300000
// run2 pools before: 7000000
// run2 voucher drop: 200000
// run2 drop == min(10%, 2 x price): ok
// run2 owner slash: 200000
// run2 juror pay: 100000
// run2 treasury gain: 300000
// run2 treasury == drop + (slash - pay): ok
// run2 pools after: 6800000
