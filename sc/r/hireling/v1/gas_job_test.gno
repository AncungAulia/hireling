package hireling

import (
	"strconv"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// Gas of Approve and of a guilty Resolve with 1 and with 1,000 active vouchers
// (test VM, not measured on chain; adv_09, PRD 10). Measure with
//
//	gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGasJob'
//
// and read the GAS line after each PASS line. Filetests have no per-call gas
// meter, so this file takes the approach of gas_score_test.gno: a SetupN test
// builds the state and an AtN test builds the same state and then makes the
// measured call, so (AtN - SetupN) is the gas of that call alone. The rule is
// gas at 1,000 <= 1.05 x gas at 1.
//
// Measured on v1.8.0-rc.1, test VM only, with each voucher at MinVouch (the
// AtN and SetupN lines are the GAS values after the PASS lines):
//
//	Approve   Setup1 7,047,047         At1 7,791,065         -> 744,018
//	          Setup1000 5,321,118,025  At1000 5,321,862,043  -> 744,018   ratio 1.000
//	Resolve   Setup1 9,073,035         At1 10,322,580        -> 1,249,545
//	(guilty)  Setup1000 5,323,502,503  At1000 5,324,755,728  -> 1,253,225 ratio 1.003
//
// Both ratios are below 1.05: the cost does not grow with the number of
// vouchers, because both calls touch pool totals and the job, never the
// positions.
const gasJobPrice = phl.MinVouch

// gasJobVouchers has n distinct wallets each vouch MinVouch for auditbot, then
// waits out the warm-up and activates every vouch through the public calls.
func gasJobVouchers(cur realm, n int) {
	for i := 0; i < n; i++ {
		asUser(cur, testAddr("gasv"+strconv.Itoa(i)))
		pay(phl.MinVouch)
		Vouch(cross(cur), auditbot)
	}
	noPay()
	days(3)
	asUser(cur, mallory)
	noPay()
	for ensureStake(auditbot).pending.Size() > 0 {
		Activate(cross(cur), auditbot)
	}
	if got := activeVouchedOf(auditbot); got != int64(n)*phl.MinVouch {
		panic("gas setup: active vouched " + strconv.FormatInt(got, 10))
	}
}

// gasJobSetup is S0 with n vouchers (auditbot owned by alice, three test
// jurors) followed by a delivered job.
func gasJobSetup(cur realm, n int) uint64 {
	disputeSetup(cur)
	gasJobVouchers(cur, n)
	return deliveredJob(cur, gasJobPrice)
}

func gasJobApprove(cur realm, t *testing.T, n int) {
	id := gasJobSetup(cur, n)
	asUser(cur, dave)
	noPay()
	Approve(cross(cur), id)
	wantStatus(t, id, JobCompleted)
}

// gasJobDisputeSetup adds a dispute with two yes votes, so Resolve is guilty.
func gasJobDisputeSetup(cur realm, n int) uint64 {
	id := gasJobSetup(cur, n)
	did := disputeJob(cur, id)
	voteAs(cur, juror1, did, "yes")
	voteAs(cur, juror2, did, "yes")
	return did
}

func gasJobResolve(cur realm, t *testing.T, n int) {
	did := gasJobDisputeSetup(cur, n)
	before := activeVouchedOf(auditbot)
	resolveAs(cur, did)
	if d := mustDispute(did); d.Outcome != phl.Guilty {
		t.Fatalf("want a guilty verdict, got %v", d.Outcome)
	}
	if activeVouchedOf(auditbot) >= before {
		t.Fatalf("vouchers were not slashed")
	}
}

func TestGasJobApproveSetup1(cur realm, t *testing.T)    { gasJobSetup(cur, 1) }
func TestGasJobApproveSetup1000(cur realm, t *testing.T) { gasJobSetup(cur, 1000) }
func TestGasJobApproveAt1(cur realm, t *testing.T)       { gasJobApprove(cur, t, 1) }
func TestGasJobApproveAt1000(cur realm, t *testing.T)    { gasJobApprove(cur, t, 1000) }

func TestGasJobResolveSetup1(cur realm, t *testing.T)    { gasJobDisputeSetup(cur, 1) }
func TestGasJobResolveSetup1000(cur realm, t *testing.T) { gasJobDisputeSetup(cur, 1000) }
func TestGasJobResolveAt1(cur realm, t *testing.T)       { gasJobResolve(cur, t, 1) }
func TestGasJobResolveAt1000(cur realm, t *testing.T)    { gasJobResolve(cur, t, 1000) }
