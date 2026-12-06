package app

import (
	"context"

	sdk "github.com/NeoLabs-Systems/neolabs-go/telemetry"
	"github.com/NeoLabs-Systems/neorecall/internal/telemetry"
)

// registerTelemetry adds NeoRecall's hourly snapshots. They carry bands and
// closed values only (see neoanalytics.yaml).
func (a *App) registerTelemetry() {
	tel := a.Telemetry
	if !tel.Enabled() {
		return
	}
	tel.Snapshot(telemetry.EventLibrary, func(ctx context.Context) (sdk.Props, bool) {
		var hours float64
		var conversations, memories, users int
		var hardware bool
		r := a.DB.R
		// Session wall-clock time, so a recording with several sources counts once.
		if err := r.QueryRowContext(ctx, `SELECT COALESCE(SUM((julianday(corrected_ended_at) - julianday(corrected_started_at)) * 24), 0)
			FROM recording_sessions WHERE corrected_ended_at IS NOT NULL AND corrected_ended_at > corrected_started_at`).Scan(&hours); err != nil {
			return nil, false
		}
		_ = r.QueryRowContext(ctx, `SELECT COUNT(*) FROM conversations`).Scan(&conversations)
		_ = r.QueryRowContext(ctx, `SELECT COUNT(*) FROM memories`).Scan(&memories)
		_ = r.QueryRowContext(ctx, `SELECT COUNT(*) FROM users WHERE disabled_at IS NULL`).Scan(&users)
		_ = r.QueryRowContext(ctx, `SELECT EXISTS(SELECT 1 FROM devices WHERE kind IN ('wearable','appliance') AND revoked_at IS NULL)`).Scan(&hardware)
		return sdk.Props{
			"recorded_hours":  sdk.Band(hours, 1, 10, 50, 100, 500, 1000, 5000),
			"conversations":   sdk.CountBand(conversations),
			"memories":        sdk.CountBand(memories),
			"users":           sdk.CountBand(users),
			"hardware_device": boolProp(hardware),
		}, true
	})
	tel.Snapshot(telemetry.EventSetup, func(ctx context.Context) (sdk.Props, bool) {
		stt, llm := "none", "none"
		if a.Status.TranscriptionReadyFn != nil && a.Status.TranscriptionReadyFn(ctx) {
			stt = telemetry.TranscriptionEngine(a.Providers.ResolveWorkload(ctx, "transcription").Provider)
		}
		if a.AI.Ready(ctx) {
			llm = telemetry.AIEngine(a.Providers.ResolveWorkload(ctx, "llm").Provider)
		}
		return sdk.Props{
			"transcription_engine":   stt,
			"ai_engine":              llm,
			"speaker_identification": boolProp(a.LocalAnalyzer.Available()),
		}, true
	})
}

// BackfillOnboarding records onboarding steps an existing installation already
// passed before it reported to NeoAnalytics. Each step is still sent only once.
func (a *App) BackfillOnboarding(ctx context.Context) {
	tel := a.Telemetry
	if !tel.Enabled() {
		return
	}
	exists := func(query string) bool {
		var ok bool
		return a.DB.R.QueryRowContext(ctx, query).Scan(&ok) == nil && ok
	}
	if exists(`SELECT EXISTS(SELECT 1 FROM users WHERE role='admin')`) {
		tel.Step(telemetry.StepAdminCreated)
	}
	if exists(`SELECT EXISTS(SELECT 1 FROM recording_sessions WHERE status <> 'active')`) {
		tel.Step(telemetry.StepFirstRecording)
	}
	if exists(`SELECT EXISTS(SELECT 1 FROM transcript_segments)`) {
		tel.Step(telemetry.StepFirstTranscript)
	}
}

func boolProp(v bool) string {
	if v {
		return "true"
	}
	return "false"
}
