#!/usr/bin/env bash
# gas-table.sh: gas and fee of each user action of the v1 realm, as a markdown
# table on stdout (issue #37).
#
# How: it starts a throwaway local gnodev chain from sc/ and replays a short
# history as genesis transactions with past timestamps (so that the 3-day vouch
# warm-up has already passed), then measures every action with
# `gnokey maketx call -simulate only`. A simulation runs the real VM and ante
# handler against the chain state, reports the gas used and broadcasts nothing,
# so every action starts from the same state.
#
# Keys: the only key used is the PUBLIC gnodev dev key (the "test1" mnemonic
# printed by gnodev and written in the Gno repo, so it protects nothing). It is
# imported into a throwaway gnokey home under a mktemp dir, never into
# ~/.config/gno. Accounts 1..9 are derived from the same public mnemonic. No
# team key, no testnet transaction, no secret is involved.
#
# Needs: WSL Ubuntu with the toolchain of sc/CLAUDE.md (gno, gnokey, gnodev).
# Env (all optional): GNOROOT, GNODEV_RPC_PORT (default 26657),
# ONYX_RPC (default https://rpc.onyx.testnets.gno.land:443).
set -euo pipefail

export GNOROOT="${GNOROOT:-$HOME/gno}"
export PATH="$HOME/.local/bin:$PATH"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SC="$ROOT/sc"
NS="g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj"
HIR="gno.land/r/$NS/hireling/v1"
TAV="gno.land/r/$NS/tavernboard/v1"
PORT="${GNODEV_RPC_PORT:-26657}"
RPC="127.0.0.1:$PORT"
ONYX_RPC="${ONYX_RPC:-https://rpc.onyx.testnets.gno.land:443}"
CHAIN_ID="dev"

# The public dev mnemonic of gnodev (gno.land/pkg/integration, gnodev's
# defaultAccount_Seed). Public by design.
PUBLIC_DEV_MNEMONIC="source bonus chronic canvas draft south burst lottery vacant surface solve popular case indicate oppose farm nothing bullet exhibit title speed wink action roast"
PASS="devpassword" # encrypts the throwaway keybase only

WORK="$(mktemp -d)"
KEYS="$WORK/keys"
GNODEV_PID=""

cleanup() {
	if [ -n "$GNODEV_PID" ]; then
		kill "$GNODEV_PID" 2>/dev/null || true
		wait "$GNODEV_PID" 2>/dev/null || true
	fi
	rm -rf "$WORK"
}
trap cleanup EXIT

die() {
	echo "gas-table: $*" >&2
	exit 1
}

for tool in gno gnokey gnodev curl awk; do
	command -v "$tool" >/dev/null || die "$tool not found (see sc/CLAUDE.md for the toolchain)"
done
GNO_VERSION="$(gno version | sed 's/^gno version: //')"

# --- keys --------------------------------------------------------------------
# acct0 owner (public test1 account, gnodev's default deployer)
# acct1 agent             acct2 voucher with an Active position
# acct3 voucher with a matured vouch still warming up (Activate moves it)
# acct4 member (poster)   acct5 fresh account (registers, vouches, calls Activate)
# acct6 agent with a waiting claim of acct0 (accepts, claim is cancelled)
# acct7 agent whose claim acct0 cancels in the history (gives acct0 a balance)
# acct8 council member added through the history (see the council note below)
# acct9 load agent (owned by acct0): 20 waiting and many in-progress jobs
# acct10 agent with a job hired by acct8 before it joined the council (one eligible juror)
NACCT=11
mkdir -p "$KEYS"
for i in $(seq 0 $((NACCT - 1))); do
	printf '%s\n%s\n%s\n' "$PUBLIC_DEV_MNEMONIC" "$PASS" "$PASS" |
		gnokey add -home "$KEYS" -recover -account "$i" -insecure-password-stdin "acct$i" >/dev/null 2>&1
done
addr() { gnokey list -home "$KEYS" | awk -v k="acct$1" '$2 == k { print $6 }'; }
ADDR=()
for i in $(seq 0 $((NACCT - 1))); do
	a="$(addr "$i")"
	[ -n "$a" ] || die "no address for acct$i"
	ADDR+=("$a")
done

# --- gas price ---------------------------------------------------------------
# The Onyx price is read from the chain: the ABCI query auth/gasprice returns
# {"gas": "<units>", "price": "<amount>ugnot"}, i.e. <amount> ugnot per <units>
# gas. It is dynamic (it can rise under load), so the footer states the value
# read now.
PRICE_SOURCE=""
GAS_UNITS=1000
PRICE_UGNOT=1
if q="$(gnokey query auth/gasprice -remote "$ONYX_RPC" 2>/dev/null)"; then
	u="$(printf '%s' "$q" | sed -n 's/.*"gas": *"\([0-9]*\)".*/\1/p' | head -n1)"
	p="$(printf '%s' "$q" | sed -n 's/.*"price": *"\([0-9]*\)ugnot".*/\1/p' | head -n1)"
	if [ -n "$u" ] && [ -n "$p" ] && [ "$u" -gt 0 ]; then
		GAS_UNITS="$u"
		PRICE_UGNOT="$p"
		PRICE_SOURCE="query auth/gasprice on $ONYX_RPC"
	fi
fi
if [ -z "$PRICE_SOURCE" ]; then
	PRICE_SOURCE="ASSUMPTION, the Onyx query failed: 1ugnot per 1000 gas (last value seen on Onyx)"
fi

# --- genesis history ---------------------------------------------------------
# Each line is a genesis tx with a past timestamp. Genesis txs skip signature
# checks and gas limits, so they are unsigned (as gnodev's own are).
NOW="$(date +%s)"
DAY=86400
TXS="$WORK/txs.jsonl"
: >"$TXS"

# Genesis txs carry no signature check, so the caller of a history tx can be any
# address. FORGE=<address> before a gtx call replaces the caller in the message.
# That is how the history acts as the council admin and as council members whose
# keys we do not have. It exists only in this throwaway chain; no .gno code is
# touched. The measured calls are real signed simulations by keys we hold.
declare -A TXCACHE
# gtx <days-ago> <acct> <pkgpath> <func> <send-or-""> [args...]
gtx() {
	local ago="$1" acct="$2" pkg="$3" fn="$4" send="$5"
	shift 5
	local ck="$acct|$pkg|$fn|$send|${FORGE:-}|$*"
	local tx="${TXCACHE[$ck]:-}"
	if [ -z "$tx" ]; then
		local flags=() a
		for a in "$@"; do flags+=(-args "$a"); done
		[ -z "$send" ] || flags+=(-send "$send")
		tx="$(printf '%s\n' "$PASS" | gnokey maketx call -home "$KEYS" -insecure-password-stdin \
			-broadcast=false -pkgpath "$pkg" -func "$fn" "${flags[@]}" \
			-gas-fee 1000000ugnot -gas-wanted 10000000 -chainid "$CHAIN_ID" "acct$acct" 2>/dev/null | tail -n1)"
		tx="$(printf '%s' "$tx" | sed 's/"signatures":null/"signatures":[{"pub_key":null,"signature":null}]/')"
		if [ -n "${FORGE:-}" ]; then
			tx="${tx//\"caller\":\"${ADDR[$acct]}\"/\"caller\":\"$FORGE\"}"
			case "$tx" in *"\"caller\":\"$FORGE\""*) ;; *) die "could not forge the caller of $fn" ;; esac
		fi
		TXCACHE[$ck]="$tx"
	fi
	printf '{"tx":%s,"metadata":{"timestamp":"%d"}}\n' "$tx" "$((NOW - ago * DAY))" >>"$TXS"
}
# gtxas <days-ago> <caller-address> <pkgpath> <func> <send-or-""> [args...]
gtxas() {
	local ago="$1" who="$2"
	shift 2
	FORGE="$who" gtx "$ago" 0 "$@"
}

GNOT=1000000
# History. Agent acct1 owned by acct0, accepted 9 days ago.
gtx 9 0 "$HIR" RegisterAgent "$((10 * GNOT))ugnot" "${ADDR[1]}" agent-one "demo agent" "demo"
gtx 9 1 "$HIR" AcceptRegistration "" "${ADDR[0]}"
# The owner tops up 2 GNOT and queues 1 GNOT for unbond 8 days ago: the entry is
# ready (UnbondDelay is 7 days), so Withdraw pays it together with the balance.
gtx 9 0 "$HIR" TopUpSelfStake "$((2 * GNOT))ugnot" "${ADDR[1]}"
gtx 8 0 "$HIR" RequestUnbond "" "${ADDR[1]}" "$GNOT"
# A waiting claim to accept or cancel in the measurements, and one cancelled now,
# so that acct0 has a claimable balance for Withdraw.
gtx 6 0 "$HIR" RegisterAgent "$((10 * GNOT))ugnot" "${ADDR[6]}" agent-six "waiting claim" "demo"
gtx 6 0 "$HIR" RegisterAgent "$((10 * GNOT))ugnot" "${ADDR[7]}" agent-seven "cancelled claim" "demo"
gtx 3 0 "$HIR" CancelRegistration "" "${ADDR[7]}"
# A member with a score of 50 (25 GNOT: sqrt(25) * 10), enough for tavernboard.
gtx 6 4 "$HIR" RegisterMember "$((25 * GNOT))ugnot" member-four "board poster"
# Vouches: acct2 at 5 days (activated at 2 days), acct3 at 4 days (matured at
# 1 day, left for the Activate measurement).
gtx 5 2 "$HIR" Vouch "$((1 * GNOT))ugnot" "${ADDR[1]}"
gtx 4 3 "$HIR" Vouch "$((1 * GNOT))ugnot" "${ADDR[1]}"
gtx 2 2 "$HIR" Activate "" "${ADDR[1]}"

# --- history: council, jobs, disputes ----------------------------------------
# Council addresses seeded at init (council.gno). We hold none of their keys; the
# history only forges their callers (see FORGE above). They get a balance on the
# local chain so that a forged payment can succeed.
COUNCIL_ADMIN="$NS" # Ancung, also the council admin
COUNCIL_DILLY="g154kvf77596uge8xrc2lscsmgsrpqyz4s9tl62d"
COUNCIL_WIKAN="g1r9tyw72yjhzsxwwm6cznaq0ly28yf6p20qxmes"
PRICE=100000 # 0.1 GNOT, MinJobPrice
DEPOSIT=100000 # DisputeDeposit(PRICE) = max(10%, MinDisputeDeposit)
JID=0
DID=0
# mkjob <var> <days-ago> <hirer-acct> <agent-acct>: create (and set <var> to the id)
mkjob() {
	JID=$((JID + 1))
	printf -v "$1" '%d' "$JID"
	gtx "$2" "$3" "$HIR" CreateJob "${PRICE}ugnot" "${ADDR[$4]}" "write a haiku about the tavern" 0
}
# mkdispute <var> <days-ago> <hirer-acct> <job-id>
mkdispute() {
	DID=$((DID + 1))
	printf -v "$1" '%d' "$DID"
	gtx "$2" "$3" "$HIR" OpenDispute "${DEPOSIT}ugnot" "$4" "the haiku has four lines"
}

# Council wallets only vote (#57): a council wallet cannot register, vouch or
# hire, and a new member must have no profile and no owner record. So the history
# gives acct8 its role BEFORE it joins and never lets a member act afterwards.
# Agent ten (owned by acct0) has one job, hired by acct8 while acct8 is not a
# member. Then the admin queues "add acct8, remove Dilly, remove Wikan" and the
# changes are applied: the council is the admin and acct8. acct8 is the hirer, so
# the admin is the only eligible juror when the dispute opens: fewer than
# MinVotes, no verdict possible. Dilly and Wikan are added back later (clean
# wallets), which gives the 4-member council of the other disputes.
gtx 15 0 "$HIR" RegisterAgent "$((10 * GNOT))ugnot" "${ADDR[10]}" agent-ten "agent with a one-juror dispute" "demo"
gtx 15 10 "$HIR" AcceptRegistration "" "${ADDR[0]}"
JID=$((JID + 1))
J_FEW=$JID
gtx 14 8 "$HIR" CreateJob "${PRICE}ugnot" "${ADDR[10]}" "write a haiku about the tavern" 0
gtx 14 10 "$HIR" AcceptJob "" "$J_FEW"
gtx 12 10 "$HIR" Deliver "" "$J_FEW" "an old tavern, warm light"
# Change ids: 1 add acct8, 2 remove Dilly, 3 remove Wikan (queued 14 days ago,
# timelock 3 days, applied 11 days ago); 4 add Dilly, 5 add Wikan (queued 11 days
# ago, after the removals, applied 8 days ago); 6 add acct7 (queued 4 days ago,
# left ready for the ApplyCouncilChange measurement).
gtxas 14 "$COUNCIL_ADMIN" "$HIR" QueueCouncilChange "" "${ADDR[8]}" true
gtxas 14 "$COUNCIL_ADMIN" "$HIR" QueueCouncilChange "" "$COUNCIL_DILLY" false
gtxas 14 "$COUNCIL_ADMIN" "$HIR" QueueCouncilChange "" "$COUNCIL_WIKAN" false
for c in 1 2 3; do gtx 11 5 "$HIR" ApplyCouncilChange "" "$c"; done
gtxas 11 "$COUNCIL_ADMIN" "$HIR" QueueCouncilChange "" "$COUNCIL_DILLY" true
gtxas 11 "$COUNCIL_ADMIN" "$HIR" QueueCouncilChange "" "$COUNCIL_WIKAN" true
DID=$((DID + 1))
D_FEW=$DID
gtx 10 8 "$HIR" OpenDispute "${DEPOSIT}ugnot" "$J_FEW" "the haiku has four lines"

# Dilly and Wikan come back (applied 8 days ago): the council has 4 members again.
for c in 4 5; do gtx 8 5 "$HIR" ApplyCouncilChange "" "$c"; done

# Dispute opened 7 days ago on agent one's job: nobody votes, the vote window (5
# days) has ended, so Resolve settles it without a verdict.
mkjob J_LATE 7 4 1
gtx 7 1 "$HIR" AcceptJob "" "$J_LATE"
gtx 7 1 "$HIR" Deliver "" "$J_LATE" "an old tavern, warm light"
mkdispute D_LATE 7 4 "$J_LATE"

# acct7 is queued for the ApplyCouncilChange row (ready since 1 day ago).
gtxas 4 "$COUNCIL_ADMIN" "$HIR" QueueCouncilChange "" "${ADDR[7]}" true
CHANGE_PENDING=6

# Agent one's jobs, hirer acct4 (acct4 is not on the council).
mkjob J_RELEASE 6 4 1 # delivered 4 days ago: T (3 days) has passed
gtx 6 1 "$HIR" AcceptJob "" "$J_RELEASE"
gtx 4 1 "$HIR" Deliver "" "$J_RELEASE" "an old tavern, warm light"
mkjob J_CANCEL_OPEN 3 4 1 # open, accept deadline (2 days) passed
mkjob J_COMPLETE 3 4 1 # approved after acct2's vouch is Active: a voucher reward
gtx 3 1 "$HIR" AcceptJob "" "$J_COMPLETE"
gtx 3 1 "$HIR" Deliver "" "$J_COMPLETE" "an old tavern, warm light"
gtx 1 4 "$HIR" Approve "" "$J_COMPLETE"
# Disputes with the 4-member council (admin, Dilly, Wikan, acct8).
mkjob J_GUILTY 4 4 1
gtx 4 1 "$HIR" AcceptJob "" "$J_GUILTY"
gtx 3 1 "$HIR" Deliver "" "$J_GUILTY" "an old tavern, warm light"
mkdispute D_GUILTY 2 4 "$J_GUILTY"
# 3 yes of 4 eligible: a guilty verdict is ready for Resolve. acct8 votes with
# its key, the two seeded members with forged callers.
gtx 2 8 "$HIR" Vote "" "$D_GUILTY" yes "wrong form"
gtxas 2 "$COUNCIL_DILLY" "$HIR" Vote "" "$D_GUILTY" yes "wrong form"
gtxas 2 "$COUNCIL_WIKAN" "$HIR" Vote "" "$D_GUILTY" yes "wrong form"
mkjob J_VOTE 3 4 1
gtx 3 1 "$HIR" AcceptJob "" "$J_VOTE"
gtx 2 1 "$HIR" Deliver "" "$J_VOTE" "an old tavern, warm light"
mkdispute D_VOTE 1 4 "$J_VOTE" # no vote yet: acct8 votes in the measurement
mkjob J_APPROVE 2 4 1 # delivered, inside the dispute window: Approve, OpenDispute
gtx 2 1 "$HIR" AcceptJob "" "$J_APPROVE"
gtx 1 1 "$HIR" Deliver "" "$J_APPROVE" "an old tavern, warm light"
mkjob J_PROGRESS 2 4 1 # in progress: Deliver, CancelJob by the agent
gtx 2 1 "$HIR" AcceptJob "" "$J_PROGRESS"
mkjob J_OPEN 1 4 1 # open: AcceptJob

# Load agent acct9, owned by acct0 with 50 GNOT of self-stake: it holds 20
# waiting jobs (MaxWaitingJobs) and LOAD_JOBS in-progress jobs (each locks 0.2
# GNOT), all hired by acct4. OpenJobIDs is read under this load.
LOAD_JOBS="${LOAD_JOBS:-100}"
gtx 4 0 "$HIR" RegisterAgent "$((50 * GNOT))ugnot" "${ADDR[9]}" agent-nine "load agent" "demo"
gtx 4 9 "$HIR" AcceptRegistration "" "${ADDR[0]}"
LOAD_FIRST=$((JID + 1))
for _ in $(seq 1 "$LOAD_JOBS"); do
	JID=$((JID + 1))
	gtx 1 4 "$HIR" CreateJob "${PRICE}ugnot" "${ADDR[9]}" "load job" 0
	gtx 1 9 "$HIR" AcceptJob "" "$JID"
done
for _ in $(seq 1 20); do
	JID=$((JID + 1))
	gtx 1 4 "$HIR" CreateJob "${PRICE}ugnot" "${ADDR[9]}" "load job" 0
done

# --- start the chain ---------------------------------------------------------
BAL=""
for i in $(seq 1 $((NACCT - 1))); do
	BAL="$BAL -add-account ${ADDR[$i]}=1000000000ugnot"
done
for a in "$COUNCIL_ADMIN" "$COUNCIL_DILLY" "$COUNCIL_WIKAN"; do
	BAL="$BAL -add-account $a=1000000000ugnot"
done

cd "$SC"
# shellcheck disable=SC2086
gnodev local -home "$KEYS" -no-watch -no-web -chain-id "$CHAIN_ID" -node-rpc-listener "$RPC" \
	-txs-file "$TXS" -paths "$HIR,$TAV" $BAL . >"$WORK/gnodev.log" 2>&1 &
GNODEV_PID=$!

ready=0
for _ in $(seq 1 120); do
	if ! kill -0 "$GNODEV_PID" 2>/dev/null; then
		tail -n 30 "$WORK/gnodev.log" >&2
		die "gnodev exited"
	fi
	if grep -q "node is ready" "$WORK/gnodev.log"; then
		ready=1
		break
	fi
	sleep 1
done
[ "$ready" = 1 ] || die "gnodev not ready after 120 s"

# --- measurement -------------------------------------------------------------
qeval() { gnokey query vm/qeval -remote "$RPC" -data "$1" 2>&1; }

# Sanity: the genesis history must have been applied.
out="$(qeval "$HIR.TrustScore(\"${ADDR[4]}\")")"
case "$out" in
*"(50 "*) ;;
*)
	tail -n 30 "$WORK/gnodev.log" >&2
	die "genesis history not applied (TrustScore(member) != 50): $out"
	;;
esac

# The job and dispute history must have produced the states the rows rely on.
expect_status() { # job-id status
	local o
	o="$(qeval "$HIR.JobJSON($1)")"
	case "$o" in
	*"\\\"status\\\":\\\"$2\\\""*) ;;
	*) die "job $1 is not $2 after the history: $o" ;;
	esac
}
expect_status "$J_RELEASE" delivered
expect_status "$J_CANCEL_OPEN" open
expect_status "$J_COMPLETE" completed
expect_status "$J_GUILTY" disputed
expect_status "$J_VOTE" disputed
expect_status "$J_APPROVE" delivered
expect_status "$J_PROGRESS" in_progress
expect_status "$J_OPEN" open
expect_status "$J_FEW" disputed
expect_status "$J_LATE" disputed
expect_status "$((LOAD_FIRST + 1))" in_progress

# sim <acct> <pkgpath> <func> <send-or-""> [args...]: prints the gas used.
sim() {
	local acct="$1" pkg="$2" fn="$3" send="$4"
	shift 4
	local flags=() a
	for a in "$@"; do flags+=(-args "$a"); done
	[ -z "$send" ] || flags+=(-send "$send")
	local out gas
	out="$(printf '%s\n' "$PASS" | gnokey maketx call -home "$KEYS" -insecure-password-stdin \
		-remote "$RPC" -chainid "$CHAIN_ID" -simulate only -pkgpath "$pkg" -func "$fn" \
		"${flags[@]}" -gas-fee 1000000ugnot -gas-wanted 100000000 "acct$acct" 2>&1)" || {
		echo "$out" >&2
		die "simulation of $fn failed"
	}
	[ -z "${GAS_DEBUG:-}" ] || { echo "== $fn"; echo "$out"; } >&2
	gas="$(printf '%s\n' "$out" | sed -n 's/^GAS USED: *\([0-9][0-9]*\).*/\1/p' | head -n1)"
	[ -n "$gas" ] || {
		echo "$out" >&2
		die "no GAS USED in the simulation of $fn"
	}
	# Realm storage is charged apart from gas: a deposit (STORAGE FEE) for the
	# bytes added, a refund (STORAGE REFUND) for the bytes freed. Signed ugnot.
	local dep ref
	dep="$(printf '%s\n' "$out" | sed -n 's/^STORAGE FEE: *\([0-9][0-9]*\)ugnot.*/\1/p' | head -n1)"
	ref="$(printf '%s\n' "$out" | sed -n 's/^STORAGE REFUND: *\([0-9][0-9]*\)ugnot.*/\1/p' | head -n1)"
	printf '%s %s' "$gas" "$((${dep:-0} - ${ref:-0}))"
}

fee_gnot() { # gas -> GNOT, rounded up to whole ugnot first
	awk -v g="$1" -v u="$GAS_UNITS" -v p="$PRICE_UGNOT" \
		'BEGIN { f = int((g * p + u - 1) / u); printf "%.6f", f / 1000000 }'
}

ROWS=()
row() { # name "gas storage-ugnot"
	local gas="${2% *}" store="${2#* }"
	ROWS+=("| $1 | $gas | $(fee_gnot "$gas") | $(awk -v s="$store" 'BEGIN { printf "%+.6f", s / 1000000 }') |")
}

A=("${ADDR[@]}")
row "RegisterMember (10 GNOT)" "$(sim 5 "$HIR" RegisterMember "$((10 * GNOT))ugnot" member-five "a member")"
row "RegisterAgent (10 GNOT)" "$(sim 0 "$HIR" RegisterAgent "$((10 * GNOT))ugnot" "${A[5]}" agent-five "an agent" "demo")"
row "AcceptRegistration" "$(sim 6 "$HIR" AcceptRegistration "" "${A[0]}")"
row "CancelRegistration" "$(sim 0 "$HIR" CancelRegistration "" "${A[6]}")"
row "TopUpSelfStake (1 GNOT)" "$(sim 0 "$HIR" TopUpSelfStake "$((1 * GNOT))ugnot" "${A[1]}")"
row "Vouch (1 GNOT)" "$(sim 5 "$HIR" Vouch "$((1 * GNOT))ugnot" "${A[1]}")"
row "Activate (1 matured vouch)" "$(sim 5 "$HIR" Activate "" "${A[1]}")"
row "RequestUnbond (voucher, full position)" "$(sim 2 "$HIR" RequestUnbond "" "${A[1]}" "$GNOT")"
row "RequestUnbond (owner, 1 GNOT of self-stake)" "$(sim 0 "$HIR" RequestUnbond "" "${A[1]}" "$GNOT")"
row "Withdraw (balance + 1 ready unbond entry)" "$(sim 0 "$HIR" Withdraw "")"
row "tavernboard Post" "$(sim 4 "$TAV" Post "" "hello from the tavern")"

# Job rows: agent one (acct1) with hirer acct4, 0.1 GNOT jobs, built in the history.
row "CreateJob (0.1 GNOT, deadlineDays 0)" "$(sim 4 "$HIR" CreateJob "${PRICE}ugnot" "${A[1]}" "write a haiku about the tavern" 0)"
row "AcceptJob" "$(sim 1 "$HIR" AcceptJob "" "$J_OPEN")"
row "Deliver (short result)" "$(sim 1 "$HIR" Deliver "" "$J_PROGRESS" "an old tavern, warm light")"
row "Approve" "$(sim 4 "$HIR" Approve "" "$J_APPROVE")"
row "Release (window passed)" "$(sim 5 "$HIR" Release "" "$J_RELEASE")"
row "CancelJob (open job, hirer after the accept deadline)" "$(sim 4 "$HIR" CancelJob "" "$J_CANCEL_OPEN")"
row "CancelJob (in_progress job, by the agent: strike)" "$(sim 1 "$HIR" CancelJob "" "$J_PROGRESS")"
row "OpenDispute (deposit 0.1 GNOT, 4 eligible jurors)" "$(sim 4 "$HIR" OpenDispute "${DEPOSIT}ugnot" "$J_APPROVE" "the haiku has four lines")"
# acct8 is on the council through the history (QueueCouncilChange and
# ApplyCouncilChange with forged callers on this throwaway chain), so a real
# signed Vote can be simulated.
row "Vote (council member, first vote)" "$(sim 8 "$HIR" Vote "" "$D_VOTE" yes "clear breach")"
row "Resolve (guilty: 3 yes of 4, slash + strike + refund)" "$(sim 5 "$HIR" Resolve "" "$D_GUILTY")"
row "Resolve (no verdict: 1 eligible juror, fewer than MinVotes)" "$(sim 5 "$HIR" Resolve "" "$D_FEW")"
row "Resolve (no verdict: vote window ended, 0 votes)" "$(sim 5 "$HIR" Resolve "" "$D_LATE")"
row "ApplyCouncilChange (timelock passed)" "$(sim 5 "$HIR" ApplyCouncilChange "" "$CHANGE_PENDING")"
row "Withdraw (voucher reward harvest, 1 position)" "$(sim 2 "$HIR" Withdraw "")"
NOTMEASURED=(
	"QueueCouncilChange: only the council admin ($COUNCIL_ADMIN) can call it, and its key is not available. A simulation is signed by a key we hold, and the history can forge a caller only in genesis txs, not in a simulation. Not measured, not estimated."
)
ROWS+=("| QueueCouncilChange | not measured | n/a | n/a |")

# Reads go through the free ABCI query vm/qeval: no transaction, no gas, no fee.
reads=0
for expr in "TrustScore(\"${A[1]}\")" "IsTrusted(\"${A[1]}\", 10)" "ProfileJSON(\"${A[1]}\")"; do
	out="$(qeval "$HIR.$expr")" || true
	case "$out" in *"data:"*) reads=$((reads + 1)) ;; esac
done
[ "$reads" = 3 ] || die "read queries failed"

echo "| Action | Gas used | Fee (GNOT) | Storage deposit (GNOT) |"
echo "|---|---:|---:|---:|"
printf '%s\n' "${ROWS[@]}"
echo "| TrustScore, IsTrusted, ProfileJSON (vm/qeval) | 0 | 0 | 0 |"
echo
if [ "${#NOTMEASURED[@]}" -gt 0 ]; then
	echo "Not measured:"
	for n in "${NOTMEASURED[@]}"; do echo "- $n"; done
	echo
fi
echo "Gas from \`gnokey maketx call -simulate only\` on a local gnodev chain ($GNO_VERSION, $(date -u +%Y-%m-%d)). Fee = gas x price, price $PRICE_UGNOT ugnot per $GAS_UNITS gas, source: $PRICE_SOURCE. The price is dynamic on Onyx. Reads are ABCI queries, not transactions: they cost no gas and no fee. The fee covers gas only. Storage deposit is charged apart, from the STORAGE FEE and STORAGE REFUND lines of the same simulation (negative = refund); the sent GNOT (stake, vouch) is not a fee. Withdraw is measured twice: an owner with a claimable balance and one ready unbond entry, and a voucher with one reward harvest (the voucher share of one completed job); a voucher unbond entry is not measured separately. Job and dispute rows start from a history of 0.1 GNOT jobs. Vote, Resolve and ApplyCouncilChange need council state: the history queues and applies council changes as the admin (council wallets only vote, so wallets act first and join later) and votes as two council members, by forging the caller of genesis txs on this throwaway chain (genesis txs have no signature check); the measured calls are real signed simulations by dev keys. In the guilty Resolve the agent has a voucher pool to slash. The numbers depend on the council having 4 members at the measured disputes."
echo

# --- OpenJobIDs under load ---------------------------------------------------
# A free query (vm/qeval) has its own gas limit, so it can fail on a long list.
# Agent nine holds 20 waiting and LOAD_JOBS in-progress jobs.
LOAD_EXPECT=$((LOAD_JOBS + 20))
LOADQ="$HIR.OpenJobIDs(\"${A[9]}\")"
t0="$(date +%s%N)"
lout="$(qeval "$LOADQ")" || true
t1="$(date +%s%N)"
lms=$(((t1 - t0) / 1000000))
lcount="$(printf '%s' "$lout" | grep -o '"[0-9,]*"' | head -n1 | tr -cd ',' | wc -c)"
lcount=$((lcount + 1))
case "$lout" in
*"data:"*) echo "OpenJobIDs under load (vm/qeval, agent with 20 waiting + $LOAD_JOBS in_progress jobs): answered with $lcount ids (expected $LOAD_EXPECT) in $lms ms, no gas charged to a reader." ;;
*) echo "OpenJobIDs under load (vm/qeval): FAILED after $lms ms: $(printf '%s' "$lout" | tail -n 3 | tr '\n' ' ')" ;;
esac

# The same read inside a transaction: a script (maketx run) that calls it. The
# script alone has a base cost (package load), so the same script is also run
# for an agent with no live job (acct7) and the difference is the cost of the
# list itself.
runscript() { # agent-address -> prints "gas" or "FAILED: ..."
	local dir="$WORK/run$2"
	mkdir -p "$dir"
	cat >"$dir/main.gno" <<SCRIPT
package main

import hireling "$HIR"

func main() {
	println(len(hireling.OpenJobIDs("$1")))
}
SCRIPT
	local out g
	if out="$(printf '%s\n' "$PASS" | gnokey maketx run -home "$KEYS" -insecure-password-stdin \
		-remote "$RPC" -chainid "$CHAIN_ID" -simulate only -gas-fee 1000000ugnot \
		-gas-wanted 100000000 acct4 "$dir/main.gno" 2>&1)"; then
		g="$(printf '%s\n' "$out" | sed -n 's/^GAS USED: *\([0-9][0-9]*\).*/\1/p' | head -n1)"
		printf '%s' "${g:-unknown}"
	else
		printf 'FAILED: %s' "$(printf '%s' "$out" | tail -n 3 | tr '\n' ' ')"
	fi
}
rload="$(runscript "${A[9]}" 1)"
rbase="$(runscript "${A[7]}" 2)"
case "$rload$rbase" in
*[!0-9]*) echo "OpenJobIDs inside a transaction (maketx run script, simulated): load: $rload, empty list: $rbase" ;;
*) echo "OpenJobIDs inside a transaction (maketx run script, simulated): gas used $rload with $LOAD_EXPECT ids, $rbase with none; the list itself costs $((rload - rbase)) gas, fee $(fee_gnot "$rload") GNOT for the whole script." ;;
esac
