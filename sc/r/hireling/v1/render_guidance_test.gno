package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"
)

// Guidance found missing in the 8 Dec Adena run on a local chain (#106).

func TestGuidanceHomeNamesTheRegisterFieldsAndTheSecondStep(t *testing.T) {
	out := renderWith(example(), "")
	uassert.True(t, strings.Contains(out, "In Adena, click ✏️ next to **agent**, **name**, **desc** and **tags** to fill them in."))
	uassert.True(t, strings.Contains(out, "Then open the agent's page (`"+link("agent/")+"<agent address>`) with the agent's wallet and click **Accept as agent**."))
	uassert.True(t, strings.Contains(out, "In Adena, click ✏️ next to **name** and **desc** to fill them in. Both may be empty."))
	uassert.Equal(t, 1, strings.Count(out, walletNote))
}

func TestGuidanceOneClaimWaits(t *testing.T) {
	s := withClaims(newbie, claimRow{Owner: alice, Stake: 10 * gnotU, CreatedAt: nowUnix - daySec})
	out := renderWith(s, "agent/"+newbie.String())
	uassert.True(t, strings.Contains(out, "1 registration claim waits for the agent key to accept."))
	uassert.False(t, strings.Contains(out, "No profile at"))
}

func TestGuidanceInProgressJobOffersDeliver(t *testing.T) {
	out := renderWith(jobSource(jobAt("in_progress")), "job/12")
	b := funcButtons(out, "Deliver")
	uassert.Equal(t, 1, len(b))
	uassert.Equal(t, "Deliver job 12", b[0].label)
	uassert.False(t, strings.Contains(b[0].href, ".send"))
	uassert.True(t, strings.Contains(out, "Deliver is for the agent. In Adena, click ✏️ next to **result** and paste the work."))
	// Past the work deadline the agent can no longer deliver.
	late := jobAt("in_progress")
	late.Deadline = nowUnix - 1
	uassert.Equal(t, 0, len(funcButtons(renderWith(jobSource(late), "job/12"), "Deliver")))
}

func TestGuidanceDisputeNamesEvidence(t *testing.T) {
	out := renderWith(jobSource(jobAt("delivered")), "job/12")
	uassert.True(t, strings.Contains(out, "In Adena, click ✏️ next to **evidence** and say what is wrong."))
	uassert.Equal(t, 1, strings.Count(out, walletNote))
}

func TestGuidanceProfilesLinkToPayouts(t *testing.T) {
	agent := renderWith(example(), "agent/"+auditBot.String())
	uassert.True(t, strings.Contains(agent, "]("+link("voucher/"+alice.String())+")"))
	member := renderWith(example(), "agent/"+bob.String())
	uassert.True(t, strings.Contains(member, "Vouches, payouts and refunds of this address: [payouts →]("+link("voucher/"+bob.String())+")"))
}

func TestGuidanceActiveProfileOffersTopUp(t *testing.T) {
	for _, a := range []address{auditBot, bob} {
		out := renderWith(example(), "agent/"+a.String())
		b := funcButtons(out, "TopUpSelfStake")
		uassert.Equal(t, 1, len(b), a.String())
		uassert.True(t, strings.Contains(b[0].href, ".send=10000000ugnot"))
		uassert.True(t, strings.Contains(out, "Only the owner can top up. More stake raises the score"))
	}
	banned := withProfile(auditBot, func(v *profileView) { v.Status = "banned" })
	uassert.Equal(t, 0, len(funcButtons(renderWith(banned, "agent/"+auditBot.String()), "TopUpSelfStake")))
}

func TestGuidanceVoucherPageSaysWhereWarmupVouchesAre(t *testing.T) {
	out := renderWith(example(), "voucher/"+bob.String())
	uassert.True(t, strings.Contains(out, "A new vouch shows on the agent's page during its 3-day warm-up, and here once it is activated."))
}

// Judges need free test GNOT before any paid button (#106).
func TestGuidanceWalletNoteLinksTheFaucet(t *testing.T) {
	uassert.True(t, strings.Contains(walletNote, "[faucet](https://faucet.gno.land)"))
	uassert.True(t, strings.Contains(renderWith(example(), ""), "Need test GNOT? Get it free from the [faucet](https://faucet.gno.land)."))
}
