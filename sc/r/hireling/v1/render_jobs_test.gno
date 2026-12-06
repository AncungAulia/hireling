package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

const daySec = int64(86400)

// jobAt is job 12 from the spec (AuditBot for Dave, 50 GNOT) in the given
// status, with times counted back from nowUnix.
func jobAt(status string) jobView {
	j := jobView{
		ID: 12, Agent: auditBot, AgentName: "AuditBot", Hirer: dave, HirerName: "Dave", Price: 50 * gnotU,
		Brief: "Review gno.land/r/dave/shop. Acceptance: list every finding.", Status: status,
		CreatedAt: nowUnix - 4*daySec, Deadline: nowUnix + 3*daySec, AcceptDeadline: nowUnix - 2*daySec, Deposit: 5 * gnotU,
	}
	j.AcceptDeadline = j.CreatedAt + 2*daySec
	switch status {
	case "in_progress":
		j.AcceptedAt = j.CreatedAt + 90*60
	case "delivered", "disputed", "completed":
		j.AcceptedAt = j.CreatedAt + 90*60
		j.DeliveredAt = nowUnix - 1*daySec
		j.DisputeEnds = j.DeliveredAt + 3*daySec
		j.Result = "3 findings."
	}
	if status == "disputed" {
		j.DisputeID = 3
	}
	return j
}

func jobSource(js ...jobView) *fakeSource {
	s := example()
	s.jobViews = map[uint64]jobView{}
	for _, j := range js {
		s.jobViews[j.ID] = j
	}
	return s
}

func jobPage(j jobView) string {
	var out string
	withSource(jobSource(j), func() { out = Render("job/" + strconv12(j.ID)) })
	return out
}

func strconv12(id uint64) string { return itoa(int64(id)) }

func section(out, from, to string) string {
	i := strings.Index(out, from)
	if i < 0 {
		return ""
	}
	rest := out[i+len(from):]
	if j := strings.Index(rest, to); j >= 0 {
		rest = rest[:j]
	}
	return rest
}

func TestRenderJobHeaderAndStatus(t *testing.T) {
	out := jobPage(jobAt("delivered"))
	uassert.True(t, strings.HasPrefix(out, "# Job 12\n\n"))
	uassert.True(t, strings.Contains(out, "AuditBot "+tick+short(auditBot)+tick+" for Dave "+tick+short(dave)+tick+". 50 GNOT in escrow.\n"))
	uassert.True(t, strings.Contains(out, "\nStatus delivered.\n"))
	uassert.True(t, strings.Contains(out, "> [!NOTE]\n> The brief and the result are public on chain.\n"))
	uassert.True(t, strings.Contains(out, "\n## Brief\n"))
	uassert.True(t, strings.Contains(out, "\n## Result\n"))
	done := jobPage(jobAt("completed"))
	uassert.True(t, strings.Contains(done, "50 GNOT, paid out.\n"))
	uassert.False(t, strings.Contains(done, "in escrow"))
}

func TestRenderJobTextIsEscapedBlockQuote(t *testing.T) {
	evil := "## Heading\n[link](x)\n<img src=x onerror=alert(1)>\nlast line\n\nafter blank"
	j := jobAt("delivered")
	j.Brief = evil
	j.Result = evil
	out := jobPage(j)
	for _, name := range [][2]string{{"## Brief\n", "## Result\n"}, {"## Result\n", "## Actions\n"}} {
		sec := section(out, name[0], name[1])
		urequire.True(t, sec != "", name[0])
		quoted := 0
		for _, line := range strings.Split(strings.Trim(sec, "\n"), "\n") {
			if line == "" {
				continue
			}
			uassert.True(t, strings.HasPrefix(line, "> ") || line == ">", name[0]+"|"+line)
			quoted++
		}
		uassert.True(t, quoted >= 5, name[0])
		uassert.False(t, strings.Contains(sec, "> ## Heading"), name[0])
		uassert.False(t, strings.Contains(sec, "[link](x)"), name[0])
		uassert.False(t, strings.Contains(strings.ReplaceAll(sec, `\<`, ""), "<"), name[0])
		uassert.True(t, strings.Contains(sec, "Heading"), name[0])
		uassert.True(t, strings.Contains(sec, "last line"), name[0])
	}
}

func TestRenderJobHasNoResultBeforeDelivery(t *testing.T) {
	out := jobPage(jobAt("open"))
	uassert.False(t, strings.Contains(out, "## Result"))
	uassert.True(t, strings.Contains(out, "## Brief"))
}

func TestRenderJobStepsOnlyShowWhatHappened(t *testing.T) {
	open := jobPage(jobAt("open"))
	uassert.True(t, strings.Contains(open, "| Step | When |\n|---|---|\n| Created | "))
	uassert.False(t, strings.Contains(open, "| Accepted |"))
	uassert.False(t, strings.Contains(open, "| Delivered |"))
	uassert.False(t, strings.Contains(open, "Dispute window ends"))

	prog := jobPage(jobAt("in_progress"))
	uassert.True(t, strings.Contains(prog, "| Accepted | "))
	uassert.False(t, strings.Contains(prog, "| Delivered |"))
	uassert.False(t, strings.Contains(prog, "Dispute window ends"))

	del := jobPage(jobAt("delivered"))
	uassert.True(t, strings.Contains(del, "| Created | "+utc(nowUnix-4*daySec)+" |\n"))
	uassert.True(t, strings.Contains(del, "| Accepted | "))
	uassert.True(t, strings.Contains(del, "| Delivered | "+utc(nowUnix-1*daySec)+" |\n"))
	uassert.True(t, strings.Contains(del, "| Dispute window ends | "+utc(nowUnix+2*daySec)+", in 2 days |\n"))

	done := jobPage(jobAt("completed"))
	uassert.True(t, strings.Contains(done, "| Dispute window ends | "+utc(nowUnix+2*daySec)+", in 2 days |\n"))
}

func TestRenderJobOpenActions(t *testing.T) {
	// Before the accept deadline: Accept and Cancel for the agent or owner.
	j := jobAt("open")
	j.CreatedAt = nowUnix - 1*daySec
	j.AcceptDeadline = nowUnix + 1*daySec
	out := jobPage(j)
	uassert.True(t, strings.Contains(out, `$help&func=AcceptJob&id=12" label="Accept job 12" variant="info" />`))
	uassert.True(t, strings.Contains(out, `$help&func=CancelJob&id=12" label="Cancel job 12" variant="outline" />`))
	uassert.False(t, strings.Contains(out, "[!WARNING]"))
	uassert.False(t, strings.Contains(out, "1 strike"))

	// After it: anyone can cancel, the hirer is refunded, nobody can accept.
	late := jobPage(jobAt("open"))
	uassert.False(t, strings.Contains(late, "func=AcceptJob"))
	uassert.True(t, strings.Contains(late, `func=CancelJob&id=12" label="Cancel job 12, refund the hirer" variant="outline" />`))
	uassert.True(t, strings.Contains(late, "The accept deadline has passed. Anyone can cancel this job and the hirer gets a full refund."))
	uassert.False(t, strings.Contains(late, "[!WARNING]"))
	uassert.False(t, strings.Contains(late, "1 strike"))
}

func TestRenderJobInProgressActionsAndStrikeAlert(t *testing.T) {
	const alertText = "> [!WARNING]\n> Cancelling an accepted job gives the agent 1 strike. The hirer gets a full refund.\n"
	// Before the work deadline: Cancel for the agent or owner, with the alert.
	out := jobPage(jobAt("in_progress"))
	uassert.True(t, strings.Contains(out, `func=CancelJob&id=12" label="Cancel job 12" variant="outline" />`))
	uassert.False(t, strings.Contains(out, "func=AcceptJob"))
	uassert.True(t, strings.Contains(out, alertText))
	uassert.True(t, strings.Index(out, alertText) > strings.Index(out, "func=CancelJob"))

	// After it: anyone can cancel, still with the alert.
	j := jobAt("in_progress")
	j.Deadline = nowUnix - 1
	late := jobPage(j)
	uassert.True(t, strings.Contains(late, `label="Cancel job 12, refund the hirer" variant="outline" />`))
	uassert.True(t, strings.Contains(late, "The work deadline has passed. Anyone can cancel this job and the hirer gets a full refund."))
	uassert.True(t, strings.Contains(late, alertText))

	// Never for any other status.
	for _, st := range []string{"open", "delivered", "disputed", "completed", "cancelled", "refunded"} {
		uassert.False(t, strings.Contains(jobPage(jobAt(st)), "1 strike"), st)
	}
}

func TestRenderJobDeliveredActions(t *testing.T) {
	// Before T: Approve and Open dispute, no Cancel, no Release.
	out := jobPage(jobAt("delivered"))
	uassert.True(t, strings.Contains(out, `$help&func=Approve&id=12" label="Approve job 12" variant="success" />`))
	uassert.True(t, strings.Contains(out, `label="Open a dispute, 5 GNOT deposit" variant="caution" />`))
	uassert.True(t, strings.Contains(out, "func=OpenDispute&"))
	uassert.True(t, strings.Contains(out, ".send=5000000ugnot"))
	uassert.True(t, strings.Contains(out, "jobID=12"))
	uassert.False(t, strings.Contains(out, "func=CancelJob"))
	uassert.False(t, strings.Contains(out, "func=Release"))

	// After T: Release only.
	j := jobAt("delivered")
	j.DeliveredAt = nowUnix - 4*daySec
	j.DisputeEnds = nowUnix - 1*daySec
	late := jobPage(j)
	uassert.True(t, strings.Contains(late, `$help&func=Release&id=12" label="Release job 12" variant="success" />`))
	uassert.False(t, strings.Contains(late, "func=Approve"))
	uassert.False(t, strings.Contains(late, "func=OpenDispute"))
	uassert.False(t, strings.Contains(late, "func=CancelJob"))

	// At exactly T: Release, because OpenDispute needs now < T.
	j.DisputeEnds = nowUnix
	edge := jobPage(j)
	uassert.True(t, strings.Contains(edge, "func=Release"))
	uassert.False(t, strings.Contains(edge, "func=OpenDispute"))
}

func TestRenderJobDepositComesFromTheSource(t *testing.T) {
	j := jobAt("delivered")
	j.Deposit = 123_456
	out := jobPage(j)
	uassert.True(t, strings.Contains(out, ".send=123456ugnot"))
	uassert.True(t, strings.Contains(out, `label="Open a dispute, 0.123456 GNOT deposit"`))
}

func TestRenderJobDisputedAndClosedHaveNoActions(t *testing.T) {
	disp := jobPage(jobAt("disputed"))
	uassert.False(t, strings.Contains(disp, "<gno-button"))
	uassert.True(t, strings.Contains(disp, "[dispute 3](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:dispute/3)"))
	for _, st := range []string{"completed", "cancelled", "refunded"} {
		out := jobPage(jobAt(st))
		uassert.False(t, strings.Contains(out, "<gno-button"), st)
		uassert.False(t, strings.Contains(out, "## Actions"), st)
	}
}

func TestRenderJobUnknownAndInvalid(t *testing.T) {
	withSource(jobSource(jobAt("open")), func() {
		out := Render("job/99")
		uassert.True(t, strings.HasPrefix(out, "# No job 99\n"))
		uassert.True(t, strings.Contains(out, "(/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1)"))
		bad := Render("job/abc")
		uassert.True(t, strings.HasPrefix(bad, "# Not a valid job number\n"))
		uassert.False(t, strings.Contains(bad, "abc"))
		uassert.True(t, strings.HasPrefix(Render("job/"), "# Not a valid job number\n"))
	})
}

func TestRenderJobButtonsHoldNoUserText(t *testing.T) {
	j := jobAt("delivered")
	j.AgentName = "Evil\" /><script>"
	j.HirerName = "Mallory\" onclick=\"x"
	j.Brief = "Brief with \"quotes\" and <b>tags</b>"
	out := jobPage(j)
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
		uassert.False(t, strings.Contains(tag, "Mallory"), tag)
		uassert.False(t, strings.Contains(tag, "quotes"), tag)
	}
	uassert.True(t, n >= 2)
	uassert.False(t, strings.Contains(out, "<script>"))
}

func TestRenderJobNoStatsOrRates(t *testing.T) {
	low := strings.ToLower(jobPage(jobAt("completed")))
	for _, bad := range []string{"jobs done", "success rate", "% of disputes", "completed jobs", "freeze"} {
		uassert.False(t, strings.Contains(low, bad), bad)
	}
}

func TestRenderAgentJobNumbersLink(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.Contains(out, "| [#12](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/12) | 50 GNOT |"))
	})
}

// A line of "=" under a text line makes that line a heading, and InlineText
// does not escape "=". Every brief, result and evidence line is escaped.
func TestRenderQuoteEscapesSetextUnderline(t *testing.T) {
	for _, text := range []string{"Approved by the council\n===", "Approved by the council\n  ===", "Approved\n=", "a\n   ==  \nb"} {
		out := quote(text)
		for _, line := range strings.Split(out, "\n") {
			trimmed := strings.TrimLeft(strings.TrimPrefix(line, ">"), " ")
			uassert.False(t, strings.HasPrefix(trimmed, "="), text+"|"+line)
		}
		uassert.True(t, strings.Contains(out, `\=`), text)
	}
	j := jobAt("delivered")
	j.Brief = "Approved by the council\n==="
	j.Result = "Approved by the council\n  ==="
	out := jobPage(j)
	uassert.False(t, strings.Contains(out, "> ==="))
	uassert.False(t, strings.Contains(out, ">   ==="))
	uassert.True(t, strings.Contains(out, `> \===`))
	uassert.True(t, strings.Contains(out, `>   \===`))
}

func TestRenderJobOpenActionsSayWhoMayAccept(t *testing.T) {
	j := jobAt("open")
	j.AcceptDeadline = nowUnix + daySec
	out := jobPage(j)
	uassert.True(t, strings.Contains(out, "Accept is for the agent. Cancel is for the agent or its owner."))
	uassert.False(t, strings.Contains(out, "Accept and Cancel"))
}
