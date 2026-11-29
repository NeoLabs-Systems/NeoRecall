// Package telemetry wires NeoRecall to NeoAnalytics through the shared NeoLabs
// telemetry client. It holds the app's event vocabulary (see neoanalytics.yaml in
// the repository root) as typed methods, so call sites cannot send a value the
// manifest does not declare.
//
// A nil *Telemetry is valid and does nothing, so services work without it in
// tests.
package telemetry

import (
	"context"
	"log/slog"
	"net/http"
	"strings"
	"time"

	sdk "github.com/NeoLabs-Systems/neolabs-go/telemetry"
	"github.com/NeoLabs-Systems/neorecall"
)

// Key is NeoRecall's public NeoAnalytics write key.
const Key = "nd_pub_ce26e925ad00cbe0578eeb9fcb791538"

// Event names declared in neoanalytics.yaml.
const (
	EventRecordings       = "recordings"
	EventTranscriptions   = "transcriptions"
	EventProcessingErrors = "processing_errors"
	EventSearches         = "searches"
	EventQuestions        = "questions"
	EventMemories         = "memories"
	EventMCPTools         = "mcp_tools"
	EventLibrary          = "library"
	EventSetup            = "setup"
	EventOnboarding       = "onboarding"
)

// Onboarding steps.
const (
	StepAdminCreated    = "admin_created"
	StepFirstRecording  = "first_recording"
	StepFirstTranscript = "first_transcript"
	StepFirstSearch     = "first_search"
	StepFirstQuestion   = "first_question"
)

// Transcription job outcomes.
const (
	OutcomeOK      = "ok"
	OutcomeRetry   = "retry"
	OutcomeFailed  = "failed"
	OutcomeWaiting = "waiting"
)

// Question outcomes.
const (
	AnswerOK        = "answered"
	AnswerNoSources = "no_sources"
	AnswerFailed    = "failed"
)

// Telemetry is NeoRecall's NeoAnalytics client.
type Telemetry struct {
	c *sdk.Client
}

// Options configures New.
type Options struct {
	Version string
	DataDir string
	Getenv  func(string) string
	Logger  *slog.Logger
}

// New creates the client from the embedded manifest. Reporting stays off when
// ANALYTICS_ENABLED is false/0/off/no.
func New(o Options) (*Telemetry, error) {
	c, err := sdk.New(sdk.Config{
		Manifest:  neorecall.NeoAnalyticsManifest,
		Version:   o.Version,
		Channel:   Channel(o.Version),
		Key:       Key,
		DataDir:   o.DataDir,
		Getenv:    o.Getenv,
		Logger:    o.Logger,
		StartedAt: time.Now(),
	})
	return &Telemetry{c: c}, err
}

// Channel derives the release channel from the build version.
func Channel(version string) string {
	v := strings.ToLower(version)
	switch {
	case strings.Contains(v, "-beta"):
		return "beta"
	case v == "" || strings.Contains(v, "dev"):
		return "dev"
	}
	return "stable"
}

// Client is the shared NeoLabs telemetry client (nil when t is nil).
func (t *Telemetry) Client() *sdk.Client { return t.client() }

func (t *Telemetry) client() *sdk.Client {
	if t == nil {
		return nil
	}
	return t.c
}

// Handler serves the browser script and the relay for the app's own clients.
func (t *Telemetry) Handler() http.Handler { return t.client().Handler() }

// InjectScript adds the browser script to an HTML page when reporting is on.
func (t *Telemetry) InjectScript(page string) string { return t.client().InjectScript(page) }

// APIUsage counts API requests under prefix by feature group.
func (t *Telemetry) APIUsage(prefix string) func(http.Handler) http.Handler {
	return t.client().APIUsage(prefix)
}

// StatusHandler shows what is sent (GET) and resets the installation id (POST).
func (t *Telemetry) StatusHandler() http.Handler { return t.client().StatusHandler() }

// Start begins reporting until ctx ends.
func (t *Telemetry) Start(ctx context.Context) {
	if c := t.client(); c != nil {
		c.Start(ctx)
	}
}

// Enabled reports whether anything is sent.
func (t *Telemetry) Enabled() bool { return t.client().Enabled() }

// Step records an onboarding step (once per installation).
func (t *Telemetry) Step(step string) { t.client().Step(EventOnboarding, step) }

// Snapshot registers an hourly snapshot.
func (t *Telemetry) Snapshot(name string, fn sdk.SnapshotFunc) { t.client().Snapshot(name, fn) }

var deviceKinds = map[string]bool{"browser": true, "desktop": true, "mobile": true, "wearable": true, "appliance": true, "import": true}

// RecordingFinished counts one finished recording or import.
func (t *Telemetry) RecordingFinished(deviceKind string, length time.Duration) {
	if !deviceKinds[deviceKind] {
		deviceKind = "unknown"
	}
	t.client().Count(EventRecordings, sdk.Props{"device": deviceKind, "length": LengthBand(length)}, 1)
	t.Step(StepFirstRecording)
}

// LengthBand is the recording length band declared in the manifest.
func LengthBand(d time.Duration) string {
	switch m := d.Minutes(); {
	case m < 1:
		return "<1m"
	case m < 5:
		return "1-5m"
	case m < 15:
		return "5-15m"
	case m < 30:
		return "15-30m"
	case m < 60:
		return "30-60m"
	case m < 120:
		return "1-2h"
	case m < 240:
		return "2-4h"
	}
	return "4h+"
}

var transcriptionEngines = map[string]bool{"openai": true, "groq": true, "deepgram": true, "assemblyai": true, "openai-compatible": true, "neorouter": true}

// TranscriptionEngine maps a transcription provider id onto the manifest's list.
func TranscriptionEngine(provider string) string {
	if transcriptionEngines[provider] {
		return provider
	}
	return "other"
}

var aiEngines = map[string]bool{"openai": true, "anthropic": true, "google": true, "groq": true, "mistral": true, "xai": true, "deepseek": true, "openrouter": true, "together": true, "openai_compatible": true, "neorouter": true}

// AIEngine maps a language model provider id onto the manifest's list.
func AIEngine(provider string) string {
	if aiEngines[provider] {
		return provider
	}
	return "other"
}

// Transcription counts one finished transcription job attempt.
func (t *Telemetry) Transcription(engine, outcome string, took time.Duration) {
	t.client().Count(EventTranscriptions, sdk.Props{
		"engine":   TranscriptionEngine(engine),
		"outcome":  outcome,
		"duration": sdk.DurationBand(took),
	}, 1)
	if outcome == OutcomeOK {
		t.Step(StepFirstTranscript)
	}
}

// ProcessingError counts one failed background job by class.
func (t *Telemetry) ProcessingError(class string) {
	t.client().Error(EventProcessingErrors, class)
}

// Search counts one search.
func (t *Telemetry) Search(results int) {
	v := "none"
	if results > 0 {
		v = "some"
	}
	t.client().Count(EventSearches, sdk.Props{"results": v}, 1)
	t.Step(StepFirstSearch)
}

// Question counts one answered (or failed) question.
func (t *Telemetry) Question(outcome string) {
	t.client().Count(EventQuestions, sdk.Props{"outcome": outcome}, 1)
	if outcome != AnswerFailed {
		t.Step(StepFirstQuestion)
	}
}

// MemoriesCreated counts memories and mini memories from one consolidation.
func (t *Telemetry) MemoriesCreated(memories, miniMemories int) {
	if memories > 0 {
		t.client().Count(EventMemories, sdk.Props{"type": "memory"}, int64(memories))
	}
	if miniMemories > 0 {
		t.client().Count(EventMemories, sdk.Props{"type": "mini_memory"}, int64(miniMemories))
	}
}

// MCPTool counts one MCP tool call. Unknown tools are dropped by the manifest.
func (t *Telemetry) MCPTool(name string) {
	t.client().Count(EventMCPTools, sdk.Props{"tool": name}, 1)
}
