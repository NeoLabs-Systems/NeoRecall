package transcription

import (
	"context"
	"testing"
)

func TestEmptyCoverageDoesNotSkipTranscription(t *testing.T) {
	ctx := context.Background()
	for _, tc := range []struct {
		name    string
		device  string
		start   string
		seconds int
		ratio   float64
	}{
		{"disabled, with a valid chunk", "device", "2026-01-01T00:00:00Z", 1, 0},
		{"disabled, incomplete metadata", "", "", 0, 0},
		{"default, unknown device", "", "2026-01-01T00:00:00Z", 1, 0.5},
		{"default, missing timestamp", "device", "", 1, 0.5},
	} {
		t.Run(tc.name, func(t *testing.T) {
			// None of these decisions has or needs a historical comparison.
			if IsCovered(ctx, nil, "test-account", tc.device, "test-source", tc.start, tc.seconds*1000, tc.ratio) {
				t.Fatal("transcription skipped without positive coverage")
			}
		})
	}
}
