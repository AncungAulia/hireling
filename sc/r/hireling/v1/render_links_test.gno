package hireling

import (
	"strings"
	"testing"

	"gno.land/p/nt/uassert/v0"
)

// wantURL is the absolute path gnoweb needs for every in-realm link (#75).
// It is the module path of gnomod.toml without the chain domain.
const wantURL = "/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"

func TestRealmPathIsAbsoluteModulePath(t *testing.T) {
	uassert.Equal(t, wantURL, realmURL())
	uassert.Equal(t, wantURL, link(""))
	uassert.Equal(t, wantURL+":council", link("council"))
	uassert.Equal(t, wantURL+":agent/g1abc", link("agent/g1abc"))
}

// markdownTargets returns every link target of a page: the text after "](".
func markdownTargets(out string) []string {
	var res []string
	rest := out
	for {
		i := strings.Index(rest, "](")
		if i < 0 {
			return res
		}
		rest = rest[i+2:]
		j := strings.Index(rest, ")")
		if j < 0 {
			return res
		}
		res = append(res, rest[:j])
		rest = rest[j:]
	}
}

// gnoweb rejects relative ":route" links (<!-- invalid link -->), so every
// in-realm link is absolute (#75).
func TestRenderNoRelativeColonLinks(t *testing.T) {
	s := jobAndDispute(houseSource())
	withSource(s, func() {
		pages := []string{"", "agent/" + auditBot.String(), "agent/" + bob.String(), "voucher/" + bob.String(), "job/12", "job/99",
			"dispute/3", "dispute/99", "council", "treasury", "nonsense", "job/x", "dispute/x", "agent/zzz"}
		seen := 0
		for _, p := range pages {
			for _, target := range markdownTargets(Render(p)) {
				seen++
				uassert.False(t, strings.HasPrefix(target, ":"), p+" -> "+target)
				// "./" resolves against the last "/" of the page path, so
				// "./$source" on agent/g1… would point under "v1:agent/".
				uassert.False(t, strings.HasPrefix(target, "./"), p+" -> "+target)
				if strings.HasPrefix(target, "data:") || target == faucetURL {
					continue
				}
				uassert.True(t, strings.HasPrefix(target, wantURL), p+" -> "+target)
			}
		}
		uassert.True(t, seen > 40)
	})
}
