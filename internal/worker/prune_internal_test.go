package worker

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/schema"
	"github.com/NeoLabs-Systems/neorecall/internal/timeutil"
)

func TestPruneHousekeepingJobs(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "jobs.sqlite3"), dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if err := schema.Ensure(ctx, db.W); err != nil {
		t.Fatal(err)
	}

	old := timeutil.FormatISO(time.Now().UTC().Add(-housekeepingJobRetention - time.Hour))
	fresh := timeutil.FormatISO(time.Now().UTC().Add(-time.Hour))
	insert := func(id, typ, status, updated string) {
		t.Helper()
		if _, err := db.W.ExecContext(ctx, `INSERT INTO jobs (id, type, status, max_attempts, updated_at)
			VALUES (?, ?, ?, 5, ?)`, id, typ, status, updated); err != nil {
			t.Fatal(err)
		}
	}
	insert("old-maintenance", "maintenance", "completed", old)
	insert("old-prune", "prune_events", "completed", old)
	insert("old-sweep", "sweep_temp_audio", "cancelled", old)
	insert("fresh-maintenance", "maintenance", "completed", fresh)
	insert("old-failed-maintenance", "maintenance", "failed", old)
	insert("old-transcribe", "transcribe_chunk", "completed", old)

	pruneHousekeepingJobs(ctx, db.W)

	rows, err := db.R.QueryContext(ctx, `SELECT id FROM jobs ORDER BY id`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	var kept []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			t.Fatal(err)
		}
		kept = append(kept, id)
	}
	want := []string{"fresh-maintenance", "old-failed-maintenance", "old-transcribe"}
	if len(kept) != len(want) {
		t.Fatalf("kept %v, want %v", kept, want)
	}
	for i := range want {
		if kept[i] != want[i] {
			t.Fatalf("kept %v, want %v", kept, want)
		}
	}
}
