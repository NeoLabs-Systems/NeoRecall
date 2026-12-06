package worker

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/ai"
	"github.com/NeoLabs-Systems/neorecall/internal/backup"
	"github.com/NeoLabs-Systems/neorecall/internal/cloud"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	nctx "github.com/NeoLabs-Systems/neorecall/internal/context"
	"github.com/NeoLabs-Systems/neorecall/internal/conversations"
	"github.com/NeoLabs-Systems/neorecall/internal/embeddings"
	"github.com/NeoLabs-Systems/neorecall/internal/ingest"
	"github.com/NeoLabs-Systems/neorecall/internal/jobs"
	"github.com/NeoLabs-Systems/neorecall/internal/memories"
	"github.com/NeoLabs-Systems/neorecall/internal/processing"
	"github.com/NeoLabs-Systems/neorecall/internal/providers"
	"github.com/NeoLabs-Systems/neorecall/internal/settings"
	"github.com/NeoLabs-Systems/neorecall/internal/speakers"
	"github.com/NeoLabs-Systems/neorecall/internal/telemetry"
	"github.com/NeoLabs-Systems/neorecall/internal/timeutil"
	"github.com/NeoLabs-Systems/neorecall/internal/transcription"
	"github.com/NeoLabs-Systems/neorecall/internal/usage"
	"github.com/google/uuid"
)

type codedErr struct {
	code      string
	msg       string
	retryable bool
}

func (e *codedErr) Error() string { return e.msg }

type Runner struct {
	DB             *dbx.DB
	Cfg            func() config.Config
	MasterKey      func() ([]byte, error)
	Jobs           *jobs.Service
	Providers      *providers.Service
	Proc           *processing.Service
	Settings       *settings.Service
	Usage          *usage.Service
	Speakers       *speakers.Service
	Embeddings     *embeddings.Service
	Context        *nctx.Service
	Insights       *conversations.InsightService
	Memories       *memories.Service
	Consolidations *memories.ConsolidationService
	Imports        *ingest.ImportService
	TempAudio      *ingest.TempAudio
	Backups        *backup.Service
	Cloud          *cloud.Service
	LocalAnalyzer  *transcription.LocalAnalyzer
	Telemetry      *telemetry.Telemetry
	Log            *slog.Logger

	// Optional hook in unit tests.
	TestTranscribeFn func(ctx context.Context, chunkID, plainAudioPath, layout string, vocab []string, vocabCorr bool) ([]transcription.Segment, error)
}

func (r *Runner) cfg() config.Config {
	if r.Cfg != nil {
		return r.Cfg()
	}
	return config.Config{}
}

func (r *Runner) isInferenceReady(ctx context.Context) bool {
	if r.TestTranscribeFn != nil {
		return true
	}
	if r.Providers == nil {
		return false
	}
	p, err := r.Providers.TranscriptionProvider(ctx)
	return err == nil && p != nil && p.Ready()
}

func (r *Runner) writeHeartbeat(ctx context.Context, workerID, jobID, state string) {
	host, _ := os.Hostname()
	var jNull any
	if jobID != "" {
		jNull = jobID
	}
	now := timeutil.NowISO()
	_, _ = r.DB.W.ExecContext(ctx, `INSERT INTO worker_heartbeats (worker_id, host, role, process_id, model_state, current_job_id, started_at, heartbeat_at)
		VALUES (?, ?, 'processor', ?, ?, ?, ?, ?)
		ON CONFLICT(worker_id) DO UPDATE SET model_state=excluded.model_state, current_job_id=excluded.current_job_id,
			process_id=excluded.process_id, heartbeat_at=excluded.heartbeat_at`,
		workerID, host, os.Getpid(), state, jNull, now, now)
}

// RunOnce processes at most one job and returns whether work was claimed (useful for deterministic tests and draining).
func (r *Runner) RunOnce(ctx context.Context, workerID string) (bool, error) {
	canTranscribe := r.isInferenceReady(ctx)
	j, err := r.Jobs.ClaimNext(ctx, workerID, r.cfg().JobLeaseMs, canTranscribe)
	if err != nil {
		return false, err
	}
	if j == nil {
		return false, nil
	}
	stopLease := make(chan struct{})
	var wg sync.WaitGroup
	wg.Add(1)
	go func() {
		defer wg.Done()
		iv := time.Duration(max(5_000, r.cfg().WorkerLeaseRenewMs)) * time.Millisecond
		t := time.NewTicker(iv)
		defer t.Stop()
		for {
			select {
			case <-stopLease:
				return
			case <-t.C:
				_, _ = r.DB.W.ExecContext(ctx, `UPDATE jobs SET lease_expires_at=?, updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now')
					WHERE id=? AND lease_owner=? AND status='leased'`,
					timeutil.FormatISO(timeutil.AddMillis(time.Now().UTC(), r.cfg().JobLeaseMs)), j.ID, workerID)
			}
		}
	}()

	started := time.Now()
	err = r.handleJob(ctx, j)
	close(stopLease)
	wg.Wait()
	took := time.Since(started)

	if err == nil {
		_ = r.Jobs.Complete(ctx, j.ID, workerID)
		r.reportJob(ctx, j, telemetry.OutcomeOK, took, nil)
		return true, nil
	}

	var ule *usage.LimitExceededError
	if errors.As(err, &ule) {
		r.Jobs.Defer(ctx, j.ID, workerID, ule.RetryAt, "USAGE_LIMIT_EXCEEDED", "Waiting for the account usage window to open.")
		r.reportJob(ctx, j, telemetry.OutcomeWaiting, took, nil)
		return true, nil
	}

	code, msg, retryable := classifyJobError(err)
	var pe *transcription.ProviderError
	if j.Type == "transcribe_chunk" && errors.As(err, &pe) && pe.NeedsUserFix() {
		retryAt := timeutil.FormatISO(timeutil.AddMillis(time.Now().UTC(), r.cfg().JobRetryMaxMs))
		if r.Jobs.Defer(ctx, j.ID, workerID, retryAt, code, msg) {
			r.markChunkFailure(ctx, j, code, msg, true)
		}
		r.reportJob(ctx, j, telemetry.OutcomeWaiting, took, err)
		return true, nil
	}
	willRetry, failErr := r.Jobs.Fail(ctx, j.ID, workerID, code, msg, retryable)
	outcome := telemetry.OutcomeFailed
	if willRetry {
		outcome = telemetry.OutcomeRetry
	}
	r.reportJob(ctx, j, outcome, took, err)
	if failErr != nil {
		// The job still holds its place in the queue, so its audio must too.
		return true, failErr
	}
	r.markChunkFailure(ctx, j, code, msg, willRetry)
	return true, nil
}

// reportJob counts a finished job attempt for NeoAnalytics: transcription jobs by
// engine, outcome and time, memories created, and failures by error class.
func (r *Runner) reportJob(ctx context.Context, j *jobs.Job, outcome string, took time.Duration, err error) {
	if !r.Telemetry.Enabled() {
		return
	}
	switch j.Type {
	case "transcribe_chunk":
		engine := ""
		if r.Providers != nil {
			engine = r.Providers.ResolveWorkload(ctx, "transcription").Provider
		}
		r.Telemetry.Transcription(engine, outcome, took)
	case "consolidate_memories":
		if err == nil {
			var mems, minis int
			if r.DB.R.QueryRowContext(ctx, `SELECT COALESCE(memory_count,0), COALESCE(mini_memory_count,0)
				FROM consolidation_runs WHERE id=? AND user_id=? AND state='succeeded'`, consolidationRunID(j), j.UserID).Scan(&mems, &minis) == nil {
				r.Telemetry.MemoriesCreated(mems, minis)
			}
		}
	}
	if err != nil {
		r.Telemetry.ProcessingError(errorClass(j.Type, err))
	}
}

func consolidationRunID(j *jobs.Job) string {
	var p struct {
		RunID string `json:"runId"`
	}
	_ = json.Unmarshal([]byte(j.PayloadJSON), &p)
	if p.RunID == "" {
		return j.ResourceID
	}
	return p.RunID
}

// errorClass maps a job error onto the closed list of classes in neoanalytics.yaml.
func errorClass(jobType string, err error) string {
	var pe *transcription.ProviderError
	if errors.As(err, &pe) {
		switch pe.Code {
		case "TRANSCRIPTION_TIMEOUT":
			return "transcription_timeout"
		case "TRANSCRIPTION_HTTP_ERROR":
			return "transcription_http"
		case "TRANSCRIPTION_NOT_CONFIGURED", "TRANSCRIPTION_PROVIDER_NOT_CONFIGURED":
			return "transcription_not_configured"
		case "TRANSCRIPTION_PROVIDER_ERROR":
			return "transcription_provider"
		}
		return "transcription_other"
	}
	var ae *ai.AIError
	if errors.As(err, &ae) {
		switch {
		case ae.Code == "AI_TIMEOUT":
			return "ai_timeout"
		case ae.Code == "AI_HTTP_ERROR" || ae.Code == "AI_REQUEST_FAILED":
			return "ai_http"
		case ae.Code == "AI_PROVIDER_ERROR" || ae.Code == "AI_EMPTY_RESPONSE":
			return "ai_provider"
		case ae.Code == "AI_CONTEXT_EXCEEDED":
			return "ai_context_exceeded"
		case ae.Code == "AI_NOT_CONFIGURED" || ae.Code == "AI_MODEL_NOT_CONFIGURED":
			return "ai_not_configured"
		case ai.ValidationFailureCodes[ae.Code]:
			return "ai_invalid_output"
		}
		return "ai_other"
	}
	var ce *codedErr
	if errors.As(err, &ce) {
		switch {
		case ce.code == "AUDIO_REUPLOAD_REQUIRED":
			return "audio_missing"
		case strings.HasPrefix(ce.code, "IMPORT_"):
			return "import_failed"
		}
	}
	switch jobType {
	case "transcribe_chunk":
		return "transcription_other"
	case "process_import":
		return "import_failed"
	}
	return "other"
}

func (r *Runner) Start(ctx context.Context) {
	c := r.cfg()
	host, _ := os.Hostname()
	workerID := fmt.Sprintf("%s-%d-%s", host, os.Getpid(), uuid.NewString()[:8])
	r.writeHeartbeat(ctx, workerID, "", "starting")
	defer func() {
		_, _ = r.DB.W.ExecContext(context.Background(), `DELETE FROM worker_heartbeats WHERE worker_id=?`, workerID)
	}()

	hbStop := make(chan struct{})
	go func() {
		iv := time.Duration(max(2_000, c.WorkerHeartbeatMs)) * time.Millisecond
		t := time.NewTicker(iv)
		defer t.Stop()
		for {
			select {
			case <-hbStop:
				return
			case <-t.C:
				st := "not_ready"
				if r.isInferenceReady(ctx) {
					st = "ready"
				}
				r.writeHeartbeat(ctx, workerID, "", st)
			}
		}
	}()
	defer close(hbStop)

	pollWait := time.Duration(max(200, c.WorkerIdlePollMs)) * time.Millisecond
	for {
		if ctx.Err() != nil {
			return
		}
		didWork, err := r.RunOnce(ctx, workerID)
		if err != nil && r.Log != nil {
			r.Log.Warn("Worker poll failed", "error", err)
		}
		if didWork {
			continue
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(pollWait):
		}
	}
}

func classifyJobError(err error) (code, msg string, retryable bool) {
	msg = err.Error()
	code = "JOB_FAILED"
	retryable = true
	var ce *codedErr
	if errors.As(err, &ce) {
		return ce.code, ce.msg, ce.retryable
	}
	var pe *transcription.ProviderError
	if errors.As(err, &pe) {
		return pe.Code, pe.Message, !pe.Permanent
	}
	var ae *ai.AIError
	if errors.As(err, &ae) && ae.Code != "" {
		return ae.Code, ae.Message, ai.TransientAICodes[ae.Code]
	}
	return code, msg, retryable
}

func (r *Runner) markChunkFailure(ctx context.Context, j *jobs.Job, code, msg string, willRetry bool) {
	if j.Type != "transcribe_chunk" {
		return
	}
	if len(msg) > 500 {
		msg = msg[:500]
	}
	var state, srcID, uid, sTP string
	rows, err := r.DB.R.QueryContext(ctx, `SELECT state, source_id, user_id, COALESCE(temporary_path,'') FROM audio_chunks WHERE id=?`, j.ResourceID)
	if err != nil {
		return
	}
	if !rows.Next() {
		rows.Close()
		return
	}
	_ = rows.Scan(&state, &srcID, &uid, &sTP)
	rows.Close()
	hasTP := sTP != ""
	if state == "persisted_cleanup_pending" {
		return
	}
	if willRetry {
		_, _ = r.DB.W.ExecContext(ctx, `UPDATE audio_chunks SET state='retryable_failed', error_code=?, error_message=?,
			updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=?`, code, msg, j.ResourceID)
		return
	}
	var srcKind string
	_ = r.DB.R.QueryRowContext(ctx, `SELECT kind FROM recording_sources WHERE id=?`, srcID).Scan(&srcKind)
	if srcKind == "import" {
		exp := timeutil.FormatISO(timeutil.AddMillis(time.Now().UTC(), int64(max(1, r.cfg().ImportFailedTTLHours))*60*60_000))
		_, _ = r.DB.W.ExecContext(ctx, `UPDATE audio_chunks SET state='retryable_failed', error_code=?, error_message=?,
			updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=?`, code, msg, j.ResourceID)
		_, _ = r.DB.W.ExecContext(ctx, `UPDATE imports SET state='failed', error_code=?, expires_at=?,
			updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE user_id=?
			AND id=(SELECT substr(client_uuid, 15) FROM recording_sources WHERE id=?)`, code, exp, uid, srcID)
		return
	}
	if hasTP {
		if err := ingest.UnlinkStrict(sTP); err != nil {
			_, _ = r.DB.W.ExecContext(ctx, `UPDATE audio_chunks SET state='retryable_failed', error_code='AUDIO_CLEANUP_FAILED', error_message=?,
				updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=?`, err.Error(), j.ResourceID)
			_, _ = r.Jobs.Enqueue(ctx, jobs.EnqueueInput{
				UserID: uid, ResourceType: "audio_chunk", ResourceID: j.ResourceID,
				Type: "cleanup_chunk_audio", Priority: 110,
			})
			return
		}
	}
	_, _ = r.DB.W.ExecContext(ctx, `UPDATE audio_chunks SET state='reupload_required', temporary_path=NULL,
		error_code=?, error_message=?, updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=?`, code, msg, j.ResourceID)
}

func sha256JSON(v any) string {
	b, _ := json.Marshal(v)
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:])
}
