package tavernboard

import "testing"

func TestConstants(t *testing.T) {
	if MinScore != 50 {
		t.Fatal("MinScore must be 50")
	}
	if MaxPost != 280 {
		t.Fatal("MaxPost must be 280")
	}
}

func TestEscape(t *testing.T) {
	got := escape("[x](https://e.example) <b>hi</b>\nnext | cell")
	for _, bad := range []string{"](", "<b>", "\n", " | "} {
		if contains(got, bad) {
			t.Fatalf("escape left %q in %q", bad, got)
		}
	}
}

func TestShortAddr(t *testing.T) {
	got := shortAddr(address("g1hfywsc0ytpxkyyrkz7dgxnkuuepsm63wae4mrj"))
	if got != "g1hfywsc..mrj"[:0]+"g1hfywsc..4mrj" {
		t.Fatalf("shortAddr = %q", got)
	}
}

func contains(s, sub string) bool {
	for i := 0; i+len(sub) <= len(s); i++ {
		if s[i:i+len(sub)] == sub {
			return true
		}
	}
	return false
}
