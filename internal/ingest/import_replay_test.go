package ingest_test

import (
	"context"
	"crypto/sha256"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"testing"

	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
	"github.com/NeoLabs-Systems/neorecall/internal/ingest"
	"github.com/google/uuid"
)

func TestImportReplayAfterPartsHaveBeenAssembled(t *testing.T) {
	ctx := context.Background()
	st := newTestStack(t, 0)
	for _, user := range []string{"owner", "other"} {
		if _, err := st.db.W.ExecContext(ctx, `INSERT INTO users (id, username, password_hash) VALUES (?, ?, 'fixture')`, user, user); err != nil {
			t.Fatal(err)
		}
	}
	svc := &ingest.ImportService{
		DB:        st.db,
		Cfg:       func() config.Config { return *st.cfg },
		MasterKey: st.keyFn,
	}

	left, right := []byte("first"), []byte("audio")
	digest := func(b []byte) string { return fmt.Sprintf("%x", sha256.Sum256(b)) }
	in := ingest.DeclareImportInput{
		ID: uuid.NewString(), OriginalName: "fixture.wav", ContentType: "audio/wav",
		TotalSize: int64(len(left) + len(right)), SHA256: digest(append(left, right...)),
		PartSize: int64(len(left)), Timezone: "UTC",
	}
	view, err := svc.Declare(ctx, "owner", in)
	if err != nil || !slices.Equal(view.MissingParts, []int{0, 1}) {
		t.Fatalf("new import missing parts = %v, error %v", view.MissingParts, err)
	}

	upload := func(number int, data []byte) ingest.ImportView {
		t.Helper()
		path := filepath.Join(t.TempDir(), "part")
		if err := os.WriteFile(path, data, 0o600); err != nil {
			t.Fatal(err)
		}
		start := int64(number) * in.PartSize
		out, err := svc.AcceptPart(ctx, "owner", in.ID, number, start,
			start+int64(len(data))-1, in.TotalSize, digest(data), path)
		if err != nil {
			t.Fatal(err)
		}
		return out
	}
	if part := upload(0, left); !slices.Equal(part.MissingParts, []int{1}) {
		t.Fatalf("partially uploaded import missing parts = %v", part.MissingParts)
	}
	upload(1, right)
	if _, err := svc.Complete(ctx, "owner", in.ID); err != nil {
		t.Fatal(err)
	}

	assertCode := func(err error, code string) {
		t.Helper()
		var apiErr *httperr.Error
		if !errors.As(err, &apiErr) || apiErr.Code != code {
			t.Fatalf("error = %v, want %s", err, code)
		}
	}
	otherContent := in
	otherContent.SHA256 = digest([]byte("other audio"))
	_, err = svc.Declare(ctx, "owner", otherContent)
	assertCode(err, "IDEMPOTENCY_CONFLICT")
	otherContent = in
	otherContent.TotalSize++
	_, err = svc.Declare(ctx, "owner", otherContent)
	assertCode(err, "IDEMPOTENCY_CONFLICT")
	_, err = svc.Get(ctx, "other", in.ID)
	assertCode(err, "NOT_FOUND")
	_, err = svc.Complete(ctx, "other", in.ID)
	assertCode(err, "NOT_FOUND")

	for _, state := range []string{"assembled", "processing", "completed"} {
		if state != "assembled" {
			if _, err := st.db.W.ExecContext(ctx, `UPDATE imports SET state=? WHERE id=?`, state, in.ID); err != nil {
				t.Fatal(err)
			}
		}
		resumed, err := svc.Declare(ctx, "owner", in)
		if err != nil || resumed.State != state || resumed.MissingParts == nil || len(resumed.MissingParts) != 0 {
			t.Errorf("replayed %s import: state=%s, missing=%v, error=%v", state, resumed.State, resumed.MissingParts, err)
		}
		completed, err := svc.Complete(ctx, "owner", in.ID)
		if err != nil || completed.State != state {
			t.Fatalf("completing existing %s import: state=%s, error=%v", state, completed.State, err)
		}
	}
	var jobs int
	if err := st.db.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM jobs WHERE resource_id=? AND type='process_import'`, in.ID).Scan(&jobs); err != nil || jobs != 1 {
		t.Fatalf("queued import jobs: %d, error %v", jobs, err)
	}
}
