package worker

import (
	"errors"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/telemetry/manifest"
	"github.com/NeoLabs-Systems/neorecall"
	"github.com/NeoLabs-Systems/neorecall/internal/ai"
	"github.com/NeoLabs-Systems/neorecall/internal/telemetry"
	"github.com/NeoLabs-Systems/neorecall/internal/transcription"
)

func TestErrorClassesAreDeclared(t *testing.T) {
	m, err := manifest.Parse(neorecall.NeoAnalyticsManifest)
	if err != nil {
		t.Fatal(err)
	}
	cases := []struct {
		job  string
		err  error
		want string
	}{
		{"transcribe_chunk", &transcription.ProviderError{Code: "TRANSCRIPTION_TIMEOUT"}, "transcription_timeout"},
		{"transcribe_chunk", &transcription.ProviderError{Code: "TRANSCRIPTION_HTTP_ERROR"}, "transcription_http"},
		{"transcribe_chunk", &transcription.ProviderError{Code: "TRANSCRIPTION_NOT_CONFIGURED"}, "transcription_not_configured"},
		{"transcribe_chunk", &transcription.ProviderError{Code: "TRANSCRIPTION_PROVIDER_ERROR"}, "transcription_provider"},
		{"transcribe_chunk", &transcription.ProviderError{Code: "SOMETHING_NEW"}, "transcription_other"},
		{"transcribe_chunk", &codedErr{code: "AUDIO_REUPLOAD_REQUIRED"}, "audio_missing"},
		{"transcribe_chunk", errors.New("disk full"), "transcription_other"},
		{"process_import", &codedErr{code: "IMPORT_EMPTY"}, "import_failed"},
		{"process_import", errors.New("decode"), "import_failed"},
		{"preview_conversation", &ai.AIError{Code: "AI_TIMEOUT"}, "ai_timeout"},
		{"preview_conversation", &ai.AIError{Code: "AI_HTTP_ERROR"}, "ai_http"},
		{"preview_conversation", &ai.AIError{Code: "AI_EMPTY_RESPONSE"}, "ai_provider"},
		{"preview_conversation", &ai.AIError{Code: "AI_SCHEMA_INVALID"}, "ai_invalid_output"},
		{"preview_conversation", &ai.AIError{Code: "AI_CONTEXT_EXCEEDED"}, "ai_context_exceeded"},
		{"preview_conversation", &ai.AIError{Code: "AI_NOT_CONFIGURED"}, "ai_not_configured"},
		{"preview_conversation", &ai.AIError{Code: "AI_NEW"}, "ai_other"},
		{"backup", errors.New("x"), "other"},
	}
	for _, c := range cases {
		got := errorClass(c.job, c.err)
		if got != c.want {
			t.Errorf("errorClass(%s, %v)=%q want %q", c.job, c.err, got, c.want)
		}
		if err := m.Check(manifest.KindError, telemetry.EventProcessingErrors, map[string]string{"class": got}, false); err != nil {
			t.Errorf("class %q is not declared: %v", got, err)
		}
	}
}
