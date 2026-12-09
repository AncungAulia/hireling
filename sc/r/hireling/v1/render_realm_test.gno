package hireling

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// These tests render pages from the real realm state (realmSource, the default
// source), after calling the real functions: register, vouch, activate, hire,
// accept, deliver, dispute, vote, resolve, approve, unbond and withdraw.

func has(t *testing.T, out, want string) {
	t.Helper()
	if !strings.Contains(out, want) {
		t.Fatalf("page does not contain %q\n%s", want, out)
	}
}

func hasNot(t *testing.T, out, bad string) {
	t.Helper()
	if strings.Contains(out, bad) {
		t.Fatalf("page contains %q\n%s", bad, out)
	}
}

func before(t *testing.T, out, first, second string) {
	t.Helper()
	i, j := strings.Index(out, first), strings.Index(out, second)
	if i < 0 || j < 0 || i >= j {
		t.Fatalf("%q must come before %q (%d, %d)\n%s", first, second, i, j, out)
	}
}

func agentPage() string { return Render("agent/" + auditbot.String()) }

func TestRealmRenderAgentVouchersScoreAndCapacity(cur realm, t *testing.T) {
	disputeSetup(cur) // alice owns auditbot with 40 GNOT
	vouchAs(cur, bob, auditbot, 5*gnotU)
	vouchAs(cur, carol, auditbot, 8*gnotU)

	// Warm-up: both vouches are listed, nothing counts yet, no Activate.
	out := agentPage()
	has(t, out, "# AuditBot\n")
	has(t, out, "| "+tick+short(alice)+tick+" (owner) | 40 GNOT | ")
	has(t, out, "| "+tick+short(bob)+tick+` | 5 GNOT | <gno-icon name="alarm" /> warm-up, counts in 3 days |`)
	has(t, out, "| "+tick+short(carol)+tick+` | 8 GNOT | <gno-icon name="alarm" /> warm-up, counts in 3 days |`)
	before(t, out, short(bob), short(carol)) // oldest warm-up first
	has(t, out, "| Total at stake | 40 GNOT |")
	hasNot(t, out, "Activate warmed-up vouches")

	// Warm-up over: Activate is offered, from the realm's own pending list.
	days(4)
	has(t, agentPage(), `label="Activate warmed-up vouches"`)
	activateAs(cur, mallory, auditbot)
	out = agentPage()
	hasNot(t, out, "Activate warmed-up vouches")
	// Active positions come from the largest down (byShares order), after the owner.
	before(t, out, "(owner)", short(carol))
	before(t, out, short(carol), short(bob))
	has(t, out, "| "+tick+short(carol)+tick+` | 8 GNOT | <gno-icon name="check-circle" /> active |`)
	has(t, out, "| "+tick+short(bob)+tick+` | 5 GNOT | <gno-icon name="check-circle" /> active |`)

	// Score, bonus and capacity are the realm's numbers.
	want := phl.TrustScore(53*gnotU, 2, 0)
	uassert.Equal(t, want, TrustScore(auditbot))
	has(t, out, "## Score "+itoa(want)+"\n")
	has(t, out, "| Total at stake | 53 GNOT |")
	has(t, out, "| Vouchers counted (1 GNOT or more) | 2 |")
	has(t, out, "| Diversity bonus | +20% |")
	has(t, out, "score = floor(√53 × 10 × 1.2 × 1.0) = "+itoa(want))
	has(t, out, "| Self-stake | 40 GNOT, 0 locked, 40 free |")
	capacity := capacityLeft(getProfile(auditbot))
	uassert.Equal(t, int64(20*gnotU), capacity)
	has(t, out, "| Capacity for new jobs | 20 GNOT |")
	has(t, out, `label="Hire for 10 GNOT"`)
	hasNot(t, out, `label="Hire for 50 GNOT"`)
	has(t, out, "No open jobs.")
	has(t, out, "has had no agent banned.")
	hasNot(t, out, "## Jobs\n")

	// The profile in ProfileJSON and the page agree.
	has(t, ProfileJSON(auditbot), `"score":`+itoa(want))
}

func TestRealmRenderFormulaFactorsMatchTrustScore(t *testing.T) {
	g := int64(400)
	for n := 0; n <= 8; n++ {
		for s := 0; s < phl.StrikeLimit; s++ {
			b, k := bonusPct(n), strikePct(s)
			// floor(sqrt(G) * 10 * (1 + b/100) * k/100), squared to stay in integers.
			got := phl.ISqrt(g * int64(100+b) * int64(100+b) * int64(k) * int64(k) / 1_000_000)
			uassert.Equal(t, phl.TrustScore(g*gnotU, n, s), got, "n="+itoa(int64(n))+" strikes="+itoa(int64(s)))
		}
	}
	uassert.Equal(t, 20, bonusPct(2))
	uassert.Equal(t, 75, strikePct(1))
}

func TestRealmRenderJobLifecycle(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 5*gnotU)
	vouchAs(cur, carol, auditbot, 8*gnotU)
	days(4)
	activateAs(cur, mallory, auditbot)

	// Job 1: open.
	price := int64(10 * gnotU)
	id := hire(cur, dave, price, 7)
	uassert.Equal(t, uint64(1), id)
	j := mustJob(id)
	out := Render("job/1")
	has(t, out, "# Job 1\n")
	has(t, out, "AuditBot "+tick+short(auditbot)+tick+" for "+tick+short(dave)+tick+". 10 GNOT in escrow.")
	has(t, out, "| Created | "+utc(j.CreatedAt)+" |")
	has(t, out, "\nStatus open.\n")
	has(t, out, `label="Accept job 1"`)
	has(t, out, `label="Cancel job 1"`)
	has(t, out, "> audit this realm\n")
	agent := agentPage()
	has(t, agent, "## Open jobs\n\n| Job | Price | Status | Updated |")
	has(t, agent, `| [#1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1) | 10 GNOT | <gno-icon name="clock" /> open | `+utc(j.CreatedAt)+" |")

	// Accepted: collateral is locked, capacity falls, a cancel costs a strike.
	acceptJobAs(cur, id)
	out = Render("job/1")
	has(t, out, "\nStatus in progress.\n")
	has(t, out, "| Accepted | "+utc(mustJob(id).AcceptedAt)+" |")
	has(t, out, "Cancelling an accepted job gives the agent 1 strike.")
	agent = agentPage()
	locked := getProfile(auditbot).Self.Locked
	uassert.Equal(t, int64(20*gnotU), locked)
	has(t, agent, "| Self-stake | 40 GNOT, 20 locked, 20 free |")
	has(t, agent, "| Capacity for new jobs | 10 GNOT |")
	has(t, agent, `<gno-icon name="clock" /> in progress`)

	// Delivered: Approve and Dispute with the deposit the realm requires.
	deliverAs(cur, id)
	j = mustJob(id)
	out = Render("job/1")
	has(t, out, "\nStatus delivered.\n")
	has(t, out, "| Delivered | "+utc(j.DeliveredAt)+" |")
	has(t, out, "| Dispute window ends | "+utc(j.disputeEnd())+", in 3 days |")
	has(t, out, "> no bugs found\n")
	has(t, out, `label="Approve job 1"`)
	deposit := phl.DisputeDeposit(price)
	has(t, out, `label="Open a dispute, `+gnotText(deposit)+` deposit"`)
	has(t, out, ".send="+itoa(deposit)+"ugnot")
	// Still listed as an open job of the agent: delivered jobs wait for a verdict.
	has(t, agentPage(), `| [#1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1) | 10 GNOT | <gno-icon name="clock" /> delivered | `+utc(j.DeliveredAt)+" |")

	// After the window anyone can release.
	days(3)
	out = Render("job/1")
	has(t, out, `label="Release job 1"`)
	hasNot(t, out, `label="Approve job 1"`)
}

func TestRealmRenderDisputeVotesResolveAndTreasury(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 5*gnotU)
	vouchAs(cur, carol, auditbot, 8*gnotU)
	days(4)
	activateAs(cur, mallory, auditbot)

	jobID, did := openDispute(cur, 10*gnotU)
	uassert.Equal(t, uint64(1), jobID)
	uassert.Equal(t, uint64(1), did)
	d := mustDispute(did)

	// Job page points to the dispute; the council lists it as open with 0 of 3.
	out := Render("job/1")
	has(t, out, "This job is in [dispute 1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/1).")
	out = Render("council")
	has(t, out, "| Juror |\n|---|\n") // the realm records no join date, so no Since column
	hasNot(t, out, "Since")
	for _, a := range []address{juror1, juror2, juror3} {
		has(t, out, tick+short(a)+tick)
	}
	has(t, out, "| [1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/1) | [1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1) | 0 of 3 | "+utc(d.voteEnd())+" |")
	has(t, out, "No changes are queued.")

	// A queued council change shows with the time the realm gave it.
	queueAs(cur, teamDeployer, mallory, true)
	out = Render("council")
	has(t, out, "| Add "+tick+short(mallory)+tick+" | ")
	hasNot(t, out, "No changes are queued.")

	// One vote: tally still open, no Resolve.
	voteAs(cur, juror1, did, "yes")
	out = Render("dispute/1")
	has(t, out, "# Dispute 1\n")
	has(t, out, tick+short(dave)+tick+" against AuditBot "+tick+short(auditbot)+tick+" on [job 1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1).")
	has(t, out, "Deposit "+gnotText(d.Deposit)+". Voting ends "+utc(d.voteEnd())+".")
	has(t, out, "> the result misses the criteria\n")
	has(t, out, "| "+tick+short(juror1)+tick+` | <gno-icon name="caution" /> guilty |  |`)
	has(t, out, "| "+tick+short(juror2)+tick+` | <gno-icon name="clock" /> waiting |  |`)
	has(t, out, "1 of 3 voted.")
	has(t, out, `label="Vote guilty"`)
	hasNot(t, out, `label="Resolve dispute 1"`)
	has(t, Render("council"), "| [1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/1) | [1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1) | 1 of 3 | ")

	// Two matching votes make a verdict: Resolve shows, as the realm says.
	voteAs(cur, juror2, did, "yes")
	uassert.True(t, d.tally() != phl.Undecided)
	out = Render("dispute/1")
	has(t, out, "2 of 3 voted.")
	has(t, out, `label="Resolve dispute 1"`)

	resolveAs(cur, did)
	out = Render("dispute/1")
	has(t, out, "## Outcome\n\nGuilty.")
	hasNot(t, out, `label="Resolve dispute 1"`)
	hasNot(t, out, `label="Vote guilty"`)
	has(t, Render("council"), "No open disputes.")
	has(t, Render("job/1"), "\nStatus refunded.\n")

	// The strike and the slashed self-stake are the realm's numbers.
	p := getProfile(auditbot)
	uassert.Equal(t, 1, p.Strikes)
	agent := agentPage()
	has(t, agent, "| Strikes | 1 of 3 |")
	has(t, agent, "× 0.75) = "+itoa(TrustScore(auditbot)))
	has(t, agent, "| Self-stake | "+gnotText(p.Self.Stake)+", 0 locked, "+gnotNumber(p.Self.Free())+" free |")
	has(t, agent, "| Capacity for new jobs | "+gnotText(capacityLeft(p))+" |")

	// Treasury: the log entries sum to the balance, and the page shows them.
	var sum int64
	var amounts []int64
	treasuryLog.Iterate("", "", func(key string, value any) bool {
		e := value.(*treasuryEntry)
		sum += e.Amount
		amounts = append(amounts, e.Amount)
		return false
	})
	urequire.Equal(t, 1, len(amounts))
	uassert.Equal(t, TreasuryBalance(), sum)
	out = Render("treasury")
	has(t, out, "# Guild Treasury\n\n"+gnotText(sum)+".")
	has(t, out, "Slash after [dispute 1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/1) | "+gnotText(amounts[0])+" |")
}

func TestRealmRenderTreasuryHomeAndLatestJobs(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 5*gnotU)
	days(4)
	activateAs(cur, mallory, auditbot)

	// A guilty verdict (job 1), then an approved job (job 2), then an open one (job 3).
	guiltyVerdict(cur, 10*gnotU)
	id2 := hire(cur, dave, 4*gnotU, 7)
	acceptJobAs(cur, id2)
	deliverAs(cur, id2)
	asUser(cur, dave)
	Approve(cross(cur), id2)
	noPay()
	id3 := hire(cur, dave, 2*gnotU, 7)
	uassert.Equal(t, uint64(3), id3)

	var entries []*treasuryEntry
	var sum int64
	treasuryLog.Iterate("", "", func(key string, value any) bool {
		e := value.(*treasuryEntry)
		entries = append(entries, e)
		sum += e.Amount
		return false
	})
	urequire.Equal(t, 2, len(entries))
	uassert.Equal(t, TreasuryBalance(), sum)

	out := Render("treasury")
	has(t, out, "# Guild Treasury\n\n"+gnotText(sum)+".")
	has(t, out, "Fee from [job 2](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/2) | "+gnotText(entries[1].Amount)+" |")
	has(t, out, "Slash after [dispute 1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/1) | "+gnotText(entries[0].Amount)+" |")
	before(t, out, "Fee from [job 2]", "Slash after [dispute 1]") // newest first

	// Home: the stats card counts, and the latest jobs are the newest ids first.
	home := Render("")
	has(t, home, "## Top agents\n\n") // one agent, so Render ranks it (#78)
	alt := statsAlt(realmSource{}.stats())
	has(t, alt, "1 profile, 1 agent and 0 members. 1 job open now: 1 waiting, 0 in progress, 0 disputed. 0 agents banned. "+gnotText(realmSource{}.stats().Locked)+" locked in Hireling. "+gnotText(sum)+" in the Guild Treasury.")
	has(t, home, "![1 profile, 1 agent and 0 members. 1 job open now: 1 waiting, 0 in progress, 0 disputed.")
	has(t, home, "| [#3](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/3) | [AuditBot](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditbot.String()+") "+tick+short(auditbot)+tick+` | 2 GNOT | <gno-icon name="clock" /> open | `)
	before(t, home, "[#3](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/3)", "[#2](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/2)")
	before(t, home, "[#2](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/2)", "[#1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1)")
	has(t, home, `<gno-icon name="check-circle" /> completed | `)
	st := realmSource{}.stats()
	uassert.Equal(t, 2, len(st.TreasuryTrail))
	uassert.Equal(t, sum, st.TreasuryTrail[1])
	uassert.Equal(t, entries[0].Amount, st.TreasuryTrail[0])

	// Open jobs of the agent: only job 3 (job 1 is refunded, job 2 completed).
	agent := agentPage()
	has(t, agent, "| [#3](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/3) | 2 GNOT |")
	hasNot(t, agent, "| [#2](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/2)")
	hasNot(t, agent, "| [#1](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/1)")
}

func TestRealmRenderVoucherPortfolioUnbondAndWithdraw(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 5*gnotU)
	days(4)
	activateAs(cur, mallory, auditbot)
	vouchAs(cur, bob, auditbot, 3*gnotU) // second vouch into warm-up (same target)

	// Voucher page: one active position; warm-up vouches are not indexed by voucher.
	out := Render("voucher/" + bob.String())
	has(t, out, "Vouches for 1 agent with 5 GNOT.")
	has(t, out, "| [AuditBot](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditbot.String()+") "+tick+short(auditbot)+tick+` | 5 GNOT | <gno-icon name="check-circle" /> active | 0 GNOT |`)
	has(t, out, "Nothing to withdraw yet.")

	// An approved job pays the vouchers a share: pending reward, shown as ready.
	id := hire(cur, dave, 4*gnotU, 7)
	acceptJobAs(cur, id)
	deliverAs(cur, id)
	asUser(cur, dave)
	Approve(cross(cur), id)
	noPay()
	reward := pendingRewardOf(auditbot, bob)
	urequire.True(t, reward > 0)
	out = Render("voucher/" + bob.String())
	has(t, out, gnotText(reward)+" ready to withdraw.")
	has(t, out, `label="Withdraw `+gnotText(reward)+`"`)
	has(t, out, "| "+gnotText(reward)+" |\n") // rewards column

	// Unbond 2 GNOT: the portfolio lists the active rest and the unbonding entry.
	asUser(cur, bob)
	noPay()
	RequestUnbond(cross(cur), auditbot, 2*gnotU)
	out = Render("voucher/" + bob.String())
	has(t, out, "Vouches for 1 agent with ") // one agent, though it has an active position and an unbonding entry (2 rows)
	has(t, out, `<gno-icon name="arrow-down" /> unbonding, paid after 7 days or later |`)
	has(t, out, `<gno-icon name="check-circle" /> active |`)
	has(t, out, `label="Request unbond, `+short(auditbot)+`"`)
	uassert.Equal(t, reward, realmSource{}.pendingRewards(bob)) // the unbond is not ready yet

	// After the unbond delay the entry counts as ready to withdraw, too.
	days(8)
	ready := realmSource{}.pendingRewards(bob)
	urequire.True(t, ready > reward)
	has(t, Render("voucher/"+bob.String()), gnotText(ready)+" ready to withdraw.")

	// Withdraw pays the rewards and the ready unbond; nothing is left to show.
	asUser(cur, bob)
	noPay()
	Withdraw(cross(cur))
	uassert.Equal(t, int64(0), realmSource{}.pendingRewards(bob))
	has(t, Render("voucher/"+bob.String()), "Nothing to withdraw yet.")
}

func TestRealmRenderRefundShowsOnVoucherPageWithoutVouches(cur realm, t *testing.T) {
	disputeSetup(cur)
	id := hire(cur, dave, 2*gnotU, 7)
	days(3) // the accept window (2 days) is over: anyone can cancel
	asUser(cur, mallory)
	noPay()
	CancelJob(cross(cur), id)
	urequire.Equal(t, int64(2*gnotU), balanceOf(dave))
	out := Render("voucher/" + dave.String())
	has(t, out, "Has no active vouches yet. A new vouch shows on the agent's page during its 3-day warm-up, and here once it is activated.")
	has(t, out, "2 GNOT ready to withdraw.")
	has(t, out, `label="Withdraw 2 GNOT"`)
	has(t, Render("job/1"), "\nStatus cancelled.\n")
}

func TestRealmRenderClaimNoProfileAndMissing(cur realm, t *testing.T) {
	disputeSetup(cur)
	asUser(cur, mallory)
	pay(phl.MinSelfStake)
	RegisterAgent(cross(cur), carol, "NewBot", "a new bot", "")
	noPay()
	out := Render("agent/" + carol.String())
	has(t, out, "## Waiting registration claims")
	has(t, out, "| "+tick+short(mallory)+tick+" | 10 GNOT | "+utc(getClaim(carol, mallory).CreatedAt)+" |")
	has(t, out, `label="Accept as agent"`)
	has(t, out, `label="Cancel my claim"`)
	// An address nobody used, an unknown job, dispute and voucher: empty states, no panic.
	has(t, Render("agent/"+testAddr("nobody").String()), "This address has not registered.")
	has(t, Render("job/77"), "# No job 77")
	has(t, Render("dispute/77"), "# No dispute 77")
	has(t, Render("voucher/"+testAddr("nobody").String()), "Has no active vouches yet. A new vouch shows on the agent's page during its 3-day warm-up, and here once it is activated.")
}

func TestRealmRenderOwnerHistoryCountsBans(cur realm, t *testing.T) {
	disputeSetup(cur)
	seamSetBanned(alice, 2)
	has(t, agentPage(), "has had 2 agents banned.")
}

func TestRealmRenderBannedAgentHasNoVouchButtons(cur realm, t *testing.T) {
	disputeSetup(cur)
	seamSetStatus(auditbot, StatusBanned)
	out := agentPage()
	has(t, out, "Agent, banned after 0 strikes.")
	hasNot(t, out, `label="Vouch `)
	hasNot(t, out, "score = floor(")
}

// Every button and every link on every page of a real scenario is valid.
func TestRealmRenderAuditEveryPageOfTheRealState(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 5*gnotU)
	vouchAs(cur, carol, auditbot, 8*gnotU)
	days(4)
	activateAs(cur, mallory, auditbot)
	guiltyVerdict(cur, 10*gnotU)
	_, did := openDispute(cur, 2*gnotU) // an open dispute, one vote
	voteAs(cur, juror1, did, "no")
	id3 := hire(cur, dave, 2*gnotU, 7)
	id4 := hire(cur, dave, gnotU, 7)
	acceptJobAs(cur, id4)
	queueAs(cur, teamDeployer, mallory, true)
	asUser(cur, mallory)
	pay(phl.MinSelfStake)
	RegisterAgent(cross(cur), testAddr("claimed"), "NewBot", "x", "")
	noPay()
	asUser(cur, bob)
	noPay()
	RequestUnbond(cross(cur), auditbot, gnotU)

	routes := []string{"", "council", "treasury", "agent/" + auditbot.String(), "agent/" + bob.String(), "agent/" + alice.String(),
		"agent/" + testAddr("claimed").String(), "voucher/" + bob.String(), "voucher/" + carol.String(), "voucher/" + dave.String(),
		"job/1", "job/2", "job/" + itoa(int64(id3)), "job/" + itoa(int64(id4)), "dispute/1", "dispute/2"}
	seen := map[string]bool{}
	for _, route := range routes {
		out := Render(route)
		hasNot(t, out, "# Page not found")
		hasNot(t, out, "Not a valid")
		for _, b := range buttons(out) {
			where := route + " -> " + b.label
			fn, args := parseHref(t, b.href)
			seen[fn] = true
			uassert.True(t, freeFuncs[fn] || paidFuncs[fn], where+" func "+fn)
			send, hasSend := args[".send"]
			uassert.Equal(t, paidFuncs[fn], hasSend, where+" .send only on paid actions")
			if hasSend {
				uassert.True(t, strings.HasSuffix(send, "ugnot") && digitsOnly(strings.TrimSuffix(send, "ugnot")), where+" send "+send)
			}
			for k, v := range args {
				switch {
				case k == ".send":
				case addressArgs[k]:
					uassert.True(t, address(v).IsValid(), where+" "+k)
				case numberArgs[k]:
					uassert.True(t, digitsOnly(v), where+" "+k+"="+v)
				case k == "choice":
					uassert.True(t, v == "yes" || v == "no" || v == "abstain", where)
				default:
					uassert.True(t, false, where+" unexpected argument "+k)
				}
			}
		}
		rest := out
		for {
			i := strings.Index(rest, "]("+wantURL+":")
			if i < 0 {
				break
			}
			rest = rest[i+len("]("+wantURL+":"):]
			j := strings.Index(rest, ")")
			target := rest[:j]
			rest = rest[j:]
			uassert.False(t, strings.HasPrefix(Render(target), "# Page not found"), route+" -> "+target)
		}
	}
	for _, fn := range []string{"Vouch", "CreateJob", "AcceptJob", "CancelJob", "Vote", "AcceptRegistration", "CancelRegistration", "RequestUnbond", "RegisterAgent", "RegisterMember"} {
		uassert.True(t, seen[fn], "never linked: "+fn)
	}
}

// harvestTargets must pick what harvestRewards visits: after the cursor, up to
// maxWithdrawPerCall keys, wrapping around at the end.
func TestRealmHarvestTargetsFollowTheWithdrawCursor(t *testing.T) {
	idx := &voucherIndex{}
	var keys []string
	for i := 0; i < 70; i++ {
		k := "k" + string(rune('A'+i/26)) + string(rune('a'+i%26)) // sorted, 70 keys
		keys = append(keys, k)
		idx.targets.Set(k, true)
	}
	got := harvestTargets(idx)
	uassert.Equal(t, maxWithdrawPerCall, len(got))
	uassert.Equal(t, keys[0], got[0])
	uassert.Equal(t, keys[49], got[49])

	idx.cursor = keys[29] // the previous call stopped at key 30
	got = harvestTargets(idx)
	uassert.Equal(t, maxWithdrawPerCall, len(got))
	uassert.Equal(t, keys[30], got[0])
	uassert.Equal(t, keys[69], got[39])
	uassert.Equal(t, keys[0], got[40]) // wrapped around
	uassert.Equal(t, keys[9], got[49])

	idx.cursor = keys[69] // at the end: start again from the first
	got = harvestTargets(idx)
	uassert.Equal(t, keys[0], got[0])
	uassert.Equal(t, maxWithdrawPerCall, len(got))

	small := &voucherIndex{}
	small.targets.Set("a", true)
	small.targets.Set("b", true)
	small.cursor = "a"
	got = harvestTargets(small)
	uassert.Equal(t, 2, len(got)) // visits b, then wraps to a, each once
	uassert.Equal(t, "b", got[0])
	uassert.Equal(t, "a", got[1])
}

// The stats card reads the ledger counters (#64), not a walk over jobs or profiles.
func TestRealmStatsComeFromTheLedgerCounters(t *testing.T) {
	savedJobs, savedAgents, savedMembers, savedBanned := jobCount, agentCount, memberCount, bannedAgents
	defer func() {
		jobCount, agentCount, memberCount, bannedAgents = savedJobs, savedAgents, savedMembers, savedBanned
	}()
	jobCount = [JobRefunded + 1]int{}
	jobCount[JobOpen], jobCount[JobDelivered], jobCount[JobInProgress], jobCount[JobDisputed] = 2, 1, 3, 4
	jobCount[JobCompleted], jobCount[JobCancelled], jobCount[JobRefunded] = 9, 8, 7 // finished: not shown
	agentCount, memberCount, bannedAgents = 5, 2, 1

	st := realmSource{}.stats()
	uassert.True(t, st.Lite) // no stake totals in the realm
	uassert.Equal(t, 7, st.Profiles)
	uassert.Equal(t, 5, st.Agents)
	uassert.Equal(t, 2, st.Members)
	uassert.Equal(t, 3, st.JobsWaiting) // open and delivered
	uassert.Equal(t, 3, st.JobsInProgress)
	uassert.Equal(t, 4, st.JobsDisputed)
	uassert.Equal(t, 1, st.Banned)
	alt := statsAlt(st)
	uassert.True(t, strings.Contains(alt, "10 jobs open now: 3 waiting, 3 in progress, 4 disputed. 1 agent banned. "+gnotText(st.Locked)+" locked in Hireling."), alt)
}

// The locked card is the coins the realm holds (stake, job escrow, rewards and
// the Treasury), read from its own balance (#75). Render never writes.
func TestRealmStatsLockedIsTheRealmBalance(cur realm, t *testing.T) {
	reset(cur)
	before := realmSource{}.stats().Locked
	payCoins(chain.NewCoins(chain.NewCoin("ugnot", 7*gnotU)))
	noPay()
	st := realmSource{}.stats()
	uassert.Equal(t, before+7*gnotU, st.Locked)
	uassert.True(t, strings.Contains(statsAlt(st), gnotText(st.Locked)+" locked in Hireling."))
	// Not the Treasury, not staked: the card says locked, never staked.
	uassert.False(t, strings.Contains(strings.ToLower(statsSVG(st)), "staked"))
}

// The registered list is a bounded page of the profiles tree in address order
// (#75). The home page shows it only above maxRankScan profiles (#78, see
// TestRealmTopAgentsFallBackAboveTheScanCap); below that it ranks the agents.
func TestRealmRenderHomeListsRegisteredProfiles(cur realm, t *testing.T) {
	disputeSetup(cur) // alice owns auditbot
	urequire.True(t, profiles.Size() >= 1)
	out := registeredList(realmSource{}, 1)
	has(t, out, "### Registered profiles\n\n")
	has(t, out, "| Profile | Kind | Status |\n|---|---|---|\n")
	has(t, out, "| [AuditBot]("+wantURL+":agent/"+auditbot.String()+") "+tick+short(auditbot)+tick+" | agent | active |")
	rows, total := realmSource{}.registered(0, pageSize)
	uassert.Equal(t, profiles.Size(), total)
	uassert.True(t, len(rows) <= pageSize)
}
