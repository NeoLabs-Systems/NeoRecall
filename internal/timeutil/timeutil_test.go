package timeutil

import (
	"testing"
	"time"
)

func TestTimezoneValidationMatchesWallTimeConversions(t *testing.T) {
	const noon = "2026-01-15T12:00:00"
	at := time.Date(2026, 1, 15, 12, 0, 0, 0, time.UTC)
	for _, tz := range []string{"", "   ", "Local", " Local ", "local", "No/Such_City"} {
		t.Run("invalid_"+tz, func(t *testing.T) {
			if IsIANATimezone(tz) {
				t.Fatalf("IsIANATimezone(%q) = true", tz)
			}
			if _, err := LocalDateTimeToUTC(noon, tz); err == nil {
				t.Errorf("LocalDateTimeToUTC accepted %q", tz)
			}
			if _, err := LocalDateTimeNow(tz, at); err == nil {
				t.Errorf("LocalDateTimeNow accepted %q", tz)
			}
		})
	}
	for _, tc := range []struct{ tz, utc, wall string }{
		{"UTC", "2026-01-15T12:00:00.000Z", "2026-01-15T12:00:00"},
		{" Europe/Berlin ", "2026-01-15T11:00:00.000Z", "2026-01-15T13:00:00"},
	} {
		t.Run("valid_"+tc.tz, func(t *testing.T) {
			if !IsIANATimezone(tc.tz) {
				t.Fatalf("rejected %q", tc.tz)
			}
			if got, err := LocalDateTimeToUTC(noon, tc.tz); err != nil || got != tc.utc {
				t.Errorf("UTC = %s, %v; want %s", got, err, tc.utc)
			}
			if got, err := LocalDateTimeNow(tc.tz, at); err != nil || got != tc.wall {
				t.Errorf("wall time = %s, %v; want %s", got, err, tc.wall)
			}
		})
	}
	if _, err := LocalDateTimeToUTC("2026-03-29T02:30:00", "Europe/Berlin"); err == nil {
		t.Fatal("nonexistent local time accepted")
	}
}
