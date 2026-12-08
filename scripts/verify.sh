#!/usr/bin/env bash
# verify.sh: one command that checks everything a reviewer or judge needs.
#
# Run from the repo root inside WSL Ubuntu (or Linux):  scripts/verify.sh
# Prints one PASS / FAIL / SKIP line per check. The last line is
# "ALL PASS (n checks, m skipped)" or "FAILED (k of n checks, m skipped)";
# any failure exits 1. SKIP never counts as a pass. The script never needs or
# reads a key.
#
# Environment (all optional):
#   GNOROOT               Gno source tree             (default: $HOME/gno)
#   HIRELING_REMOTE       RPC for the live checks     (default: Onyx)
#   HIRELING_LIVE         space-separated realm paths to check on chain
#                         (default: the v1 realms in the team namespace)
#   HIRELING_NO_LIVE      set to 1 to skip the live checks (offline runs)
#   HIRELING_REQUIRE_LIVE set to 1 to require every realm to be live and
#                         answer; anything else fails (use this for the README
#                         and the submission)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SC="$ROOT/sc"
NS="g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj"
export GNOROOT="${GNOROOT:-$HOME/gno}"
export PATH="$HOME/.local/bin:$PATH"
REMOTE="${HIRELING_REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
LIVE="${HIRELING_LIVE-gno.land/r/$NS/hireling/v1 gno.land/r/$NS/tavernboard/v1}"
REQUIRE_LIVE="${HIRELING_REQUIRE_LIVE:-0}"
LOGDIR="$(mktemp -d)"
trap 'rm -rf "$LOGDIR"' EXIT

total=0
failed=0
skipped=0

pass() { total=$((total + 1)); echo "PASS  $1"; }
fail() { total=$((total + 1)); failed=$((failed + 1)); echo "FAIL  $1"; [ -n "${2:-}" ] && sed 's/^/      /' "$2" | tail -n 15; }
skip() { skipped=$((skipped + 1)); echo "SKIP  $1"; }
# notlive: a realm that is not live is a SKIP, or a FAIL when live is required.
notlive() { if [ "$REQUIRE_LIVE" = "1" ]; then fail "$1 (HIRELING_REQUIRE_LIVE=1)"; else skip "$1"; fi; }

# 1. Toolchain matches the version pinned in sc/CLAUDE.md, exactly.
# shellcheck disable=SC2016 # the backticks are literal markdown in sc/CLAUDE.md
pinned="$(grep -o 'release binaries `v[^`]*`' "$SC/CLAUDE.md" | head -n 1 | sed 's/.*`\(v[^`]*\)`/\1/')"
if ! command -v gno >/dev/null 2>&1; then
	fail "toolchain: gno not found (install it with the steps in sc/CLAUDE.md)"
elif [ -z "$pinned" ]; then
	fail "toolchain: no pinned version found in sc/CLAUDE.md"
else
	have="$(gno version 2>/dev/null | head -n 1 | sed -n 's/^gno version: *//p')"
	if [ "$have" = "$pinned" ]; then
		pass "toolchain $pinned"
	else
		fail "toolchain: want $pinned, have ${have:-unknown}"
	fi
fi

cd "$SC" || exit 1

# 2. Formatting and lint.
if gno fmt -diff ./... >"$LOGDIR/fmt" 2>&1 && [ ! -s "$LOGDIR/fmt" ]; then
	pass "gno fmt"
else
	fail "gno fmt (run: gno fmt -w ./... in sc/)" "$LOGDIR/fmt"
fi
if gno lint ./... >"$LOGDIR/lint" 2>&1; then
	pass "gno lint"
else
	fail "gno lint" "$LOGDIR/lint"
fi

# 3. Tests, one check per package (unit tests and filetests).
pkgs=0
while IFS= read -r mod; do
	pkgs=$((pkgs + 1))
	pkg="./$(dirname "${mod#./}")"
	log="$LOGDIR/test-$(echo "$pkg" | tr '/.' '__')"
	if gno test "$pkg" >"$log" 2>&1; then
		pass "gno test $pkg"
	else
		fail "gno test $pkg" "$log"
	fi
done < <(find . -name gnomod.toml -not -path '*/filetests/*' | sort)
[ "$pkgs" -eq 0 ] && fail "no packages found under sc/"

# 3b. docs/THREATS.md names only tests that exist (#30): every `Test...` in
# backticks must be a func in an sc/ test file, every `adv_...` a filetest.
# TestX is the naming example in the file's intro.
threats="$ROOT/docs/THREATS.md"
if [ -f "$threats" ]; then
	: >"$LOGDIR/threats"
	# shellcheck disable=SC2016 # the backticks are literal markdown in docs/THREATS.md
	for name in $(grep -o '`\(Test[A-Za-z0-9_]*\|adv_[0-9a-z_]*\)`' "$threats" | tr -d '`' | sort -u); do
		[ "$name" = "TestX" ] && continue
		case "$name" in
		adv_*) [ -n "$(find . -name "${name}_filetest.gno" -print -quit)" ] || echo "$name" >>"$LOGDIR/threats" ;;
		*) grep -rqs --include='*_test.gno' "^func $name(" . || echo "$name" >>"$LOGDIR/threats" ;;
		esac
	done
	if [ -s "$LOGDIR/threats" ]; then
		fail "docs/THREATS.md names tests that do not exist" "$LOGDIR/threats"
	else
		pass "docs/THREATS.md names only existing tests"
	fi
fi

# 4. Live on chain: the package status (vm/qpkgmeta_json), then a read-only
# Render("") call for a live realm. A connection error is a FAIL, never a SKIP.
if [ "${HIRELING_NO_LIVE:-0}" = "1" ]; then
	notlive "live checks (HIRELING_NO_LIVE=1)"
elif ! command -v gnokey >/dev/null 2>&1; then
	notlive "live checks (gnokey not found)"
elif [ -z "${LIVE// /}" ]; then
	notlive "live checks (HIRELING_LIVE is empty)"
else
	for path in $LIVE; do
		if ! gnokey query vm/qpkgmeta_json -data "$path" -remote "$REMOTE" >"$LOGDIR/meta" 2>&1; then
			fail "live $path: query failed ($REMOTE)" "$LOGDIR/meta"
			continue
		fi
		status="$(grep '^data: ' "$LOGDIR/meta" | grep -o '"status":"[^"]*"' | head -n 1 | sed 's/.*:"\(.*\)"/\1/')"
		case "$status" in
		live) ;;
		absent | inert)
			notlive "live $path (status: $status)"
			continue
			;;
		*)
			fail "live $path: unexpected answer (status: ${status:-none})" "$LOGDIR/meta"
			continue
			;;
		esac
		gnokey query vm/qeval -data "$path.Render(\"\")" -remote "$REMOTE" >"$LOGDIR/qeval" 2>&1
		if grep -q "^data: (\"" "$LOGDIR/qeval" && ! grep -q -- "--= Error =--" "$LOGDIR/qeval"; then
			pass "live $path answers Render(\"\")"
		else
			fail "live $path: Render(\"\") failed" "$LOGDIR/qeval"
		fi
	done
fi

echo
if [ "$failed" -eq 0 ] && [ "$total" -gt 0 ]; then
	echo "ALL PASS ($total checks, $skipped skipped)"
	exit 0
fi
echo "FAILED ($failed of $total checks, $skipped skipped)"
exit 1
