package hireling

import (
	"strings"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

const jobDay = int64(86_400)

// jobSetup resets all state and registers auditbot (owner alice) with stake.
func jobSetup(cur realm, stake int64) {
	reset(cur)
	resetJobs()
	registerActiveAgent(cur, stake)
}

// hire makes hirer create a job for auditbot and returns its id.
func hire(cur realm, hirer address, price int64, deadlineDays int) uint64 {
	asUser(cur, hirer)
	pay(price)
	id := CreateJob(cross(cur), auditbot, "audit this realm", deadlineDays)
	noPay()
	return id
}

func acceptJobAs(cur realm, id uint64) {
	asUser(cur, auditbot)
	noPay()
	AcceptJob(cross(cur), id)
}

func deliverAs(cur realm, id uint64) {
	asUser(cur, auditbot)
	noPay()
	Deliver(cross(cur), id, "no bugs found")
}

// abortsWith fails unless fn aborts with exactly want. A failed call in a unit
// test is not rolled back, so nothing after it may rely on state.
func abortsWith(t *testing.T, rlm realm, want string, fn func(realm)) {
	t.Helper()
	did, msg := aborts(fn, rlm)
	if !did || msg != want {
		t.Fatalf("want abort %q, got aborted=%t %q", want, did, msg)
	}
}

func wantStatus(t *testing.T, id uint64, want JobStatus) {
	t.Helper()
	if got := mustJob(id).Status; got != want {
		t.Fatalf("job %d: want %s, got %s", id, want.String(), got.String())
	}
}

func TestCreateJobChecks(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	asUser(cur, dave)
	pay(phl.MinJobPrice - 1)
	abortsWith(t, cur, "hireling: price below minimum", func(cur realm) { CreateJob(cur, auditbot, "x", 0) })
	pay(5*phl.MinVouch + 1)
	abortsWith(t, cur, "hireling: price above capacity", func(cur realm) { CreateJob(cur, auditbot, "x", 0) })
	pay(phl.MinVouch)
	abortsWith(t, cur, "hireling: unknown profile", func(cur realm) { CreateJob(cur, carol, "x", 0) })
	abortsWith(t, cur, "hireling: brief must not be empty", func(cur realm) { CreateJob(cur, auditbot, " \n\t", 0) })
	abortsWith(t, cur, "hireling: brief too long", func(cur realm) {
		CreateJob(cur, auditbot, strings.Repeat("a", phl.MaxBrief+1), 0)
	})
	abortsWith(t, cur, "hireling: invalid deadline", func(cur realm) { CreateJob(cur, auditbot, "x", -1) })
	abortsWith(t, cur, "hireling: invalid deadline", func(cur realm) { CreateJob(cur, auditbot, "x", 31) })
	asUser(cur, alice)
	pay(phl.MinVouch)
	abortsWith(t, cur, "hireling: cannot hire your own agent", func(cur realm) { CreateJob(cur, auditbot, "x", 0) })
	asUser(cur, auditbot)
	pay(phl.MinVouch)
	abortsWith(t, cur, "hireling: cannot hire your own agent", func(cur realm) { CreateJob(cur, auditbot, "x", 0) })
	asCode(cur)
	mustAbort(t, cur, "code realm", func(cur realm) { CreateJob(cur, auditbot, "x", 0) })
	eq(t, "no job stored", 0, int64(jobs.Size()))
}

func TestCreateJobTargetMustBeActiveAgent(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	asUser(cur, bob)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "Bob", "member")
	asUser(cur, dave)
	pay(phl.MinVouch)
	abortsWith(t, cur, "hireling: profile is not an agent", func(cur realm) { CreateJob(cur, bob, "x", 0) })
	for _, s := range []Status{StatusInactive, StatusBanned} {
		seamSetStatus(auditbot, s)
		abortsWith(t, cur, "hireling: profile is not active", func(cur realm) { CreateJob(cur, auditbot, "x", 0) })
	}
}

func TestCreateJobLimitsAndDefaults(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	atMax := hire(cur, dave, 5*phl.MinVouch, 30) // exactly the capacity
	zero := hire(cur, dave, phl.MinJobPrice, 0)
	eq(t, "nothing is locked", 0, getProfile(auditbot).Self.Locked)
	eq(t, "30 days", 30*jobDay, mustJob(atMax).Deadline-mustJob(atMax).CreatedAt)
	eq(t, "0 means 7 days", 7*jobDay, mustJob(zero).Deadline-mustJob(zero).CreatedAt)
	eq(t, "ids start at 1", 1, int64(atMax))
}

func TestWaitingJobsLimit(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	first := hire(cur, dave, phl.MinJobPrice, 1)
	second := hire(cur, dave, phl.MinJobPrice, 1)
	for i := 2; i < phl.MaxWaitingJobs; i++ {
		hire(cur, dave, phl.MinJobPrice, 1)
	}
	acceptJobAs(cur, first) // frees a place
	hire(cur, dave, phl.MinJobPrice, 1)
	days(1) // all waiting jobs have expired, but still count
	asUser(cur, mallory)
	noPay()
	CancelJob(cross(cur), second) // anyone can clear an expired job
	hire(cur, dave, phl.MinJobPrice, 1)
	eq(t, "full", int64(phl.MaxWaitingJobs), int64(getProfile(auditbot).WaitingJobs))
	asUser(cur, dave)
	pay(phl.MinJobPrice)
	abortsWith(t, cur, "hireling: too many waiting jobs", func(cur realm) { CreateJob(cur, auditbot, "x", 1) })
}

func TestAcceptJobLocksAndOrders(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	a := hire(cur, dave, 2*phl.MinVouch, 7)
	b := hire(cur, dave, 3*phl.MinVouch, 7)
	acceptJobAs(cur, b) // accept order, not creation order
	acceptJobAs(cur, a)
	p := getProfile(auditbot)
	eq(t, "locked", 10*phl.MinVouch, p.Self.Locked)
	eq(t, "first accepted", 1, int64(mustJob(b).AcceptSeq))
	eq(t, "second accepted", 2, int64(mustJob(a).AcceptSeq))
	eq(t, "open jobs", 2, int64(p.OpenJobs.Size()))
	eq(t, "no waiting jobs", 0, int64(p.WaitingJobs))
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: job is not open", func(cur realm) { AcceptJob(cur, a) })
}

// adv_25: one deposit cannot back two jobs.
func TestAcceptJobNeedsFreeStake(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	a := hire(cur, dave, 5*phl.MinVouch, 7)
	b := hire(cur, dave, 5*phl.MinVouch, 7)
	acceptJobAs(cur, a)
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: not enough free self-stake", func(cur realm) { AcceptJob(cur, b) })
	wantStatus(t, b, JobOpen)
	eq(t, "one lock", 10*phl.MinVouch, getProfile(auditbot).Self.Locked)
}

func TestAcceptJobCallerAndStatus(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	id := hire(cur, dave, phl.MinVouch, 7)
	asUser(cur, alice)
	abortsWith(t, cur, "hireling: only the agent can do this", func(cur realm) { AcceptJob(cur, id) })
	asUser(cur, auditbot)
	for _, s := range []Status{StatusInactive, StatusBanned} {
		seamSetStatus(auditbot, s)
		abortsWith(t, cur, "hireling: profile is not active", func(cur realm) { AcceptJob(cur, id) })
	}
	abortsWith(t, cur, "hireling: unknown job", func(cur realm) { AcceptJob(cur, 99) })
}

func TestAcceptBoundaryIsAcceptWindow(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	ok := hire(cur, dave, phl.MinVouch, 7)
	late := hire(cur, dave, phl.MinVouch, 7)
	testing.SkipHeights(2*day - 1) // 5 s before the accept window ends
	acceptJobAs(cur, ok)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: cannot cancel this job yet", func(cur realm) { CancelJob(cur, late) })
	testing.SkipHeights(1)
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: accept deadline passed", func(cur realm) { AcceptJob(cur, late) })
	asUser(cur, mallory)
	CancelJob(cross(cur), late)
	wantStatus(t, late, JobCancelled)
	eq(t, "refund to the hirer", phl.MinVouch, balanceOf(dave))
	eq(t, "nothing to the caller", 0, balanceOf(mallory))
}

func TestAcceptBoundaryIsWorkDeadline(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	id := hire(cur, dave, phl.MinVouch, 1)
	days(1)
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: accept deadline passed", func(cur realm) { AcceptJob(cur, id) })
	asUser(cur, mallory)
	CancelJob(cross(cur), id)
	wantStatus(t, id, JobCancelled)
}

func TestDeliverChecks(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	id := hire(cur, dave, phl.MinVouch, 1)
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: job is not in progress", func(cur realm) { Deliver(cur, id, "x") })
	acceptJobAs(cur, id)
	asUser(cur, alice)
	abortsWith(t, cur, "hireling: only the agent can do this", func(cur realm) { Deliver(cur, id, "x") })
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: result must not be empty", func(cur realm) { Deliver(cur, id, "  ") })
	abortsWith(t, cur, "hireling: result too long", func(cur realm) {
		Deliver(cur, id, strings.Repeat("a", phl.MaxResult+1))
	})
	testing.SkipHeights(day - 1)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: cannot cancel this job yet", func(cur realm) { CancelJob(cur, id) })
	testing.SkipHeights(1)
	asUser(cur, auditbot)
	abortsWith(t, cur, "hireling: work deadline passed", func(cur realm) { Deliver(cur, id, "x") })
	asUser(cur, mallory)
	CancelJob(cross(cur), id)
	p := getProfile(auditbot)
	eq(t, "unlocked", 0, p.Self.Locked)
	eq(t, "closed", 0, int64(p.OpenJobs.Size()))
	eq(t, "refund", phl.MinVouch, balanceOf(dave))
}

func TestDeliverAtLimitsThenCannotCancel(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	id := hire(cur, dave, phl.MinVouch, 1)
	acceptJobAs(cur, id)
	testing.SkipHeights(day - 1)
	seamSetStatus(auditbot, StatusBanned) // accepted jobs continue after a ban
	asUser(cur, auditbot)
	Deliver(cross(cur), id, strings.Repeat("a", phl.MaxResult))
	wantStatus(t, id, JobDelivered)
	eq(t, "lock stays", 2*phl.MinVouch, getProfile(auditbot).Self.Locked)
	asUser(cur, alice)
	abortsWith(t, cur, "hireling: job cannot be cancelled", func(cur realm) { CancelJob(cur, id) })
}

func TestAgentAndOwnerCancelEarly(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	a := hire(cur, dave, phl.MinVouch, 7)
	b := hire(cur, dave, phl.MinVouch, 7)
	acceptJobAs(cur, b)
	asUser(cur, dave)
	abortsWith(t, cur, "hireling: cannot cancel this job yet", func(cur realm) { CancelJob(cur, b) })
	asUser(cur, auditbot)
	CancelJob(cross(cur), a)
	asUser(cur, alice)
	CancelJob(cross(cur), b)
	p := getProfile(auditbot)
	eq(t, "refunds", 2*phl.MinVouch, balanceOf(dave))
	eq(t, "unlocked", 0, p.Self.Locked)
	eq(t, "no waiting jobs", 0, int64(p.WaitingJobs))
	eq(t, "no live jobs", 0, int64(liveJobs.Size()))
	abortsWith(t, cur, "hireling: job cannot be cancelled", func(cur realm) { CancelJob(cur, b) })
}

func TestApproveSplitsFee(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	price := phl.MinVouch + 7
	id := hire(cur, dave, price, 7)
	acceptJobAs(cur, id)
	deliverAs(cur, id)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: only the hirer can do this", func(cur realm) { Approve(cur, id) })
	asUser(cur, dave)
	Approve(cross(cur), id)
	owner, vouchers, fee := phl.SplitFee(price)
	eq(t, "owner", owner, balanceOf(alice))
	eq(t, "vouchers", vouchers, pendingRewardOf(auditbot, bob)+getStake(auditbot).Active.RewardRemainder/1_000_000)
	eq(t, "treasury", fee, treasury)
	eq(t, "unlocked", 0, getProfile(auditbot).Self.Locked)
	eq(t, "closed", 0, int64(getProfile(auditbot).OpenJobs.Size()))
	wantStatus(t, id, JobCompleted)
	asUser(cur, dave)
	abortsWith(t, cur, "hireling: job is not delivered", func(cur realm) { Approve(cur, id) })
}

func TestReleaseBoundaryNoVouchers(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	id := hire(cur, dave, phl.MinVouch, 7)
	acceptJobAs(cur, id)
	deliverAs(cur, id)
	testing.SkipHeights(3*day - 1)
	asUser(cur, mallory)
	abortsWith(t, cur, "hireling: dispute window is still open", func(cur realm) { Release(cur, id) })
	testing.SkipHeights(1)
	Release(cross(cur), id)
	owner, vouchers, fee := phl.SplitFee(phl.MinVouch)
	eq(t, "owner", owner, balanceOf(alice))
	eq(t, "treasury gets the voucher share too", vouchers+fee, treasury)
	wantStatus(t, id, JobCompleted)
}

// adv_27: a voucher waits for older jobs, and is paid once they close.
func TestVoucherWaitsForRealJob(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	vouchAs(cur, bob, auditbot, 10*phl.MinVouch)
	days(3)
	activateAs(cur, mallory, auditbot)
	old := hire(cur, dave, phl.MinVouch, 30)
	acceptJobAs(cur, old)
	unbondAs(cur, bob, auditbot, 10*phl.MinVouch)
	newer := hire(cur, dave, phl.MinVouch, 30)
	acceptJobAs(cur, newer)
	days(7)
	eq(t, "older job is open", 0, withdrawAs(cur, bob))
	asUser(cur, alice)
	CancelJob(cross(cur), old)
	eq(t, "newer job does not block", 10*phl.MinVouch, withdrawAs(cur, bob))
}

func TestUnpaidJobCallsRejectCoins(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	id := hire(cur, dave, phl.MinVouch, 7)
	asUser(cur, dave)
	pay(1)
	want := "hireling: unexpected send"
	abortsWith(t, cur, want, func(cur realm) { AcceptJob(cur, id) })
	abortsWith(t, cur, want, func(cur realm) { Deliver(cur, id, "x") })
	abortsWith(t, cur, want, func(cur realm) { Approve(cur, id) })
	abortsWith(t, cur, want, func(cur realm) { Release(cur, id) })
	abortsWith(t, cur, want, func(cur realm) { CancelJob(cur, id) })
}

func TestOpenJobIDsAndJobJSON(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	a := hire(cur, dave, phl.MinVouch, 7)
	b := hire(cur, dave, phl.MinVouch, 7)
	c := hire(cur, dave, phl.MinVouch, 7)
	acceptJobAs(cur, a)
	acceptJobAs(cur, b)
	deliverAs(cur, a)
	if got := OpenJobIDs(auditbot); got != "2,3" {
		t.Fatalf("want 2,3, got %q", got)
	}
	if got := OpenJobIDs(carol); got != "" {
		t.Fatalf("want empty, got %q", got)
	}
	_ = c
	if got := JobJSON(99); got != "{}" {
		t.Fatalf("unknown job: %q", got)
	}
	mustJob(a).Brief = "a\"b\n"
	got := JobJSON(a)
	for _, want := range []string{
		`{"id":1,"agent":"` + auditbot.String() + `","hirer":"` + dave.String() + `","price":1000000`,
		`"brief":"a\"b\n","result":"no bugs found","status":"delivered"`,
		`"disputeId":0}`,
	} {
		if !strings.Contains(got, want) {
			t.Fatalf("missing %s in %s", want, got)
		}
	}
}

// #45: cancelling an accepted job gives the agent a strike, whoever cancels it.
// The hirer is refunded, the lock is released and nothing is slashed.
func TestCancelAcceptedJobGivesStrike(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	byAgent := hire(cur, dave, phl.MinVouch, 7)
	byOwner := hire(cur, dave, phl.MinVouch, 7)
	late := hire(cur, dave, phl.MinVouch, 1)
	acceptJobAs(cur, byAgent)
	acceptJobAs(cur, byOwner)
	acceptJobAs(cur, late)

	asUser(cur, auditbot)
	CancelJob(cross(cur), byAgent)
	eq(t, "agent cancel: 1 strike", 1, int64(getProfile(auditbot).Strikes))

	asUser(cur, alice)
	CancelJob(cross(cur), byOwner)
	eq(t, "owner cancel: 2 strikes", 2, int64(getProfile(auditbot).Strikes))

	days(1) // the work deadline of late passes
	asUser(cur, mallory)
	CancelJob(cross(cur), late)
	p := getProfile(auditbot)
	eq(t, "stranger cancel after the deadline: 3 strikes", 3, int64(p.Strikes))
	eq(t, "refunds", 3*phl.MinVouch, balanceOf(dave))
	eq(t, "every lock released", 0, p.Self.Locked)
	eq(t, "no slash", phl.MinSelfStake, p.Self.Stake)
	eq(t, "no open jobs", 0, int64(p.OpenJobs.Size()))
	eq(t, "nothing to the treasury", 0, TreasuryBalance())
}

func TestCancelOpenJobGivesNoStrike(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	byAgent := hire(cur, dave, phl.MinVouch, 7)
	expired := hire(cur, dave, phl.MinVouch, 1)
	asUser(cur, auditbot)
	CancelJob(cross(cur), byAgent)
	days(1)
	asUser(cur, mallory)
	CancelJob(cross(cur), expired)
	eq(t, "no strike", 0, int64(getProfile(auditbot).Strikes))
	eq(t, "refunds", 2*phl.MinVouch, balanceOf(dave))
}

func TestThirdCancelStrikeBans(cur realm, t *testing.T) {
	jobSetup(cur, phl.MinSelfStake)
	for i := 0; i < phl.StrikeLimit; i++ {
		id := hire(cur, dave, phl.MinVouch, 7)
		acceptJobAs(cur, id)
		asUser(cur, auditbot)
		CancelJob(cross(cur), id)
	}
	p := getProfile(auditbot)
	if p.Status != StatusBanned {
		t.Fatalf("want banned after %d strikes, got status %d", phl.StrikeLimit, p.Status)
	}
	eq(t, "owner ban count", 1, int64(bannedCountOf(alice)))
	eq(t, "banned scores 0", 0, TrustScore(auditbot))
}
