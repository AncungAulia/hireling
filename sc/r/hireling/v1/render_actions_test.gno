package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func (f *fakeSource) claims(agent address, offset, limit int) ([]claimRow, int) {
	rows := f.claimRows[agent]
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func withClaims(agent address, rows ...claimRow) *fakeSource {
	s := example()
	s.claimRows = map[address][]claimRow{agent: rows}
	return s
}

func renderWith(s viewSource, path string) string {
	var out string
	withSource(s, func() { out = Render(path) })
	return out
}

func TestClaimsListedOnAgentPageWithoutProfile(t *testing.T) {
	s := withClaims(newbie,
		claimRow{Owner: alice, Stake: 10 * gnotU, CreatedAt: nowUnix - daySec},
		claimRow{Owner: carol, Stake: 12_500_000, CreatedAt: nowUnix - 3600})
	out := renderWith(s, "agent/"+newbie.String())
	uassert.True(t, strings.HasPrefix(out, "# No profile at "+tick+short(newbie)+tick+"\n"))
	uassert.True(t, strings.Contains(out, "## Waiting registration claims\n\n| Owner | Stake | Created |\n|---|---:|---|\n"))
	uassert.True(t, strings.Contains(out, "| "+tick+short(alice)+tick+" | 10 GNOT | 27 Nov 2026, 12:00 UTC |\n"))
	uassert.True(t, strings.Contains(out, "| "+tick+short(carol)+tick+" | 12.5 GNOT | 28 Nov 2026, 11:00 UTC |\n"))
	uassert.True(t, strings.Contains(out, "Only the agent key can accept a claim. Only the owner of a claim can cancel it, for a full refund."))
	// One Accept per claim, naming the owner; one Cancel naming the agent. No amount on either.
	uassert.Equal(t, 2, strings.Count(out, `label="Accept as agent"`))
	uassert.Equal(t, 1, strings.Count(out, `label="Cancel my claim"`))
	uassert.Equal(t, 1, strings.Count(out, "func=CancelRegistration"))
	uassert.True(t, strings.Contains(out, "owner="+alice.String()))
	uassert.True(t, strings.Contains(out, "owner="+carol.String()))
	uassert.True(t, strings.Contains(out, "agent="+newbie.String()))
	for _, b := range buttons(out) {
		if strings.Contains(b.href, "func=AcceptRegistration") || strings.Contains(b.href, "func=CancelRegistration") {
			uassert.False(t, strings.Contains(b.href, ".send"), b.href)
		}
	}
	// A claim is never a profile status.
	uassert.False(t, strings.Contains(out, "Agent, "))
	uassert.False(t, strings.Contains(out, "pending"))
	// The Register buttons stay, as on the plain not-found page.
	uassert.True(t, strings.Contains(out, `label="Register an agent, 10 GNOT"`))
}

func TestClaimsAbsentWhenThereAreNone(t *testing.T) {
	out := renderWith(example(), "agent/"+newbie.String())
	uassert.False(t, strings.Contains(out, "Waiting registration claims"))
	uassert.False(t, strings.Contains(out, "AcceptRegistration"))
	uassert.True(t, strings.Contains(out, "This address has not registered."))
}

func TestClaimsNotShownOnARealProfile(t *testing.T) {
	s := withClaims(auditBot, claimRow{Owner: alice, Stake: 10 * gnotU, CreatedAt: nowUnix})
	out := renderWith(s, "agent/"+auditBot.String())
	uassert.False(t, strings.Contains(out, "Waiting registration claims"))
	uassert.False(t, strings.Contains(out, "AcceptRegistration"))
}

func TestClaimsArePagedAtTwenty(t *testing.T) {
	var rows []claimRow
	for i := 0; i < 25; i++ {
		rows = append(rows, claimRow{Owner: testutils.TestAddress("owner" + itoa(int64(i))), Stake: 10 * gnotU, CreatedAt: nowUnix})
	}
	s := withClaims(newbie, rows...)
	p1 := renderWith(s, "agent/"+newbie.String())
	uassert.Equal(t, 20, strings.Count(p1, `label="Accept as agent"`))
	uassert.True(t, strings.Contains(p1, "[Next 5 claims](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+newbie.String()+"?page=2)"))
	p2 := renderWith(s, "agent/"+newbie.String()+"?page=2")
	uassert.Equal(t, 5, strings.Count(p2, `label="Accept as agent"`))
	uassert.True(t, strings.Contains(p2, "[Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+newbie.String()+"?page=1)"))
}

// A button as it appears in a page.
type pageButton struct {
	href, label, variant string
}

// buttons lists every <gno-button> on a page, in order.
func buttons(out string) []pageButton {
	var res []pageButton
	const open = "<gno-button "
	for {
		i := strings.Index(out, open)
		if i < 0 {
			return res
		}
		out = out[i+len(open):]
		j := strings.Index(out, " />")
		tag := out[:j]
		out = out[j:]
		res = append(res, pageButton{href: attr(tag, "href"), label: attr(tag, "label"), variant: attr(tag, "variant")})
	}
}

func attr(tag, name string) string {
	k := strings.Index(tag, name+"=\"")
	if k < 0 {
		return ""
	}
	rest := tag[k+len(name)+2:]
	return rest[:strings.Index(rest, "\"")]
}

func withProfile(addr address, change func(v *profileView)) *fakeSource {
	s := example()
	v := s.profiles[addr]
	change(&v)
	s.profiles[addr] = v
	return s
}

func TestActivateShownOnlyWhenVouchesAreReady(t *testing.T) {
	ready := withProfile(auditBot, func(v *profileView) { v.ReadyToActivate = 2 })
	out := renderWith(ready, "agent/"+auditBot.String())
	var found []pageButton
	for _, b := range buttons(out) {
		if strings.Contains(b.href, "func=Activate") {
			found = append(found, b)
		}
	}
	uassert.Equal(t, 1, len(found))
	uassert.Equal(t, "Activate warmed-up vouches", found[0].label)
	uassert.Equal(t, "outline", found[0].variant)
	uassert.True(t, strings.Contains(found[0].href, "target="+auditBot.String()))
	uassert.False(t, strings.Contains(found[0].href, ".send"))
	uassert.True(t, strings.Contains(out, "Anyone can do this. It makes vouches that finished the warm-up count."))

	none := renderWith(example(), "agent/"+auditBot.String())
	uassert.False(t, strings.Contains(none, "func=Activate"))
	uassert.False(t, strings.Contains(none, "Activate warmed-up vouches"))
	uassert.False(t, strings.Contains(none, "Anyone can do this."))
}

func TestTopUpOnInactiveProfile(t *testing.T) {
	s := withProfile(auditBot, func(v *profileView) {
		v.Status, v.SelfStake, v.RequiredSelfStake = "inactive", 6*gnotU, 10*gnotU
	})
	out := renderWith(s, "agent/"+auditBot.String())
	var found []pageButton
	for _, b := range buttons(out) {
		if strings.Contains(b.href, "func=TopUpSelfStake") {
			found = append(found, b)
		}
	}
	uassert.Equal(t, 1, len(found))
	uassert.Equal(t, "Top up self-stake, 4 GNOT", found[0].label)
	uassert.True(t, strings.Contains(found[0].href, "target="+auditBot.String()))
	uassert.True(t, strings.Contains(found[0].href, ".send=4000000ugnot"))
	uassert.True(t, strings.Contains(out, "Only the owner can top up."))
}

func TestTopUpNeedsTheMissingAmountFromTheSource(t *testing.T) {
	// The source gives no required amount, or the stake is not below it.
	for _, req := range []int64{0, 5 * gnotU, 6 * gnotU} {
		s := withProfile(auditBot, func(v *profileView) {
			v.Status, v.SelfStake, v.RequiredSelfStake = "inactive", 6*gnotU, req
		})
		out := renderWith(s, "agent/"+auditBot.String())
		uassert.False(t, strings.Contains(out, "TopUpSelfStake"), itoa(req))
		uassert.False(t, strings.Contains(out, "Only the owner can top up."), itoa(req))
	}
}

func TestTopUpNotOnActiveOrBannedProfiles(t *testing.T) {
	for _, status := range []string{"active", "banned"} {
		s := withProfile(auditBot, func(v *profileView) {
			v.Status, v.SelfStake, v.RequiredSelfStake = status, 6*gnotU, 10*gnotU
		})
		uassert.False(t, strings.Contains(renderWith(s, "agent/"+auditBot.String()), "TopUpSelfStake"), status)
	}
}

func funcButtons(out, name string) []pageButton {
	var res []pageButton
	for _, b := range buttons(out) {
		if strings.Contains(b.href, "func="+name+"&") || strings.HasSuffix(b.href, "func="+name) {
			res = append(res, b)
		}
	}
	return res
}

func TestVoucherPageOffersUnbondOnlyForActiveStake(t *testing.T) {
	s := example()
	s.folio[bob] = append(s.folio[bob],
		vouchRow{Agent: carol, Name: "WarmBot", Stake: 5 * gnotU, Status: "warmup", At: nowUnix + daySec},
		vouchRow{Agent: newbie, Name: "OldBot", Stake: 60 * gnotU, Status: "unbonding", At: nowUnix + daySec})
	out := renderWith(s, "voucher/"+bob.String())
	found := funcButtons(out, "RequestUnbond")
	uassert.Equal(t, 1, len(found))
	uassert.True(t, strings.Contains(found[0].href, "target="+auditBot.String()))
	uassert.False(t, strings.Contains(found[0].href, "amount"))
	uassert.False(t, strings.Contains(found[0].href, ".send"))
	uassert.Equal(t, "Request unbond, "+short(auditBot), found[0].label)
	uassert.True(t, strings.Contains(out, "You type the amount on the transaction page. It must leave 0 or at least 1 GNOT."))
	// The payout note stays.
	uassert.True(t, strings.Contains(out, "Unbonding takes 7 days or longer. A payout waits until every job"))
}

func TestVoucherPageHasNoUnbondWithoutActiveStake(t *testing.T) {
	s := example()
	s.folio[bob] = []vouchRow{{Agent: carol, Name: "WarmBot", Stake: 5 * gnotU, Status: "warmup", At: nowUnix + daySec}}
	out := renderWith(s, "voucher/"+bob.String())
	uassert.False(t, strings.Contains(out, "RequestUnbond"))
	uassert.False(t, strings.Contains(out, "You type the amount"))
}

func TestVoucherWithdrawOnlyWhenSomethingIsReady(t *testing.T) {
	out := renderWith(example(), "voucher/"+bob.String())
	found := funcButtons(out, "Withdraw")
	uassert.Equal(t, 1, len(found))
	uassert.Equal(t, "Withdraw 3.4 GNOT", found[0].label)
	uassert.False(t, strings.Contains(found[0].href, ".send"))

	s := example()
	s.rewards[bob] = 0
	none := renderWith(s, "voucher/"+bob.String())
	uassert.Equal(t, 0, len(funcButtons(none, "Withdraw")))
	uassert.True(t, strings.Contains(none, "Nothing to withdraw yet."))
}

// gnoweb does not pass .send to Adena, so every paid button needs the line
// that tells the user the amount to type, with the same amount as its link.
func TestEveryPaidButtonHasTheAdenaLineWithItsAmount(t *testing.T) {
	topUp := withProfile(auditBot, func(v *profileView) {
		v.Status, v.SelfStake, v.RequiredSelfStake = "inactive", 6*gnotU, 10*gnotU
	})
	delivered := jobSource(jobAt("delivered"))
	claimsPage := withClaims(newbie, claimRow{Owner: alice, Stake: 10 * gnotU, CreatedAt: nowUnix - daySec})
	cases := []struct {
		name string
		s    viewSource
		path string
	}{
		{"home", example(), ""},
		{"agent", example(), "agent/" + auditBot.String()},
		{"member", example(), "agent/" + bob.String()},
		{"topup", topUp, "agent/" + auditBot.String()},
		{"noprofile", example(), "agent/" + newbie.String()},
		{"claims", claimsPage, "agent/" + newbie.String()},
		{"job", delivered, "job/12"},
	}
	totalPaid := 0
	for _, c := range cases {
		out := renderWith(c.s, c.path)
		paid := 0
		for _, b := range buttons(out) {
			i := strings.Index(b.href, ".send=")
			if i < 0 {
				continue
			}
			amount := b.href[i+len(".send="):]
			if j := strings.Index(amount, "&"); j >= 0 {
				amount = amount[:j]
			}
			paid++
			want := "In Adena, set send to `" + amount + "` before you approve. The gnokey command on the transaction page already includes it."
			uassert.True(t, strings.Contains(out, want), c.name+": "+b.label+" -> "+want)
			// The line is right under its button.
			pos := strings.Index(out, b.href)
			rest := out[pos:]
			after := rest[strings.Index(rest, "/>")+2:]
			uassert.True(t, strings.HasPrefix(after, "\n\n"+want+"\n\n"), c.name+": "+b.label)
		}
		uassert.Equal(t, paid, strings.Count(out, "In Adena, set send to"), c.name)
		uassert.False(t, strings.Contains(out, "Nothing is sent until you confirm it there."), c.name)
		uassert.False(t, strings.Contains(out, "with the amount filled in"), c.name)
		totalPaid += paid
	}
	uassert.True(t, totalPaid >= 14, itoa(int64(totalPaid))) // register x2 (3 pages), vouch x3 (3), hire x3, top up, dispute
}
