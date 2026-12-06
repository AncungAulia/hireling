package hireling

import (
	"strconv"
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"

	phl "gno.land/p/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// Top agents (#78): Render ranks the Active agents itself while the registry
// holds at most maxRankScan profiles; above that the home page falls back to
// the registered list.

// The order is score, then total stake, then address, so equal agents always
// keep one order.
func TestRankedBeforeOrdersScoreStakeAddress(t *testing.T) {
	a, b, c, d := testAddr("rank-a"), testAddr("rank-b"), testAddr("rank-c"), testAddr("rank-d")
	rows := []agentRow{
		{Addr: a, Score: 10, Stake: 5},
		{Addr: b, Score: 30, Stake: 1},
		{Addr: c, Score: 10, Stake: 9},
		{Addr: d, Score: 10, Stake: 5},
	}
	sortAgentRows(rows)
	uassert.Equal(t, b.String(), rows[0].Addr.String()) // highest score
	uassert.Equal(t, c.String(), rows[1].Addr.String()) // tie on score, more stake
	first, second := a, d
	if d.String() < a.String() {
		first, second = d, a
	}
	uassert.Equal(t, first.String(), rows[2].Addr.String()) // full tie: smaller address
	uassert.Equal(t, second.String(), rows[3].Addr.String())
}

// registerAgentFor has owner register agent with stake, and the agent accept.
func registerAgentFor(cur realm, owner, agent address, name string, stake int64) {
	asUser(cur, owner)
	pay(stake)
	RegisterAgent(cross(cur), agent, name, "ranked agent", "")
	acceptAs(cur, agent, owner)
	asUser(cur, owner)
	noPay()
}

func TestRealmTopAgentsRanksActiveAgentsOnly(cur realm, t *testing.T) {
	disputeSetup(cur) // auditbot, 4 × MinSelfStake
	big := testAddr("rank-big")
	gone := testAddr("rank-gone")
	registerAgentFor(cur, bob, big, "BigBot", 9*phl.MinSelfStake)
	registerAgentFor(cur, carol, gone, "GoneBot", 9*phl.MinSelfStake)
	seamSetStatus(gone, StatusInactive)
	asUser(cur, dave)
	pay(phl.MinSelfStake)
	RegisterMember(cross(cur), "Dave", "Hirer")
	noPay()

	uassert.Equal(t, "", realmSource{}.rankingNote())
	rows, total := realmSource{}.topAgents(0, pageSize)
	uassert.Equal(t, 2, total) // the member and the Inactive agent are left out
	uassert.Equal(t, big.String(), rows[0].Addr.String())
	uassert.Equal(t, auditbot.String(), rows[1].Addr.String())
	uassert.Equal(t, TrustScore(big), rows[0].Score)
	uassert.Equal(t, totalStakeOf(getProfile(big)), rows[0].Stake)
	uassert.True(t, rows[0].Score > rows[1].Score)

	home := Render("")
	has(t, home, "## Top agents\n\n")
	has(t, home, "| #1 | [BigBot]("+wantURL+":agent/"+big.String()+")")
	has(t, home, "| #2 | [AuditBot]("+wantURL+":agent/"+auditbot.String()+")")
	uassert.False(t, strings.Contains(home, rankingUnavailable))
	uassert.False(t, strings.Contains(home, "GoneBot"))
}

func TestRealmTopAgentsPagesPastTheEnd(cur realm, t *testing.T) {
	disputeSetup(cur)
	rows, total := realmSource{}.topAgents(pageSize, pageSize)
	uassert.Equal(t, 1, total)
	uassert.Equal(t, 0, len(rows))
}

// Above maxRankScan profiles the home page does not rank; it shows the note
// and the registered list in address order.
func TestRealmTopAgentsFallBackAboveTheScanCap(cur realm, t *testing.T) {
	disputeSetup(cur)
	for i := 0; profiles.Size() <= maxRankScan; i++ {
		m := testAddr("rank-member-" + strconv.Itoa(i))
		profiles.Set(m.String(), &Profile{Addr: m, Owner: m, Kind: KindMember, Name: "M", Status: StatusActive})
	}
	uassert.Equal(t, rankingUnavailable, realmSource{}.rankingNote())
	home := Render("")
	has(t, home, rankingUnavailable)
	has(t, home, "### Registered profiles\n\n")
	uassert.False(t, strings.Contains(home, "## Top agents"))
	reset(cur)
}

// Gas of the ranked home page with maxRankScan Active agents, each with a few
// vouchers (test VM). Measure with
//
//	gno test ./r/hireling/v1 -v -print-runtime-metrics -run 'TestGasRank'
//
// and read (At - Setup) / renderCalls from the GAS lines.
//
// Measured on v1.8.0-rc.1, test VM only, not on chain (5 calls; At also
// holds one topAgents call): Setup 2,076,175,099, At 4,080,752,565 ->
// about 400M per call. The query limit is 3,000M (vm.DefaultQueryMaxGas).
func gasRankSetup(cur realm) {
	disputeSetup(cur)
	for i := 0; profiles.Size() < maxRankScan; i++ {
		a := testAddr("rank-gas-" + strconv.Itoa(i))
		profiles.Set(a.String(), &Profile{Addr: a, Owner: alice, Kind: KindAgent, Name: "Gas" + strconv.Itoa(i),
			Status: StatusActive, Self: phl.Self{Stake: int64(1+i%9) * phl.MinSelfStake}})
		st := ensureStake(a)
		for v := 0; v < 3; v++ {
			st.addToPosition(testAddr("rank-gas-v"+strconv.Itoa(v)), int64(2+v)*phl.MinVouch)
		}
	}
}

func TestGasRankSetup(cur realm, t *testing.T) { gasRankSetup(cur) }

func TestGasRankHome(cur realm, t *testing.T) {
	gasRankSetup(cur)
	rows, total := realmSource{}.topAgents(0, pageSize)
	uassert.Equal(t, maxRankScan, total)
	uassert.Equal(t, pageSize, len(rows))
	gasRender(t, "")
	reset(cur)
}
