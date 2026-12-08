// PKGPATH: gno.land/r/test/adv_46_solvency
package adv_46_solvency

// SolvencyJSON (#101) after every step of a full flow: held must equal the
// realm's bank balance, and owed must never be above held. Each line prints
// the gap held - owed, so a change in it shows up in the golden output.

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

const day = 17280 // heights per day at 5 s per height

var hrl = chain.PackageAddress("gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1")

const (
	j1 = address("g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj") // admin and juror 1
	j2 = address("g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d") // juror 2
	j3 = address("g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes") // juror 3
)

const P = 5 * phl.MinJobPrice

func as(cur realm, a address) { testing.SetRealm(testing.NewUserRealm(a)) }
func noPay()                  { testing.SetOriginSend(chain.NewCoins()) }
func pay(amt int64) {
	c := chain.NewCoins(chain.NewCoin("ugnot", amt))
	testing.IssueCoins(hrl, c)
	testing.SetOriginSend(c)
}
func days(n int)            { testing.SkipHeights(int64(n * day)) }
func bal(a address) int64   { return banker.NewReadonlyBanker().GetCoin(a, "ugnot") }
func u(name string) address { return testutils.TestAddress(name) }

func num(js, key string) int64 {
	k := `"` + key + `":`
	i := strings.Index(js, k)
	if i < 0 {
		return -1
	}
	rest := js[i+len(k):]
	end := 0
	for end < len(rest) && ((rest[end] >= '0' && rest[end] <= '9') || rest[end] == '-') {
		end++
	}
	n, err := strconv.ParseInt(rest[:end], 10, 64)
	if err != nil {
		return -1
	}
	return n
}

// check prints "<label>: ok gap=<held-owed>" or what is wrong.
func check(label string) {
	js := hireling.SolvencyJSON()
	held, owed := num(js, "held"), num(js, "owed")
	switch {
	case held < 0 || owed < 0:
		println(label+": FAIL bad json", js)
	case held != bal(hrl):
		println(label+": FAIL held", held, "bank", bal(hrl))
	case owed > held:
		println(label+": FAIL owed", owed, "above held", held)
	default:
		println(label + ": ok gap=" + strconv.FormatInt(held-owed, 10))
	}
}

func hireDelivered(cur realm, hirer, agent address) uint64 {
	as(cur, hirer)
	pay(P)
	id := hireling.CreateJob(cross(cur), agent, "audit this contract, criteria: no reentrancy", 0)
	check("job created")
	as(cur, agent)
	noPay()
	hireling.AcceptJob(cross(cur), id)
	check("job accepted")
	hireling.Deliver(cross(cur), id, "result: report")
	check("job delivered")
	return id
}

func withdraw(cur realm, who address, label string) {
	as(cur, who)
	noPay()
	hireling.Withdraw(cross(cur))
	check(label)
}

func main(cur realm) {
	alice, auditbot, bob, carol, dave := u("alice"), u("auditbot"), u("bob"), u("carol"), u("dave")
	check("empty realm")

	as(cur, alice)
	pay(phl.RequiredSelfStake(0))
	hireling.RegisterAgent(cross(cur), auditbot, "AuditBot", "audits code", "code,review")
	check("claim open")
	as(cur, auditbot)
	noPay()
	hireling.AcceptRegistration(cross(cur), alice)
	check("agent registered")

	as(cur, bob)
	pay(5 * phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	as(cur, carol)
	pay(2 * phl.MinVouch)
	hireling.Vouch(cross(cur), auditbot)
	check("vouches warming up")
	days(3)
	as(cur, dave)
	noPay()
	hireling.Activate(cross(cur), auditbot)
	check("vouches active")

	// A completed job: fee split to the owner, the vouchers and the Treasury.
	id := hireDelivered(cur, dave, auditbot)
	as(cur, dave)
	noPay()
	hireling.Approve(cross(cur), id)
	check("job approved")

	// A disputed job with a guilty verdict: owner and voucher slash.
	id = hireDelivered(cur, dave, auditbot)
	as(cur, dave)
	pay(phl.DisputeDeposit(P))
	d := hireling.OpenDispute(cross(cur), id, "the report does not match the brief")
	check("dispute open")
	for _, j := range []address{j1, j2} {
		as(cur, j)
		noPay()
		hireling.Vote(cross(cur), d, "yes", "")
	}
	check("votes cast")
	as(cur, dave)
	noPay()
	hireling.Resolve(cross(cur), d)
	check("guilty resolved")

	// The slash left the agent below its required stake: the owner tops up.
	as(cur, alice)
	pay(phl.RequiredSelfStake(0) - num(hireling.ProfileJSON(auditbot), "selfStake"))
	hireling.TopUpSelfStake(cross(cur), auditbot)
	check("owner topped up")

	// An open job the hirer cancels.
	as(cur, dave)
	pay(P)
	id = hireling.CreateJob(cross(cur), auditbot, "audit this contract, criteria: no reentrancy", 0)
	days(3)
	noPay()
	hireling.CancelJob(cross(cur), id)
	check("open job cancelled")

	// Voucher and owner unbonds, then every party withdraws.
	as(cur, bob)
	noPay()
	hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	check("voucher unbond queued")
	as(cur, alice)
	pay(phl.MinVouch)
	hireling.TopUpSelfStake(cross(cur), auditbot)
	noPay()
	hireling.RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	check("owner unbond queued")
	days(8)
	withdraw(cur, bob, "bob withdrew")
	withdraw(cur, carol, "carol withdrew")
	withdraw(cur, alice, "alice withdrew")
	withdraw(cur, dave, "dave withdrew")
	withdraw(cur, j1, "juror 1 withdrew")
	withdraw(cur, j2, "juror 2 withdrew")

	// Coins sent to the realm outside any call are held but owed to nobody.
	testing.IssueCoins(hrl, chain.NewCoins(chain.NewCoin("ugnot", 1000)))
	check("stray coins")
}

// Output:
// empty realm: ok gap=0
// claim open: ok gap=0
// agent registered: ok gap=0
// vouches warming up: ok gap=0
// vouches active: ok gap=0
// job created: ok gap=0
// job accepted: ok gap=0
// job delivered: ok gap=0
// job approved: ok gap=2
// job created: ok gap=2
// job accepted: ok gap=2
// job delivered: ok gap=2
// dispute open: ok gap=2
// votes cast: ok gap=2
// guilty resolved: ok gap=2
// owner topped up: ok gap=2
// open job cancelled: ok gap=2
// voucher unbond queued: ok gap=2
// owner unbond queued: ok gap=2
// bob withdrew: ok gap=2
// carol withdrew: ok gap=2
// alice withdrew: ok gap=2
// dave withdrew: ok gap=2
// juror 1 withdrew: ok gap=2
// juror 2 withdrew: ok gap=2
// stray coins: ok gap=1002
