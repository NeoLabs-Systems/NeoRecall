package conversations_test

import (
	"context"
	"database/sql"
	"path/filepath"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/conversations"
)

// Aggregate and segment reads are independent queries in the production reader.
// Return a deterministic pair of SQLite results rather than changing real tables.
type pendingFixture struct {
	db       *sql.DB
	segments string
}

func (p pendingFixture) QueryRowContext(ctx context.Context, _ string, _ ...any) *sql.Row {
	return p.db.QueryRowContext(ctx, "SELECT '2026-01-01', '2026-01-02', 2")
}

func (p pendingFixture) QueryContext(ctx context.Context, _ string, _ ...any) (*sql.Rows, error) {
	return p.db.QueryContext(ctx, p.segments)
}

func TestPendingDoesNotReportPartialReadAsComplete(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "test.sqlite"), dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	// First row is valid so errors discovered after a partial read are covered.
	const first = "SELECT 1, 'seg-a', 'user', 'chunk', NULL, NULL, 'stt', '2026-01-01', '2026-01-02', 0, 1, 'fixture', NULL, NULL, NULL, 0, '2026-01-02', 'session'"
	const tail = ", 'seg-b', 'user', 'chunk', NULL, NULL, 'stt', '2026-01-01', '2026-01-02', 1, 2, 'fixture', NULL, NULL, NULL, 0, '2026-01-02', 'session'"
	for _, tc := range []struct {
		name, second string
		fail         bool
	}{
		{"complete", "2", false},
		{"invalid column in subsequent row", "'not a segment number'", true},
		{"subsequent row cannot be read", "json_extract('invalid', '$')", true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			p, err := conversations.GetPending(ctx, pendingFixture{db.R, first + " UNION ALL SELECT " + tc.second + tail}, "user", true)
			if tc.fail {
				if err == nil || p != nil {
					t.Fatalf("expected error and no partial moment; got %v, %+v", err, p)
				}
				return
			}
			if err != nil || p == nil || p.SegmentCount != 2 || len(p.Segments) != 2 {
				t.Fatalf("expected two pending segments; got %v, %+v", err, p)
			}
		})
	}
}
