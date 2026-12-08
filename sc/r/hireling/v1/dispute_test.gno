package hireling

import (
	"strconv"
	"strings"
	"testing"

	"gno.land/p/moul/addrset/v0"
	"gno.land/p/nt/avl/v0"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

var (
	juror1 = testAddr("juror1")
	juror2 = testAddr("juror2")
	juror3 = testAddr("juror3")
)

// disputeSetup resets everything, seeds three test jurors and registers
// auditbot with 40 GNOT.
func disputeSetup(cur realm) {
	reset(cur)
	resetJobs()
	disputes = avl.Tree{}
	lastDisputeID = 0
	council = addrset.Set{}
	councilChanges = avl.Tree{}
	lastChangeID = 0
	seedCouncil(juror1, juror2, juror3)
	registerActiveAgent(cur, 4*phl.MinSelfStake)
}

// deliveredJob has dave hire auditbot, which accepts and delivers.
func deliveredJob(cur realm, price int64) uint64 {
	id := hire(cur, dave, price, 7)
	acceptJobAs(cur, id)
	deliverAs(cur, id)
	return id
}

func disputeJob(cur realm, id uint64) uint64 {
	asUser(cur, dave)
	pay(phl.DisputeDeposit(mustJob(id).Price))
	did := OpenDispute(cross(cur), id, "the result misses the criteria")
	noPay()
	return did
}

func openDispute(cur realm, price int64) (jobID, disputeID uint64) {
	jobID = deliveredJob(cur, price)
	return jobID, disputeJob(cur, jobID)
}

func voteAs(cur realm, who address, id uint64, choice string) {
	asUser(cur, who)
	noPay()
	Vote(cross(cur), id, choice, "")
}

func resolveAs(cur realm, id uint64) {
	asUser(cur, mallory)
	noPay()
	Resolve(cross(cur), id)
}

// guiltyVerdict opens a dispute on a new job and has two jurors vote yes.
func guiltyVerdict(cur realm, price int64) {
	_, did := openDispute(cur, price)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	resolveAs(cur, did)
}

func TestOpenDisputeChecks(cur realm, t *testing.T) {
	disputeSetup(cur)
	id := hire(cur, dave, phl.MinVouch, 7)
	deposit := phl.DisputeDeposit(phl.MinVouch)
	asUser(cur, dave)
	pay(deposit)
	abortsWith(t, cur, "hireling: job is not delivered", func(cur realm) { OpenDispute(cur, id, "x") })
	acceptJobAs(cur, id)
	deliverAs(cur, id)
	asUser(cur, mallory)
	pay(deposit)
	abortsWith(t, cur, "hireling: only the hirer can do this", func(cur realm) { OpenDispute(cur, id, "x") })
	asUser(cur, dave)
	for _, wrong := range []int64{deposit - 1, deposit + 1} {
		pay(wrong)
		abortsWith(t, cur, "hireling: wrong dispute deposit", func(cur realm) { OpenDispute(cur, id, "x") })
	}
	pay(deposit)
	abortsWith(t, cur, "hireling: evidence must not be empty", func(cur realm) { OpenDispute(cur, id, " ") })
	abortsWith(t, cur, "hireling: evidence too long", func(cur realm) {
		OpenDispute(cur, id, strings.Repeat("a", phl.MaxEvidence+1))
	})
}

func TestOpenDisputeBoundary(cur realm, t *testing.T) {
	disputeSetup(cur)
	a := deliveredJob(cur, phl.MinVouch)
	b := deliveredJob(cur, phl.MinVouch)
	testing.SkipHeights(3*day - 1)
	did := disputeJob(cur, a)
	eq(t, "dispute id", int64(did), int64(mustJob(a).DisputeID))
	wantStatus(t, a, JobDisputed)
	testing.SkipHeights(1)
	asUser(cur, dave)
	pay(phl.DisputeDeposit(phl.MinVouch))
	abortsWith(t, cur, "hireling: dispute window has ended", func(cur realm) { OpenDispute(cur, b, "x") })
	noPay()
	abortsWith(t, cur, "hireling: job is not delivered", func(cur realm) { Approve(cur, a) })
	abortsWith(t, cur, "hireling: job is not delivered", func(cur realm) { Release(cur, a) })
	abortsWith(t, cur, "hireling: job cannot be cancelled", func(cur realm) { CancelJob(cur, a) })
}

func TestGuiltyMoney(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	price := phl.MinVouch
	id, did := openDispute(cur, price)
	deposit := phl.DisputeDeposit(price)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	resolveAs(cur, did)

	slash := phl.JobCollateral(price)
	p := getProfile(auditbot)
	eq(t, "hirer gets price and deposit", price+deposit, balanceOf(dave))
	eq(t, "juror1", deposit/2, balanceOf(juror1))
	eq(t, "juror2", deposit/2, balanceOf(juror2))
	eq(t, "juror3 did not vote", 0, balanceOf(juror3))
	eq(t, "owner gets nothing", 0, balanceOf(alice))
	eq(t, "stake", 4*phl.MinSelfStake-slash, p.Self.Stake)
	eq(t, "lock", 0, p.Self.Locked)
	eq(t, "vouchers lose 10%", 9*phl.MinVouch, activeVouchedOf(auditbot))
	eq(t, "treasury", slash-deposit+phl.MinVouch, treasury)
	eq(t, "strikes", 1, int64(p.Strikes))
	eq(t, "open jobs", 0, int64(p.OpenJobs.Size()))
	wantStatus(t, id, JobRefunded)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: dispute is resolved", func(cur realm) { Resolve(cur, did) })
}

// adv_29: the voucher slash is capped at 2 x price.
func TestGuiltyVoucherCap(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 7*phl.MinVouch)
	guiltyVerdict(cur, phl.MinJobPrice)
	eq(t, "vouchers lose 0.2", 7*phl.MinVouch-200_000, getStake(auditbot).Inactive.TotalAmount)
	eq(t, "treasury", 200_000-100_000+200_000, treasury)
}

func TestNotGuiltyMoneyAndRemainder(cur realm, t *testing.T) {
	disputeSetup(cur)
	price := phl.MinVouch
	id, did := openDispute(cur, price)
	voteAs(cur, juror1, did, "abstain")
	voteAs(cur, juror2, did, "no")
	voteAs(cur, juror3, did, "no")
	resolveAs(cur, did)
	deposit := phl.DisputeDeposit(price) // 100,000: each juror gets 33,333, and 1 is left
	owner, vouchers, fee := phl.SplitFee(price)
	for _, j := range []address{juror1, juror2, juror3} {
		eq(t, "juror pay, also for abstain", deposit/3, balanceOf(j))
	}
	eq(t, "hirer gets nothing", 0, balanceOf(dave))
	eq(t, "owner", owner, balanceOf(alice))
	eq(t, "treasury gets the remainder", vouchers+fee+1, treasury)
	eq(t, "stake kept", 4*phl.MinSelfStake, getProfile(auditbot).Self.Stake)
	eq(t, "unlocked", 0, getProfile(auditbot).Self.Locked)
	eq(t, "no strike", 0, int64(getProfile(auditbot).Strikes))
	wantStatus(t, id, JobCompleted)
}

// adv_30: 1 yes and 2 abstain is not a verdict.
func TestNoVerdictAfterVoteWindow(cur realm, t *testing.T) {
	disputeSetup(cur)
	price := phl.MinVouch
	id, did := openDispute(cur, price)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "abstain")
	voteAs(cur, juror3, did, "abstain")
	testing.SkipHeights(5*day - 1)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: dispute is still open", func(cur realm) { Resolve(cur, did) })
	testing.SkipHeights(1)
	resolveAs(cur, did)
	eq(t, "hirer gets everything back", price+phl.DisputeDeposit(price), balanceOf(dave))
	eq(t, "jurors are not paid", 0, balanceOf(juror1)+balanceOf(juror2)+balanceOf(juror3))
	eq(t, "no strike", 0, int64(getProfile(auditbot).Strikes))
	eq(t, "stake kept", 4*phl.MinSelfStake, getProfile(auditbot).Self.Stake)
	eq(t, "unlocked", 0, getProfile(auditbot).Self.Locked)
	eq(t, "treasury", 0, treasury)
	wantStatus(t, id, JobRefunded)
}

func TestVerdictStandsAfterVoteWindow(cur realm, t *testing.T) {
	disputeSetup(cur)
	id, did := openDispute(cur, phl.MinVouch)
	voteAs(cur, juror1, did, "no")
	voteAs(cur, juror2, did, "no")
	days(6)
	resolveAs(cur, did)
	wantStatus(t, id, JobCompleted)
}

func TestVoteChecks(cur realm, t *testing.T) {
	disputeSetup(cur)
	_, did := openDispute(cur, phl.MinVouch)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: not an eligible juror", func(cur realm) { Vote(cur, did, "yes", "") })
	asUser(cur, juror1)
	abortsWith(t, cur, "hireling: unknown dispute", func(cur realm) { Vote(cur, 99, "yes", "") })
	abortsWith(t, cur, "hireling: invalid vote", func(cur realm) { Vote(cur, did, "YES", "") })
	abortsWith(t, cur, "hireling: reason too long", func(cur realm) {
		Vote(cur, did, "yes", strings.Repeat("a", phl.MaxDesc+1))
	})
	Vote(cross(cur), did, "yes", strings.Repeat("a", phl.MaxDesc))
	abortsWith(t, cur, "hireling: already voted", func(cur realm) { Vote(cur, did, "no", "") })
	voteAs(cur, juror2, did, "yes")
	asUser(cur, juror3)
	abortsWith(t, cur, "hireling: there is already a verdict", func(cur realm) { Vote(cur, did, "no", "") })
}

func TestLateVoteFails(cur realm, t *testing.T) {
	disputeSetup(cur)
	_, did := openDispute(cur, phl.MinVouch)
	testing.SkipHeights(5*day - 1)
	voteAs(cur, juror1, did, "yes")
	testing.SkipHeights(1)
	asUser(cur, juror2)
	abortsWith(t, cur, "hireling: voting has ended", func(cur realm) { Vote(cur, did, "yes", "") })
}

func TestRelatedJurorsAreExcluded(cur realm, t *testing.T) {
	// Council wallets only vote (#57), so the relations are made first and
	// the related wallets join the council only after that, through the test
	// seam: the exclusion is the second guard.
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, phl.MinVouch)
	vouchAs(cur, carol, auditbot, phl.MinVouch)
	days(3)
	activateAs(cur, juror1, auditbot)
	unbondAs(cur, carol, auditbot, phl.MinVouch)  // carol is unbonding, bob is active
	vouchAs(cur, mallory, auditbot, phl.MinVouch) // mallory is in warm-up
	id := deliveredJob(cur, phl.MinVouch)
	seedCouncil(alice, auditbot, dave, bob, carol, mallory)
	did := disputeJob(cur, id)
	d := mustDispute(did)
	eq(t, "three eligible jurors", 3, int64(len(d.jurors)))
	for _, a := range []address{juror1, juror2, juror3} {
		if d.seat(a) < 0 {
			t.Fatalf("missing %s", a)
		}
	}
}

func TestTooFewJurorsResolvesAtOnce(cur realm, t *testing.T) {
	for n := 0; n < 2; n++ {
		disputeSetup(cur)
		council = addrset.Set{}
		if n == 1 {
			seedCouncil(juror1)
		}
		id, did := openDispute(cur, phl.MinVouch)
		if n == 1 {
			asUser(cur, juror1)
			abortsWith(t, cur, "hireling: too few eligible jurors", func(cur realm) { Vote(cur, did, "yes", "") })
		}
		resolveAs(cur, did)
		wantStatus(t, id, JobRefunded)
		eq(t, "refund", phl.MinVouch+phl.DisputeDeposit(phl.MinVouch), balanceOf(dave))
	}
}

func TestGuiltyUsesOnlyItsOwnLock(cur realm, t *testing.T) {
	disputeSetup(cur)
	other := hire(cur, dave, 3*phl.MinVouch, 7)
	acceptJobAs(cur, other)
	guiltyVerdict(cur, 2*phl.MinVouch)
	p := getProfile(auditbot)
	eq(t, "other lock", 6*phl.MinVouch, p.Self.Locked)
	eq(t, "stake", 4*phl.MinSelfStake-4*phl.MinVouch, p.Self.Stake)
	deliverAs(cur, other)
	wantStatus(t, other, JobDelivered)
}

func TestGuiltyMakesLowStakeInactive(cur realm, t *testing.T) {
	disputeSetup(cur)
	guiltyVerdict(cur, 16*phl.MinVouch) // 40 - 32 = 8 GNOT, below the minimum
	p := getProfile(auditbot)
	eq(t, "stake", 8*phl.MinVouch, p.Self.Stake)
	if p.Status != StatusInactive {
		t.Fatalf("want inactive, got %s", p.Status.String())
	}
}

func TestThirdStrikeBansOnce(cur realm, t *testing.T) {
	disputeSetup(cur)
	old := deliveredJob(cur, phl.MinVouch) // accepted before the ban
	for i := 0; i < phl.StrikeLimit; i++ {
		guiltyVerdict(cur, phl.MinJobPrice)
	}
	p := getProfile(auditbot)
	if p.Status != StatusBanned {
		t.Fatalf("want banned, got %s", p.Status.String())
	}
	eq(t, "ban count", 1, int64(bannedCountOf(alice)))
	did := disputeJob(cur, old)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	resolveAs(cur, did)
	eq(t, "fourth strike", 4, int64(p.Strikes))
	eq(t, "still one ban", 1, int64(bannedCountOf(alice)))
	if p.Status != StatusBanned {
		t.Fatal("the ban must stay")
	}
}

// #40, adv_33: an unbond works during a dispute, waits for the verdict and
// takes the slash.
func TestUnbondDuringDisputeIsStillSlashed(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	_, did := openDispute(cur, phl.MinVouch)
	unbondAs(cur, bob, auditbot, 10*phl.MinVouch)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	days(8)
	eq(t, "nothing paid while the dispute is open", 0, withdrawAs(cur, bob))
	resolveAs(cur, did)
	eq(t, "paid after the slash", 9*phl.MinVouch, withdrawAs(cur, bob))
}

// #40, adv_33: a dispute over a newer job does not trap an older unbond.
func TestNewerDisputeDoesNotTrapVoucher(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	_, first := openDispute(cur, phl.MinVouch)
	unbondAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(5)
	resolveAs(cur, first) // no verdict
	openDispute(cur, phl.MinVouch)
	days(2)
	eq(t, "paid", 10*phl.MinVouch, withdrawAs(cur, bob))
}

// #40: the owner can take all free stake, and the full slash is still covered.
func TestOwnerUnbondDuringDispute(cur realm, t *testing.T) {
	disputeSetup(cur)
	_, did := openDispute(cur, phl.MinVouch)
	free := getProfile(auditbot).Self.Free()
	asUser(cur, alice)
	abortsWith(t, cur, "hireling: amount exceeds free self-stake", func(cur realm) { RequestUnbond(cur, auditbot, free+1) })
	RequestUnbond(cross(cur), auditbot, free)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	resolveAs(cur, did)
	eq(t, "full collateral slashed", 0, getProfile(auditbot).Self.Stake)
}

// adv_34: a ban removes the 7-day wait, but not the watermark.
func TestBanKeepsWatermark(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	old := hire(cur, dave, phl.MinVouch, 30)
	acceptJobAs(cur, old)
	unbondAs(cur, bob, auditbot, 10*phl.MinVouch)
	for i := 0; i < phl.StrikeLimit; i++ {
		guiltyVerdict(cur, phl.MinJobPrice)
	}
	eq(t, "older job is open", 0, withdrawAs(cur, bob))
	asUser(cur, alice)
	CancelJob(cross(cur), old)
	got := withdrawAs(cur, bob)
	eq(t, "paid at once, after 3 slashes of 0.2", 10*phl.MinVouch-600_000, got)
}

// Alice hires her own agent from another wallet (dave). She loses money
// whether she wins or loses the dispute.
func TestSelfDealingCostsMoney(cur realm, t *testing.T) {
	for _, choice := range []string{"yes", "no"} {
		disputeSetup(cur)
		price := phl.MinVouch
		deposit := phl.DisputeDeposit(price)
		_, did := openDispute(cur, price)
		voteAs(cur, juror1, did, choice)
		voteAs(cur, juror2, did, choice)
		resolveAs(cur, did)
		before := 4*phl.MinSelfStake + price + deposit
		after := getProfile(auditbot).Self.Stake + balanceOf(alice) + balanceOf(dave)
		if after >= before {
			t.Fatalf("%s: no loss, %d -> %d", choice, before, after)
		}
		t.Logf("verdict %s: alice and dave lose %d ugnot together", choice, before-after)
	}
}

func TestUnpaidDisputeCallsRejectCoins(cur realm, t *testing.T) {
	disputeSetup(cur)
	_, did := openDispute(cur, phl.MinVouch)
	asUser(cur, juror1)
	pay(1)
	abortsWith(t, cur, "hireling: unexpected send", func(cur realm) { Vote(cur, did, "yes", "") })
	abortsWith(t, cur, "hireling: unexpected send", func(cur realm) { Resolve(cur, did) })
}

// owed adds up everything the realm must be able to pay.
func owed() int64 {
	total := treasury
	profiles.Iterate("", "", func(key string, v any) bool {
		total += v.(*Profile).Self.Stake
		return false
	})
	claims.Iterate("", "", func(key string, v any) bool {
		total += v.(*Claim).Stake
		return false
	})
	balances.Iterate("", "", func(key string, v any) bool {
		total += v.(int64)
		return false
	})
	stakes.Iterate("", "", func(key string, v any) bool {
		st := v.(*Stake)
		total += st.Active.TotalAmount + st.Inactive.TotalAmount
		st.positions.Iterate("", "", func(k string, pv any) bool {
			total += pendingRewardOf(st.target, pv.(*Position).Voucher)
			return false
		})
		return false
	})
	unbonds.Iterate("", "", func(key string, v any) bool {
		v.(*unbondQueue).entries.Iterate("", "", func(k string, ev any) bool {
			if e := ev.(*Unbond); e.Owner {
				total += e.Amount // voucher entries are in the Inactive pool
			}
			return false
		})
		return false
	})
	jobs.Iterate("", "", func(key string, v any) bool {
		switch j := v.(*Job); j.Status {
		case JobOpen, JobInProgress, JobDelivered, JobDisputed:
			total += j.Price
		}
		return false
	})
	disputes.Iterate("", "", func(key string, v any) bool {
		if d := v.(*Dispute); !d.Resolved {
			total += d.Deposit
		}
		return false
	})
	return total
}

// adv_32: after every step of a full flow, the realm holds what it owes. Only
// reward rounding may leave a few ugnot over. Other tests also leave coins in
// the realm, so the test compares with what was there at the start.
func TestBooksMatchThroughFullFlow(cur realm, t *testing.T) {
	disputeSetup(cur)
	base := bal(hrl) - owed()
	check := func(step string) {
		extra := bal(hrl) - base - owed()
		if extra < 0 || extra > 10 {
			t.Fatalf("%s: held minus owed is %d", step, extra)
		}
	}
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	vouchAs(cur, carol, auditbot, 3*phl.MinVouch+1)
	check("vouched")
	days(3)
	activateAs(cur, mallory, auditbot)
	check("activated")

	smooth := deliveredJob(cur, phl.MinVouch+7)
	check("delivered")
	asUser(cur, dave)
	Approve(cross(cur), smooth)
	check("approved")

	unbondAs(cur, bob, auditbot, 4*phl.MinVouch)
	asUser(cur, alice)
	RequestUnbond(cross(cur), auditbot, phl.MinVouch)
	check("unbonds requested")

	cancelled := hire(cur, dave, phl.MinVouch+3, 7)
	check("created")
	asUser(cur, alice)
	CancelJob(cross(cur), cancelled)
	check("cancelled")

	for _, choice := range []string{"yes", "no", "abstain"} {
		_, did := openDispute(cur, phl.MinVouch+11)
		check("disputed " + choice)
		voteAs(cur, juror1, did, choice)
		voteAs(cur, juror2, did, choice)
		if choice == "abstain" {
			days(5)
		}
		resolveAs(cur, did)
		check("resolved " + choice)
	}

	days(7)
	for _, who := range []address{alice, bob, carol, dave, juror1, juror2, juror3} {
		withdrawAs(cur, who)
		check("withdrawn by " + who.String())
	}
}

func TestManyDisputesKeepOpenJobsInSync(cur realm, t *testing.T) {
	disputeSetup(cur)
	var open []uint64
	for i := 0; i < 5; i++ {
		_, did := openDispute(cur, phl.MinJobPrice)
		open = append(open, did)
	}
	p := getProfile(auditbot)
	for i, did := range open {
		eq(t, "open jobs before "+strconv.Itoa(i), int64(5-i), int64(p.OpenJobs.Size()))
		eq(t, "locked before "+strconv.Itoa(i), int64(5-i)*200_000, p.Self.Locked)
		voteAs(cur, juror1, did, "no")
		voteAs(cur, juror2, did, "no")
		resolveAs(cur, did)
	}
	eq(t, "all closed", 0, int64(p.OpenJobs.Size())+p.Self.Locked)
}

// A juror who vouches for the agent after the snapshot cannot vote (Wikan's
// note on #41). The seat stays, so the juror counts like an absent one.
func TestJurorWhoVouchesAfterSnapshotCannotVote(cur realm, t *testing.T) {
	// A council wallet cannot vouch (#57), but a juror removed from the
	// council keeps the seat in disputes opened before, and may then vouch.
	disputeSetup(cur)
	_, did := openDispute(cur, phl.MinVouch)
	change := queueAs(cur, teamDeployer, juror1, false)
	days(3)
	asUser(cur, mallory)
	ApplyCouncilChange(cross(cur), change)
	vouchAs(cur, juror1, auditbot, phl.MinVouch) // in warm-up: hasStakeIn counts it
	asUser(cur, juror1)
	abortsWith(t, cur, "hireling: juror has stake in the agent", func(cur realm) { Vote(cur, did, "no", "") })
	eq(t, "seat kept", 3, int64(len(mustDispute(did).jurors)))
}

// The four rules from Wikan's #41 review that keep the slash reachable
// without a freeze.

// Rule 1: one AcceptJob sets the lock, the sequence and the OpenJobs entry.
func TestRuleAcceptSetsLockSeqAndOpenJob(cur realm, t *testing.T) {
	disputeSetup(cur)
	id := hire(cur, dave, 2*phl.MinVouch, 7)
	acceptJobAs(cur, id)
	p := getProfile(auditbot)
	j := mustJob(id)
	eq(t, "lock", 4*phl.MinVouch, p.Self.Locked)
	eq(t, "sequence", 1, int64(j.AcceptSeq))
	eq(t, "profile sequence", 1, int64(p.AcceptSeq))
	if !p.OpenJobs.Has(seqKey(j.AcceptSeq)) {
		t.Fatal("job is not in OpenJobs")
	}
	if !strings.Contains(OpenJobIDs(auditbot), idString(id)) {
		t.Fatal("job is not in OpenJobIDs")
	}
}

// Rule 2: nothing removes a disputed job before Resolve.
func TestRuleDisputedJobCannotLeave(cur realm, t *testing.T) {
	disputeSetup(cur)
	id, _ := openDispute(cur, phl.MinVouch)
	days(10) // past the work deadline and the dispute window
	for _, who := range []address{auditbot, alice, mallory} {
		asUser(cur, who)
		abortsWith(t, cur, "hireling: job cannot be cancelled", func(cur realm) { CancelJob(cur, id) })
	}
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: job is not delivered", func(cur realm) { Release(cur, id) })
	wantStatus(t, id, JobDisputed)
	if !getProfile(auditbot).OpenJobs.Has(seqKey(mustJob(id).AcceptSeq)) {
		t.Fatal("disputed job left OpenJobs")
	}
}

// Rules 3 and 4: Resolve slashes in the same call that removes the job, and
// the owner slash comes only from that job's lock.
func TestRuleResolveSlashesOnlyThatLock(cur realm, t *testing.T) {
	disputeSetup(cur)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, bob, auditbot)
	other := hire(cur, dave, 3*phl.MinVouch, 30)
	acceptJobAs(cur, other)
	id, did := openDispute(cur, phl.MinVouch)
	p := getProfile(auditbot)
	freeBefore := p.Self.Free()
	stakeBefore := p.Self.Stake
	poolBefore := activeVouchedOf(auditbot)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	resolveAs(cur, did)
	// Checked right after Resolve, before any other call.
	eq(t, "owner slash 2x price", stakeBefore-2*phl.MinVouch, p.Self.Stake)
	eq(t, "only the other job stays locked", 6*phl.MinVouch, p.Self.Locked)
	eq(t, "free stake unchanged", freeBefore, p.Self.Free())
	eq(t, "voucher slash in the same call", poolBefore-phl.MinVouch, activeVouchedOf(auditbot))
	if p.OpenJobs.Has(seqKey(mustJob(id).AcceptSeq)) {
		t.Fatal("resolved job is still in OpenJobs")
	}
	if !p.OpenJobs.Has(seqKey(mustJob(other).AcceptSeq)) {
		t.Fatal("the other job left OpenJobs")
	}
}

// Render indexes (#17): open disputes, and one Treasury entry per call that
// added to it, summing to the balance.
func TestOpenDisputesIndex(cur realm, t *testing.T) {
	disputeSetup(cur)
	_, first := openDispute(cur, phl.MinVouch)
	_, second := openDispute(cur, phl.MinVouch)
	eq(t, "two open", 2, int64(openDisputes.Size()))
	voteAs(cur, juror1, first, "no")
	voteAs(cur, juror2, first, "no")
	resolveAs(cur, first)
	eq(t, "one open", 1, int64(openDisputes.Size()))
	if !openDisputes.Has(seqKey(second)) || openDisputes.Has(seqKey(first)) {
		t.Fatal("wrong dispute left in the index")
	}
}

func TestTreasuryLogMatchesBalance(cur realm, t *testing.T) {
	disputeSetup(cur)
	id := deliveredJob(cur, 10*phl.MinVouch)
	asUser(cur, dave)
	Approve(cross(cur), id) // no vouchers: 5% + the 15% voucher share
	guiltyVerdict(cur, phl.MinVouch)
	_, nv := openDispute(cur, phl.MinVouch)
	days(5)
	resolveAs(cur, nv) // no verdict: refund only, no entry

	eq(t, "two entries", 2, int64(treasuryLog.Size()))
	e1 := treasuryLog.Get(seqKey(1)).(*treasuryEntry)
	e2 := treasuryLog.Get(seqKey(2)).(*treasuryEntry)
	if e1.Kind != "job_completed" || e1.JobID != id || e2.Kind != "guilty_verdict" {
		t.Fatalf("entries: %s job %d, %s", e1.Kind, e1.JobID, e2.Kind)
	}
	eq(t, "fee entry", 2*phl.MinVouch, e1.Amount)
	eq(t, "entries sum to the balance", TreasuryBalance(), e1.Amount+e2.Amount)
}
