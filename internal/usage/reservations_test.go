package usage_test

import (
	"context"
	"errors"
	"path/filepath"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/schema"
	"github.com/NeoLabs-Systems/neorecall/internal/usage"
)

func TestReservationLifecycle(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "fixture.sqlite"), dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	if err := schema.Ensure(ctx, db.W); err != nil {
		t.Fatal(err)
	}
	const uid = "fixture-owner"
	if _, err := db.W.ExecContext(ctx, `INSERT INTO users (id,username,email,password_hash,role) VALUES (?, 'fixture', 'fixture@example.test', 'fixture', 'user')`, uid); err != nil {
		t.Fatal(err)
	}
	s := usage.Service{DB: db, Cfg: func() config.Config {
		return config.Config{AITokens4h: 5, AITokensWeekly: 10, TranscriptionSeconds4h: 20}
	}}
	_, release, err := s.Enforce(ctx, uid, "ai", 3)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(release)
	snap, err := s.GetUsageSnapshot(ctx, uid, true)
	if err != nil || snap.AI.Usage.FourHour != 3 || snap.Transcription.Usage.FourHour != 0 {
		t.Fatalf("held snapshot=%+v err=%v", snap, err)
	}
	_, denied, err := s.Enforce(ctx, uid, "ai", 3)
	var limit *usage.LimitExceededError
	if !errors.As(err, &limit) || denied != nil {
		t.Fatalf("expected ordinary limit denial, got %v", err)
	}
	release()
	_, next, err := s.Enforce(ctx, uid, "ai", 5)
	if err != nil {
		t.Fatal(err)
	}
	next()
	snap, err = s.GetUsageSnapshot(ctx, uid, true)
	if err != nil || snap.AI.Usage.FourHour != 0 {
		t.Fatalf("released snapshot=%+v err=%v", snap, err)
	}
	// Both windows explicitly configured as unlimited retain no reservation.
	noLimit := 0
	if _, err := s.SetInstallDefaults(ctx, map[string]*int{"aiTokens4h": &noLimit, "aiTokensWeekly": &noLimit}); err != nil {
		t.Fatal(err)
	}
	_, unlimited, err := s.Enforce(ctx, uid, "ai", 8)
	if err != nil {
		t.Fatal(err)
	}
	unlimited()
	snap, err = s.GetUsageSnapshot(ctx, uid, true)
	if err != nil || snap.AI.Usage.FourHour != 0 || snap.AI.Limits.FourHour != nil {
		t.Fatalf("unlimited snapshot=%+v err=%v", snap, err)
	}
}

func TestUnknownAccountHasNoUsageSnapshot(t *testing.T) {
	ctx := context.Background()
	db, err := dbx.Open(ctx, filepath.Join(t.TempDir(), "fixture.sqlite"), dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	if err := schema.Ensure(ctx, db.W); err != nil {
		t.Fatal(err)
	}
	if _, err := (&usage.Service{DB: db}).GetUsageSnapshot(ctx, "no-such-fixture", true); err == nil {
		t.Error("unknown account reported as having an available usage snapshot")
	}
}
