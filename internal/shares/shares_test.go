package shares_test

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/auth"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/schema"
	"github.com/NeoLabs-Systems/neorecall/internal/shares"
)

const (
	uid    = "00000000-0000-0000-0000-0000000000a1"
	other  = "00000000-0000-0000-0000-0000000000a2"
	convID = "00000000-0000-0000-0000-0000000000a6"
	seg1   = "00000000-0000-0000-0000-0000000000b1"
	seg2   = "00000000-0000-0000-0000-0000000000b2"
	seg3   = "00000000-0000-0000-0000-0000000000b3"
)

type fixture struct {
	t     *testing.T
	ctx   context.Context
	db    *dbx.DB
	svc   *shares.Service
	mux   *http.ServeMux
	token string
	now   time.Time
}

func setup(t *testing.T) *fixture {
	t.Helper()
	ctx := context.Background()
	home := t.TempDir()
	cfg, err := config.Load(func(k string) string {
		if k == "NEORECALL_HOME" {
			return home
		}
		return ""
	}, home, home)
	if err != nil {
		t.Fatal(err)
	}
	_ = cfg.Paths.Ensure()
	db, err := dbx.Open(ctx, cfg.Paths.Database, dbx.Options{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	if err := schema.Ensure(ctx, db.W); err != nil {
		t.Fatal(err)
	}
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := db.W.ExecContext(ctx, q, args...); err != nil {
			t.Fatalf("exec %q: %v", q, err)
		}
	}
	devID, sessID, srcID, chkID := "00000000-0000-0000-0000-0000000000a3", "00000000-0000-0000-0000-0000000000a4", "00000000-0000-0000-0000-0000000000a5", "00000000-0000-0000-0000-0000000000a7"
	exec(`INSERT INTO users (id, username, email, password_hash, role) VALUES (?, 'sharer', 's@x.io', 'h', 'user')`, uid)
	exec(`INSERT INTO users (id, username, email, password_hash, role) VALUES (?, 'someone', 'o@x.io', 'h', 'user')`, other)
	exec(`INSERT INTO devices (id, user_id, client_uuid, name, platform, kind) VALUES (?, ?, 'dev-cu', 'D', 'ios', 'mobile')`, devID, uid)
	exec(`INSERT INTO recording_sessions (id, user_id, device_id, client_uuid, device_started_at, corrected_started_at, timezone, consent_attested_at, status)
		VALUES (?, ?, ?, 'cu', '2026-04-01T10:00:00.000Z', '2026-04-01T10:00:00.000Z', 'UTC', '2026-04-01T10:00:00.000Z', 'ended')`, sessID, uid, devID)
	exec(`INSERT INTO recording_sources (id, session_id, client_uuid, kind, channel_layout, sample_rate, sample_format)
		VALUES (?, ?, 'src-cu', 'microphone', 'mono', 16000, 'pcm_s16le')`, srcID, sessID)
	exec(`INSERT INTO audio_chunks (id, user_id, session_id, source_id, sequence, idempotency_key, sha256, byte_size, container, codec, channel_layout, device_started_at, monotonic_offset_ms, duration_ms, state)
		VALUES (?, ?, ?, ?, 0, 'ik0', '0000000000000000000000000000000000000000000000000000000000000000', 100, 'wav', 'pcm', 'mono', '2026-04-01T10:00:00.000Z', 0, 300000, 'transcribed')`, chkID, uid, sessID, srcID)
	exec(`INSERT INTO conversations (id, user_id, started_at, ended_at, state, boundary_method, boundary_version, title_en, summary_en, topics_json)
		VALUES (?, ?, '2026-04-01T10:00:00.000Z', '2026-04-01T10:05:00.000Z', 'consolidated', 'time-gap', '1', 'Beta <sync>', 'Agreed on beta milestones.', '["Beta","beta","Launch"]')`, convID, uid)
	for i, seg := range []struct{ id, text string }{{seg1, "We ship on Friday."}, {seg2, "I will write the notes."}, {seg3, "Private remark."}} {
		exec(`INSERT INTO transcript_segments (public_id, user_id, chunk_id, conversation_id, source_component, started_at, ended_at, chunk_start_ms, chunk_end_ms, text)
			VALUES (?, ?, ?, ?, 'stt', ?, ?, ?, ?, ?)`, seg.id, uid, chkID, convID,
			"2026-04-01T10:0"+string(rune('1'+i))+":00.000Z", "2026-04-01T10:0"+string(rune('1'+i))+":30.000Z", i*1000, i*1000+900, seg.text)
	}
	exec(`INSERT INTO consolidation_runs (id, user_id, state, reserved_at) VALUES ('run-1', ?, 'succeeded', '2026-04-01T11:00:00.000Z')`, uid)
	exec(`INSERT INTO memories (public_id, user_id, type, title_en, summary_en, importance, started_at, ended_at, consolidation_run_id)
		VALUES ('mem-1', ?, 'meeting', 'Beta', 'S', 5, '2026-04-01T10:00:00.000Z', '2026-04-01T10:05:00.000Z', 'run-1')`, uid)
	exec(`INSERT INTO mini_memories (public_id, user_id, memory_id, kind, text_en, importance, confidence, status)
		VALUES ('mm-1', ?, (SELECT id FROM memories WHERE public_id='mem-1'), 'task', 'Write release notes', 5, 0.9, 'open')`, uid)
	exec(`INSERT INTO mini_memory_sources (mini_memory_id, segment_id)
		VALUES ((SELECT id FROM mini_memories WHERE public_id='mm-1'), (SELECT id FROM transcript_segments WHERE public_id=?))`, seg2)

	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	cfgFn := func() config.Config { return cfg }
	f := &fixture{t: t, ctx: ctx, db: db, now: time.Date(2026, 4, 2, 12, 0, 0, 0, time.UTC)}
	f.svc = &shares.Service{DB: db, Cfg: cfgFn, Log: log, Now: func() time.Time { return f.now }}
	authSvc := &auth.Service{DB: db, Cfg: cfgFn}
	key, err := authSvc.CreateAPIKey(ctx, uid, "share-key", []string{"recordings:read", "recordings:write"}, nil)
	if err != nil {
		t.Fatal(err)
	}
	f.token = key.Token
	f.mux = http.NewServeMux()
	(&shares.Routes{Svc: f.svc, Auth: &auth.Authenticator{Service: authSvc, Log: log}, Log: log}).Mount(f.mux)
	return f
}

func (f *fixture) api(method, path, body string) *httptest.ResponseRecorder {
	f.t.Helper()
	req := httptest.NewRequest(method, path, bytes.NewBufferString(body))
	req.Header.Set("Authorization", "Bearer "+f.token)
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	f.mux.ServeHTTP(rec, req)
	return rec
}

func (f *fixture) visit(path, code string) *httptest.ResponseRecorder {
	f.t.Helper()
	var req *http.Request
	if code == "" {
		req = httptest.NewRequest(http.MethodGet, path, nil)
	} else {
		req = httptest.NewRequest(http.MethodPost, path, strings.NewReader(url.Values{"code": {code}}.Encode()))
		req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	}
	req.RemoteAddr = "203.0.113.9:1234"
	rec := httptest.NewRecorder()
	f.mux.ServeHTTP(rec, req)
	return rec
}

func (f *fixture) create(body string) shares.Link {
	f.t.Helper()
	rec := f.api(http.MethodPost, "/api/v1/conversations/"+convID+"/shares", body)
	if rec.Code != http.StatusCreated {
		f.t.Fatalf("create: status=%d body=%s", rec.Code, rec.Body.String())
	}
	var l shares.Link
	if err := json.Unmarshal(rec.Body.Bytes(), &l); err != nil {
		f.t.Fatal(err)
	}
	return l
}

func TestSharedLinkShowsOnlyWhatWasPicked(t *testing.T) {
	f := setup(t)
	l := f.create(`{"includeSummary":true,"includeTasks":true,"segmentIds":["` + seg2 + `","` + seg1 + `"],"expiresInHours":168}`)
	if !l.Active || l.Code != nil || l.Parts.Lines != 2 || l.Parts.Tasks != 1 || !l.Parts.Summary {
		t.Fatalf("unexpected link %+v", l)
	}
	if !strings.HasPrefix(l.Path, "/s/") || len(l.Path) < 20 {
		t.Fatalf("unexpected path %q", l.Path)
	}

	rec := f.visit(l.Path, "")
	if rec.Code != http.StatusOK {
		t.Fatalf("visit status=%d", rec.Code)
	}
	page := rec.Body.String()
	for _, want := range []string{"Beta &lt;sync&gt;", "Agreed on beta milestones.", "We ship on Friday.", "I will write the notes.", "Write release notes", "Shared by sharer", "2 lines picked from a longer conversation"} {
		if !strings.Contains(page, want) {
			t.Errorf("page is missing %q", want)
		}
	}
	if strings.Contains(page, "Private remark.") {
		t.Error("page shows a line that was not picked")
	}
	if strings.Count(page, `class="chip"`) != 2 {
		t.Errorf("expected topics without duplicates, page: %s", page)
	}
	if csp := rec.Header().Get("Content-Security-Policy"); !strings.Contains(csp, "default-src 'none'") {
		t.Errorf("missing strict CSP: %q", csp)
	}
	if rec.Header().Get("X-Robots-Tag") == "" {
		t.Error("shared page must not be indexed")
	}

	// Later edits never change what the link shows.
	if _, err := f.db.W.ExecContext(f.ctx, `UPDATE conversations SET summary_en='Changed later' WHERE id=?`, convID); err != nil {
		t.Fatal(err)
	}
	if page := f.visit(l.Path, "").Body.String(); strings.Contains(page, "Changed later") {
		t.Error("link picked up a later edit")
	}

	list := f.api(http.MethodGet, "/api/v1/shares", "")
	var listed struct{ Items []shares.Link }
	_ = json.Unmarshal(list.Body.Bytes(), &listed)
	if len(listed.Items) != 1 || listed.Items[0].ViewCount != 2 {
		t.Fatalf("expected one link with two views, got %+v", listed.Items)
	}
}

func TestHideNamesAndOwnership(t *testing.T) {
	f := setup(t)
	l := f.create(`{"segmentIds":["` + seg1 + `"],"hideNames":true}`)
	page := f.visit(l.Path, "").Body.String()
	if strings.Contains(page, "sharer") {
		t.Error("hidden names still show the sharer")
	}
	if !strings.Contains(page, "Speaker 1") {
		t.Error("expected anonymous speaker label")
	}

	// Lines from elsewhere are refused rather than silently dropped.
	rec := f.api(http.MethodPost, "/api/v1/conversations/"+convID+"/shares", `{"segmentIds":["not-a-line"]}`)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for a foreign line, got %d", rec.Code)
	}
	// Nothing picked is refused.
	if rec := f.api(http.MethodPost, "/api/v1/conversations/"+convID+"/shares", `{}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for an empty share, got %d", rec.Code)
	}
	// Another account cannot share or stop this moment's links.
	if _, err := f.svc.Create(f.ctx, other, shares.Target{ConversationID: convID}, shares.CreateInput{IncludeSummary: true}); err == nil {
		t.Fatal("another account shared someone else's moment")
	}
	if err := f.svc.Revoke(f.ctx, other, l.ID); err == nil {
		t.Fatal("another account stopped someone else's link")
	}
}

func TestExpiryRevokeAndDelete(t *testing.T) {
	f := setup(t)
	l := f.create(`{"includeSummary":true,"expiresInHours":24}`)
	if rec := f.visit(l.Path, ""); rec.Code != http.StatusOK {
		t.Fatalf("fresh link status=%d", rec.Code)
	}
	f.now = f.now.Add(25 * time.Hour)
	if rec := f.visit(l.Path, ""); rec.Code != http.StatusNotFound || !strings.Contains(rec.Body.String(), "isn’t available anymore") {
		t.Fatalf("expired link status=%d", rec.Code)
	}

	l2 := f.create(`{"includeSummary":true}`)
	if rec := f.api(http.MethodDelete, "/api/v1/shares/"+l2.ID, ""); rec.Code != http.StatusOK {
		t.Fatalf("revoke status=%d", rec.Code)
	}
	if rec := f.visit(l2.Path, ""); rec.Code != http.StatusNotFound {
		t.Fatalf("revoked link status=%d", rec.Code)
	}

	l3 := f.create(`{"includeSummary":true}`)
	if _, err := f.db.W.ExecContext(f.ctx, `DELETE FROM conversations WHERE id=?`, convID); err != nil {
		t.Fatal(err)
	}
	if rec := f.visit(l3.Path, ""); rec.Code != http.StatusNotFound {
		t.Fatalf("link of a deleted moment status=%d", rec.Code)
	}
	if rec := f.visit("/s/doesnotexist", ""); rec.Code != http.StatusNotFound {
		t.Fatalf("unknown token status=%d", rec.Code)
	}
}

func TestCodeProtectedLinkLocksAfterWrongCodes(t *testing.T) {
	f := setup(t)
	l := f.create(`{"includeSummary":true,"requireCode":true}`)
	if l.Code == nil || len(*l.Code) != 6 {
		t.Fatalf("expected a 6-digit code, got %v", l.Code)
	}
	rec := f.visit(l.Path, "")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `name="code"`) || strings.Contains(rec.Body.String(), "Agreed on beta") {
		t.Fatalf("expected the code form only, status=%d", rec.Code)
	}
	good := *l.Code
	if rec := f.visit(l.Path, good[:3]+" "+good[3:]); rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "Agreed on beta") {
		t.Fatalf("right code (with a space) refused, status=%d", rec.Code)
	}
	wrong := "000000"
	if wrong == good {
		wrong = "111111"
	}
	for i := 0; i < shares.MaxCodeAttempts-1; i++ {
		if rec := f.visit(l.Path, wrong); rec.Code != http.StatusUnauthorized {
			t.Fatalf("wrong code %d: status=%d", i, rec.Code)
		}
	}
	if rec := f.visit(l.Path, wrong); rec.Code != http.StatusForbidden {
		t.Fatalf("expected lock on the last wrong code, status=%d", rec.Code)
	}
	if rec := f.visit(l.Path, good); rec.Code != http.StatusForbidden {
		t.Fatalf("locked link opened with the right code, status=%d", rec.Code)
	}
	got, err := f.svc.Get(f.ctx, uid, l.ID)
	if err != nil || !got.Locked || got.Active {
		t.Fatalf("expected locked, inactive link: %+v err=%v", got, err)
	}
}

func TestMemorySpanningMomentsSharesTheMemory(t *testing.T) {
	f := setup(t)
	conv2 := "00000000-0000-0000-0000-0000000000c1"
	seg4 := "00000000-0000-0000-0000-0000000000c2"
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := f.db.W.ExecContext(f.ctx, q, args...); err != nil {
			t.Fatalf("exec %q: %v", q, err)
		}
	}
	exec(`INSERT INTO conversations (id, user_id, started_at, ended_at, state, boundary_method, boundary_version, title_en, summary_en)
		VALUES (?, ?, '2026-04-01T11:00:00.000Z', '2026-04-01T11:05:00.000Z', 'consolidated', 'time-gap', '1', 'Other moment', 'Other summary')`, conv2, uid)
	exec(`INSERT INTO transcript_segments (public_id, user_id, chunk_id, conversation_id, source_component, started_at, ended_at, chunk_start_ms, chunk_end_ms, text)
		VALUES (?, ?, '00000000-0000-0000-0000-0000000000a7', ?, 'stt', '2026-04-01T11:01:00.000Z', '2026-04-01T11:01:30.000Z', 5000, 5900, 'Second moment line.')`, seg4, uid, conv2)
	exec(`UPDATE memories SET title_en='Whole showcase', summary_en='The memory summary.' WHERE public_id='mem-1'`)
	exec(`INSERT INTO memory_sources (memory_id, conversation_id) SELECT id, ? FROM memories WHERE public_id='mem-1'`, convID)
	exec(`INSERT INTO memory_sources (memory_id, conversation_id) SELECT id, ? FROM memories WHERE public_id='mem-1'`, conv2)

	lines := f.api(http.MethodGet, "/api/v1/memories/mem-1/shares/lines", "")
	var listed struct{ Items []shares.ShareableLine }
	_ = json.Unmarshal(lines.Body.Bytes(), &listed)
	if lines.Code != http.StatusOK || len(listed.Items) != 4 {
		t.Fatalf("expected lines from both moments, status=%d body=%s", lines.Code, lines.Body.String())
	}

	rec := f.api(http.MethodPost, "/api/v1/memories/mem-1/shares", `{"includeSummary":true,"includeTasks":true,"segmentIds":["`+seg1+`","`+seg4+`"]}`)
	if rec.Code != http.StatusCreated {
		t.Fatalf("create: status=%d body=%s", rec.Code, rec.Body.String())
	}
	var l shares.Link
	_ = json.Unmarshal(rec.Body.Bytes(), &l)
	if l.MemoryID != "mem-1" || l.ConversationID != "" || l.Title != "Whole showcase" {
		t.Fatalf("unexpected link %+v", l)
	}
	page := f.visit(l.Path, "").Body.String()
	for _, want := range []string{"Whole showcase", "The memory summary.", "We ship on Friday.", "Second moment line.", "Write release notes"} {
		if !strings.Contains(page, want) {
			t.Errorf("page is missing %q", want)
		}
	}
	if strings.Contains(page, "Beta &lt;sync&gt;") || strings.Contains(page, "Other moment") {
		t.Error("memory link shows a single moment's title")
	}
	mine := f.api(http.MethodGet, "/api/v1/memories/mem-1/shares", "")
	var mineList struct{ Items []shares.Link }
	_ = json.Unmarshal(mine.Body.Bytes(), &mineList)
	if len(mineList.Items) != 1 {
		t.Fatalf("expected the memory's one link, got %d", len(mineList.Items))
	}
	// Lines outside the memory are refused.
	if rec := f.api(http.MethodPost, "/api/v1/memories/mem-1/shares", `{"segmentIds":["nope"]}`); rec.Code != http.StatusBadRequest {
		t.Fatalf("expected 400, got %d", rec.Code)
	}
}
