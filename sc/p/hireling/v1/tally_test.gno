package hireling

import "testing"

func TestTally(t *testing.T) {
	cases := []struct {
		name                       string
		eligible, yes, no, abstain int
		want                       Outcome
	}{
		{"3 jurors 2 yes", 3, 2, 0, 0, Guilty},
		{"3 jurors 2 no", 3, 0, 2, 0, NotGuilty},
		{"3 jurors 1 yes 1 no", 3, 1, 1, 0, Undecided},
		{"3 jurors 1 yes only", 3, 1, 0, 0, Undecided},
		{"1 yes 2 abstain", 3, 1, 0, 2, Undecided},
		{"1 no 2 abstain", 3, 0, 1, 2, Undecided},
		{"2 yes 1 abstain", 3, 2, 0, 1, Guilty},
		{"2 no 1 abstain", 3, 0, 2, 1, NotGuilty},
		{"5 jurors 3 yes", 5, 3, 0, 0, Guilty},
		{"5 jurors 2 yes 2 no", 5, 2, 2, 0, Undecided},
		{"5 jurors 2 yes only", 5, 2, 0, 0, Undecided},
		{"5 jurors 2 yes 1 abstain (4 is not > D=4)", 5, 2, 0, 1, Undecided},
		{"5 jurors 3 yes 2 no", 5, 3, 2, 0, Guilty},
		{"5 jurors 3 no 2 yes", 5, 2, 3, 0, NotGuilty},
		{"4 jurors 2 yes 2 no", 4, 2, 2, 0, Undecided},
		{"4 jurors 3 yes", 4, 3, 0, 0, Guilty},
		{"2 jurors 2 yes", 2, 2, 0, 0, Guilty},
		{"2 jurors 1 yes 1 no", 2, 1, 1, 0, Undecided},
		{"1 juror 1 yes below MinVotes", 1, 1, 0, 0, Undecided},
		{"0 eligible", 0, 0, 0, 0, Undecided},
		{"all abstain", 3, 0, 0, 3, Undecided},
		{"nobody voted", 5, 0, 0, 0, Undecided},
		{"7 jurors 4 yes", 7, 4, 0, 0, Guilty},
		{"7 jurors 3 yes 3 no", 7, 3, 3, 0, Undecided},
		{"7 jurors 3 yes 1 abstain (6 is not > D=6)", 7, 3, 0, 1, Undecided},
		{"7 jurors 4 yes 3 no", 7, 4, 3, 0, Guilty},
	}
	for _, c := range cases {
		if got := Tally(c.eligible, c.yes, c.no, c.abstain); got != c.want {
			t.Errorf("%s: Tally(%d,%d,%d,%d) = %d, want %d", c.name, c.eligible, c.yes, c.no, c.abstain, got, c.want)
		}
	}
}

func TestOutcomeValues(t *testing.T) {
	if Undecided != 0 || Guilty == Undecided || NotGuilty == Undecided || Guilty == NotGuilty {
		t.Fatal("Outcome values must be distinct and Undecided must be the zero value")
	}
	var o Outcome
	if o != Undecided {
		t.Fatal("zero value must be Undecided")
	}
}

func TestTallyPanics(t *testing.T) {
	wantAbort(t, "neg eligible", func() { Tally(-1, 0, 0, 0) })
	wantAbort(t, "neg yes", func() { Tally(3, -1, 0, 0) })
	wantAbort(t, "neg no", func() { Tally(3, 0, -1, 0) })
	wantAbort(t, "neg abstain", func() { Tally(3, 0, 0, -1) })
	wantAbort(t, "votes over eligible", func() { Tally(3, 2, 1, 1) })
	wantAbort(t, "yes over eligible", func() { Tally(2, 3, 0, 0) })
}

// Brute force over every vote split of up to 12 jurors against the rule in
// PRD 9.5. Guilty and NotGuilty cannot both hold: 2*yes > D and 2*no > D would
// need yes + no > D.
func TestTallyExhaustive(t *testing.T) {
	for e := 0; e <= 12; e++ {
		for y := 0; y <= e; y++ {
			for n := 0; y+n <= e; n++ {
				for a := 0; y+n+a <= e; a++ {
					d := e - a
					want := Undecided
					if y >= MinVotes && 2*y > d {
						want = Guilty
					} else if n >= MinVotes && 2*n > d {
						want = NotGuilty
					}
					if got := Tally(e, y, n, a); got != want {
						t.Fatalf("Tally(%d,%d,%d,%d) = %d, want %d", e, y, n, a, got, want)
					}
				}
			}
		}
	}
}
