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
NACCT=8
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

# gtx <days-ago> <acct> <pkgpath> <func> <send-or-""> [args...]
gtx() {
	local ago="$1" acct="$2" pkg="$3" fn="$4" send="$5"
	shift 5
	local flags=() a
	for a in "$@"; do flags+=(-args "$a"); done
	[ -z "$send" ] || flags+=(-send "$send")
	local tx
	tx="$(printf '%s\n' "$PASS" | gnokey maketx call -home "$KEYS" -insecure-password-stdin \
		-broadcast=false -pkgpath "$pkg" -func "$fn" "${flags[@]}" \
		-gas-fee 1000000ugnot -gas-wanted 10000000 -chainid "$CHAIN_ID" "acct$acct" 2>/dev/null | tail -n1)"
	tx="$(printf '%s' "$tx" | sed 's/"signatures":null/"signatures":[{"pub_key":null,"signature":null}]/')"
	printf '{"tx":%s,"metadata":{"timestamp":"%d"}}\n' "$tx" "$((NOW - ago * DAY))" >>"$TXS"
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

# --- start the chain ---------------------------------------------------------
BAL=""
for i in $(seq 1 $((NACCT - 1))); do
	BAL="$BAL -add-account ${ADDR[$i]}=1000000000ugnot"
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
echo "Gas from \`gnokey maketx call -simulate only\` on a local gnodev chain ($GNO_VERSION, $(date -u +%Y-%m-%d)). Fee = gas x price, price $PRICE_UGNOT ugnot per $GAS_UNITS gas, source: $PRICE_SOURCE. The price is dynamic on Onyx. Reads are ABCI queries, not transactions: they cost no gas and no fee. The fee covers gas only. Storage deposit is charged apart, from the STORAGE FEE and STORAGE REFUND lines of the same simulation (negative = refund); the sent GNOT (stake, vouch) is not a fee. Withdraw is measured with a claimable balance and one ready unbond entry; a voucher unbond entry is not measured separately."
