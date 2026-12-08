// Package gate is a template: a realm that lets in only addresses that
// Hireling trusts. Copy this folder, deploy it under your own address, and
// replace Enter with whatever your realm should protect.
package gate

import (
	"strconv"

	"gno.land/r/g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj/hireling/v1"
)

// MinScore is the Hireling trust score a caller needs. A member with
// 25 GNOT of self-stake scores 50.
const MinScore int64 = 50

var (
	entries   int
	lastIn    address
	lastScore int64
)

// Enter succeeds only for callers with a trust score of at least MinScore.
func Enter(cur realm) {
	caller := cur.Previous().Address()
	// The one line this template exists to show.
	if !hireling.IsTrusted(caller, MinScore) {
		panic("gate: trust score too low")
	}
	entries++
	lastIn = caller
	lastScore = hireling.TrustScore(caller)
}

// Render shows the threshold and the latest address that got in.
func Render(path string) string {
	out := "# Trust gate\n\nOnly addresses with a Hireling trust score of at least " +
		strconv.FormatInt(MinScore, 10) + " can call `Enter`.\n\n"
	if entries == 0 {
		return out + "Nobody has entered yet.\n"
	}
	return out + "Entries: " + strconv.Itoa(entries) + ". Latest: `" + lastIn.String() +
		"` with score " + strconv.FormatInt(lastScore, 10) + ".\n"
}
