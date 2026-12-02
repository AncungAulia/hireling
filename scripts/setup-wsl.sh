#!/usr/bin/env bash
# setup-wsl.sh: install the pinned Gno toolchain in WSL Ubuntu.
#
# Run:  bash scripts/setup-wsl.sh
# Installs the release binaries gno, gnokey and gnodev (linux_amd64) into
# ~/.local/bin, each checked against the release CHECKSUMS.txt, and makes a
# shallow clone of gnolang/gno at the pinned tag to use as GNOROOT. It prints
# the lines to add to ~/.bashrc and never edits it. Run again at any time: when
# everything is already right it prints "already installed" and changes nothing.
#
# Environment (all optional):
#   GNOROOT                an existing clone at the pinned commit is reused
#   HIRELING_GNOROOT       where to clone when GNOROOT is not usable
#                          (default: $HOME/.cache/hireling/gno)
#   DRY_RUN=1              print the commands that change the system, run none
#   FORCE=1                skip the WSL check
#   HIRELING_TEST_CORRUPT  test only: set to 1 to damage the downloaded gno
#                          binary, to prove the checksum check fails
set -euo pipefail

# Pin: copied as literals from "Stack" in sc/CLAUDE.md. Change both together.
GNO_TAG="v1.8.0-rc.1"
GNO_COMMIT="fc79041f4cd1a7b3ed4b316dc5ac14162eb78730"

# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

REPO_URL="https://github.com/gnolang/gno"
RELEASE_URL="$REPO_URL/releases/download/$GNO_TAG"
BIN_DIR="$HOME/.local/bin"
TOOLS="gno gnokey gnodev"
ARCH_SUFFIX="linux_amd64"

# 1. Platform guard.
if [ "${FORCE:-0}" != "1" ] && ! uname -r | grep -qiE 'microsoft|WSL'; then
	die "this script is for WSL Ubuntu (uname -r has no 'microsoft' or 'WSL'); set FORCE=1 to override"
fi
[ "$(uname -m)" = "x86_64" ] || die "only x86_64 is supported (the pin uses *_$ARCH_SUFFIX binaries)"

# 2. State checks. Neither check changes anything.
installed_version() { # $1 = path to gno
	"$1" version 2>/dev/null | head -n1 | sed -n 's/^gno version: *//p'
}
binaries_ok() {
	local t
	for t in $TOOLS; do [ -x "$BIN_DIR/$t" ] || return 1; done
	[ "$(installed_version "$BIN_DIR/gno")" = "$GNO_TAG" ]
}
clone_ok() { # $1 = dir
	[ -d "$1/.git" ] && [ "$(git -C "$1" rev-parse HEAD 2>/dev/null)" = "$GNO_COMMIT" ]
}

# Pick GNOROOT: the one already set if it is right, else the cache clone.
if [ -n "${GNOROOT:-}" ] && clone_ok "$GNOROOT"; then
	ROOT_DIR="$GNOROOT"
	ROOT_NOTE="reusing existing GNOROOT $ROOT_DIR"
else
	ROOT_DIR="${HIRELING_GNOROOT:-$HOME/.cache/hireling/gno}"
	ROOT_NOTE="GNOROOT $ROOT_DIR"
fi

print_env() {
	log ""
	log "Add these lines to ~/.bashrc (this script does not edit it):"
	log "  export PATH=\"$BIN_DIR:\$PATH\""
	log "  export GNOROOT=\"$ROOT_DIR\""
}

if binaries_ok && clone_ok "$ROOT_DIR"; then
	log "already installed: gno $GNO_TAG in $BIN_DIR, $ROOT_NOTE"
	print_env
	exit 0
fi

# 3. Packages. apt runs only for what is missing.
missing=""
for c in git curl tar sha256sum; do
	command -v "$c" >/dev/null 2>&1 || missing="$missing $c"
done
if [ -n "$missing" ]; then
	# sha256sum is in coreutils; every other name is its own package.
	pkgs="${missing/sha256sum/coreutils}"
	log "installing missing packages:$pkgs"
	# shellcheck disable=SC2086 # word splitting of the package list is intended
	run sudo apt-get install -y $pkgs
fi

# 4. Binaries.
if ! binaries_ok; then
	TMP="$(mktemp -d)"
	trap 'rm -rf "$TMP"' EXIT
	log "downloading $GNO_TAG release binaries and CHECKSUMS.txt"
	run curl -fsSL -o "$TMP/CHECKSUMS.txt" "$RELEASE_URL/CHECKSUMS.txt"
	for t in $TOOLS; do
		run curl -fsSL -o "$TMP/${t}_$ARCH_SUFFIX" "$RELEASE_URL/${t}_$ARCH_SUFFIX"
	done
	if [ "${DRY_RUN:-0}" = "1" ]; then
		log "dry run: skipping checksum check and install"
	else
		if [ "${HIRELING_TEST_CORRUPT:-0}" = "1" ]; then
			log "TEST ONLY: damaging the downloaded gno binary"
			printf 'x' >>"$TMP/gno_$ARCH_SUFFIX"
		fi
		# Verify all files before installing any of them.
		for t in $TOOLS; do
			name="${t}_$ARCH_SUFFIX"
			want="$(awk -v n="$name" '$2 == n { print $1 }' "$TMP/CHECKSUMS.txt")"
			[ -n "$want" ] || die "$name is not listed in CHECKSUMS.txt"
			have="$(sha256sum "$TMP/$name" | awk '{ print $1 }')"
			[ "$have" = "$want" ] || die "checksum mismatch for $name (want $want, have $have); nothing was installed"
			log "checksum ok: $name"
		done
		mkdir -p "$BIN_DIR"
		for t in $TOOLS; do
			install -m 0755 "$TMP/${t}_$ARCH_SUFFIX" "$BIN_DIR/$t"
		done
		log "installed $TOOLS into $BIN_DIR"
	fi
fi

# 5. GNOROOT: shallow clone at the pinned tag.
if clone_ok "$ROOT_DIR"; then
	log "reusing clone at $ROOT_DIR"
elif [ -e "$ROOT_DIR" ] && [ -n "$(ls -A "$ROOT_DIR" 2>/dev/null)" ]; then
	die "$ROOT_DIR exists but is not a clone of $GNO_TAG at $GNO_COMMIT; move it away or set HIRELING_GNOROOT"
else
	run mkdir -p "$(dirname "$ROOT_DIR")"
	run git clone -q -c advice.detachedHead=false --depth 1 --branch "$GNO_TAG" "$REPO_URL" "$ROOT_DIR"
fi

if [ "${DRY_RUN:-0}" = "1" ]; then
	log "dry run: skipping final checks"
	print_env
	exit 0
fi

# 6. Final checks.
clone_ok "$ROOT_DIR" || die "git rev-parse HEAD in $ROOT_DIR is not $GNO_COMMIT"
have="$(installed_version "$BIN_DIR/gno")"
[ "$have" = "$GNO_TAG" ] || die "gno version reports '${have:-nothing}', want $GNO_TAG"
# gnokey --help exits 1 after printing its usage, so check the output, not the exit code.
for t in gnokey gnodev; do
	out="$("$BIN_DIR/$t" --help 2>&1 || true)"
	case "$out" in *USAGE*) ;; *) die "$t --help did not print its usage" ;; esac
done
log "ok: gno $have, gnokey and gnodev run, GNOROOT at $GNO_COMMIT"
print_env
