package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

var (
	rjuror1 = testutils.TestAddress("rjuror1")
	rjuror2 = testutils.TestAddress("rjuror2")
	rjuror3 = testutils.TestAddress("rjuror3")
)

func (f *fakeSource) dispute(id uint64) (disputeView, bool) {
	d, ok := f.disputeViews[id]
	return d, ok
}

func (f *fakeSource) disputeVotes(id uint64, offset, limit int) ([]voteRow, int) {
	rows := f.voteRows[id]
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func disputeAt() disputeView {
	return disputeView{
		ID: 3, JobID: 12, Hirer: dave, HirerName: "Dave", Agent: auditBot, AgentName: "AuditBot",
		Price: 50 * gnotU, Deposit: 5 * gnotU, Evidence: "The result claims 3 findings, but the brief lists 5.",
		VotingEnds: nowUnix + 2*daySec, Voted: 2, Eligible: 3,
	}
}

func votesAt() []voteRow {
	return []voteRow{
		{Juror: rjuror1, Name: "Juror1", Choice: "yes", Reason: "Missed two required checks."},
		{Juror: rjuror2, Name: "Juror2", Choice: "no", Reason: "The brief did not require line numbers."},
		{Juror: rjuror3, Name: "Juror3"},
	}
}

func disputePage(d disputeView, votes []voteRow, path string) string {
	s := example()
	s.disputeViews = map[uint64]disputeView{d.ID: d}
	s.voteRows = map[uint64][]voteRow{d.ID: votes}
	var out string
	withSource(s, func() { out = Render(path) })
	return out
}

func TestRenderDisputeHeaderEvidenceAndVotes(t *testing.T) {
	out := disputePage(disputeAt(), votesAt(), "dispute/3")
	uassert.True(t, strings.HasPrefix(out, "# Dispute 3\n\n"))
	uassert.True(t, strings.Contains(out, "Dave "+tick+short(dave)+tick+" against AuditBot "+tick+short(auditBot)+tick+" on [job 12](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/12).\n"))
	uassert.True(t, strings.Contains(out, "Deposit 5 GNOT. Voting ends "+utc(nowUnix+2*daySec)+".\n"))
	uassert.True(t, strings.Contains(out, "## Evidence\n\n> The result claims 3 findings, but the brief lists 5\\.\n"))
	uassert.True(t, strings.Contains(out, "| Juror | Vote | Reason |\n|---|---|---|\n"))
	uassert.True(t, strings.Contains(out, "| Juror1 "+tick+short(rjuror1)+tick+` | <gno-icon name="caution" /> guilty | Missed two required checks`))
	uassert.True(t, strings.Contains(out, "| Juror2 "+tick+short(rjuror2)+tick+` | <gno-icon name="close-circle" /> not guilty | `))
	uassert.True(t, strings.Contains(out, "| Juror3 "+tick+short(rjuror3)+tick+` | <gno-icon name="clock" /> waiting |  |`))
	uassert.True(t, strings.Contains(out, "\n2 of 3 voted. A verdict needs a majority of eligible jurors who did not abstain, and at least 2 matching votes. Jurors who have not voted still count.\n"))
}

func TestRenderDisputeEvidenceIsEscapedBlockQuote(t *testing.T) {
	d := disputeAt()
	d.Evidence = "## Heading\n[link](x)\n<img src=x>\n\nend"
	out := disputePage(d, votesAt(), "dispute/3")
	sec := section(out, "## Evidence\n", "## Votes\n")
	urequire.True(t, sec != "")
	for _, line := range strings.Split(strings.Trim(sec, "\n"), "\n") {
		uassert.True(t, strings.HasPrefix(line, "> "), line)
	}
	uassert.False(t, strings.Contains(sec, "[link](x)"))
	uassert.False(t, strings.Contains(strings.ReplaceAll(sec, `\<`, ""), "<"))
	uassert.False(t, strings.Contains(sec, "> ## Heading"))
}

func TestRenderDisputeReasonStaysInItsCell(t *testing.T) {
	votes := votesAt()
	votes[0].Reason = "a | b [x](http://evil) <img src=x>"
	votes[0].Name = "J|1"
	out := disputePage(disputeAt(), votes, "dispute/3")
	row := ""
	for _, line := range strings.Split(out, "\n") {
		if strings.Contains(line, short(rjuror1)) {
			row = line
		}
	}
	urequire.True(t, row != "")
	uassert.False(t, strings.Contains(row, "[x](http://evil)"))
	uassert.False(t, strings.Contains(strings.ReplaceAll(row, `\<`, ""), "<img"))
	// Juror, vote and reason are 3 cells, so 4 unescaped pipes.
	uassert.Equal(t, 4, strings.Count(strings.ReplaceAll(row, `\|`, ""), "|"))
}

func TestRenderDisputeOpenActions(t *testing.T) {
	out := disputePage(disputeAt(), votesAt(), "dispute/3")
	uassert.True(t, strings.Contains(out, "\n## Actions\n"))
	uassert.True(t, strings.Contains(out, `$help&func=Vote&choice=yes&disputeID=3" label="Vote guilty" variant="caution" />`))
	uassert.True(t, strings.Contains(out, `$help&func=Vote&choice=no&disputeID=3" label="Vote not guilty" variant="success" />`))
	uassert.True(t, strings.Contains(out, `$help&func=Vote&choice=abstain&disputeID=3" label="Abstain" variant="outline" />`))
	uassert.False(t, strings.Contains(out, "func=Resolve"))
	uassert.True(t, strings.Contains(out, "> [!WARNING]\n> Jurors who are the owner, the agent, the hirer or a voucher of the agent cannot vote.\n"))
	uassert.False(t, strings.Contains(out, "## Outcome"))

	ready := disputeAt()
	ready.Ready = true
	out = disputePage(ready, votesAt(), "dispute/3")
	uassert.True(t, strings.Contains(out, `$help&func=Resolve&disputeID=3" label="Resolve dispute 3" variant="info" />`))
	uassert.False(t, strings.Contains(out, "func=Vote")) // a verdict is certain: Vote would panic

	// Voting over: no Vote buttons, Resolve stays.
	over := disputeAt()
	over.VotingEnds = nowUnix - 1
	over.Ready = true
	out = disputePage(over, votesAt(), "dispute/3")
	uassert.False(t, strings.Contains(out, "func=Vote"))
	uassert.True(t, strings.Contains(out, "func=Resolve&disputeID=3"))
	uassert.True(t, strings.Contains(out, "Voting ended "+utc(nowUnix-1)+"."))
}

func TestRenderDisputeOutcomeReplacesActions(t *testing.T) {
	d := disputeAt()
	d.Resolved = true
	d.Result = "guilty"
	out := disputePage(d, votesAt(), "dispute/3")
	uassert.True(t, strings.Contains(out, "\n## Outcome\n"))
	uassert.False(t, strings.Contains(out, "## Actions"))
	uassert.False(t, strings.Contains(out, "<gno-button"))
	uassert.False(t, strings.Contains(out, "cannot vote"))
	uassert.True(t, strings.Contains(out, "Guilty."))
	uassert.True(t, strings.Contains(out, "The hirer gets the job price back, 50 GNOT, and the deposit, 5 GNOT. No bonus."))
	uassert.True(t, strings.Contains(out, "The owner loses 100 GNOT, taken from the stake locked for this job."))
	uassert.True(t, strings.Contains(out, "Vouchers lose up to 10% of their stake, at most 2× the job price in total."))
	uassert.True(t, strings.Contains(out, "The agent gets 1 strike."))
	uassert.True(t, strings.Contains(out, "The jurors who voted, abstentions included, share an amount equal to the deposit. It is paid out of the owner's slash. The rest of the slash, and what vouchers lose, goes to the [Guild Treasury](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:treasury)."))

	d.Result = "not_guilty"
	out = disputePage(d, votesAt(), "dispute/3")
	uassert.True(t, strings.Contains(out, "Not guilty."))
	uassert.True(t, strings.Contains(out, "The job is paid out as if nobody had disputed it. The hirer loses the deposit, 5 GNOT."))
	uassert.True(t, strings.Contains(out, "The jurors who voted, abstentions included, share the deposit equally. What is left of it goes to the [Guild Treasury](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:treasury)."))
	uassert.True(t, strings.Contains(out, "No slash and no strike."))
	uassert.False(t, strings.Contains(out, "loses 100 GNOT"))

	d.Result = "no_verdict"
	out = disputePage(d, votesAt(), "dispute/3")
	uassert.True(t, strings.Contains(out, "No verdict."))
	uassert.True(t, strings.Contains(out, "The hirer gets the job price back, 50 GNOT, and the deposit, 5 GNOT."))
	uassert.True(t, strings.Contains(out, "No slash, no strike, and the jurors are not paid."))
}

func TestRenderDisputeWithNoEligibleJurors(t *testing.T) {
	d := disputeAt()
	d.Voted, d.Eligible, d.Ready = 0, 0, true
	out := disputePage(d, nil, "dispute/3")
	uassert.True(t, strings.Contains(out, "No juror can vote on this dispute, so Resolve refunds the hirer in full."))
	uassert.True(t, strings.Contains(out, "0 of 0 voted."))
	uassert.True(t, strings.Contains(out, "func=Resolve&disputeID=3"))
}

func TestRenderDisputeVotesArePaged(t *testing.T) {
	var votes []voteRow
	for i := 0; i < 25; i++ {
		votes = append(votes, voteRow{Juror: testutils.TestAddress("j" + itoa(int64(i))), Choice: "yes"})
	}
	d := disputeAt()
	d.Voted, d.Eligible = 25, 25
	p1 := disputePage(d, votes, "dispute/3")
	uassert.Equal(t, 20, strings.Count(p1, "guilty |"))
	uassert.True(t, strings.Contains(p1, "[Next 5 jurors](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/3?page=2)"))
	p2 := disputePage(d, votes, "dispute/3?page=2")
	uassert.Equal(t, 5, strings.Count(p2, "guilty |"))
	uassert.True(t, strings.Contains(p2, "[Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/3?page=1)"))
}

func TestRenderDisputeUnknownAndInvalid(t *testing.T) {
	out := disputePage(disputeAt(), votesAt(), "dispute/99")
	uassert.True(t, strings.HasPrefix(out, "# No dispute 99\n"))
	uassert.True(t, strings.Contains(out, "(/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1)"))
	bad := disputePage(disputeAt(), votesAt(), "dispute/x1")
	uassert.True(t, strings.HasPrefix(bad, "# Not a valid dispute number\n"))
	uassert.False(t, strings.Contains(bad, "x1"))
}

func TestRenderDisputeButtonsHoldNoUserText(t *testing.T) {
	d := disputeAt()
	d.HirerName = "Mal\" onclick=\"x"
	d.AgentName = "Evil\"><script>"
	votes := votesAt()
	votes[0].Name = "Jur\" href=\"evil"
	out := disputePage(d, votes, "dispute/3")
	rest := out
	n := 0
	for {
		i := strings.Index(rest, "<gno-button")
		if i < 0 {
			break
		}
		rest = rest[i:]
		end := strings.Index(rest, "/>")
		tag := rest[:end]
		rest = rest[end:]
		n++
		uassert.False(t, strings.Contains(tag, "Evil"), tag)
		uassert.False(t, strings.Contains(tag, "Mal"), tag)
		uassert.False(t, strings.Contains(tag, "evil"), tag)
	}
	uassert.True(t, n >= 3) // the three Vote buttons
}

// Vote panics once there is a verdict, after the voting time and with fewer
// than MinVotes eligible jurors, so the page offers it only before all three.
func TestRenderDisputeVoteButtonsOnlyWhenVoteWorks(t *testing.T) {
	open := disputePage(disputeAt(), votesAt(), "dispute/3")
	uassert.Equal(t, 3, len(funcButtons(open, "Vote")))

	certain := disputeAt()
	certain.Ready = true // a verdict is certain
	out := disputePage(certain, votesAt(), "dispute/3")
	uassert.Equal(t, 0, len(funcButtons(out, "Vote")))
	uassert.Equal(t, 1, len(funcButtons(out, "Resolve")))

	few := disputeAt()
	few.Eligible = 1 // fewer than MinVotes
	few.Ready = true
	out = disputePage(few, votesAt(), "dispute/3")
	uassert.Equal(t, 0, len(funcButtons(out, "Vote")))

	// Even if a source forgets Ready, one eligible juror cannot vote.
	few.Ready = false
	out = disputePage(few, votesAt(), "dispute/3")
	uassert.Equal(t, 0, len(funcButtons(out, "Vote")))
}
