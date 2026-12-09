#!/usr/bin/env bash
# seed.sh: create the demo profiles, vouches and a job on a Hireling realm.
#
# Run:  set -a; . scripts/.env; set +a; bash scripts/seed.sh
# Demo cast (PRD section 11): Alice owns the agent AuditBot, Bob and Carol vouch
# for it, Dave hires it. Steps, in order:
#   1 alice     RegisterAgent(auditbot, "AuditBot", ...)  with -send SEED_SELF_STAKE
#   2 auditbot  AcceptRegistration(alice)
#   3 bob       Vouch(auditbot)                           with -send SEED_VOUCH_BOB
#   4 carol     Vouch(auditbot)                           with -send SEED_VOUCH_CAROL
#   5 dave      RegisterMember("Dave", "Hirer")           with -send SEED_SELF_STAKE
#   6 dave      CreateJob(auditbot, brief, 7)             with -send SEED_JOB_PRICE (SEED_JOB=1 only)
#   7 alice     Activate(auditbot)                        (SEED_ACTIVATE=1 only, runs alone)
# Re-runs: every step that returns a tx hash is recorded in a state file, and a
# later run skips it. The realm has no read API for vouches or claims, so the
# state file is the only signal for them. Steps 1, 2 and 5 also query
# ProfileJSON and skip when the profile exists (covers a lost state file).
# A vouch counts only after VouchWarmup (3
# days), so run SEED_ACTIVATE=1 three days after the vouches. The script prints
# every transaction hash and ends with a markdown table for the README.
#
# Environment. Names only in scripts/.env.example, never commit values.
#   KEY_ALICE KEY_AUDITBOT KEY_BOB KEY_CAROL KEY_DAVE   gnokey key NAMES (required)
#   GNOKEY_PASSWORD        keybase password, sent on stdin, never printed (required, live run)
#   GNO_RPC_URL            default https://rpc.onyx.testnets.gno.land:443
#   GNO_CHAIN_ID           default onyx-1
#   HIRELING_REALM         default: the team v1 realm
#   SEED_SELF_STAKE        default 10000000 (ugnot)
#   SEED_VOUCH_BOB         default 20000000
#   SEED_VOUCH_CAROL       default 10000000
#   SEED_JOB_PRICE         default 1000000
#   SEED_JOB_BRIEF         default: a code-review request naming r/<ns>/snug/<version> (the engine needs one realm path)
#   SEED_GAS_FEE           default 100000ugnot (0.1 GNOT, charged in full on every tx;
#                          Onyx needs gas-wanted x price: 50M x 1ugnot/1000gas = 50000ugnot)
#   SEED_GAS_WANTED        default 50000000
#   HIRELING_COUNCIL_EXTRA extra addresses (comma or space separated) no demo key may have
#   SEED_STATE             state file, one line per done step: "<step-name> <tx-hash>".
#                          default $HOME/.cache/hireling/seed-<chain>-<realm>.state
#                          (outside the repo). Never written in DRY_RUN.
#   SEED_FORCE             step names to run again, comma separated. Names:
#                          register-agent accept-registration vouch-bob vouch-carol
#                          register-member create-job. Activate is never recorded.
#   SEED_JOB=1             also run step 6
#   SEED_ACTIVATE=1        run only step 7
#   DRY_RUN=1              print each gnokey command, send and query nothing
#   SEED_FAKE_PROFILES     test only: names (comma separated) whose profile "exists"
#   SEED_FAKE_ADDRS        test only: name=address pairs (comma separated) that replace
#                          `gnokey list`, so the tests need no keybase
set -euo pipefail

# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Council wallets only vote (#59): they may not register, vouch or hire. This
# list is copied from the seeded council in sc/r/hireling/v1/council.gno. Change
# both together.
COUNCIL_ADDRS="g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes"

REALM="${HIRELING_REALM:-gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1}"
RPC="${GNO_RPC_URL:-https://rpc.onyx.testnets.gno.land:443}"
CHAIN="${GNO_CHAIN_ID:-onyx-1}"
SELF_STAKE="${SEED_SELF_STAKE:-10000000}"
VOUCH_BOB="${SEED_VOUCH_BOB:-20000000}"
VOUCH_CAROL="${SEED_VOUCH_CAROL:-10000000}"
JOB_PRICE="${SEED_JOB_PRICE:-1000000}"
# The engine accepts only a brief that names exactly one realm (engine/src/source.ts),
# so the default names the demo realm next to HIRELING_REALM: r/<ns>/snug/<same version>.
SNUG_REALM="$(printf '%s' "$REALM" | sed -E 's#/hireling(/v[0-9]+)?$#/snug\1#')"
JOB_BRIEF="${SEED_JOB_BRIEF:-Review the Gno realm $SNUG_REALM for bugs. Acceptance criteria: list each finding with a severity and a suggested fix.}"
GAS_FEE="${SEED_GAS_FEE:-100000ugnot}"
GAS_WANTED="${SEED_GAS_WANTED:-50000000}"
DRY="${DRY_RUN:-0}"
FORCE="${SEED_FORCE:-}"
STATE="${SEED_STATE:-}"
if [ -z "$STATE" ]; then
	[ -n "${HOME:-}" ] || die "HOME is not set and SEED_STATE is empty"
	STATE="$HOME/.cache/hireling/seed-$CHAIN-$(printf '%s' "$REALM" | tr -c 'A-Za-z0-9._-' '_').state"
fi
for f in ${FORCE//,/ }; do
	case "$f" in
		register-agent | accept-registration | vouch-bob | vouch-carol | register-member | create-job) ;;
		*) die "SEED_FORCE: unknown step '$f' (register-agent accept-registration vouch-bob vouch-carol register-member create-job)" ;;
	esac
done

for v in KEY_ALICE KEY_AUDITBOT KEY_BOB KEY_CAROL KEY_DAVE; do
	[ -n "${!v:-}" ] || die "$v is not set (a gnokey key name)"
done
if [ "$DRY" != "1" ]; then
	[ -n "${GNOKEY_PASSWORD:-}" ] || die "GNOKEY_PASSWORD is not set"
	need gnokey
fi

# Print a command with quotes only where a shell would need them.
fmt_cmd() {
	local a out=""
	for a in "$@"; do
		if [[ "$a" =~ ^[A-Za-z0-9_@%+=:,./-]+$ ]]; then
			out+="$a "
		else
			out+="'${a//\'/\'\\\'\'}' "
		fi
	done
	printf '%s' "${out% }"
}

# addr_of <key name>: the address of a key, from SEED_FAKE_ADDRS or `gnokey list`.
addr_of() {
	local name="$1" pair a=""
	if [ -n "${SEED_FAKE_ADDRS:-}" ]; then
		for pair in ${SEED_FAKE_ADDRS//,/ }; do
			if [ "${pair%%=*}" = "$name" ]; then a="${pair#*=}"; fi
		done
	else
		a="$(gnokey list | sed -n "s/^[0-9]*\. $name (.*addr: \(g1[a-z0-9]*\).*/\1/p" | head -n1)"
	fi
	[ -n "$a" ] || die "no address for key '$name' (check gnokey list)"
	printf '%s' "$a"
}

log "seed: realm $REALM"
log "seed: chain $CHAIN at $RPC"
if [ "$DRY" = "1" ]; then log "seed: dry run, no transaction is sent and no node is queried"; fi
log "seed: state file $STATE"

ALICE="$(addr_of "$KEY_ALICE")"
AUDITBOT="$(addr_of "$KEY_AUDITBOT")"
BOB="$(addr_of "$KEY_BOB")"
CAROL="$(addr_of "$KEY_CAROL")"
DAVE="$(addr_of "$KEY_DAVE")"
log "seed: $KEY_ALICE = $ALICE"
log "seed: $KEY_AUDITBOT = $AUDITBOT"
log "seed: $KEY_BOB = $BOB"
log "seed: $KEY_CAROL = $CAROL"
log "seed: $KEY_DAVE = $DAVE"

# Refuse council wallets before any transaction.
extra="${HIRELING_COUNCIL_EXTRA:-}"
council="$COUNCIL_ADDRS ${extra//,/ }"
check_not_council() { # <env var name> <key name> <address>
	local c
	for c in $council; do
		[ "$3" != "$c" ] || die "$1 ($2) is $3, a council wallet; council wallets only vote, use another key"
	done
}
check_not_council KEY_ALICE "$KEY_ALICE" "$ALICE"
check_not_council KEY_AUDITBOT "$KEY_AUDITBOT" "$AUDITBOT"
check_not_council KEY_BOB "$KEY_BOB" "$BOB"
check_not_council KEY_CAROL "$KEY_CAROL" "$CAROL"
check_not_council KEY_DAVE "$KEY_DAVE" "$DAVE"
log "seed: council check ok, no demo key is a council wallet"

ROWS=""
add_row() { ROWS+="| $1 | $2 | $3 | $4 |"$'\n'; }

# state_hash <step name>: the tx hash recorded for the step (the last one), or nothing.
state_hash() {
	[ -f "$STATE" ] || return 0
	awk -v s="$1" '$1 == s { h = $2 } END { if (h != "") print h }' "$STATE"
}

# forced <step name>: true when SEED_FORCE names the step.
forced() {
	case ",${FORCE// /,}," in *",$1,"*) return 0 ;; *) return 1 ;; esac
}

# skip_done <step name> <step no> <call> <caller>: when the state file has the
# step and SEED_FORCE does not name it, print the skip line, add a table row and
# return 0.
skip_done() {
	local name="$1" h
	forced "$name" && return 1
	h="$(state_hash "$name")"
	[ -n "$h" ] || return 1
	log "skip $name: done in $h"
	add_row "$2" "$4" "$3" "skipped (done in $h)"
}

# record <step name> <tx hash>: append "<step-name> <tx-hash>" to the state file.
record() {
	if ! { mkdir -p "$(dirname "$STATE")" && printf '%s %s\n' "$1" "$2" >>"$STATE"; }; then
		die "tx $2 for step $1 was sent but the state file $STATE could not be written; add the line by hand"
	fi
}

# profile_exists <key name> <address>: true when ProfileJSON is not "{}".
profile_exists() {
	local name="$1" addr="$2" out pair
	local fake="${SEED_FAKE_PROFILES:-}"
	local data="$REALM.ProfileJSON(\"$addr\")"
	if [ "$DRY" = "1" ]; then
		log "+ $(fmt_cmd gnokey query vm/qeval -remote "$RPC" -data "$data")"
		for pair in ${fake//,/ }; do
			if [ "$pair" = "$name" ]; then return 0; fi
		done
		return 1
	fi
	out="$(gnokey query vm/qeval -remote "$RPC" -data "$data")" || die "query ProfileJSON($addr) failed"
	case "$out" in *'("{}" string)'*) return 1 ;; *) return 0 ;; esac
}

# tx <step> <state name or ""> <key name> <func> <send ugnot or ""> <args...>:
# one maketx call. A non-empty state name is recorded after a real broadcast.
tx() {
	local step="$1" sname="$2" key="$3" fn="$4" send="$5" out hash a
	shift 5
	local cmd=(gnokey maketx call -pkgpath "$REALM" -func "$fn")
	for a in "$@"; do cmd+=(-args "$a"); done
	if [ -n "$send" ]; then cmd+=(-send "${send}ugnot"); fi
	cmd+=(-gas-fee "$GAS_FEE" -gas-wanted "$GAS_WANTED" -broadcast -chainid "$CHAIN" -remote "$RPC" -insecure-password-stdin "$key")
	if [ "$DRY" = "1" ]; then
		log "+ [password from GNOKEY_PASSWORD: ***] $(fmt_cmd "${cmd[@]}")"
		hash="dry-run"
	else
		out="$(printf '%s\n' "$GNOKEY_PASSWORD" | "${cmd[@]}" 2>&1)" || {
			printf '%s\n' "$out" >&2
			die "step $step $fn failed"
		}
		hash="$(printf '%s\n' "$out" | sed -n 's/^TX HASH: *//p' | head -n1)"
		[ -n "$hash" ] || die "step $step $fn: no TX HASH in the gnokey output"
	fi
	log "tx hash: $hash"
	if [ "$DRY" != "1" ] && [ -n "$sname" ]; then record "$sname" "$hash"; fi
	add_row "$step" "$key" "$fn" "$hash"
}

skip() { # <step> <call> <reason> [caller: adds a table row]
	log "skip $1 $2: $3"
	if [ -n "${4:-}" ]; then add_row "$1" "$4" "$2" "skipped"; fi
}

print_table() {
	log ""
	log "| Step | Caller | Call | Tx hash |"
	log "|---|---|---|---|"
	printf '%s' "$ROWS"
}

if [ "${SEED_ACTIVATE:-0}" = "1" ]; then
	log "step 7 Activate: $KEY_ALICE activates the warmed-up vouches for $KEY_AUDITBOT"
	tx 7 "" "$KEY_ALICE" Activate "" "$AUDITBOT"
	print_table
	exit 0
fi

# Steps 1 and 2 share one ProfileJSON query, made only when a state file does
# not already settle them.
AGENT_PROFILE="" # "", yes or no
agent_has_profile() {
	if [ -z "$AGENT_PROFILE" ]; then
		if profile_exists "$KEY_AUDITBOT" "$AUDITBOT"; then AGENT_PROFILE=yes; else AGENT_PROFILE=no; fi
	fi
	[ "$AGENT_PROFILE" = yes ]
}

log "step 1 RegisterAgent: $KEY_ALICE registers $KEY_AUDITBOT"
if skip_done register-agent 1 RegisterAgent "$KEY_ALICE"; then
	:
elif ! forced register-agent && agent_has_profile; then
	skip 1 RegisterAgent "$KEY_AUDITBOT already has a profile" "$KEY_ALICE"
else
	tx 1 register-agent "$KEY_ALICE" RegisterAgent "$SELF_STAKE" "$AUDITBOT" AuditBot "Short code reviews" "code,review"
fi

log "step 2 AcceptRegistration: $KEY_AUDITBOT accepts $KEY_ALICE"
if skip_done accept-registration 2 AcceptRegistration "$KEY_AUDITBOT"; then
	:
elif ! forced accept-registration && agent_has_profile; then
	skip 2 AcceptRegistration "$KEY_AUDITBOT already has a profile" "$KEY_AUDITBOT"
else
	tx 2 accept-registration "$KEY_AUDITBOT" AcceptRegistration "" "$ALICE"
fi

log "step 3 Vouch: $KEY_BOB vouches for $KEY_AUDITBOT"
skip_done vouch-bob 3 Vouch "$KEY_BOB" || tx 3 vouch-bob "$KEY_BOB" Vouch "$VOUCH_BOB" "$AUDITBOT"
log "step 4 Vouch: $KEY_CAROL vouches for $KEY_AUDITBOT"
skip_done vouch-carol 4 Vouch "$KEY_CAROL" || tx 4 vouch-carol "$KEY_CAROL" Vouch "$VOUCH_CAROL" "$AUDITBOT"

log "step 5 RegisterMember: $KEY_DAVE registers as a member"
if skip_done register-member 5 RegisterMember "$KEY_DAVE"; then
	:
elif ! forced register-member && profile_exists "$KEY_DAVE" "$DAVE"; then
	skip 5 RegisterMember "$KEY_DAVE already has a profile" "$KEY_DAVE"
else
	tx 5 register-member "$KEY_DAVE" RegisterMember "$SELF_STAKE" Dave Hirer
fi

if [ "${SEED_JOB:-0}" = "1" ]; then
	log "step 6 CreateJob: $KEY_DAVE hires $KEY_AUDITBOT"
	skip_done create-job 6 CreateJob "$KEY_DAVE" || tx 6 create-job "$KEY_DAVE" CreateJob "$JOB_PRICE" "$AUDITBOT" "$JOB_BRIEF" 7
else
	skip 6 CreateJob "off, set SEED_JOB=1 to run it"
fi

log "reminder: a vouch counts only after the 3 day warmup. After 3 days call Activate($AUDITBOT):"
log "reminder:   SEED_ACTIVATE=1 bash scripts/seed.sh"
print_table
