package hireling

// Audit of every action link on every page (FR-13). One rich fake source has
// every kind of profile, claim, job and dispute, with hostile text in every
// user field. The test walks all routes and checks each <gno-button>.

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

const evilText = `ZZUSER"><img src=x>|[l](http://e.vil)&func=Approve&.send=1ugnot`

var (
	inactiveAgent = testutils.TestAddress("inactive")
	bannedAgent   = testutils.TestAddress("banned")
	noCapAgent    = testutils.TestAddress("nocap")
)

// Public functions of the realm (docs/interface.md) that a page may link to.
// Free ones carry no coins, paid ones always carry exactly one amount.
var (
	freeFuncs = map[string]bool{
		"AcceptRegistration": true, "CancelRegistration": true, "Activate": true, "RequestUnbond": true, "Withdraw": true,
		"AcceptJob": true, "Deliver": true, "Approve": true, "Release": true, "CancelJob": true, "Vote": true, "Resolve": true,
	}
	paidFuncs = map[string]bool{
		"RegisterAgent": true, "RegisterMember": true, "TopUpSelfStake": true, "Vouch": true, "CreateJob": true, "OpenDispute": true,
	}
	addressArgs = map[string]bool{"target": true, "agent": true, "owner": true}
	numberArgs  = map[string]bool{"id": true, "jobID": true, "disputeID": true, "deadlineDays": true}
)

func richSource() *fakeSource {
	s := example()
	mk := func(addr address, kind, status string, capacity int64) profileView {
		return profileView{
			Addr: addr, Kind: kind, Name: evilText, Desc: evilText, Status: status, Owner: alice, OwnerName: evilText,
			SelfStake: 6 * gnotU, TotalStake: 20 * gnotU, Score: 100, StrikePct: 100, CapacityLeft: capacity,
			RequiredSelfStake: 10 * gnotU, OwnedAgents: 1, BannedAgents: []nameAddr{{Name: evilText, Addr: bannedAgent}},
		}
	}
	act := mk(auditBot, "agent", "active", 30*gnotU)
	act.ReadyToActivate = 1
	s.profiles[auditBot] = act
	s.profiles[inactiveAgent] = mk(inactiveAgent, "agent", "inactive", 0)
	s.profiles[bannedAgent] = mk(bannedAgent, "agent", "banned", 0)
	s.profiles[noCapAgent] = mk(noCapAgent, "agent", "active", 0)
	s.profiles[bob] = mk(bob, "member", "active", 0)
	s.vouches[auditBot] = []voucherRow{{Addr: bob, Name: evilText, Amount: 5 * gnotU, Status: "active"}}
	s.folio[bob] = []vouchRow{
		{Agent: auditBot, Name: evilText, Stake: 5 * gnotU, Status: "active", Rewards: gnotU},
		{Agent: noCapAgent, Name: evilText, Stake: 5 * gnotU, Status: "warmup", At: nowUnix + daySec},
	}
	s.claimRows = map[address][]claimRow{newbie: {
		{Owner: alice, Stake: 10 * gnotU, CreatedAt: nowUnix},
		{Owner: carol, Stake: 10 * gnotU, CreatedAt: nowUnix},
	}}

	s.jobViews = map[uint64]jobView{}
	add := func(id uint64, j jobView) {
		j.ID, j.AgentName, j.HirerName, j.Brief, j.Result = id, evilText, evilText, evilText, evilText
		s.jobViews[id] = j
	}
	fresh := jobAt("open")
	fresh.AcceptDeadline = nowUnix + daySec
	add(1, fresh)
	late := jobAt("open")
	late.AcceptDeadline = nowUnix - 1
	add(2, late)
	add(3, jobAt("in_progress"))
	lateRun := jobAt("in_progress")
	lateRun.Deadline = nowUnix - 1
	add(4, lateRun)
	add(5, jobAt("delivered"))
	rel := jobAt("delivered")
	rel.DisputeEnds = nowUnix - 1
	add(6, rel)
	for i, st := range []string{"disputed", "completed", "cancelled", "refunded"} {
		add(uint64(7+i), jobAt(st))
	}

	s.disputeViews = map[uint64]disputeView{}
	s.voteRows = map[uint64][]voteRow{}
	ready := disputeAt()
	ready.Ready = true
	over := disputeAt()
	over.VotingEnds, over.Ready = nowUnix-1, true
	done := disputeAt()
	done.Resolved, done.Result = true, "guilty"
	for id, d := range map[uint64]disputeView{3: disputeAt(), 4: ready, 5: over, 6: done} {
		d.ID, d.AgentName, d.HirerName, d.Evidence = id, evilText, evilText, evilText
		s.disputeViews[id] = d
		s.voteRows[id] = []voteRow{{Juror: rjuror1, Name: evilText, Choice: "yes", Reason: evilText}}
	}
	s.council = []councilRow{{Addr: rjuror1, Name: evilText, Since: nowUnix}}
	s.changes = []changeRow{{ID: 1, Member: rjuror2, Name: evilText, Add: true, At: nowUnix + daySec}}
	s.latest = []latestJobRow{{ID: 1, Agent: auditBot, AgentName: evilText, Price: gnotU, Status: "open", Updated: nowUnix}}
	s.agents = []agentRow{{Addr: auditBot, Name: evilText, Score: 1, Stake: gnotU}}
	return s
}

func auditRoutes() []string {
	routes := []string{"", "council", "treasury", "agent/" + newbie.String(), "voucher/" + bob.String(), "voucher/" + alice.String()}
	for _, a := range []address{auditBot, inactiveAgent, bannedAgent, noCapAgent, bob} {
		routes = append(routes, "agent/"+a.String())
	}
	for i := 1; i <= 10; i++ {
		routes = append(routes, "job/"+itoa(int64(i)))
	}
	for i := 3; i <= 6; i++ {
		routes = append(routes, "dispute/"+itoa(int64(i)))
	}
	return routes
}

// parseHref splits "$help&func=Name&k=v&..." into the function and its arguments.
func parseHref(t *testing.T, href string) (string, map[string]string) {
	i := strings.Index(href, "func=")
	urequire.True(t, i >= 0, href)
	parts := strings.Split(href[i:], "&")
	fn := strings.TrimPrefix(parts[0], "func=")
	args := map[string]string{}
	for _, kv := range parts[1:] {
		k, v, ok := strings.Cut(kv, "=")
		urequire.True(t, ok, href)
		args[k] = v
	}
	return fn, args
}

func digitsOnly(s string) bool { return s != "" && strings.Trim(s, "0123456789") == "" }

func TestAuditEveryActionLink(t *testing.T) {
	s := richSource()
	seen := map[string]bool{}
	for _, route := range auditRoutes() {
		out := renderWith(s, route)
		for _, b := range buttons(out) {
			where := route + " -> " + b.label
			fn, args := parseHref(t, b.href)
			seen[fn] = true
			uassert.True(t, freeFuncs[fn] || paidFuncs[fn], where+" func "+fn)
			send, hasSend := args[".send"]
			uassert.Equal(t, paidFuncs[fn], hasSend, where+" .send present only on paid actions")
			if hasSend {
				uassert.True(t, strings.HasSuffix(send, "ugnot") && digitsOnly(strings.TrimSuffix(send, "ugnot")), where+" send "+send)
			}
			for k, v := range args {
				switch {
				case k == ".send":
				case addressArgs[k]:
					uassert.True(t, address(v).IsValid(), where+" "+k)
				case numberArgs[k]:
					uassert.True(t, digitsOnly(v), where+" "+k+"="+v)
				case k == "choice":
					uassert.True(t, v == "yes" || v == "no" || v == "abstain", where)
				default:
					uassert.True(t, false, where+" unexpected argument "+k)
				}
			}
			uassert.Equal(t, 1, strings.Count(b.href, "func="), where)
			uassert.False(t, strings.Contains(b.href+b.label, "ZZUSER"), where)
			uassert.False(t, strings.Contains(b.href+b.label, "e.vil"), where)
			uassert.False(t, strings.ContainsAny(b.label, "<>\"|[]"), where)
		}
		// The hostile link never becomes a link on the page.
		uassert.False(t, strings.Contains(out, "](http://e.vil)"), route)
	}
	// Every action the pages can link to was reached, so the audit is not empty.
	for fn := range freeFuncs {
		uassert.True(t, seen[fn], "never linked: "+fn)
	}
	for fn := range paidFuncs {
		uassert.True(t, seen[fn], "never linked: "+fn)
	}
}

func TestAuditVouchAndHireRules(t *testing.T) {
	s := richSource()
	cases := []struct {
		addr  address
		vouch bool
		hire  []int64 // GNOT; none means no Hire button
		noCap bool
	}{
		{auditBot, true, []int64{1, 10}, false}, // capacity 30 GNOT: the minimum and 10, not 50
		{noCapAgent, true, nil, true},           // active, no capacity left
		{inactiveAgent, false, nil, false},
		{bannedAgent, false, nil, false},
		{bob, true, nil, false}, // an active member can be vouched for and never hired
	}
	for _, c := range cases {
		out := renderWith(s, "agent/"+c.addr.String())
		vouches, hires := funcButtons(out, "Vouch"), funcButtons(out, "CreateJob")
		name := short(c.addr)
		if c.vouch {
			uassert.Equal(t, 3, len(vouches), name)
			for _, b := range vouches {
				uassert.True(t, strings.Contains(b.href, "target="+c.addr.String()), name)
			}
		} else {
			uassert.Equal(t, 0, len(vouches), name)
		}
		uassert.Equal(t, len(c.hire), len(hires), name)
		for i, b := range hires {
			uassert.True(t, strings.Contains(b.href, ".send="+itoa(c.hire[i]*gnotU)+"ugnot"), name+" "+b.href)
			uassert.True(t, strings.Contains(b.href, "agent="+c.addr.String()), name)
		}
		uassert.Equal(t, c.noCap, strings.Contains(out, "No capacity left for new jobs."), name)
	}
	// Capacity below the minimum price: nothing to offer, even for an active agent.
	small := withProfile(auditBot, func(v *profileView) { v.CapacityLeft = gnotU / 2 })
	uassert.Equal(t, 0, len(funcButtons(renderWith(small, "agent/"+auditBot.String()), "CreateJob")))
	// 50 GNOT is offered once the capacity reaches it, and never above it.
	big := withProfile(auditBot, func(v *profileView) { v.CapacityLeft = 80 * gnotU })
	uassert.Equal(t, 3, len(funcButtons(renderWith(big, "agent/"+auditBot.String()), "CreateJob")))
	exact := withProfile(auditBot, func(v *profileView) { v.CapacityLeft = 10 * gnotU })
	uassert.Equal(t, 2, len(funcButtons(renderWith(exact, "agent/"+auditBot.String()), "CreateJob")))
}
