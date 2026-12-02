#!/usr/bin/env bash
# lib.sh: shared helpers for the scripts in this folder. Source it, do not run it.
#
#   log <msg>      print a message
#   die <msg>      print an error to stderr and exit 1
#   need <cmd>     die unless <cmd> is on PATH
#   run <cmd...>   run a command; with DRY_RUN=1 print it instead of running it

log() { printf '%s\n' "$*"; }

die() {
	printf 'error: %s\n' "$*" >&2
	exit 1
}

need() {
	command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

run() {
	if [ "${DRY_RUN:-0}" = "1" ]; then
		printf '+ %s\n' "$*"
	else
		"$@"
	fi
}
