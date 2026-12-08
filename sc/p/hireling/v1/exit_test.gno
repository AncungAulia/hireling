package hireling

import "testing"

func TestCanExit(t *testing.T) {
	cases := []struct {
		name        string
		now, unlock int64
		watermark   uint64
		hasOpen     bool
		oldestOpen  uint64
		want        bool
	}{
		{"before unlock", 99, 100, 0, false, 0, false},
		{"exactly at unlock", 100, 100, 0, false, 0, true},
		{"after unlock", 101, 100, 0, false, 0, true},
		{"no open jobs, any watermark", 200, 100, 50, false, 0, true},
		{"oldest open older than watermark", 200, 100, 5, true, 3, false},
		{"oldest open equals watermark blocks", 200, 100, 5, true, 5, false},
		{"oldest open newer than watermark", 200, 100, 5, true, 6, true},
		{"watermark 0, seqs start at 1, never blocks", 200, 100, 0, true, 1, true},
		{"watermark 0, big seq", 200, 100, 0, true, 1 << 60, true},
		{"time blocks even if jobs allow", 99, 100, 5, true, 6, false},
		{"unlockAt 0 after a ban", 1, 0, 5, false, 0, true},
		{"unlockAt 0 after a ban, old job still blocks", 1, 0, 5, true, 5, false},
		{"now 0 unlock 0", 0, 0, 0, false, 0, true},
		{"hasOpen false ignores oldestOpen", 200, 100, 5, false, 1, true},
	}
	for _, c := range cases {
		if got := CanExit(c.now, c.unlock, c.watermark, c.hasOpen, c.oldestOpen); got != c.want {
			t.Errorf("%s: CanExit = %v, want %v", c.name, got, c.want)
		}
	}
}
