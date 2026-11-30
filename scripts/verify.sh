#!/usr/bin/env bash
# verify.sh: one command that checks everything a reviewer or judge needs.
#
# Run from the repo root inside WSL Ubuntu (or Linux):  scripts/verify.sh
# Prints one PASS / FAIL / SKIP line per check. The last line is
# "ALL PASS (n checks)" or "FAILED (k of n checks)"; any failure exits 1.
# SKIP never counts as a pass. The script never needs or reads a key.
#
# Environment (all optional):
#   GNOROOT          Gno source tree             (default: $HOME/gno)
#   HIRELING_REMOTE  RPC for the live checks     (default: Onyx)
#   HIRELING_LIVE    space-separated realm paths to check on chain
#                    (default: the v1 realms in the team namespace)
#   HIRELING_NO_LIVE set to 1 to skip the live checks (offline runs)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SC="$ROOT/sc"
NS="g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj"
export GNOROOT="${GNOROOT:-$HOME/gno}"
export PATH="$HOME/.local/bin:$PATH"
REMOTE="${HIRELING_REMOTE:-https://rpc.onyx.testnets.gno.land:443}"
LIVE="${HIRELING_LIVE:-gno.land/r/$NS/hireling/v1 gno.land/r/$NS/tavernboard/v1}"
LOGDIR="$(mktemp -d)"

total=0
failed=0
skipped=0

pass() { total=$((total + 1)); echo "PASS  $1"; }
fail() { total=$((total + 1)); failed=$((failed + 1)); echo "FAIL  $1"; [ -n "${2:-}" ] && sed 's/^/      /' "$2" | tail -n 15; }
skip() { skipped=$((skipped + 1)); echo "SKIP  $1"; }

# 1. Toolchain matches the version pinned in sc/CLAUDE.md.
pinned="$(grep -o 'release binaries `v[^`]*`' "$SC/CLAUDE.md" | head -n 1 | sed 's/.*`\(v[^`]*\)`/\1/')"
if ! command -v gno >/dev/null 2>&1; then
	fail "toolchain: gno not found (install it with the steps in sc/CLAUDE.md)"
elif [ -z "$pinned" ]; then
	fail "toolchain: no pinned version found in sc/CLAUDE.md"
elif gno version 2>/dev/null | grep -q "$pinned"; then
	pass "toolchain $pinned"
else
	fail "toolchain: want $pinned, have $(gno version 2>/dev/null | head -n 1)"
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
while IFS= read -r mod; do
	pkg="./$(dirname "${mod#./}")"
	log="$LOGDIR/test-$(echo "$pkg" | tr '/.' '__')"
	if gno test "$pkg" >"$log" 2>&1; then
		pass "gno test $pkg"
	else
		fail "gno test $pkg" "$log"
	fi
done < <(find . -name gnomod.toml -not -path '*/filetests/*' | sort)

# 4. Live on chain: the package exists and answers a read-only call.
if [ "${HIRELING_NO_LIVE:-0}" = "1" ]; then
	skip "live checks (HIRELING_NO_LIVE=1)"
elif ! command -v gnokey >/dev/null 2>&1; then
	skip "live checks (gnokey not found)"
else
	for path in $LIVE; do
		gnokey query vm/qfile -data "$path" -remote "$REMOTE" >"$LOGDIR/qfile" 2>&1
		if grep -q -- "--= Error =--" "$LOGDIR/qfile" || ! grep -q "^data:" "$LOGDIR/qfile"; then
			skip "live $path (not deployed or not approved yet)"
			continue
		fi
		gnokey query vm/qeval -data "$path.Render(\"\")" -remote "$REMOTE" >"$LOGDIR/qeval" 2>&1
		if grep -q "^data: (\"" "$LOGDIR/qeval" && ! grep -q -- "--= Error =--" "$LOGDIR/qeval"; then
			pass "live $path answers Render(\"\")"
		else
			fail "live $path: Render(\"\") failed" "$LOGDIR/qeval"
		fi
	done
fi

rm -rf "$LOGDIR"
echo
if [ "$failed" -eq 0 ] && [ "$total" -gt 0 ]; then
	echo "ALL PASS ($total checks, $skipped skipped)"
	exit 0
fi
echo "FAILED ($failed of $total checks, $skipped skipped)"
exit 1
