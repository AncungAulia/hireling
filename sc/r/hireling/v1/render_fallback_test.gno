package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"
)

// liteSource is a source with the limits of the realm: no ranking, no stake
// split, no Since for council members, owner history by count only.
type liteSource struct{ *fakeSource }

func (liteSource) rankingNote() string { return rankingUnavailable }

func (l liteSource) stats() homeStats {
	return homeStats{Lite: true, Profiles: 3, Agents: 2, Members: 1, JobsWaiting: 1, JobsInProgress: 2, JobsDisputed: 1, Banned: 1, Locked: 9 * gnotU, Treasury: 2 * gnotU}
}

func (l liteSource) profile(a address) (profileView, bool) {
	v, ok := l.fakeSource.profile(a)
	v.OwnerCountsOnly, v.BannedCount = true, 0
	v.OwnedAgents, v.BannedAgents = 0, nil
	return v, ok
}

func TestHomeWithoutRankingShowsOneNoteAndNoTable(t *testing.T) {
	withSource(liteSource{example()}, func() {
		out := Render("")
		uassert.True(t, strings.Contains(out, "## Agents\n\n"+rankingUnavailable+"\n\n"))
		uassert.Equal(t, "Ranking by trust score is not on chain yet.", rankingUnavailable)
		uassert.False(t, strings.Contains(out, "Top agents"))
		uassert.False(t, strings.Contains(out, "| # | Agent | Score |"))
		uassert.False(t, strings.Contains(out, "No agents yet"))
		uassert.True(t, strings.Contains(out, "## Latest jobs"))
	})
}

func TestOwnerHistoryFromBanCountOnly(t *testing.T) {
	withSource(liteSource{example()}, func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.Contains(out, "has had no agent banned."))
		uassert.False(t, strings.Contains(out, "owns "))
	})
	withSource(bannedSource{liteSource{example()}}, func() {
		uassert.True(t, strings.Contains(Render("agent/"+auditBot.String()), "has had 2 agents banned."))
	})
}

type bannedSource struct{ liteSource }

func (b bannedSource) profile(a address) (profileView, bool) {
	v, ok := b.liteSource.profile(a)
	v.BannedCount = 2
	return v, ok
}

func TestCouncilWithoutSinceLeavesTheColumnOut(t *testing.T) {
	s := example()
	s.council = []councilRow{{Addr: rjuror1, Name: "Juror1"}, {Addr: rjuror2}}
	withSource(s, func() {
		out := Render("council")
		uassert.True(t, strings.Contains(out, "| Juror |\n|---|\n| Juror1 "+tick+short(rjuror1)+tick+" |\n| "+tick+short(rjuror2)+tick+" |\n"))
		uassert.False(t, strings.Contains(out, "Since"))
		uassert.False(t, strings.Contains(out, "1970"))
	})
}

func TestTreasuryDepositRow(t *testing.T) {
	s := example()
	s.incoming = []incomingRow{{At: nowUnix, Kind: "deposit", JobID: 12, DisputeID: 4, Amount: gnotU / 2}}
	withSource(s, func() {
		out := Render("treasury")
		uassert.True(t, strings.Contains(out, "| 28 Nov 2026 | Fee and deposit left after [dispute 4](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/4) | 0.5 GNOT |\n"), out)
		uassert.False(t, strings.Contains(out, "Slash after"))
	})
}

func TestVoucherPageWithNoVouchesStillOffersWithdraw(t *testing.T) {
	s := example()
	s.rewards[newbie] = 3 * gnotU // a hirer's refund, say
	out := renderWith(s, "voucher/"+newbie.String())
	uassert.True(t, strings.Contains(out, "Vouches for no agents yet."))
	uassert.True(t, strings.Contains(out, "3 GNOT ready to withdraw."))
	uassert.Equal(t, 1, len(funcButtons(out, "Withdraw")))
	none := renderWith(example(), "voucher/"+newbie.String())
	uassert.Equal(t, 0, len(funcButtons(none, "Withdraw")))
}

func TestInactiveProfileHasNoScoreFormula(t *testing.T) {
	s := withProfile(auditBot, func(v *profileView) { v.Status = "inactive"; v.Score = 0 })
	out := renderWith(s, "agent/"+auditBot.String())
	uassert.True(t, strings.Contains(out, "Only an active profile has a score; this one scores 0."))
	uassert.False(t, strings.Contains(out, "score = floor("))
}
