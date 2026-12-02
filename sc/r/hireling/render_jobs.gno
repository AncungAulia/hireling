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
