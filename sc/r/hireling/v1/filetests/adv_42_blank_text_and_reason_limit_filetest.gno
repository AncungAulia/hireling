// PKGPATH: gno.land/r/test/adv_42_blank_text_and_reason_limit
package adv_42_blank_text_and_reason_limit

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

// blanks are the texts that must count as empty: nothing, or only whitespace.
var blanks = []string{"", " ", "   ", "\t", "\n", " \t\r\n "}

// Interface "Jobs": the brief, result and evidence cannot be empty or contain
// only whitespace, and each has an upper limit in bytes. A vote reason may be
// empty and has at most MaxDesc bytes (bytes, not characters).
func main(cur realm) {
	auditbot, dave := u("auditbot"), u("dave")
	setup(cur)

	// Brief: blank aborts, MaxBrief bytes passes, one byte more aborts.
	for _, b := range blanks {
		bad := b
		as(cur, dave)
		pay(P)
		mustAbort(cur, "blank brief "+strconv.Quote(bad), func() {
			hireling.CreateJob(cross(cur), auditbot, bad, 0)
		})
	}
	as(cur, dave)
	pay(P)
	mustAbort(cur, "brief MaxBrief + 1 bytes", func() {
		hireling.CreateJob(cross(cur), auditbot, strings.Repeat("b", phl.MaxBrief+1), 0)
	})
	noPay()
	println("jobs after aborts:", len(hireling.OpenJobIDs(auditbot)))
	pay(P)
	var id uint64
	mustPass(cur, "brief MaxBrief bytes", func() {
		id = hireling.CreateJob(cross(cur), auditbot, strings.Repeat("b", phl.MaxBrief), 0)
	})
	noPay()

	// Result: blank aborts and leaves the job in progress.
	accept(cur, auditbot, id)
	for _, b := range blanks {
		bad := b
		mustAbort(cur, "blank result "+strconv.Quote(bad), func() {
			hireling.Deliver(cross(cur), id, bad)
		})
	}
	mustAbort(cur, "result MaxResult + 1 bytes", func() {
		hireling.Deliver(cross(cur), id, strings.Repeat("r", phl.MaxResult+1))
	})
	println("status after aborts:", status(id))
	mustPass(cur, "result MaxResult bytes", func() {
		hireling.Deliver(cross(cur), id, strings.Repeat("r", phl.MaxResult))
	})
	println("status after deliver:", status(id))

	// Evidence: blank aborts and the job stays delivered, still disputable.
	for _, b := range blanks {
		bad := b
		as(cur, dave)
		pay(phl.DisputeDeposit(P))
		mustAbort(cur, "blank evidence "+strconv.Quote(bad), func() {
			hireling.OpenDispute(cross(cur), id, bad)
		})
	}
	mustAbort(cur, "evidence MaxEvidence + 1 bytes", func() {
		hireling.OpenDispute(cross(cur), id, strings.Repeat("e", phl.MaxEvidence+1))
	})
	println("status after aborts:", status(id))
	var d uint64
	mustPass(cur, "evidence MaxEvidence bytes", func() {
		d = hireling.OpenDispute(cross(cur), id, strings.Repeat("e", phl.MaxEvidence))
	})
	noPay()
	println("status after dispute:", status(id))

	// Vote reason: MaxDesc bytes passes, one more aborts, empty passes. The
	// accent takes 2 bytes, so 141 of them are 141 characters and 282 bytes.
	long := strings.Repeat("a", phl.MaxDesc+1)
	accents := strings.Repeat("é", phl.MaxDesc/2+1)
	as(cur, j1)
	mustAbort(cur, "reason MaxDesc + 1 bytes", func() { hireling.Vote(cross(cur), d, "no", long) })
	mustAbort(cur, "reason of MaxDesc/2 + 1 two-byte characters", func() {
		hireling.Vote(cross(cur), d, "no", accents)
	})
	mustPass(cur, "reason MaxDesc bytes", func() {
		hireling.Vote(cross(cur), d, "no", strings.Repeat("a", phl.MaxDesc))
	})
	as(cur, j2)
	mustPass(cur, "empty reason", func() { hireling.Vote(cross(cur), d, "abstain", "") })
	as(cur, j3)
	mustAbort(cur, "reason MaxDesc + 1 bytes again", func() { hireling.Vote(cross(cur), d, "yes", long) })
	mustPass(cur, "reason of MaxDesc/2 two-byte characters", func() {
		hireling.Vote(cross(cur), d, "yes", strings.Repeat("é", phl.MaxDesc/2))
	})
	println("status after votes:", status(id))
}

// Output:
// blank brief "": ok
// blank brief " ": ok
// blank brief "   ": ok
// blank brief "\t": ok
// blank brief "\n": ok
// blank brief " \t\r\n ": ok
// brief MaxBrief + 1 bytes: ok
// jobs after aborts: 0
// brief MaxBrief bytes: ok
// blank result "": ok
// blank result " ": ok
// blank result "   ": ok
// blank result "\t": ok
// blank result "\n": ok
// blank result " \t\r\n ": ok
// result MaxResult + 1 bytes: ok
// status after aborts: in_progress
// result MaxResult bytes: ok
// status after deliver: delivered
// blank evidence "": ok
// blank evidence " ": ok
// blank evidence "   ": ok
// blank evidence "\t": ok
// blank evidence "\n": ok
// blank evidence " \t\r\n ": ok
// evidence MaxEvidence + 1 bytes: ok
// status after aborts: delivered
// evidence MaxEvidence bytes: ok
// status after dispute: disputed
// reason MaxDesc + 1 bytes: ok
// reason of MaxDesc/2 + 1 two-byte characters: ok
// reason MaxDesc bytes: ok
// empty reason: ok
// reason MaxDesc + 1 bytes again: ok
// reason of MaxDesc/2 two-byte characters: ok
// status after votes: disputed
