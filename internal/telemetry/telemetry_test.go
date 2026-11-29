package telemetry

import (
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/telemetry/manifest"
	"github.com/NeoLabs-Systems/neorecall"
)

func TestManifestParses(t *testing.T) {
	m, err := manifest.Parse(neorecall.NeoAnalyticsManifest)
	if err != nil {
		t.Fatalf("neoanalytics.yaml: %v", err)
	}
	if m.App != "neorecall" || m.Name != "NeoRecall" {
		t.Fatalf("app=%q name=%q", m.App, m.Name)
	}
	for _, name := range []string{EventRecordings, EventTranscriptions, EventProcessingErrors, EventSearches,
		EventQuestions, EventMemories, EventMCPTools, EventLibrary, EventSetup, EventOnboarding} {
		if _, ok := m.Events[name]; !ok {
			t.Errorf("event %q is not declared", name)
		}
	}
	if len(m.Features) == 0 || len(m.Sections) == 0 {
		t.Fatalf("features=%v sections=%d", m.Features, len(m.Sections))
	}
	// Every band the helpers can produce must be a declared value.
	for _, d := range []time.Duration{0, 30 * time.Second, 3 * time.Minute, 10 * time.Minute, 20 * time.Minute,
		45 * time.Minute, 90 * time.Minute, 3 * time.Hour, 10 * time.Hour} {
		if err := m.Check(manifest.KindCounter, EventRecordings, map[string]string{"device": "import", "length": LengthBand(d)}, false); err != nil {
			t.Errorf("length %s: %v", d, err)
		}
	}
	for _, step := range []string{StepAdminCreated, StepFirstRecording, StepFirstTranscript, StepFirstSearch, StepFirstQuestion} {
		if err := m.Check(manifest.KindLifecycle, EventOnboarding, map[string]string{"step": step}, false); err != nil {
			t.Errorf("step %s: %v", step, err)
		}
	}
}

func TestEventsPassTheManifest(t *testing.T) {
	var hits atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		w.WriteHeader(http.StatusAccepted)
	}))
	defer srv.Close()
	tel, err := New(Options{
		Version: "1.2.3-beta.4",
		DataDir: t.TempDir(),
		Getenv: func(k string) string {
			if k == "NEOANALYTICS_ENDPOINT" {
				return srv.URL
			}
			return ""
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	if !tel.Enabled() {
		t.Fatal("telemetry should be on by default")
	}
	tel.RecordingFinished("wearable", 42*time.Minute)
	tel.RecordingFinished("something-new", time.Second)
	for _, outcome := range []string{OutcomeOK, OutcomeRetry, OutcomeFailed, OutcomeWaiting} {
		tel.Transcription("deepgram", outcome, 4*time.Second)
	}
	tel.Transcription("custom-engine", OutcomeOK, time.Minute)
	for _, class := range []string{"transcription_timeout", "ai_invalid_output", "import_failed", "other"} {
		tel.ProcessingError(class)
	}
	tel.Search(0)
	tel.Search(3)
	tel.Question(AnswerOK)
	tel.Question(AnswerNoSources)
	tel.Question(AnswerFailed)
	tel.MemoriesCreated(2, 5)
	for _, tool := range []string{"search", "list_memories", "get_memory", "list_mini_memories", "list_daily_summaries", "list_conversations", "get_conversation"} {
		tel.MCPTool(tool)
	}
	if st := tel.Client().Status(); len(st.Dropped) != 0 {
		t.Fatalf("dropped events: %v", st.Dropped)
	}
	if hits.Load() != 0 {
		t.Fatal("nothing may be sent before Start")
	}
}

func TestDisabledAndNil(t *testing.T) {
	tel, err := New(Options{Version: "1.0.0", DataDir: t.TempDir(), Getenv: func(k string) string {
		if k == "ANALYTICS_ENABLED" {
			return "false"
		}
		return ""
	}})
	if err != nil {
		t.Fatal(err)
	}
	if tel.Enabled() || tel.InjectScript("<head></head>") != "<head></head>" {
		t.Fatal("ANALYTICS_ENABLED=false must turn reporting off")
	}
	var none *Telemetry
	none.Search(1)
	none.Step(StepFirstSearch)
	none.RecordingFinished("browser", time.Minute)
	if none.Enabled() || none.InjectScript("<head></head>") != "<head></head>" {
		t.Fatal("nil telemetry must do nothing")
	}
}

func TestChannel(t *testing.T) {
	for v, want := range map[string]string{"0.2.2-beta.9": "beta", "1.4.0": "stable", "": "dev", "0.0.0-dev": "dev"} {
		if got := Channel(v); got != want {
			t.Errorf("Channel(%q)=%q want %q", v, got, want)
		}
	}
}
