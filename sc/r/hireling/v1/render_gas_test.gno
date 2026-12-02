package hireling

import (
	"strconv"
	"testing"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// Gas of Render on the heaviest pages (test VM, not measured on chain).
// Measure with
//
//	gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGasRender'
//
// and compare the GAS lines (the one after each PASS line): (At - Setup) /
// renderCalls is the cost of one Render call. The setup has an agent with
// gasVouchers Active positions and 25 jobs; the agent page lists the owner and
// the first 19 vouchers and the graph reads at most graphMaxNodes of them.
//
// Measured on v1.8.0-rc.1, test VM only, not on chain (5 calls per test):
//
//	agent page, 40 vouchers: Setup 118,397,313, At 750,571,837 -> 126.4M per call
//	agent page, 12 vouchers: Setup 37,789,415, At 655,966,589 -> 123.6M per call
//	home page, 40 vouchers, 25 jobs: At 367,828,037 -> 49.9M per call
//	council and treasury (10 calls): At 122,755,620 -> 0.44M per call
//
// The agent page cost does not grow with the number of vouchers (the list and
// the graph are capped). Where the cost goes (the three SVG images, hashing,
// base64) is not measured.
const (
	renderCalls = 5
	gasVouchers = 40
	gasJobs     = 25
)

func gasRenderSetup(cur realm, vouchers, nJobs int) {
	disputeSetup(cur)
	st := ensureStake(auditbot)
	for i := 0; i < vouchers; i++ {
		st.addToPosition(testAddr("rgas"+strconv.Itoa(i)), int64(2+i%7)*phl.MinVouch)
	}
	for i := 0; i < nJobs; i++ {
		lastJobID++
		j := &Job{ID: lastJobID, Agent: auditbot, Hirer: dave, Price: phl.MinJobPrice, Brief: "brief", Status: JobCompleted, CreatedAt: 1_700_000_000 + int64(i)}
		jobs.Set(seqKey(j.ID), j)
	}
}

func gasRender(t *testing.T, route string) {
	for i := 0; i < renderCalls; i++ {
		if out := Render(route); len(out) == 0 {
			t.Fatal("empty page")
		}
	}
}

func TestGasRenderSetup(cur realm, t *testing.T) { gasRenderSetup(cur, gasVouchers, gasJobs) }

func TestGasRenderAgentPage(cur realm, t *testing.T) {
	gasRenderSetup(cur, gasVouchers, gasJobs)
	gasRender(t, "agent/"+auditbot.String())
}

func TestGasRenderAgentPageTwelveVouchers(cur realm, t *testing.T) {
	gasRenderSetup(cur, 12, gasJobs)
	gasRender(t, "agent/"+auditbot.String())
}

func TestGasRenderSetupTwelveVouchers(cur realm, t *testing.T) { gasRenderSetup(cur, 12, gasJobs) }

func TestGasRenderHome(cur realm, t *testing.T) {
	gasRenderSetup(cur, gasVouchers, gasJobs)
	gasRender(t, "")
}

func TestGasRenderCouncilAndTreasury(cur realm, t *testing.T) {
	gasRenderSetup(cur, gasVouchers, gasJobs)
	gasRender(t, "council")
	gasRender(t, "treasury")
}
