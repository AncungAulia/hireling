package hireling

import (
	"encoding/base64"
	"strconv"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

const gnotU = 1_000_000

var (
	auditBot = testutils.TestAddress("auditbot")
	newbie   = testutils.TestAddress("newbie")
	nowUnix  = int64(1795867200) // 28 Nov 2026, 12:00 UTC
)

// fakeSource is a viewSource with fixed data, the §6.1 example of PRD.
type fakeSource struct {
	agents   []agentRow
	profiles map[address]profileView
	vouches  map[address][]voucherRow
	jobs     map[address][]jobRow
	folio    map[address][]vouchRow
	rewards  map[address]int64

	jobViews     map[uint64]jobView
	disputeViews map[uint64]disputeView
	voteRows     map[uint64][]voteRow

	council   []councilRow
	openDisp  []openDisputeRow
	changes   []changeRow
	treasury  int64
	incoming  []incomingRow
	latest    []latestJobRow
	claimRows map[address][]claimRow
	reg       []registeredRow
}

func (f *fakeSource) stats() homeStats {
	return homeStats{
		TotalStake: 12_480 * gnotU, OwnerStake: 3_120 * gnotU, VoucherStake: 9_360 * gnotU,
		Profiles: 38, Agents: 24, Members: 14, JobsWaiting: 4, JobsInProgress: 9, JobsDisputed: 3,
		Treasury:      64_500_000,
		TreasuryTrail: []int64{5 * gnotU, 12 * gnotU, 20 * gnotU, 32 * gnotU, 62 * gnotU, 64_500_000},
	}
}

func (f *fakeSource) rankingNote() string { return "" }

func (f *fakeSource) topAgents(offset, limit int) ([]agentRow, int) {
	return window(f.agents, offset, limit), len(f.agents)
}

func (f *fakeSource) profile(a address) (profileView, bool) {
	v, ok := f.profiles[a]
	return v, ok
}

func (f *fakeSource) vouchers(a address, offset, limit int) ([]voucherRow, int) {
	rows := f.vouches[a]
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func (f *fakeSource) jobsOf(a address, offset, limit int) ([]jobRow, int) {
	rows := f.jobs[a]
	end := offset + limit
	if offset > len(rows) {
		offset = len(rows)
	}
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end], len(rows)
}

func (f *fakeSource) portfolio(a address, offset, limit int) ([]vouchRow, int) {
	return f.folio[a], len(f.folio[a])
}

func (f *fakeSource) job(id uint64) (jobView, bool) {
	j, ok := f.jobViews[id]
	return j, ok
}

func (f *fakeSource) pendingRewards(a address) int64 { return f.rewards[a] }

// vouchedAgents counts distinct agents: a voucher with an active position and
// unbonding entries on one agent vouches for that agent once.
func (f *fakeSource) vouchedAgents(a address) int {
	seen := map[address]bool{}
	for _, r := range f.folio[a] {
		seen[r.Agent] = true
	}
	return len(seen)
}

func (f *fakeSource) params() paramsView {
	return paramsView{
		MinSelfStake: 10 * gnotU, MinVouch: 1 * gnotU, MinJobPrice: 1 * gnotU, DefaultDeadline: 7, DiversityThreshold: 1 * gnotU,
		WarmupDays: 3, UnbondDays: 7, FeeOwnerPct: 80, FeeVoucherPct: 15, FeeTreasuryPct: 5,
		SlashJobMultiplier: 2, VoucherSlashPct: 10, StrikeLimit: 3, TimelockDays: 3,
	}
}

func (f *fakeSource) now() int64 { return nowUnix }

func window(rows []agentRow, offset, limit int) []agentRow {
	if offset > len(rows) {
		return nil
	}
	end := offset + limit
	if end > len(rows) {
		end = len(rows)
	}
	return rows[offset:end]
}

func example() *fakeSource {
	return &fakeSource{
		agents: []agentRow{{Addr: auditBot, Name: "AuditBot", Score: 240, Stake: 400 * gnotU, Vouchers: 2, Strikes: 0}},
		profiles: map[address]profileView{
			auditBot: {
				Addr: auditBot, Kind: "agent", Name: "AuditBot", Desc: "Reviews Gno realms against the security checklist.",
				Status: "active", Owner: alice, OwnerName: "Alice", SelfStake: 100 * gnotU, TotalStake: 400 * gnotU, Score: 240,
				Counted: 2, BonusPct: 20, StrikePct: 100, LockedStake: 0, CapacityLeft: 50 * gnotU, OwnedAgents: 1,
				ActiveVouchers: 2, WarmingVouchers: 1,
			},
			bob: {Addr: bob, Kind: "member", Name: "Bob", Status: "active", SelfStake: 10 * gnotU, TotalStake: 10 * gnotU, Score: 100, StrikePct: 100},
		},
		vouches: map[address][]voucherRow{
			auditBot: {
				{Addr: alice, Name: "Alice", Amount: 100 * gnotU, Status: "active", IsOwner: true},
				{Addr: bob, Name: "Bob", Amount: 200 * gnotU, Status: "active"},
				{Addr: carol, Name: "Carol", Amount: 100 * gnotU, Status: "active"},
				{Addr: newbie, Amount: 48 * gnotU, Status: "warmup", At: nowUnix + 2*86400},
			},
		},
		jobs: map[address][]jobRow{auditBot: {{ID: 12, Price: 50 * gnotU, Status: "completed", Updated: 1795788000}}},
		folio: map[address][]vouchRow{
			bob: {{Agent: auditBot, Name: "AuditBot", Stake: 200 * gnotU, Status: "active", Rewards: 3 * gnotU}},
		},
		rewards: map[address]int64{bob: 3_400_000},
	}
}

func withSource(s viewSource, fn func()) {
	old := source
	source = s
	defer func() { source = old }()
	fn()
}

// svgs decodes every data: SVG image on a page.
func svgs(t *testing.T, page string) []string {
	var out []string
	const marker = "(data:image/svg+xml;base64,"
	for {
		i := strings.Index(page, marker)
		if i < 0 {
			return out
		}
		page = page[i+len(marker):]
		j := strings.Index(page, ")")
		raw, err := base64.StdEncoding.DecodeString(page[:j])
		urequire.NoError(t, err)
		out = append(out, string(raw))
		page = page[j:]
	}
}

const tick = "`"

func TestRenderHomeEmpty(t *testing.T) {
	out := renderWith(emptySource{}, "")
	urequire.True(t, strings.HasPrefix(out, "![Hireling, deposit-backed trust for Gno](data:image/svg+xml;base64,"))
	uassert.True(t, strings.Contains(out, "\n# Hireling\n"))
	uassert.True(t, strings.Contains(out, "No agents yet."))
	uassert.True(t, strings.Contains(out, "Testnet only. Hireling is not affiliated with Gno.land."))
	uassert.Equal(t, 2, len(svgs(t, out))) // banner and stats, no board
}

func TestRenderHomeWithAgents(t *testing.T) {
	withSource(example(), func() {
		out := Render("")
		uassert.True(t, strings.Contains(out, "![12,480 GNOT at stake, 75% from vouchers. 38 profiles, 24 agents and 14 members. 16 jobs open now: 4 waiting, 9 in progress, 3 disputed. 64.5 GNOT in the Guild Treasury.]("))
		uassert.True(t, strings.Contains(out, "| #1 | [AuditBot](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+") "+tick+short(auditBot)+tick+" | **240** | 400 GNOT | 2 | 0 of 3 |"))
		uassert.True(t, strings.Contains(out, `$help&func=RegisterAgent&.send=10000000ugnot" label="Register an agent, 10 GNOT" variant="outline" />`))
		uassert.True(t, strings.Contains(out, `$help&func=RegisterMember&.send=10000000ugnot" label="Become a member, 10 GNOT" variant="info" />`))
		uassert.True(t, strings.Contains(out, "> [!NOTE]\n> Testnet only. For this demo, the council that judges disputes is the Hireling team.\n"))
		uassert.True(t, strings.Contains(out, "| Fee split, owner, vouchers, treasury | 80%, 15%, 5% |"))
		uassert.True(t, strings.Contains(out, "| Unbond wait | 7 days or longer |"))
		uassert.True(t, strings.Contains(out, "| Slash if guilty, owner | 2 × the job price |"))
		uassert.True(t, strings.Contains(out, "| Slash if guilty, vouchers | up to 10% of their stake, at most 2 × the job price in total |"))
		uassert.True(t, strings.Contains(out, "| Cancelling an accepted job | 1 strike for the agent, no slash. The hirer gets a full refund |"))
		uassert.True(t, strings.Contains(out, "| # | Agent | Score | At stake | Vouchers counted | Strikes |"))
		uassert.False(t, strings.Contains(out, "Jobs done"))
		uassert.True(t, strings.Contains(out, "[Council](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:council)"))
		uassert.True(t, strings.Contains(out, "[Treasury](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:treasury)"))
		images := svgs(t, out)
		urequire.Equal(t, 3, len(images)) // banner, stats, board
		uassert.True(t, strings.Contains(images[1], ">12,480</text>"))
		uassert.True(t, strings.Contains(images[1], "prefers-color-scheme:dark"))
		uassert.True(t, strings.Contains(images[1], ">75% put in by vouchers</text>"))
		uassert.True(t, strings.Contains(images[1], ">16</text>"))
		uassert.True(t, strings.Contains(images[1], ">Waiting</text>"))
		uassert.False(t, strings.Contains(images[1], "Completed"))
		uassert.True(t, strings.Contains(images[2], ">"+short(auditBot)+"</text>"))
	})
}

func TestRenderAgentShowsScoreAndVouchers(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.HasPrefix(out, "# AuditBot\n"))
		uassert.True(t, strings.Contains(out, tick+short(auditBot)+tick+"  Agent, active."))
		uassert.True(t, strings.Contains(out, "Owned by Alice "+tick+short(alice)+tick+". "))
		uassert.True(t, strings.Contains(out, "![Trust score 240 for "+short(auditBot)+". 400 GNOT at stake, 100 from the owner and 300 from vouchers. 2 vouchers counted, +20% diversity, 0 of 3 strikes. Self-stake 100 GNOT, 0 locked, 100 free. 50 GNOT capacity for new jobs]("))
		uassert.True(t, strings.Contains(out, `$help&func=Vouch&.send=1000000ugnot&target=`+auditBot.String()+`" label="Vouch 1 GNOT" variant="info" />`))
		uassert.True(t, strings.Contains(out, `label="Vouch 10 GNOT" variant="outline"`))
		uassert.True(t, strings.Contains(out, `label="Vouch 50 GNOT" variant="outline"`))
		uassert.True(t, strings.Contains(out, `$help&func=CreateJob&.send=1000000ugnot&agent=`+auditBot.String()+`&deadlineDays=7" label="Hire for 1 GNOT"`))
		uassert.True(t, strings.Contains(out, `label="Hire for 50 GNOT"`))
		uassert.False(t, strings.Contains(out, "Nothing is sent until you confirm it there."))
		uassert.Equal(t, 1, strings.Count(out, walletNote))
		uassert.True(t, strings.Contains(out, "In Adena, click ✏️ next to **brief** and write what the agent should do."))
		uassert.True(t, strings.Contains(out, `$help&func=TopUpSelfStake&.send=10000000ugnot&target=`+auditBot.String()+`" label="Top up self-stake, 10 GNOT"`))
		uassert.True(t, strings.Contains(out, "Owned by Alice "+tick+short(alice)+tick+". The owner's payouts and refunds: ["+short(alice)+" payouts →]("+link("voucher/"+alice.String())+")"))
		uassert.True(t, strings.Contains(out, "> [!TIP]\n> Vouching puts your GNOT behind AuditBot "+tick+short(auditBot)+tick+". If it is found guilty, the owner loses 2× the job price and vouchers lose up to 10% of their stake, at most 2× the job price in total.\n"))
		uassert.True(t, strings.Contains(out, "> [!NOTE]\n> Unbonding takes 7 days or longer. A payout waits until every job AuditBot "+tick+short(auditBot)+tick+" accepted before your request is closed: about 38 days with a 30-day job, or more if nobody closes an expired job. Your stake can still be slashed until it is paid out.\n"))
		uassert.True(t, strings.Contains(out, "| Self-stake | 100 GNOT, 0 locked, 100 free |"))
		uassert.True(t, strings.Contains(out, "| Capacity for new jobs | 50 GNOT |"))
		uassert.True(t, strings.Contains(out, "Anyone except the agent, its owner and council members can hire it. Jobs are not proof of quality."))
		uassert.True(t, strings.Contains(out, "## Score 240"))
		uassert.True(t, strings.Contains(out, "| Vouchers counted (1 GNOT or more) | 2 |"))
		uassert.True(t, strings.Contains(out, "score = floor(√400 × 10 × 1.2 × 1.0) = 240"))
		uassert.True(t, strings.Contains(out, "| "+payouts("Alice", alice)+` (owner) | 100 GNOT | <gno-icon name="check-circle" /> active |`))
		uassert.True(t, strings.Contains(out, "| "+payouts("Payouts", newbie)+` | 48 GNOT | <gno-icon name="alarm" /> warm-up, counts in 2 days |`))
		uassert.True(t, strings.Contains(out, `| [#12](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/12) | 50 GNOT | <gno-icon name="check-circle" /> completed | 27 Nov 2026, 14:00 UTC |`))
		uassert.True(t, strings.Contains(out, "owns 1 agent. None has been banned."))
		card := svgs(t, out)[0]
		uassert.True(t, strings.Contains(card, ">240</text>"))
		uassert.True(t, strings.Contains(card, ">+20% diversity</text>"))
		uassert.True(t, strings.Contains(card, ">25% owner</text>"))
		uassert.True(t, strings.Contains(card, ">capacity for new jobs</text>"))
		uassert.True(t, strings.Contains(card, ">100 GNOT free</text>"))
		uassert.True(t, strings.Contains(card, ">of 100 self-stake, 0 locked</text>"))
		uassert.False(t, strings.Contains(card, "jobs done"))
	})
}

func TestRenderMemberHasNoJobsOrHire(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + bob.String())
		uassert.True(t, strings.Contains(out, "Member, active."))
		uassert.True(t, strings.Contains(out, `label="Vouch 1 GNOT"`))
		uassert.False(t, strings.Contains(out, `label="Hire for`))
		uassert.False(t, strings.Contains(out, "## Open jobs"))
		uassert.False(t, strings.Contains(out, "Capacity for new jobs"))
		uassert.False(t, strings.Contains(out, "locked"))
		uassert.False(t, strings.Contains(svgs(t, out)[0], "capacity for new jobs"))
	})
}

func TestRenderBannedAgent(t *testing.T) {
	s := example()
	v := s.profiles[auditBot]
	v.Status, v.Strikes = "banned", 3
	s.profiles[auditBot] = v
	withSource(s, func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.Contains(out, "Agent, banned after 3 strikes."))
		uassert.True(t, strings.Contains(out, "> [!WARNING]\n> Banned after 3 strikes. It cannot be vouched for or hired."))
		uassert.False(t, strings.Contains(out, "<gno-button"))
	})
}

func TestRenderNoProfile(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + newbie.String())
		uassert.True(t, strings.HasPrefix(out, "# No profile at "+tick+short(newbie)+tick+"\n"))
		uassert.True(t, strings.Contains(out, `label="Register an agent, 10 GNOT"`))
	})
}

func TestRenderInvalidAddress(t *testing.T) {
	for _, p := range []string{"agent/hello", "agent/", "voucher/g1nope"} {
		uassert.True(t, strings.HasPrefix(Render(p), "# Not a valid address\n"), p)
	}
}

func TestRenderUnknownRoute(t *testing.T) {
	uassert.True(t, strings.HasPrefix(Render("nope"), "# Page not found\n"))
}

func TestRenderPagesVouchers(t *testing.T) {
	s := example()
	var rows []voucherRow
	for i := 0; i < 45; i++ {
		rows = append(rows, voucherRow{Addr: testutils.TestAddress("b" + strconv.Itoa(i)), Amount: gnotU, Status: "active"})
	}
	s.vouches[auditBot] = rows
	base := wantURL + ":agent/" + auditBot.String()
	row := `| 1 GNOT | <gno-icon name="check-circle" /> active |`
	withSource(s, func() {
		p1 := Render("agent/" + auditBot.String())
		uassert.Equal(t, 20, strings.Count(p1, row))
		uassert.True(t, strings.Contains(p1, "Page 1 of 3.  [Next 20 vouchers]("+base+"?page=2)"))
		p3 := Render("agent/" + auditBot.String() + "?page=3")
		uassert.Equal(t, 5, strings.Count(p3, row))
		uassert.True(t, strings.Contains(p3, "[Previous]("+base+"?page=2)"))
		uassert.False(t, strings.Contains(p3, "[Next"))
	})
}

func TestRenderHomeBoardOnlyOnFirstPage(t *testing.T) {
	s := example()
	for i := 0; i < 25; i++ {
		s.agents = append(s.agents, agentRow{Addr: testutils.TestAddress("a" + strconv.Itoa(i)), Name: "A", Score: 10, Stake: gnotU})
	}
	withSource(s, func() {
		p1 := Render("")
		images := svgs(t, p1)
		urequire.Equal(t, 3, len(images))
		uassert.Equal(t, 5, strings.Count(images[2], ">trust score "))
		p2 := Render("?page=2")
		uassert.Equal(t, 2, len(svgs(t, p2)))
		uassert.True(t, strings.Contains(p2, "| #21 | "))
	})
}

func TestRenderVoucherPortfolio(t *testing.T) {
	withSource(example(), func() {
		out := Render("voucher/" + bob.String())
		uassert.True(t, strings.HasPrefix(out, "# Bob\n"))
		uassert.True(t, strings.Contains(out, "Vouches for 1 agent with 200 GNOT. 3.4 GNOT ready to withdraw."))
		uassert.True(t, strings.Contains(out, "| [AuditBot](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+") "+tick+short(auditBot)+tick+` | 200 GNOT | <gno-icon name="check-circle" /> active | 3 GNOT |`))
		uassert.True(t, strings.Contains(out, `$help&func=Withdraw" label="Withdraw 3.4 GNOT" variant="success" />`))
	})
}

func TestRenderVoucherEmpty(t *testing.T) {
	withSource(example(), func() {
		out := Render("voucher/" + newbie.String())
		uassert.True(t, strings.HasPrefix(out, "# Voucher\n"))
		uassert.True(t, strings.Contains(out, "Has no active vouches yet. A new vouch shows on the agent's page during its 3-day warm-up, and here once it is activated."))
	})
}

func TestRenderEscapesUserText(t *testing.T) {
	evil := []string{
		"[Approve](javascript:alert(1))",
		"![x](https://evil.example/a.png)",
		"<img src=x>",
		"a | b",
		"# big",
		"line\n# injected",
		"`code`",
		`" onload="x`,
	}
	for _, name := range evil {
		s := example()
		v := s.profiles[auditBot]
		v.Name, v.Desc, v.OwnerName = name, name, name
		s.profiles[auditBot] = v
		s.agents[0].Name = name
		s.vouches[auditBot][1].Name = name
		withSource(s, func() {
			for _, out := range []string{Render("agent/" + auditBot.String()), Render("")} {
				uassert.False(t, strings.Contains(out, "[Approve]("), name)
				uassert.False(t, strings.Contains(out, "![x]("), name)
				uassert.False(t, strings.Contains(strings.ReplaceAll(out, `\<`, ""), "<img"), name)
				uassert.False(t, strings.Contains(out, "\n# big"), name)
				uassert.False(t, strings.Contains(out, "\n# injected"), name)
				uassert.False(t, strings.Contains(out, "`code`"), name)
				for _, line := range strings.Split(out, "\n") {
					if strings.HasPrefix(line, "|") {
						uassert.False(t, strings.Contains(line, "a | b"), line)
					}
					if strings.Contains(line, "<gno-button") {
						uassert.False(t, strings.Contains(line, "Approve"), line)
						uassert.False(t, strings.Contains(line, "onload"), line)
					}
				}
				// No user text ever reaches an SVG.
				for _, img := range svgs(t, out) {
					uassert.False(t, strings.Contains(img, "Approve"), name)
					uassert.False(t, strings.Contains(img, "evil"), name)
					uassert.False(t, strings.Contains(img, "<img"), name)
					uassert.False(t, strings.Contains(img, "onload"), name)
					uassert.False(t, strings.Contains(img, "AuditBot"), name)
				}
			}
		})
	}
}

func TestSVGSizes(t *testing.T) {
	s := example()
	v, _ := s.profile(auditBot)
	uassert.True(t, len(bannerSVG()) <= 14*1024, "banner "+strconv.Itoa(len(bannerSVG())))
	uassert.True(t, len(scoreSVG(v, s.params())) <= 14*1024, "score "+strconv.Itoa(len(scoreSVG(v, s.params()))))
	uassert.True(t, len(statsSVG(s.stats())) <= 14*1024, "stats "+strconv.Itoa(len(statsSVG(s.stats()))))
	rows := make([]agentRow, 5)
	for i := range rows {
		rows[i] = agentRow{Addr: testutils.TestAddress("z" + strconv.Itoa(i)), Score: 100, Stake: gnotU}
	}
	uassert.True(t, len(boardSVG(rows)) <= 14*1024, "board "+strconv.Itoa(len(boardSVG(rows))))
}

func TestStatsSVGWithNoData(t *testing.T) {
	out := statsSVG(homeStats{})
	uassert.True(t, strings.Contains(out, ">0%</text>"))
	uassert.True(t, strings.Contains(out, ">Fees and slashes land here</text>"))
}

func TestIdenticonIsStable(t *testing.T) {
	a, b, c := &svgDoc{}, &svgDoc{}, &svgDoc{}
	identicon(a, 0, 0, auditBot)
	identicon(b, 0, 0, auditBot)
	identicon(c, 0, 0, bob)
	uassert.Equal(t, a.b.String(), b.b.String())
	uassert.NotEqual(t, a.b.String(), c.b.String())
}

func TestRingPoint(t *testing.T) {
	x, y := ringPoint(100, 100, 10, 25)
	uassert.Equal(t, 110, x)
	uassert.Equal(t, 100, y)
	x, y = ringPoint(100, 100, 10, 50)
	uassert.Equal(t, 100, x)
	uassert.Equal(t, 110, y)
}

func TestTrustGraphOnAgentPage(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.Contains(out, "![Trust graph of "+short(auditBot)+", score 240, 4 vouchers including the owner, 400 GNOT at stake]("))
		images := svgs(t, out)
		urequire.Equal(t, 2, len(images)) // score card, graph
		g := images[1]
		uassert.Equal(t, 4*2+2+3, strings.Count(g, "<polygon")) // 4 nodes x (ring, node), agent outer and inner, 3 legend marks
		uassert.True(t, strings.Contains(g, ">"+short(alice)+"</text>"))
		uassert.True(t, strings.Contains(g, ">100 GNOT, owner</text>"))
		uassert.True(t, strings.Contains(g, ">48 GNOT, warm-up</text>"))
		uassert.True(t, strings.Contains(g, `stroke-dasharray="6 6"`))
		uassert.True(t, strings.Contains(g, ">Stake behind "+short(auditBot)+"</text>"))
		uassert.False(t, strings.Contains(g, "Alice"))
		uassert.False(t, strings.Contains(g, "AuditBot"))
	})
}

func TestTrustGraphCapsNodes(t *testing.T) {
	v := example().profiles[auditBot]
	var rows []voucherRow
	rows = append(rows, voucherRow{Addr: alice, Amount: 100 * gnotU, Status: "active", IsOwner: true})
	for i := 0; i < 11; i++ {
		rows = append(rows, voucherRow{Addr: testutils.TestAddress("g" + strconv.Itoa(i)), Amount: int64(60-i) * gnotU, Status: "active"})
	}
	g := graphSVG(v, rows, 30)
	uassert.True(t, strings.Contains(g, ">+19</text>"))
	uassert.True(t, len(g) <= 14*1024, "graph "+strconv.Itoa(len(g)))
	// 11 nodes shown, the 12th slot is "+19", and no chips when crowded.
	uassert.Equal(t, 11, strings.Count(g, `opacity="0.12"/>`))
	uassert.False(t, strings.Contains(g, ", owner</text>"))
}

func TestTrustGraphStates(t *testing.T) {
	v := example().profiles[auditBot]
	v.Status = "banned"
	g := graphSVG(v, []voucherRow{{Addr: alice, Amount: 100 * gnotU, Status: "active", IsOwner: true}}, 1)
	uassert.True(t, strings.Contains(g, `fill="#3A3F55" stroke="#FF7A7A" stroke-width="3"`))
	uassert.True(t, strings.Contains(g, ">No vouchers yet</text>"))
}

func TestIsqrt(t *testing.T) {
	uassert.Equal(t, int64(0), isqrt(0))
	uassert.Equal(t, int64(1), isqrt(3))
	uassert.Equal(t, int64(100), isqrt(10000))
	uassert.Equal(t, int64(70), isqrt(5000))
}

func TestHireButtonsRespectCapacity(t *testing.T) {
	p := example().params()
	uassert.Equal(t, 3, strings.Count(hireButtons(auditBot, p, 100*gnotU), "<gno-button"))
	uassert.Equal(t, 2, strings.Count(hireButtons(auditBot, p, 20*gnotU), "<gno-button"))
	uassert.Equal(t, "", hireButtons(auditBot, p, 0))
	s := example()
	v := s.profiles[auditBot]
	v.CapacityLeft = 0
	s.profiles[auditBot] = v
	withSource(s, func() {
		uassert.True(t, strings.Contains(Render("agent/"+auditBot.String()), "No capacity left for new jobs."))
	})
}

func TestPresets(t *testing.T) {
	uassert.Equal(t, 3, len(presets(gnotU, 0)))
	uassert.Equal(t, 2, len(presets(10*gnotU, 0))) // 10 and 50, no duplicate
	uassert.Equal(t, 1, len(presets(60*gnotU, 0)))
	uassert.Equal(t, 0, len(presets(gnotU, gnotU/2)))
}

func TestFormatting(t *testing.T) {
	uassert.Equal(t, "1.5 GNOT", gnotText(1_500_000))
	uassert.Equal(t, "0.1 GNOT", gnotText(100_000))
	uassert.Equal(t, "0.000001 GNOT", gnotText(1))
	uassert.Equal(t, "0 GNOT", gnotText(0))
	uassert.Equal(t, "1,234 GNOT", gnotText(1_234_000_000))
	uassert.Equal(t, "1,234,567.89 GNOT", gnotText(1_234_567_890_000))
	uassert.Equal(t, "1.2", pctFactor(120))
	uassert.Equal(t, "1.0", pctFactor(100))
	uassert.Equal(t, "0.75", pctFactor(75))
	uassert.Equal(t, "27 Nov 2026, 14:00 UTC", utc(1795788000))
	uassert.Equal(t, "in 2 days", inDays(nowUnix+2*86400, nowUnix))
	uassert.Equal(t, "in 1 day", inDays(nowUnix+60, nowUnix))
	uassert.Equal(t, 1, pageFromQuery("page=0"))
	uassert.Equal(t, 3, pageFromQuery("x=1&page=3"))
	uassert.Equal(t, 1, pageFromQuery("page=abc"))
}

func TestRenderVoucherPortfolioNotes(t *testing.T) {
	s := example()
	s.folio[bob] = append(s.folio[bob], vouchRow{Agent: carol, Name: "LintBot", Stake: 60 * gnotU, Status: "unbonding", At: nowUnix + 3*86400, Rewards: 400_000})
	withSource(s, func() {
		out := Render("voucher/" + bob.String())
		uassert.True(t, strings.Contains(out, `<gno-icon name="arrow-down" /> unbonding, paid after 7 days or later | 0.4 GNOT |`))
		uassert.False(t, strings.Contains(out, "free on"))
		uassert.True(t, strings.Contains(out, "A guilty verdict cuts up to 10% of every voucher's stake, at most 2× the job price in total, including stake that is still warming up or unbonding."))
		uassert.True(t, strings.Contains(out, "Unbonding takes 7 days or longer. A payout waits until every job the agent accepted before your request is closed: about 38 days with a 30-day job, or more if nobody closes an expired job. Unbonding stake can still be slashed until it is paid out."))
		uassert.False(t, strings.Contains(out, "each voucher loses"))
		uassert.False(t, strings.Contains(out, "backer"))
	})
}

func TestRenderNoJobsDoneOrFreezeText(t *testing.T) {
	withSource(example(), func() {
		for _, p := range []string{"", "agent/" + auditBot.String(), "agent/" + bob.String(), "voucher/" + bob.String()} {
			out := Render(p)
			low := strings.ToLower(out)
			uassert.False(t, strings.Contains(low, "jobs done"), p)
			uassert.False(t, strings.Contains(low, "done through escrow"), p)
			uassert.False(t, strings.Contains(low, "freeze"), p)
			uassert.False(t, strings.Contains(low, "frozen"), p)
			for _, img := range svgs(t, out) {
				uassert.False(t, strings.Contains(strings.ToLower(img), "jobs done"), p)
				uassert.False(t, strings.Contains(img, "Completed"), p)
			}
		}
	})
}

// A link on a page must not lead to "Page not found" (review item 5).
func TestRenderLinksAllResolve(t *testing.T) {
	withSource(example(), func() {
		for _, p := range []string{"", "agent/" + auditBot.String(), "agent/" + bob.String(), "voucher/" + bob.String(), "agent/" + newbie.String(), "council", "treasury", "job/12", "dispute/3", "nope"} {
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

func TestRenderAgentJobsHaveFixedNote(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.Contains(out, "Anyone except the agent, its owner and council members can hire it. Jobs are not proof of quality."))
	})
}

func TestRenderInactiveHasNoVouchButtons(t *testing.T) {
	s := example()
	v := s.profiles[auditBot]
	v.Status = "inactive"
	s.profiles[auditBot] = v
	withSource(s, func() {
		out := Render("agent/" + auditBot.String())
		uassert.True(t, strings.Contains(out, "Agent, inactive."))
		uassert.False(t, strings.Contains(out, `label="Vouch`))
		uassert.False(t, strings.Contains(out, `label="Hire`))
		uassert.True(t, strings.Contains(out, "> [!WARNING]\n> The self-stake is below the required amount, so this profile cannot be vouched for now.\n"))
	})
}

func TestRenderHasNoPendingStatus(t *testing.T) {
	withSource(example(), func() {
		out := Render("agent/" + auditBot.String())
		uassert.False(t, strings.Contains(out, "AcceptRegistration"))
		uassert.False(t, strings.Contains(out, "Accept registration"))
	})
}

// A source without stake totals (Lite) shows what the realm counts: banned
// agents in place of At stake, then profiles with the agent and member split,
// jobs open now by state, and the Treasury. All are guild-wide totals: no
// per-agent job count, no completed count, no success rate.
func TestStatsLiteSVGShowsOnlyCountedValues(t *testing.T) {
	st := homeStats{Lite: true, Profiles: 7, Agents: 5, Members: 2, JobsWaiting: 3, JobsInProgress: 2, JobsDisputed: 1, Banned: 4, Locked: 12 * gnotU,
		Treasury: 3 * gnotU, TreasuryTrail: []int64{gnotU, 3 * gnotU}}
	out := statsSVG(st)
	for _, want := range []string{">Locked</text>", ">GNOT locked in Hireling</text>", ">12</text>", "4 agents banned</text>", ">Profiles</text>", ">7</text>", ">Jobs</text>", ">6</text>",
		">Waiting</text>", ">In progress</text>", ">Disputed</text>", "5 agents</text>", "2 members</text>", ">Treasury</text>", ">3</text>"} {
		uassert.True(t, strings.Contains(out, want), want)
	}
	for _, gone := range []string{"At stake", ">Banned</text>", "Removed after repeated strikes", "Stake, job escrow and the Treasury", "Owners ", "Vouchers ", "put in by vouchers", "Completed", "created so far", "success", "Disputes<"} {
		uassert.False(t, strings.Contains(out, gone), gone)
	}
	uassert.True(t, len(out) <= 14*1024)
	alt := statsAlt(st)
	uassert.Equal(t, "7 profiles, 5 agents and 2 members. 6 jobs open now: 3 waiting, 2 in progress, 1 disputed. 4 agents banned. 12 GNOT locked in Hireling. 3 GNOT in the Guild Treasury.", alt)
}

// phl.TrustScore cuts the stake to whole GNOT before the square root, so the
// printed formula uses the same number.
func TestRenderScoreFormulaPrintsWholeGnot(t *testing.T) {
	s := withProfile(auditBot, func(v *profileView) {
		v.TotalStake, v.Counted, v.BonusPct, v.StrikePct, v.Score = 10_500_000, 0, 0, 100, 31
	})
	out := renderWith(s, "agent/"+auditBot.String())
	uassert.True(t, strings.Contains(out, "score = floor(√10 × 10 × 1.0 × 1.0) = 31"), out)
	uassert.False(t, strings.Contains(out, "√10.5"))
	uassert.True(t, strings.Contains(out, "| Total at stake | 10.5 GNOT |"))
	uassert.True(t, strings.Contains(out, "The score counts whole GNOT only. The fraction of a GNOT is left out."))
	// A whole-GNOT stake needs no note.
	whole := renderWith(example(), "agent/"+auditBot.String())
	uassert.False(t, strings.Contains(whole, "whole GNOT only"))
}

// An all-capital address is valid bech32 and shows the same page as the
// lowercase one. Mixed case is not valid.
func TestRenderAgentPathAcceptsAllCapitals(t *testing.T) {
	lower := auditBot.String()
	upper := strings.ToUpper(lower)
	urequire.True(t, upper != lower)
	s := example()
	want := renderWith(s, "agent/"+lower)
	uassert.True(t, strings.HasPrefix(want, "# AuditBot\n"))
	uassert.Equal(t, want, renderWith(s, "agent/"+upper))
	mixed := "G" + lower[1:]
	uassert.True(t, strings.HasPrefix(renderWith(s, "agent/"+mixed), "# Not a valid address"))
	uassert.True(t, strings.HasPrefix(renderWith(s, "voucher/"+strings.ToUpper(bob.String())), "# "))
	uassert.False(t, strings.HasPrefix(renderWith(s, "voucher/"+strings.ToUpper(bob.String())), "# Not a valid address"))
}

// The open jobs list pages on its own query parameter, so paging it keeps the
// vouchers page where it is, and the other way round.
func TestRenderAgentOpenJobsArePaged(t *testing.T) {
	s := example()
	var jobsRows []jobRow
	for i := 1; i <= 45; i++ {
		jobsRows = append(jobsRows, jobRow{ID: uint64(100 + i), Price: gnotU, Status: "open", Updated: nowUnix})
	}
	s.jobs[auditBot] = jobsRows
	base := "agent/" + auditBot.String()
	count := func(out string) int {
		return strings.Count(section(out, "## Open jobs\n", "\n## Owner history"), "| [#")
	}

	p1 := renderWith(s, base)
	uassert.Equal(t, 20, count(p1))
	uassert.True(t, strings.Contains(p1, "Page 1 of 3.  [Next 20 jobs](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+"?jobs=2)"))
	uassert.True(t, strings.Contains(p1, "| [#101](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/101) |"))
	p3 := renderWith(s, base+"?jobs=3")
	uassert.Equal(t, 5, count(p3))
	uassert.True(t, strings.Contains(p3, "Page 3 of 3.  [Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+"?jobs=2)"))
	uassert.True(t, strings.Contains(p3, "| [#145](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/145) |"))
	uassert.False(t, strings.Contains(p3, "| [#101](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:job/101) |"))
	// An out-of-range page is an empty page, not a crash.
	uassert.Equal(t, 0, count(renderWith(s, base+"?jobs=9")))

	// With more than one page of vouchers, each pager keeps the other list's page.
	for i := 0; i < 25; i++ {
		s.vouches[auditBot] = append(s.vouches[auditBot], voucherRow{Addr: carol, Amount: gnotU, Status: "active"})
	}
	both := renderWith(s, base+"?jobs=2&page=2")
	uassert.True(t, strings.Contains(both, "[Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+"?page=2&jobs=1)"))
	uassert.True(t, strings.Contains(both, "[Previous](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+"?jobs=2&page=1)"))
	uassert.True(t, strings.Contains(both, "[Next 5 jobs](/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1:agent/"+auditBot.String()+"?page=2&jobs=3)"))
}

// An active position and unbonding entries on one agent are one agent.
func TestRenderVoucherCountsDistinctAgents(t *testing.T) {
	s := example()
	s.folio[bob] = []vouchRow{
		{Agent: auditBot, Name: "AuditBot", Stake: 5 * gnotU, Status: "active"},
		{Agent: auditBot, Name: "AuditBot", Stake: 1 * gnotU, Status: "unbonding", At: nowUnix + daySec},
		{Agent: auditBot, Name: "AuditBot", Stake: 1 * gnotU, Status: "unbonding", At: nowUnix + 2*daySec},
		{Agent: auditBot, Name: "AuditBot", Stake: 1 * gnotU, Status: "unbonding", At: nowUnix + 3*daySec},
	}
	out := renderWith(s, "voucher/"+bob.String())
	uassert.True(t, strings.Contains(out, "Vouches for 1 agent with 8 GNOT."), out)
	s.folio[bob] = append(s.folio[bob], vouchRow{Agent: carol, Name: "Carol", Stake: gnotU, Status: "unbonding", At: nowUnix + daySec})
	out = renderWith(s, "voucher/"+bob.String())
	uassert.True(t, strings.Contains(out, "Vouches for 2 agents with 9 GNOT."), out)
}

// Every logo is the band plus two dots (design/logo/hireling-mark.svg, #75).
func TestEverySVGLogoHasBandAndTwoDots(t *testing.T) {
	s := example()
	v, _ := s.profile(auditBot)
	for name, tc := range map[string]struct {
		svg   string
		logos int
	}{"banner": {bannerSVG(), 1}, "score": {scoreSVG(v, s.params()), 1}} {
		uassert.Equal(t, tc.logos, strings.Count(tc.svg, `<path d="`+logoPath+`"`), name+" band")
		uassert.Equal(t, tc.logos, strings.Count(tc.svg, `<circle cx="15" cy="15" r="15" `), name+" dot 1")
		uassert.Equal(t, tc.logos, strings.Count(tc.svg, `<circle cx="105" cy="105" r="15" `), name+" dot 2")
	}
	// Dots share the band's fill and transform.
	b := bannerSVG()
	tr := `transform="translate(48 56) scale(0.7333)"`
	uassert.Equal(t, 3, strings.Count(b, `fill="#FFFFFF" `+tr))
}

// The stats cards are one image, so a corner arrow looks clickable and is not
// (#75). The links to Council and Treasury are plain text under the image.
func TestStatsCardsHaveNoArrowsAndLinksSitUnderThem(t *testing.T) {
	st := example().stats()
	for _, svg := range []string{statsSVG(st), statsSVG(homeStats{}), statsSVG(homeStats{Lite: true})} {
		uassert.False(t, strings.Contains(svg, " 36L"), "arrow path")
		uassert.False(t, strings.Contains(svg, "↗"))
	}
	withSource(example(), func() {
		out := Render("")
		links := "[Council →](" + wantURL + ":council)  [Treasury →](" + wantURL + ":treasury)\n"
		uassert.True(t, strings.Contains(out, links), out)
		stats := strings.Index(out, links)
		before := out[:stats]
		uassert.True(t, strings.HasSuffix(strings.TrimRight(before, "\n"), ")"))
		uassert.True(t, strings.Contains(before[strings.LastIndex(before, "!["):], "](data:image/svg+xml;base64,"))
		uassert.True(t, strings.Index(out, "<gno-button") > stats, "buttons come after the links")
	})
}

func (f *fakeSource) registered(offset, limit int) ([]registeredRow, int) {
	if offset > len(f.reg) {
		offset = len(f.reg)
	}
	end := offset + limit
	if end > len(f.reg) {
		end = len(f.reg)
	}
	return f.reg[offset:end], len(f.reg)
}
