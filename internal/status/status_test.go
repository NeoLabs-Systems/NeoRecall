package status

import (
	"context"
	"path/filepath"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
)

// If a later read fails, do not claim the worker stopped or return zero counts.
func TestForUserRejectsPartialStatus(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "status.sqlite3"), dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err := db.W.ExecContext(ctx, "CREATE TABLE audio_chunks (user_id TEXT, state TEXT)"); err != nil {
		t.Fatal(err)
	}
	service := Service{DB: db}
	report, err := service.ForUser(ctx, "user")
	if err == nil || report != nil {
		t.Fatalf("expected no report on a partial read, got report=%v error=%v", report, err)
	}
}

// Counts must remain user-scoped when the status facts are fetched together.
func TestForUserCountsOnlyOwnData(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "status.sqlite3"), dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	for _, stmt := range []string{
		"CREATE TABLE audio_chunks (user_id TEXT, state TEXT)",
		"CREATE TABLE transcript_segments (user_id TEXT, conversation_id TEXT)",
		"CREATE TABLE conversations (user_id TEXT, state TEXT, quarantined_at TEXT)",
		"CREATE TABLE memories (user_id TEXT)",
		"CREATE TABLE jobs (user_id TEXT, status TEXT, created_at TEXT)",
		"CREATE TABLE worker_heartbeats (heartbeat_at TEXT)",
		"INSERT INTO memories VALUES ('owner'), ('other'), ('other')",
		"INSERT INTO audio_chunks VALUES ('owner','processing'), ('other','processing')",
		"INSERT INTO conversations VALUES ('owner','open',NULL), ('other','open',NULL)",
	} {
		if _, err := db.W.ExecContext(ctx, stmt); err != nil {
			t.Fatal(err)
		}
	}
	report, err := (&Service{DB: db}).ForUser(ctx, "owner")
	if err != nil {
		t.Fatal(err)
	}
	for section, field := range map[string]string{"audio": "processing", "memories": "total", "conversations": "open"} {
		if got := report[section].(map[string]any)[field]; got != 1 {
			t.Errorf("%s.%s: got %v, want 1", section, field, got)
		}
	}
}
