package search_test

import (
	"context"
	"fmt"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/embeddings"
	"github.com/NeoLabs-Systems/neorecall/internal/schema"
	"github.com/NeoLabs-Systems/neorecall/internal/search"
)

func TestSemanticCandidatesAreRankedWithinRequestedPeriod(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	cfg, err := config.Load(func(key string) string {
		if key == "NEORECALL_HOME" {
			return home
		}
		return ""
	}, home, home)
	if err != nil {
		t.Fatal(err)
	}
	if err := cfg.Paths.Ensure(); err != nil {
		t.Fatal(err)
	}
	db, err := dbx.Open(ctx, cfg.Paths.Database, dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if err := schema.Ensure(ctx, db.W); err != nil {
		t.Fatal(err)
	}
	uid := "00000000-0000-0000-0000-000000000033"
	if _, err := db.W.ExecContext(ctx, `INSERT INTO users (id, username, email, password_hash, role) VALUES (?, 'reader', 'reader@example.test', 'fixture', 'user')`, uid); err != nil {
		t.Fatal(err)
	}

	emb := &embeddings.Service{DB: db, Cfg: func() config.Config { return cfg },
		TestEmbedFn: func(_ context.Context, text, prefix string) ([]float32, error) {
			v := make([]float32, 384)
			v[0] = 1
			if prefix != "query" && text == "onsite notes" {
				v[0], v[1] = 0.8, 0.6
			}
			return v, nil
		},
	}
	tx, err := db.W.BeginTx(ctx, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback()
	const from, to = "2026-03-01T00:00:00.000Z", "2026-04-01T00:00:00.000Z"
	ids := []int64{}
	add := func(source, kind, body, at string) {
		t.Helper()
		doc, err := embeddings.UpsertDocumentExec(ctx, tx, 3, uid, kind, source, nil, body, at, 5)
		if err != nil {
			t.Fatal(err)
		}
		ids = append(ids, doc.ID)
	}
	for i := 0; i < 55; i++ {
		add(fmt.Sprintf("older-%d", i), "memory", "old notes", "2026-02-28T23:59:59.999Z")
	}
	add("eligible", "memory", "onsite notes", from)
	add("outside-end", "memory", "new notes", to)
	add("other-kind", "segment", "onsite notes", from)
	if err := tx.Commit(); err != nil {
		t.Fatal(err)
	}
	if err := emb.EmbedDocuments(ctx, ids); err != nil {
		t.Fatal(err)
	}
	s := search.Service{DB: db, Cfg: func() config.Config { return cfg }, Embeddings: emb}
	// The query has no keyword hit; older neighbours must not crowd the
	// requested month out of the candidate set before date filtering.
	result, err := s.Search(ctx, uid, "milestone", search.SearchOptions{Limit: 1, Kinds: []string{"memory"}, From: from, To: to})
	if err != nil {
		t.Fatal(err)
	}
	if len(result.Results) != 1 || result.Results[0].SourceID != "eligible" || result.Results[0].Branches["semantic"] != 1 {
		t.Fatalf("expected March's semantic match, got %+v", result)
	}
}
