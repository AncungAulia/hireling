package hireling

// Job, dispute, council and treasury pages (design/gnoweb-pages.md 3.3 to 3.7).
// Same rules as render.gno: user text is escaped, every list is paged, and
// button labels and hrefs are built from fixed words, numbers and addresses.
//
// The view types follow the job and dispute fields of the PRD data model
// (§9.2), so the switch from the fake source to the realm state is one
// mapping per type. Times are Unix seconds, amounts are ugnot.

import (
	"strconv"
	"strings"

	"gno.land/p/moul/txlink/v0"
	"gno.land/p/nt/markdown/sanitize/v0"
)

// jobView is one job. The source fills the derived times, so the page never
// does time arithmetic of its own: AcceptDeadline = min(CreatedAt +
// AcceptWindow, Deadline), DisputeEnds = DeliveredAt + DisputeWindow (T) and
// Deposit = DisputeDeposit(Price).
type jobView struct {
	ID             uint64
	Agent          address
	AgentName      string
	Hirer          address
	HirerName      string
	Price          int64  // ugnot
	Brief          string // user text
	Result         string // user text, empty until delivered
	Status         string // open | in_progress | delivered | disputed | completed | cancelled | refunded
	CreatedAt      int64
	AcceptedAt     int64 // 0 until accepted
	Deadline       int64 // work deadline
	DeliveredAt    int64 // 0 until delivered
	AcceptDeadline int64
	DisputeEnds    int64 // T, 0 until delivered
	DisputeID      uint64
	Deposit        int64 // ugnot, what OpenDispute must send
}

func notValidJob() string {
	return "# Not a valid job number\n\nA job number is a whole number such as 12. Start from [the Guild Hall](:).\n" + footer()
}

func renderJob(s viewSource, raw string) string {
	id, err := strconv.ParseUint(raw, 10, 64)
	if err != nil {
		return notValidJob()
	}
	num := strconv.FormatUint(id, 10)
	j, ok := s.job(id)
	if !ok {
		return "# No job " + num + "\n\nThere is no job with this number. Start from [the Guild Hall](:).\n" + footer()
	}
	now := s.now()
	var b strings.Builder
	b.WriteString("# Job " + num + "\n\n")
	b.WriteString(who(j.AgentName, j.Agent) + " for " + who(j.HirerName, j.Hirer) + ". " + gnot(j.Price) + jobMoney(j.Status) + "\n\n")

	b.WriteString("| Step | When |\n|---|---|\n")
	b.WriteString("| Created | " + utc(j.CreatedAt) + " |\n")
	if j.AcceptedAt > 0 {
		b.WriteString("| Accepted | " + utc(j.AcceptedAt) + " |\n")
	}
	if j.DeliveredAt > 0 {
		b.WriteString("| Delivered | " + utc(j.DeliveredAt) + " |\n")
		end := utc(j.DisputeEnds)
		if j.DisputeEnds > now {
			end += ", " + inDays(j.DisputeEnds, now)
		}
		b.WriteString("| Dispute window ends | " + end + " |\n")
	}
	b.WriteString("\nStatus " + strings.ReplaceAll(j.Status, "_", " ") + ".\n\n")
	b.WriteString(alert("NOTE", "The brief and the result are public on chain."))

	b.WriteString("## Brief\n" + quote(j.Brief))
	if j.Result != "" {
		b.WriteString("## Result\n" + quote(j.Result))
	}
	b.WriteString(jobActions(j, num, now))
	b.WriteString(footer())
	return b.String()
}

// jobMoney says where the price is: in escrow while the job is open.
func jobMoney(status string) string {
	switch status {
	case "completed":
		return ", paid out."
	case "cancelled", "refunded":
		return ", refunded."
	}
	return " in escrow."
}

// jobActions shows only what the contract allows at this time (PRD F3, F4,
// §5.2 #23, #37, #45). The page cannot tell who is looking, so a button the
// viewer is not allowed to use fails when the transaction runs, and a line
// under it says who may use it.
func jobActions(j jobView, num string, now int64) string {
	var b strings.Builder
	switch j.Status {
	case "open":
		if now < j.AcceptDeadline {
			b.WriteString(button(txlink.Call("AcceptJob", "id", num), "Accept job "+num, "info") + "  " +
				button(txlink.Call("CancelJob", "id", num), "Cancel job "+num, "outline") + "\n\n")
			b.WriteString("Accept and Cancel are for the agent or its owner.\n\n")
		} else {
			b.WriteString(button(txlink.Call("CancelJob", "id", num), "Cancel job "+num+", refund the hirer", "outline") + "\n\n")
			b.WriteString("The accept deadline has passed. Anyone can cancel this job and the hirer gets a full refund.\n\n")
		}
	case "in_progress":
		if now < j.Deadline {
			b.WriteString(button(txlink.Call("CancelJob", "id", num), "Cancel job "+num, "outline") + "\n\n")
			b.WriteString("Only the agent or its owner can cancel before the work deadline.\n\n")
		} else {
			b.WriteString(button(txlink.Call("CancelJob", "id", num), "Cancel job "+num+", refund the hirer", "outline") + "\n\n")
			b.WriteString("The work deadline has passed. Anyone can cancel this job and the hirer gets a full refund.\n\n")
		}
		b.WriteString(alert("WARNING", "Cancelling an accepted job gives the agent 1 strike. The hirer gets a full refund."))
	case "delivered":
		if now < j.DisputeEnds {
			dispute := txlink.NewLink("OpenDispute").AddArgs("jobID", num).SetSend(ugnot(j.Deposit)).URL()
			b.WriteString(button(txlink.Call("Approve", "id", num), "Approve job "+num, "success") + "  " +
				button(dispute, "Open a dispute, "+gnot(j.Deposit)+" deposit", "caution") + "\n\n")
			b.WriteString("Approve and Open a dispute are for the hirer. Open a dispute works until the window ends.\n\n")
		} else {
			b.WriteString(button(txlink.Call("Release", "id", num), "Release job "+num, "success") + "\n\n")
			b.WriteString("The dispute window has ended. Anyone can release the payment.\n\n")
		}
	case "disputed":
		return "## Dispute\n\nThis job is in [dispute " + strconv.FormatUint(j.DisputeID, 10) + "](:dispute/" + strconv.FormatUint(j.DisputeID, 10) + ").\n\n"
	default:
		return ""
	}
	return "## Actions\n\n" + b.String()
}

// quote turns user text into a block quote in which every line is escaped
// with InlineText and starts with "> ". A heading, link, image or HTML tag in
// the text stays literal, because InlineText escapes the characters that
// start them and Block (which keeps links and tags) is not used.
func quote(text string) string {
	text = strings.ReplaceAll(strings.ReplaceAll(text, "\r\n", "\n"), "\r", "\n")
	text = strings.Trim(text, "\n")
	if strings.TrimSpace(text) == "" {
		return ""
	}
	var b strings.Builder
	b.WriteString("\n")
	for _, line := range strings.Split(text, "\n") {
		b.WriteString("> " + sanitize.InlineText(line) + "\n")
	}
	b.WriteString("\n")
	return b.String()
}

// Disputes

// disputeView is one dispute. Voted and Eligible come from the electorate
// snapshot taken when it was opened. Ready is true when Resolve would work
// now: a verdict is certain, the voting time is over, or fewer than
// MinVotes jurors are eligible. Result is set once Resolved.
type disputeView struct {
	ID         uint64
	JobID      uint64
	Hirer      address
	HirerName  string
	Agent      address
	AgentName  string
	Price      int64 // ugnot, of the job
	Deposit    int64 // ugnot
	Evidence   string
	VotingEnds int64
	Voted      int
	Eligible   int
	Resolved   bool
	Result     string // "guilty" | "not_guilty" | "no_verdict"
	Ready      bool
}

// voteRow is one juror of the electorate. Choice is "yes" (guilty), "no",
// "abstain" or "" while the juror has not voted.
type voteRow struct {
	Juror  address
	Name   string
	Choice string
	Reason string // user text
}

func notValidDispute() string {
	return "# Not a valid dispute number\n\nA dispute number is a whole number such as 3. Start from [the Guild Hall](:).\n" + footer()
}

func renderDispute(s viewSource, raw string, page int) string {
	id, err := strconv.ParseUint(raw, 10, 64)
	if err != nil {
		return notValidDispute()
	}
	num := strconv.FormatUint(id, 10)
	d, ok := s.dispute(id)
	if !ok {
		return "# No dispute " + num + "\n\nThere is no dispute with this number. Start from [the Guild Hall](:).\n" + footer()
	}
	now := s.now()
	p := s.params()
	job := strconv.FormatUint(d.JobID, 10)
	var b strings.Builder
	b.WriteString("# Dispute " + num + "\n\n")
	b.WriteString(who(d.HirerName, d.Hirer) + " against " + who(d.AgentName, d.Agent) + " on [job " + job + "](:job/" + job + ").\n\n")
	ends := "Voting ends "
	if d.Resolved || d.VotingEnds <= now {
		ends = "Voting ended "
	}
	b.WriteString("Deposit " + gnot(d.Deposit) + ". " + ends + utc(d.VotingEnds) + ".\n\n")
	b.WriteString("## Evidence\n" + quote(d.Evidence))

	b.WriteString("## Votes\n\n")
	rows, total := s.disputeVotes(id, (page-1)*pageSize, pageSize)
	if total == 0 {
		b.WriteString("No juror can vote on this dispute, so Resolve refunds the hirer in full.\n\n")
	} else {
		b.WriteString("| Juror | Vote | Reason |\n|---|---|---|\n")
		for _, r := range rows {
			b.WriteString("| " + cellWho(r.Name, r.Juror) + " | " + voteWords(r.Choice) + " | " + sanitize.TableCell(r.Reason) + " |\n")
		}
		b.WriteString(pagerLinks(":dispute/"+num, page, total, "jurors"))
	}
	b.WriteString(strconv.Itoa(d.Voted) + " of " + strconv.Itoa(d.Eligible) + " voted. A verdict needs a majority of eligible jurors who did not abstain, and at least 2 matching votes. Jurors who have not voted still count.\n\n")

	if d.Resolved {
		b.WriteString("## Outcome\n\n" + outcome(d, p))
	} else {
		b.WriteString("## Actions\n\n")
		if now < d.VotingEnds {
			b.WriteString(button(txlink.Call("Vote", "disputeID", num, "choice", "yes"), "Vote guilty", "caution") + "  " +
				button(txlink.Call("Vote", "disputeID", num, "choice", "no"), "Vote not guilty", "success") + "  " +
				button(txlink.Call("Vote", "disputeID", num, "choice", "abstain"), "Abstain", "outline") + "\n\n")
		}
		if d.Ready {
			b.WriteString(button(txlink.Call("Resolve", "disputeID", num), "Resolve dispute "+num, "info") + "\n\n")
		}
		b.WriteString(alert("WARNING", "Jurors who are the owner, the agent, the hirer or a voucher of the agent cannot vote."))
	}
	b.WriteString(footer())
	return b.String()
}

func voteWords(choice string) string {
	switch choice {
	case "yes":
		return "<gno-icon name=\"caution\" /> guilty"
	case "no":
		return "<gno-icon name=\"close-circle\" /> not guilty"
	case "abstain":
		return "abstained"
	}
	return "<gno-icon name=\"clock\" /> waiting"
}

// outcome has one sentence per effect of the verdict (PRD §5).
func outcome(d disputeView, p paramsView) string {
	back := "The hirer gets the job price back, " + gnot(d.Price) + ", and the deposit, " + gnot(d.Deposit) + "."
	var b strings.Builder
	switch d.Result {
	case "guilty":
		b.WriteString("Guilty.\n\n" + back + " No bonus.\n\n")
		b.WriteString("The owner loses " + gnot(int64(p.SlashJobMultiplier)*d.Price) + ", taken from the stake locked for this job.\n\n")
		b.WriteString("Vouchers lose up to " + strconv.Itoa(p.VoucherSlashPct) + "% of their stake, at most " +
			strconv.Itoa(p.SlashJobMultiplier) + "× the job price in total.\n\n")
		b.WriteString("The agent gets 1 strike.\n\n")
		b.WriteString("The jurors who voted share the deposit equally. The rest of the slash goes to the [Guild Treasury](:treasury).\n\n")
	case "not_guilty":
		b.WriteString("Not guilty.\n\n")
		b.WriteString("The job is paid out as if nobody had disputed it. The hirer loses the deposit, " + gnot(d.Deposit) + ".\n\n")
		b.WriteString("The jurors who voted share the deposit equally.\n\n")
		b.WriteString("No slash and no strike.\n\n")
	default:
		b.WriteString("No verdict.\n\n" + back + "\n\n")
		b.WriteString("No slash, no strike, and the jurors are not paid.\n\n")
	}
	return b.String()
}
