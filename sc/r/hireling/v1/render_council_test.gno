package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

const spec_footer = "---\n\n[The Guild Hall](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1)  [Council](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:council)  [Treasury](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:treasury)  [Source](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1$source)\n\nTestnet only. Hireling is not affiliated with Gno.land.\n"

func (f *fakeSource) councilMembers(offset, limit int) ([]councilRow, int) {
	rows := f.council
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func (f *fakeSource) openDisputes(offset, limit int) ([]openDisputeRow, int) {
	rows := f.openDisp
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func (f *fakeSource) queuedChanges(offset, limit int) ([]changeRow, int) {
	rows := f.changes
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func (f *fakeSource) treasuryBalance() int64 { return f.treasury }

func (f *fakeSource) treasuryIncoming(offset, limit int) ([]incomingRow, int) {
	rows := f.incoming
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func houseSource() *fakeSource {
	s := example()
	s.council = []councilRow{{Addr: rjuror1, Name: "Juror1", Since: 1795564800}}
	s.openDisp = []openDisputeRow{{ID: 3, JobID: 12, Voted: 2, Eligible: 3, Ends: nowUnix + 2*daySec}}
	s.changes = []changeRow{{ID: 1, Member: testutils.TestAddress("juror4"), Name: "Juror4", Add: true, At: nowUnix + 2*daySec}}
	s.treasury = 70 * gnotU // not the 64.5 of stats(), so the page must use treasuryBalance()
	s.incoming = []incomingRow{
		{At: 1795788000, Kind: "fee", JobID: 12, Amount: 2_500_000},
		{At: 1795701600, Kind: "slash", DisputeID: 2, Amount: 30 * gnotU},
	}
	return s
}

func TestRenderCouncilPage(t *testing.T) {
	withSource(houseSource(), func() {
		out := Render("council")
		uassert.True(t, strings.HasPrefix(out, "# Council\n\n"))
		uassert.True(t, strings.Contains(out, "Three jurors judge disputes. In this demo the jurors are the Hireling team. A self-governing council is on the roadmap.\n"))
		uassert.True(t, strings.Contains(out, "| Juror | Since |\n|---|---|\n| Juror1 "+tick+short(rjuror1)+tick+" | 25 Nov 2026 |\n"))
		uassert.True(t, strings.Contains(out, "## Open disputes\n\n| Dispute | Job | Votes | Ends |\n|---|---|---:|---|\n| [3](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/3) | [12](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/12) | 2 of 3 | "+utc(nowUnix+2*daySec)+" |\n"))
		uassert.True(t, strings.Contains(out, "## Queued changes\n\n| Change | Takes effect |\n|---|---|\n| Add Juror4 "+tick+short(testutils.TestAddress("juror4"))+tick+" | "+utc(nowUnix+2*daySec)+" |\n"))
		uassert.True(t, strings.Contains(out, "\nChanges wait 3 days and never apply to disputes already open.\n"))
		uassert.True(t, strings.HasSuffix(out, spec_footer))
	})
}

func TestRenderCouncilTimelockComesFromTheSource(t *testing.T) {
	s := houseSource()
	// The text says "3 days" because CouncilTimelock is 3 days; the page prints
	// it from params so a change of the constant cannot leave a stale sentence.
	withSource(s, func() {
		uassert.True(t, strings.Contains(Render("council"), "Changes wait "+plural(s.params().TimelockDays, "day")+" and never apply"))
	})
}

func TestRenderCouncilRemoveChangeAndEmptyStates(t *testing.T) {
	s := houseSource()
	s.changes[0].Add = false
	withSource(s, func() {
		uassert.True(t, strings.Contains(Render("council"), "| Remove Juror4 "))
	})
	withSource(example(), func() {
		out := Render("council")
		uassert.True(t, strings.Contains(out, "No jurors yet."))
		uassert.True(t, strings.Contains(out, "No open disputes."))
		uassert.True(t, strings.Contains(out, "No changes are queued."))
		uassert.True(t, strings.Contains(out, "Changes wait 3 days and never apply to disputes already open."))
	})
}

func TestRenderCouncilEscapesNames(t *testing.T) {
	s := houseSource()
	s.council[0].Name = "Ju|ror [x](http://evil) <b>"
	s.changes[0].Name = "Ch|ange [y](http://evil)"
	withSource(s, func() {
		out := Render("council")
		uassert.False(t, strings.Contains(out, "[x](http://evil)"))
		uassert.False(t, strings.Contains(out, "[y](http://evil)"))
		uassert.False(t, strings.Contains(strings.ReplaceAll(out, `\<`, ""), "<b>"))
		for _, line := range strings.Split(out, "\n") {
			if strings.Contains(line, short(rjuror1)) {
				uassert.Equal(t, 3, strings.Count(strings.ReplaceAll(line, `\|`, ""), "|"))
			}
		}
	})
}

func TestRenderCouncilListsArePaged(t *testing.T) {
	s := houseSource()
	s.openDisp = nil
	for i := 0; i < 25; i++ {
		s.openDisp = append(s.openDisp, openDisputeRow{ID: uint64(100 + i), JobID: uint64(i + 1), Voted: 1, Eligible: 3, Ends: nowUnix + daySec})
	}
	withSource(s, func() {
		p1 := Render("council")
		uassert.Equal(t, 20, strings.Count(p1, "| 1 of 3 |"))
		uassert.True(t, strings.Contains(p1, "[Next 5 disputes](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:council?disputes=2)"))
		p2 := Render("council?disputes=2")
		uassert.Equal(t, 5, strings.Count(p2, "| 1 of 3 |"))
		uassert.True(t, strings.Contains(p2, "[Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:council?disputes=1)"))
		uassert.True(t, strings.Contains(p2, "| Juror1 ")) // the other lists stay on their first page
	})
}

func TestRenderTreasuryPage(t *testing.T) {
	withSource(houseSource(), func() {
		out := Render("treasury")
		uassert.True(t, strings.HasPrefix(out, "# Guild Treasury\n\n70 GNOT. The treasury has no withdrawal function, so nobody can take it out, including the team.\n"))
		uassert.True(t, strings.Contains(out, "## Incoming funds\n\n| Date | Source | Amount |\n|---|---|---:|\n"))
		uassert.True(t, strings.Contains(out, "| 27 Nov 2026 | Fee from [job 12](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/12) | 2.5 GNOT |\n"))
		uassert.True(t, strings.Contains(out, "| 26 Nov 2026 | Slash after [dispute 2](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/2) | 30 GNOT |\n"))
		uassert.False(t, strings.Contains(out, "<gno-button"))
		uassert.False(t, strings.Contains(out, "64.5 GNOT"))
		uassert.True(t, strings.HasSuffix(out, spec_footer))
	})
}

func TestRenderTreasuryBalanceIsTheSourceBalance(t *testing.T) {
	s := houseSource()
	s.treasury = 1_234_567
	withSource(s, func() {
		uassert.True(t, strings.Contains(Render("treasury"), "\n\n1.234567 GNOT. The treasury has no withdrawal function"))
	})
	s.treasury = 0
	s.incoming = nil
	withSource(s, func() {
		out := Render("treasury")
		uassert.True(t, strings.Contains(out, "\n\n0 GNOT. The treasury has no withdrawal function"))
		uassert.True(t, strings.Contains(out, "No funds yet."))
	})
}

func TestRenderTreasuryIncomingIsPaged(t *testing.T) {
	s := houseSource()
	s.incoming = nil
	for i := 0; i < 45; i++ {
		s.incoming = append(s.incoming, incomingRow{At: nowUnix - int64(i)*daySec, Kind: "fee", JobID: uint64(i + 1), Amount: gnotU})
	}
	withSource(s, func() {
		p1 := Render("treasury")
		uassert.Equal(t, 20, strings.Count(p1, "| Fee from [job "))
		uassert.True(t, strings.Contains(p1, "[Next 20 entries](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:treasury?page=2)"))
		p3 := Render("treasury?page=3")
		uassert.Equal(t, 5, strings.Count(p3, "| Fee from [job "))
		uassert.True(t, strings.Contains(p3, "[Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:treasury?page=2)"))
	})
}

func TestRenderFooterOnEveryPage(t *testing.T) {
	s := houseSource()
	s = jobAndDispute(s)
	withSource(s, func() {
		for _, p := range []string{"", "agent/" + auditBot.String(), "agent/" + newbie.String(), "voucher/" + bob.String(), "voucher/" + newbie.String(),
			"job/12", "job/99", "job/x", "dispute/3", "dispute/99", "council", "treasury", "agent/nope", "voucher/nope", "nope"} {
			out := Render(p)
			urequire.True(t, strings.HasSuffix(out, spec_footer), p)
		}
	})
}

func jobAndDispute(s *fakeSource) *fakeSource {
	s.jobViews = map[uint64]jobView{12: jobAt("disputed")}
	s.disputeViews = map[uint64]disputeView{3: disputeAt(), 2: disputeAt()}
	s.voteRows = map[uint64][]voteRow{3: votesAt()}
	return s
}

// Every internal link on every page must resolve (review item 5).
func TestRenderLinksAllResolveEveryPage(t *testing.T) {
	s := jobAndDispute(houseSource())
	withSource(s, func() {
		pages := []string{"", "agent/" + auditBot.String(), "agent/" + bob.String(), "voucher/" + bob.String(), "job/12", "job/99",
			"dispute/3", "dispute/99", "council", "treasury"}
		for _, p := range pages {
			out := Render(p)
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
				page := Render(target)
				uassert.False(t, strings.HasPrefix(page, "# Page not found"), p+" -> "+target)
			}
		}
	})
}

func TestRenderCouncilAndTreasuryHaveNoRatesOrFreezeText(t *testing.T) {
	withSource(houseSource(), func() {
		for _, p := range []string{"council", "treasury"} {
			low := strings.ToLower(Render(p))
			for _, bad := range []string{"jobs done", "success rate", "freeze", "frozen"} {
				uassert.False(t, strings.Contains(low, bad), p+bad)
			}
		}
	})
}
