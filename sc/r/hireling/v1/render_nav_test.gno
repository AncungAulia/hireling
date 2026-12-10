package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

// Navigation found missing in the pre-deploy walkthrough (#117).

const navBase = "/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"

// prof is how a line links a name to its profile page.
func prof(name string, addr address) string {
	return "[" + name + "](" + navBase + ":agent/" + addr.String() + ") " + tick + short(addr) + tick
}

// payouts is how the voucher table links a voucher to its payouts page.
func payouts(name string, addr address) string {
	return "[" + name + "](" + navBase + ":voucher/" + addr.String() + ") " + tick + short(addr) + tick
}

func TestNavJobPageLinksAgentAndHirer(t *testing.T) {
	out := jobPage(jobAt("delivered"))
	uassert.True(t, strings.Contains(out, prof("AuditBot", auditBot)+" for "+prof("Dave", dave)+"."), out)
}

func TestNavDisputePageLinksHirerAndAgent(t *testing.T) {
	out := disputePage(disputeAt(), votesAt(), "dispute/3")
	uassert.True(t, strings.Contains(out, prof("Dave", dave)+" against "+prof("AuditBot", auditBot)+" on [job 12]"), out)
}

func TestNavNamelessPartyStillLinks(t *testing.T) {
	stranger := testutils.TestAddress("stranger")
	uassert.Equal(t, prof("Profile", stranger), linkWhoLine("", stranger))
}

func TestNavFooterLinksAreSeparated(t *testing.T) {
	for _, p := range []string{"", "council", "treasury", "agent/" + auditBot.String()} {
		out := renderWith(example(), p)
		uassert.True(t, strings.Contains(out, "[Hireling]("+navBase+") · [Council]("+navBase+":council) · [Treasury]("+navBase+":treasury) · [Source]("), p)
	}
}

func TestNavMemberButtonBeforeAgentButton(t *testing.T) {
	for _, p := range []string{"", "agent/" + testutils.TestAddress("nobody").String()} {
		out := renderWith(example(), p)
		m := strings.Index(out, `label="Become a member, 10 GNOT" variant="info"`)
		a := strings.Index(out, `label="Register an agent, 10 GNOT" variant="outline"`)
		uassert.True(t, m >= 0 && a > m, p)
	}
}

func TestNavHomeHasFindForm(t *testing.T) {
	out := renderWith(example(), "")
	uassert.True(t, strings.Contains(out, "## Find a profile\n\n"))
	uassert.True(t, strings.Contains(out, "<gno-form path=\"find\">\n  <gno-input name=\"addr\" placeholder=\"g1… your address, from Adena\" />\n</gno-form>\n"))
	// The form sits above the agents list, where a first-time visitor still looks.
	uassert.True(t, strings.Index(out, "## Find a profile") < strings.Index(out, "## Top agents"))
}

func TestNavFindOpensTheProfile(t *testing.T) {
	s := example()
	want := renderWith(s, "agent/"+auditBot.String())
	uassert.Equal(t, want, renderWith(s, "find?addr="+auditBot.String()))
	// A pasted address with spaces around it still works.
	uassert.Equal(t, want, renderWith(s, "find?addr=+"+auditBot.String()+"%20"))
}

func TestNavFindBadOrMissingAddress(t *testing.T) {
	for _, q := range []string{"find", "find?addr=", "find?addr=hello", "find?other=1"} {
		out := renderWith(example(), q)
		uassert.True(t, strings.HasPrefix(out, "# Not a valid address\n"), q)
	}
}

func TestNavFindUnknownAddressOffersRegistration(t *testing.T) {
	nobody := testutils.TestAddress("nobody")
	out := renderWith(example(), "find?addr="+nobody.String())
	uassert.True(t, strings.HasPrefix(out, "# No profile at "), out)
	uassert.True(t, strings.Contains(out, `label="Become a member, 10 GNOT"`))
}

func TestNavVoucherRowsLinkToPayouts(t *testing.T) {
	out := renderWith(example(), "agent/"+auditBot.String())
	uassert.True(t, strings.Contains(out, "| "+payouts("Alice", alice)+" (owner) | 100 GNOT | "), out)
}
