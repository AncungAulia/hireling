#!/usr/bin/env bash
# seed-dry-run.sh: test scripts/seed.sh without a node, a keybase or a key.
#
# Run:  bash scripts/test/seed-dry-run.sh
# Each case runs seed.sh with DRY_RUN=1 and a fixed fake env, then diffs the
# output against a golden file in this folder. Cases:
#   fresh     no profile exists: every step runs
#   existing  the agent and Dave already have a profile: register steps skip
#   job       SEED_JOB=1 adds the CreateJob step
#   activate  SEED_ACTIVATE=1 runs only the Activate step
#   council   a demo key is a council wallet: must exit non-zero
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
		KEY_ALICE=alice KEY_AUDITBOT=auditbot KEY_BOB=bob KEY_CAROL=carol KEY_DAVE=dave \
		GNOKEY_PASSWORD="$PASSWORD" \
		SEED_FAKE_ADDRS="alice=g1aliceaddr,auditbot=g1auditbotaddr,bob=g1bobaddr,carol=g1caroladdr,dave=g1daveaddr" \
		"$@" bash "$SEED"
}

check() { # $1 = case name, rest = extra env assignments
	local name="$1" out
	shift
	out="$(base_env "$@" 2>&1)"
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
check existing SEED_FAKE_PROFILES="auditbot,dave"
check job SEED_JOB=1
check activate SEED_ACTIVATE=1

# Case council: Bob's key resolves to a seeded council address.
out="$(base_env SEED_FAKE_ADDRS="alice=g1aliceaddr,auditbot=g1auditbotaddr,bob=g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d,carol=g1caroladdr,dave=g1daveaddr" 2>&1)"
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

# Case password: no output of any case may hold the password.
pw_out="$({ base_env SEED_JOB=1 SEED_FAKE_PROFILES=dave; base_env SEED_ACTIVATE=1; } 2>&1)"
if [ -z "$pw_out" ] || grep -q "$PASSWORD" <<<"$pw_out"; then
	echo "FAIL password (empty output or password found in output)"
	fail=1
else
	echo "PASS password"
fi

exit "$fail"
