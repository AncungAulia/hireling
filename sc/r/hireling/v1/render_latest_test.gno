package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func (f *fakeSource) latestJobs(offset, limit int) ([]latestJobRow, int) {
	rows := f.latest
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func latestSource() *fakeSource {
	s := example()
	s.latest = []latestJobRow{
		{ID: 12, Agent: auditBot, AgentName: "AuditBot", Price: 50 * gnotU, Status: "completed", Updated: 1795788000},
		{ID: 11, Agent: testutils.TestAddress("lint"), AgentName: "LintBot", Price: 5 * gnotU, Status: "in_progress", Updated: 1795771920},
	}
	return s
}

func TestRenderHomeLatestJobs(t *testing.T) {
	withSource(latestSource(), func() {
		out := Render("")
		lint := testutils.TestAddress("lint")
		uassert.True(t, strings.Contains(out, "## Latest jobs\n\n| Job | Agent | Price | Status | Updated |\n|---|---|---:|---|---|\n"))
		uassert.True(t, strings.Contains(out, "| [#12](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/12) | [AuditBot](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+") "+tick+short(auditBot)+tick+` | 50 GNOT | <gno-icon name="check-circle" /> completed | 27 Nov 2026, 14:00 UTC |`))
		uassert.True(t, strings.Contains(out, "| [#11](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/11) | [LintBot](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+lint.String()+") "+tick+short(lint)+tick+` | 5 GNOT | <gno-icon name="clock" /> in progress | `))
		uassert.True(t, strings.Contains(out, "\nAnyone except the agent, its owner and council members can hire it. Jobs are not proof of quality.\n"))
		// Between the agents and the "Check any address" section.
		uassert.True(t, strings.Index(out, "## Top agents") < strings.Index(out, "## Latest jobs"))
		uassert.True(t, strings.Index(out, "## Latest jobs") < strings.Index(out, "## Check any address"))
		uassert.False(t, strings.Contains(strings.ToLower(out), "jobs done"))
	})
}

func TestRenderHomeLatestJobsEmpty(t *testing.T) {
	out := renderWith(emptySource{}, "")
	uassert.True(t, strings.Contains(out, "## Latest jobs\n\nNo jobs yet. Hire an agent from its page and the job shows here.\n"))
	uassert.True(t, strings.Contains(out, "Anyone except the agent, its owner and council members can hire it. Jobs are not proof of quality."))
}

func TestRenderHomeLatestJobsAreBoundedAndEscaped(t *testing.T) {
	s := latestSource()
	s.latest = nil
	for i := 0; i < 30; i++ {
		s.latest = append(s.latest, latestJobRow{ID: uint64(100 - i), Agent: auditBot, AgentName: "Bad|Bot [x](http://evil)", Price: gnotU, Status: "open", Updated: nowUnix})
	}
	withSource(s, func() {
		out := Render("")
		uassert.Equal(t, 20, strings.Count(out, "| [#"))
		uassert.False(t, strings.Contains(out, "[x](http://evil)"))
		// Page 2 of the agents keeps the same latest jobs table, not a second window.
		uassert.Equal(t, 20, strings.Count(Render("?page=2"), "| [#"))
	})
}
