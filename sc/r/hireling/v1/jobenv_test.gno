package hireling

import "gno.land/p/nt/avl/v0"

// resetJobs clears the job state. Call it after reset(cur).
func resetJobs() {
	jobs = avl.Tree{}
	liveJobs = avl.Tree{}
	lastJobID = 0
	openDisputes = avl.Tree{}
	treasuryLog = avl.Tree{}
	lastTreasuryEntry = 0
	jobCount = [JobRefunded + 1]int{}
	agentCount, memberCount, bannedAgents = 0, 0, 0
}
