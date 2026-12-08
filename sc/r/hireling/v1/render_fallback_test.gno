package hireling

import (
	"strconv"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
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
	uassert.True(t, strings.Contains(out, "Has no active vouches yet. A new vouch shows on the agent's page during its 3-day warm-up, and here once it is activated."))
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

// Without a ranking, the home page lists registered profiles in address order,
// one page of 20 at a time, and says it is not ranked by score (#75).
func TestHomeListsRegisteredProfilesWithoutRanking(t *testing.T) {
	f := example()
	for i := 0; i < 25; i++ {
		kind, name := "agent", "Bot"+strconv.Itoa(i)
		if i == 3 {
			kind, name = "member", "Evil | [x](http://evil.example)"
		}
		f.reg = append(f.reg, registeredRow{Addr: testutils.TestAddress("reg" + strconv.Itoa(i)), Name: name, Kind: kind, Status: "active"})
	}
	withSource(liteSource{f}, func() {
		p1 := Render("")
		uassert.True(t, strings.Contains(p1, "## Agents\n\n"+rankingUnavailable+"\n\n"))
		uassert.True(t, strings.Contains(p1, "### Registered profiles\n\n"))
		uassert.True(t, strings.Contains(p1, "not ranked by score"))
		uassert.True(t, strings.Contains(p1, "| Profile | Kind | Status |\n|---|---|---|\n"))
		uassert.True(t, strings.Contains(p1, "| member | active |"))
		uassert.False(t, strings.Contains(p1, "http://evil.example"))
		uassert.True(t, strings.Contains(p1, "[Next 5 profiles]("+wantURL+"?page=2)"))
		uassert.False(t, strings.Contains(p1, "Top agents"))
		p2 := Render("?page=2")
		uassert.True(t, strings.Contains(p2, "Page 2 of 2."))
		uassert.True(t, strings.Contains(p2, "[Previous]("+wantURL+"?page=1)"))
		uassert.True(t, strings.Contains(p2, short(testutils.TestAddress("reg24"))))
		uassert.False(t, strings.Contains(p2, short(testutils.TestAddress("reg0"))))
	})
}

func TestHomeRegisteredProfilesEmpty(t *testing.T) {
	f := example()
	f.reg = nil
	withSource(liteSource{f}, func() {
		out := Render("")
		uassert.False(t, strings.Contains(out, "| Profile | Kind | Status |"))
	})
}
