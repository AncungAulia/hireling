#!/usr/bin/env bash
# seed-dry-run.sh: test scripts/seed.sh without a node, a keybase or a key.
#
# Run:  bash scripts/test/seed-dry-run.sh
# Each case runs seed.sh with DRY_RUN=1 and a fixed fake env, then diffs the
# output against a golden file in this folder. Cases:
#   fresh     no profile exists: every step runs
#   existing  both agents and Dave have a profile and the vouches are listed:
#             register and vouch steps skip (the state of Onyx on 13 Dec)
#   job       SEED_JOB=1 adds the CreateJob step
#   activate  SEED_ACTIVATE=1 runs only the Activate step
#   council   a demo key is a council wallet: must exit non-zero
#   rerun     a state file lists 4 done steps: they skip, the rest runs
#   force     same state file plus SEED_FORCE=vouch-bob: only Bob's vouch runs again
#   no-write  a dry run never creates or changes the state file
#   record    live run with a stub gnokey: steps are recorded, a re-run sends nothing
#   funds     live run, a key short of send + fee + margin: stops before any tx
#   legacy    KEY_AUDITBOT still works when KEY_AUDITOR is empty
#   password  the password never shows in the output
# Set UPDATE=1 to rewrite the golden files, then read the diff before you commit.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEED="$HERE/../seed.sh"
PASSWORD="hunter2-do-not-print"
fail=0

# Fixed fake env. SEED_FAKE_ADDRS replaces `gnokey list`; it is test only.
base_env() {
	env -i PATH="$PATH" DRY_RUN=1 \
		GNO_RPC_URL=http://rpc.test:26657 GNO_CHAIN_ID=test-1 \
		KEY_ALICE=alice KEY_AUDITOR=auditor KEY_EXPLAINER=explainer KEY_BOB=bob KEY_CAROL=carol KEY_DAVE=dave \
		GNOKEY_PASSWORD="$PASSWORD" \
		SEED_STATE=/nonexistent/seed.state \
		SEED_FAKE_ADDRS="alice=g1aliceaddr,auditor=g1auditoraddr,explainer=g1explaineraddr,bob=g1bobaddr,carol=g1caroladdr,dave=g1daveaddr" \
		"$@" bash "$SEED"
}

check() { # $1 = case name, rest = extra env assignments
	local name="$1" out
	shift
	out="$(base_env "$@" 2>&1)"
	out="${out//$HERE/<test>}"
	if [ "${UPDATE:-0}" = "1" ]; then
		printf '%s\n' "$out" >"$HERE/seed-$name.golden"
	fi
	if diff -u "$HERE/seed-$name.golden" <(printf '%s\n' "$out"); then
		echo "PASS $name"
	else
		echo "FAIL $name"
		fail=1
	fi
}

check fresh
check existing SEED_FAKE_PROFILES="auditor,explainer,dave" SEED_FAKE_VOUCHES="auditor:bob,auditor:carol,explainer:bob"
check job SEED_JOB=1
check activate SEED_ACTIVATE=1
check rerun SEED_STATE="$HERE/seed-rerun.state"
check force SEED_STATE="$HERE/seed-rerun.state" SEED_FORCE=vouch-bob

# Case council: Bob's key resolves to a seeded council address.
out="$(base_env SEED_FAKE_ADDRS="alice=g1aliceaddr,auditor=g1auditoraddr,explainer=g1explaineraddr,bob=g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d,carol=g1caroladdr,dave=g1daveaddr" 2>&1)"
code=$?
if [ "$code" -ne 0 ] && grep -q 'council wallet' <<<"$out" && grep -q 'KEY_BOB' <<<"$out" && ! grep -q 'step 1' <<<"$out"; then
	echo "PASS council"
else
	echo "FAIL council (exit $code)"
	printf '%s\n' "$out"
	fail=1
fi

# Case council-extra: HIRELING_COUNCIL_EXTRA adds an address to the refused list.
out="$(base_env HIRELING_COUNCIL_EXTRA="g1someoneelse,g1daveaddr" 2>&1)"
code=$?
if [ "$code" -ne 0 ] && grep -q 'KEY_DAVE' <<<"$out"; then
	echo "PASS council-extra"
else
	echo "FAIL council-extra (exit $code)"
	printf '%s\n' "$out"
	fail=1
fi

# Case no-write: a dry run must not create the state file or its folder.
nw="$(mktemp -d)"
base_env SEED_STATE="$nw/sub/new.state" SEED_JOB=1 >/dev/null 2>&1
if [ -e "$nw/sub" ]; then
	echo "FAIL no-write (dry run created $nw/sub)"
	fail=1
else
	cp "$HERE/seed-rerun.state" "$nw/old.state"
	base_env SEED_STATE="$nw/old.state" SEED_FORCE=vouch-bob >/dev/null 2>&1
	if cmp -s "$HERE/seed-rerun.state" "$nw/old.state"; then echo "PASS no-write"; else echo "FAIL no-write (state file changed)"; fail=1; fi
fi
rm -rf "$nw"

# Case record: a live run with a stub gnokey records each step, and a second run
# sends nothing. The stub prints a fake TX HASH and appends its args to a log.
rc="$(mktemp -d)"
mkdir "$rc/bin"
cat >"$rc/bin/gnokey" <<STUB
#!/usr/bin/env bash
if [ "\$1" = query ]; then
	case "\$2" in bank/balances/*) echo "height: 0"; echo "data: \"\${STUB_BALANCE:-100000000000}ugnot\"" ;; *) echo '("{}" string)' ;; esac
	exit 0
fi
cat >/dev/null
echo "\$*" >>"$rc/calls.log"
echo "TX HASH: HASH\$(wc -l <"$rc/calls.log" | tr -d ' ')"
STUB
chmod +x "$rc/bin/gnokey"
live() { # a live run: no DRY_RUN, the stub answers every query with "{}"
	env -i PATH="$rc/bin:$PATH" GNO_RPC_URL=http://rpc.test:26657 GNO_CHAIN_ID=test-1 \
		KEY_ALICE=alice KEY_AUDITOR=auditor KEY_EXPLAINER=explainer KEY_BOB=bob KEY_CAROL=carol KEY_DAVE=dave \
		GNOKEY_PASSWORD="$PASSWORD" SEED_STATE="$rc/state/s.state" \
		SEED_FAKE_ADDRS="alice=g1aliceaddr,auditor=g1auditoraddr,explainer=g1explaineraddr,bob=g1bobaddr,carol=g1caroladdr,dave=g1daveaddr" \
		"$@" bash "$SEED" 2>&1
}
live >/dev/null
first="$(wc -l <"$rc/state/s.state" | tr -d ' ')"
calls1="$(wc -l <"$rc/calls.log" | tr -d ' ')"
out="$(live)"
calls2="$(wc -l <"$rc/calls.log" | tr -d ' ')"
live SEED_FORCE=vouch-bob >/dev/null
calls3="$(wc -l <"$rc/calls.log" | tr -d ' ')"
if [ "$first" = 8 ] && grep -q '^vouch-bob HASH[0-9]' "$rc/state/s.state" &&
	grep -q 'skip vouch-carol: done in HASH' <<<"$out" && [ $((calls2 - calls1)) -eq 0 ] && [ $((calls3 - calls2)) -eq 1 ]; then
	echo "PASS record"
else
	echo "FAIL record (state lines $first, calls $calls1/$calls2/$calls3)"
	cat "$rc/state/s.state"
	fail=1
fi

# Case funds: the check is per tx (send + fee + margin). Alice with exactly
# 10.85 GNOT sends step 1 (needs 10850000); with 1 ugnot less she sends nothing.
calls4="$(wc -l <"$rc/calls.log" | tr -d ' ')"
live SEED_STATE="$rc/state/exact.state" STUB_BALANCE=10850000 >/dev/null
calls5="$(wc -l <"$rc/calls.log" | tr -d ' ')"
low="$(live SEED_STATE="$rc/state/low.state" STUB_BALANCE=10849999)"
lcode=$?
calls6="$(wc -l <"$rc/calls.log" | tr -d ' ')"
if [ $((calls5 - calls4)) -ge 1 ] && grep -q '^register-agent HASH' "$rc/state/exact.state" &&
	[ "$lcode" -ne 0 ] && [ $((calls6 - calls5)) -eq 0 ] && [ ! -e "$rc/state/low.state" ] &&
	grep -q 'alice (g1aliceaddr) has 10849999 ugnot; this tx needs 10850000' <<<"$low"; then
	echo "PASS funds"
else
	echo "FAIL funds (calls $calls4/$calls5/$calls6, short-balance exit $lcode)"
	printf '%s\n' "$low"
	fail=1
fi
rm -rf "$rc"

# Case legacy: KEY_AUDITBOT is read when KEY_AUDITOR is empty; same output as fresh.
if [ "$(base_env KEY_AUDITOR= KEY_AUDITBOT=auditor 2>&1)" = "$(base_env 2>&1)" ]; then
	echo "PASS legacy"
else
	echo "FAIL legacy"
	fail=1
fi

# Case password: no output of any case may hold the password.
pw_out="$({ base_env SEED_JOB=1 SEED_FAKE_PROFILES=dave; base_env SEED_ACTIVATE=1; } 2>&1)"
if [ -z "$pw_out" ] || grep -q "$PASSWORD" <<<"$pw_out"; then
	echo "FAIL password (empty output or password found in output)"
	fail=1
else
	echo "PASS password"
fi

exit "$fail"
