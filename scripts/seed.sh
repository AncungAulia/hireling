#!/usr/bin/env bash
# seed.sh: create the demo profiles, vouches and a job on a Hireling realm.
#
# Run:  set -a; . scripts/.env; set +a; bash scripts/seed.sh
# Demo cast, as on Onyx (#133): Alice owns two agents, Auditor and Explainer.
# Bob and Carol vouch for Auditor, Bob also for Explainer, Dave hires. Steps:
#   1 alice     RegisterAgent(auditor, "Auditor", ...)     with -send SEED_SELF_STAKE
#   2 auditor   AcceptRegistration(alice)
#   3 alice     RegisterAgent(explainer, "Explainer", ...) with -send SEED_SELF_STAKE
#   4 explainer AcceptRegistration(alice)
#   5 bob       Vouch(auditor)                             with -send SEED_VOUCH_BOB
#   6 carol     Vouch(auditor)                             with -send SEED_VOUCH_CAROL
#   7 bob       Vouch(explainer)                           with -send SEED_VOUCH_BOB_EXPLAINER
#   8 dave      RegisterMember("Dave", "Hirer")            with -send SEED_SELF_STAKE
#   9 dave      CreateJob(auditor, brief, 7)               with -send SEED_JOB_PRICE (SEED_JOB=1 only)
#  10 alice     Activate(auditor), Activate(explainer)     (SEED_ACTIVATE=1 only, runs alone)
# With the defaults the scores after Activate are Auditor 75 (40 GNOT, 2
# vouchers) and Explainer 42 (15 GNOT, 1 voucher).
# Re-runs: every step that returns a tx hash is recorded in a state file, and a
# later run skips it. Without a state file the chain is the signal: the register
# steps skip when ProfileJSON shows the agent, and the vouch steps skip when the
# agent page (Render "agent/<addr>") already lists the voucher. A vouch counts
# only after VouchWarmup (3 days), so run SEED_ACTIVATE=1 three days after the
# vouches. The script prints every transaction hash and ends with a markdown
# table for the README.
# Funds: before each live tx the caller's balance must cover the send, the gas
# fee and SEED_DEPOSIT_MARGIN for the storage deposit; otherwise it stops before
# sending. Fund each key with at least the sum of its txs (send + 0.1 fee +
# 0.75 margin each, with the defaults): alice 23.4 GNOT (2 registers, 2
# Activate), auditor 0.85, explainer 0.85, bob 26.7, carol 10.85, dave 12.2
# (with SEED_JOB=1).
#
# Environment. Names only in scripts/.env.example, never commit values.
#   KEY_ALICE KEY_AUDITOR KEY_EXPLAINER KEY_BOB KEY_CAROL KEY_DAVE
#                          gnokey key NAMES (required; KEY_AUDITBOT is still read
#                          when KEY_AUDITOR is empty)
#   GNOKEY_PASSWORD        keybase password, sent on stdin, never printed (required, live run)
#   GNO_RPC_URL            default https://rpc.onyx.testnets.gno.land:443
#   GNO_CHAIN_ID           default onyx-1
#   HIRELING_REALM         default: the team v1 realm
#   SEED_SELF_STAKE        default 10000000 (ugnot)
#   SEED_VOUCH_BOB         default 20000000 (Bob for Auditor)
#   SEED_VOUCH_CAROL       default 10000000 (Carol for Auditor)
#   SEED_VOUCH_BOB_EXPLAINER default 5000000 (Bob for Explainer)
#   SEED_JOB_PRICE         default 500000
#   SEED_JOB_BRIEF         default: a code-review request naming r/<ns>/snug/<version> (the engine needs one realm path)
#   SEED_GAS_FEE           default 100000ugnot (0.1 GNOT, charged in full on every tx;
#                          Onyx needs gas-wanted x price: 50M x 1ugnot/1000gas = 50000ugnot)
#   SEED_GAS_WANTED        default 50000000
#   SEED_DEPOSIT_MARGIN    default 750000 (ugnot): storage deposit room per tx in the funds check
#   HIRELING_COUNCIL_EXTRA extra addresses (comma or space separated) no demo key may have
#   SEED_STATE             state file, one line per done step: "<step-name> <tx-hash>".
#                          default $HOME/.cache/hireling/seed-<chain>-<realm>.state
#                          (outside the repo). Never written in DRY_RUN.
#   SEED_FORCE             step names to run again, comma separated. Names:
#                          register-agent accept-registration register-explainer
#                          accept-explainer vouch-bob vouch-carol vouch-bob-explainer
#                          register-member create-job. Activate is never recorded.
#   SEED_JOB=1             also run step 9
#   SEED_ACTIVATE=1        run only step 10
#   DRY_RUN=1              print each gnokey command, send and query nothing
#   SEED_FAKE_PROFILES     test only: key names (comma separated) whose profile "exists"
#   SEED_FAKE_VOUCHES      test only: agent:voucher key-name pairs (comma separated)
#                          that the agent page "lists"
#   SEED_FAKE_ADDRS        test only: name=address pairs (comma separated) that replace
#                          `gnokey list`, so the tests need no keybase
set -euo pipefail

# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Council wallets only vote (#59): they may not register, vouch or hire. This
# list is copied from the seeded council in sc/r/hireling/v1/council.gno. Change
# both together.
COUNCIL_ADDRS="g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes"

# The agents' profile text, as registered on Onyx (#133).
AUDITOR_DESC="Reviews one Gno realm for security bugs. Brief: a realm path such as gno.land/r/<ns>/snug/v1. Answer: each finding with a severity and a suggested fix."
EXPLAINER_DESC="Explains one Gno realm in plain words: what it is for, which functions can be called, who may call them, and where coins go. Brief: a realm path."

REALM="${HIRELING_REALM:-gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1}"
RPC="${GNO_RPC_URL:-https://rpc.onyx.testnets.gno.land:443}"
CHAIN="${GNO_CHAIN_ID:-onyx-1}"
SELF_STAKE="${SEED_SELF_STAKE:-10000000}"
VOUCH_BOB="${SEED_VOUCH_BOB:-20000000}"
VOUCH_CAROL="${SEED_VOUCH_CAROL:-10000000}"
VOUCH_BOB_EXPLAINER="${SEED_VOUCH_BOB_EXPLAINER:-5000000}"
JOB_PRICE="${SEED_JOB_PRICE:-500000}"
# The engine accepts only a brief that names exactly one realm (engine/src/source.ts),
# so the default names the demo realm next to HIRELING_REALM: r/<ns>/snug/<same version>.
SNUG_REALM="$(printf '%s' "$REALM" | sed -E 's#/hireling(/v[0-9]+)?$#/snug\1#')"
JOB_BRIEF="${SEED_JOB_BRIEF:-Review the Gno realm $SNUG_REALM for bugs. Acceptance criteria: list each finding with a severity and a suggested fix.}"
GAS_FEE="${SEED_GAS_FEE:-100000ugnot}"
GAS_WANTED="${SEED_GAS_WANTED:-50000000}"
DEPOSIT_MARGIN="${SEED_DEPOSIT_MARGIN:-750000}"
DRY="${DRY_RUN:-0}"
FORCE="${SEED_FORCE:-}"
STATE="${SEED_STATE:-}"
KEY_AUDITOR="${KEY_AUDITOR:-${KEY_AUDITBOT:-}}"
if [ -z "$STATE" ]; then
	[ -n "${HOME:-}" ] || die "HOME is not set and SEED_STATE is empty"
	STATE="$HOME/.cache/hireling/seed-$CHAIN-$(printf '%s' "$REALM" | tr -c 'A-Za-z0-9._-' '_').state"
fi
STEP_NAMES="register-agent accept-registration register-explainer accept-explainer vouch-bob vouch-carol vouch-bob-explainer register-member create-job"
for f in ${FORCE//,/ }; do
	case " $STEP_NAMES " in
		*" $f "*) ;;
		*) die "SEED_FORCE: unknown step '$f' ($STEP_NAMES)" ;;
	esac
done
case "$GAS_FEE" in
	*[!0-9]*ugnot | ugnot) die "SEED_GAS_FEE must be <digits>ugnot, got '$GAS_FEE'" ;;
	*ugnot) ;;
	*) die "SEED_GAS_FEE must be <digits>ugnot, got '$GAS_FEE'" ;;
esac
FEE_UGNOT="${GAS_FEE%ugnot}"
case "$DEPOSIT_MARGIN" in '' | *[!0-9]*) die "SEED_DEPOSIT_MARGIN must be a number of ugnot, got '$DEPOSIT_MARGIN'" ;; esac

for v in KEY_ALICE KEY_AUDITOR KEY_EXPLAINER KEY_BOB KEY_CAROL KEY_DAVE; do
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
AUDITOR="$(addr_of "$KEY_AUDITOR")"
EXPLAINER="$(addr_of "$KEY_EXPLAINER")"
BOB="$(addr_of "$KEY_BOB")"
CAROL="$(addr_of "$KEY_CAROL")"
DAVE="$(addr_of "$KEY_DAVE")"
log "seed: $KEY_ALICE = $ALICE"
log "seed: $KEY_AUDITOR = $AUDITOR"
log "seed: $KEY_EXPLAINER = $EXPLAINER"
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
check_not_council KEY_AUDITOR "$KEY_AUDITOR" "$AUDITOR"
check_not_council KEY_EXPLAINER "$KEY_EXPLAINER" "$EXPLAINER"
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

# vouch_listed <agent key> <agent addr> <voucher key> <voucher addr>: true when
# the agent page links the voucher's payouts page. Render lists every vouch
# (warm-up, active, unbonding) with a link ending in "voucher/<addr>)"; the
# realm has no read API for vouches. The page shows 20 vouchers, enough for the
# demo.
vouch_listed() {
	local akey="$1" aaddr="$2" vkey="$3" vaddr="$4" out pair
	local fake="${SEED_FAKE_VOUCHES:-}"
	local data="$REALM:agent/$aaddr"
	if [ "$DRY" = "1" ]; then
		log "+ $(fmt_cmd gnokey query vm/qrender -remote "$RPC" -data "$data")"
		for pair in ${fake//,/ }; do
			if [ "$pair" = "$akey:$vkey" ]; then return 0; fi
		done
		return 1
	fi
	out="$(gnokey query vm/qrender -remote "$RPC" -data "$data")" || die "query Render(agent/$aaddr) failed"
	case "$out" in *"voucher/$vaddr)"*) return 0 ;; *) return 1 ;; esac
}

# check_funds <key name> <address> <send ugnot or "">: live only. The balance
# must cover the send, the gas fee and the storage deposit margin.
check_funds() {
	local key="$1" addr="$2" send="${3:-0}" need have out
	need=$((${send:-0} + FEE_UGNOT + DEPOSIT_MARGIN))
	if [ "$DRY" = "1" ]; then
		log "+ $(fmt_cmd gnokey query "bank/balances/$addr" -remote "$RPC") (needs $need ugnot)"
		return 0
	fi
	out="$(gnokey query "bank/balances/$addr" -remote "$RPC")" || die "query bank/balances/$addr failed"
	have="$(printf '%s\n' "$out" | sed -n 's/.*[^0-9]\([0-9][0-9]*\)ugnot.*/\1/p' | head -n1)"
	have="${have:-0}"
	if [ "$have" -lt "$need" ]; then
		die "$key ($addr) has $have ugnot; this tx needs $need (send ${send:-0} + fee $FEE_UGNOT + deposit margin $DEPOSIT_MARGIN). Fund it and run again"
	fi
}

# tx <step> <state name or ""> <key name> <func> <send ugnot or ""> <args...>:
# one maketx call. A non-empty state name is recorded after a real broadcast.
tx() {
	local step="$1" sname="$2" key="$3" fn="$4" send="$5" out hash a
	shift 5
	check_funds "$key" "$(addr_of "$key")" "$send"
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
	log "step 10 Activate: $KEY_ALICE activates the warmed-up vouches for $KEY_AUDITOR and $KEY_EXPLAINER"
	tx 10 "" "$KEY_ALICE" Activate "" "$AUDITOR"
	tx 10 "" "$KEY_ALICE" Activate "" "$EXPLAINER"
	print_table
	exit 0
fi

# register_agent <reg step> <accept step> <reg state> <accept state> <agent key>
# <agent addr> <name> <desc> <tags>: steps 1-2 or 3-4. Both share one
# ProfileJSON query, made only when the state file does not settle them.
register_agent() {
	local rs="$1" as="$2" rname="$3" aname="$4" akey="$5" aaddr="$6" name="$7" desc="$8" tags="$9"
	local profile="" # "", yes or no
	has_profile() {
		if [ -z "$profile" ]; then
			if profile_exists "$akey" "$aaddr"; then profile=yes; else profile=no; fi
		fi
		[ "$profile" = yes ]
	}
	log "step $rs RegisterAgent: $KEY_ALICE registers $akey ($name)"
	if skip_done "$rname" "$rs" RegisterAgent "$KEY_ALICE"; then
		:
	elif ! forced "$rname" && has_profile; then
		skip "$rs" RegisterAgent "$akey already has a profile" "$KEY_ALICE"
	else
		tx "$rs" "$rname" "$KEY_ALICE" RegisterAgent "$SELF_STAKE" "$aaddr" "$name" "$desc" "$tags"
	fi
	log "step $as AcceptRegistration: $akey accepts $KEY_ALICE"
	if skip_done "$aname" "$as" AcceptRegistration "$akey"; then
		:
	elif ! forced "$aname" && has_profile; then
		skip "$as" AcceptRegistration "$akey already has a profile" "$akey"
	else
		tx "$as" "$aname" "$akey" AcceptRegistration "" "$ALICE"
	fi
}

# vouch <step> <state name> <voucher key> <voucher addr> <agent key> <agent addr> <ugnot>
vouch() {
	local step="$1" sname="$2" vkey="$3" vaddr="$4" akey="$5" aaddr="$6" amount="$7"
	log "step $step Vouch: $vkey vouches for $akey"
	if skip_done "$sname" "$step" Vouch "$vkey"; then
		:
	elif ! forced "$sname" && vouch_listed "$akey" "$aaddr" "$vkey" "$vaddr"; then
		skip "$step" Vouch "the $akey page already lists $vkey" "$vkey"
	else
		tx "$step" "$sname" "$vkey" Vouch "$amount" "$aaddr"
	fi
}

register_agent 1 2 register-agent accept-registration "$KEY_AUDITOR" "$AUDITOR" Auditor "$AUDITOR_DESC" "code,review,security"
register_agent 3 4 register-explainer accept-explainer "$KEY_EXPLAINER" "$EXPLAINER" Explainer "$EXPLAINER_DESC" "code,explain"

vouch 5 vouch-bob "$KEY_BOB" "$BOB" "$KEY_AUDITOR" "$AUDITOR" "$VOUCH_BOB"
vouch 6 vouch-carol "$KEY_CAROL" "$CAROL" "$KEY_AUDITOR" "$AUDITOR" "$VOUCH_CAROL"
vouch 7 vouch-bob-explainer "$KEY_BOB" "$BOB" "$KEY_EXPLAINER" "$EXPLAINER" "$VOUCH_BOB_EXPLAINER"

log "step 8 RegisterMember: $KEY_DAVE registers as a member"
if skip_done register-member 8 RegisterMember "$KEY_DAVE"; then
	:
elif ! forced register-member && profile_exists "$KEY_DAVE" "$DAVE"; then
	skip 8 RegisterMember "$KEY_DAVE already has a profile" "$KEY_DAVE"
else
	tx 8 register-member "$KEY_DAVE" RegisterMember "$SELF_STAKE" Dave Hirer
fi

if [ "${SEED_JOB:-0}" = "1" ]; then
	log "step 9 CreateJob: $KEY_DAVE hires $KEY_AUDITOR"
	skip_done create-job 9 CreateJob "$KEY_DAVE" || tx 9 create-job "$KEY_DAVE" CreateJob "$JOB_PRICE" "$AUDITOR" "$JOB_BRIEF" 7
else
	skip 9 CreateJob "off, set SEED_JOB=1 to run it"
fi

log "reminder: a vouch counts only after the 3 day warmup. After 3 days call Activate($AUDITOR) and Activate($EXPLAINER):"
log "reminder:   SEED_ACTIVATE=1 bash scripts/seed.sh"
print_table
