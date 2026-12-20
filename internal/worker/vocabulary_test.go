package worker_test

import (
	"context"
	"io"
	"net/http"
	"strings"
	"testing"

	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/providers"
	"github.com/NeoLabs-Systems/neorecall/internal/settings"
)

type vocabularyFixtureTransport func(*http.Request) (*http.Response, error)

func (f vocabularyFixtureTransport) RoundTrip(req *http.Request) (*http.Response, error) {
	return f(req)
}

func TestChunkVocabularyCorrectionUsesConfiguredOptions(t *testing.T) {
	for _, tc := range []struct {
		name       string
		correction bool
		minLength  int
		want       string
	}{
		{"enabled", true, 8, "NeoRecall is ready."},
		{"disabled", false, 8, "NeoRecal is ready."},
		{"higher minimum length", true, 10, "NeoRecal is ready."},
	} {
		t.Run(tc.name, func(t *testing.T) {
			ctx := context.Background()
			runner, db, _ := chunkRunner(t)
			cfg := runner.Cfg()
			cfg.TranscriptionProvider = "openai-compatible"
			cfg.TranscriptionAPIBaseURL = "http://transcription.test"
			cfg.AudioPreprocessEnabled = false
			cfg.VocabularyCorrectionMinimumLength = tc.minLength
			runner.Cfg = func() config.Config { return cfg }
			runner.MasterKey = func() ([]byte, error) { return make([]byte, 32), nil }
			runner.Providers = &providers.Service{
				Cfg:    runner.Cfg,
				Getenv: func(string) string { return "" },
				HTTP: &http.Client{Transport: vocabularyFixtureTransport(func(req *http.Request) (*http.Response, error) {
					if got := req.URL.Path; got != "/audio/transcriptions" {
						t.Errorf("path = %q", got)
					}
					if got := req.FormValue("prompt"); got != "NeoRecall" {
						t.Errorf("provider vocabulary prompt = %q", got)
					}
					return &http.Response{
						StatusCode: http.StatusOK,
						Body:       io.NopCloser(strings.NewReader(`{"text":"NeoRecal is ready.","duration":4}`)),
					}, nil
				})},
			}
			runner.Settings = &settings.Service{DB: db, Cfg: runner.Cfg}
			if _, err := runner.Settings.Update(ctx, "u", map[string]any{
				"customVocabulary":            []any{"NeoRecall"},
				"vocabularyCorrectionEnabled": tc.correction,
			}); err != nil {
				t.Fatal(err)
			}
			if ran, err := runner.RunOnce(ctx, "test-worker"); err != nil || !ran {
				t.Fatalf("run: %v %v", ran, err)
			}
			var got string
			if err := db.R.QueryRowContext(ctx, `SELECT text FROM transcript_segments WHERE chunk_id='c'`).Scan(&got); err != nil {
				t.Fatal(err)
			}
			if got != tc.want {
				t.Fatalf("transcript = %q, want %q", got, tc.want)
			}
		})
	}
}
