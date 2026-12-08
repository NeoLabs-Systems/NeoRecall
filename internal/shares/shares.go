// Package shares turns picked parts of one moment into a link other people
// can open without an account. A link stores a copy of what was picked when
// it was made: later edits, reprocessing or new lines never widen it, and
// deleting the moment or stopping the link ends it.
package shares

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math/big"
	"net/http"
	"strings"
	"time"

	cryptorand "crypto/rand"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/ai"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/crypto"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
	"github.com/google/uuid"
)

const (
	// MaxLines caps how many transcript lines one link can carry.
	MaxLines = 200
	// MaxLinksPerUser caps live links per account.
	MaxLinksPerUser = 500
	// MaxCodeAttempts locks a coded link after this many wrong codes.
	MaxCodeAttempts = 10
	codeDigits      = 6
	tokenBytes      = 18
)

// Snapshot is what a link shows. It is written once, at creation.
type Snapshot struct {
	Title     string         `json:"title"`
	Summary   string         `json:"summary,omitempty"`
	StartedAt string         `json:"startedAt"`
	EndedAt   string         `json:"endedAt"`
	Topics    []string       `json:"topics,omitempty"`
	Tasks     []SnapshotTask `json:"tasks,omitempty"`
	Lines     []SnapshotLine `json:"lines,omitempty"`
	// TotalLines is how many lines the whole moment had, so the page can say
	// the lines were picked from a longer conversation.
	TotalLines int    `json:"totalLines"`
	SharedBy   string `json:"sharedBy,omitempty"`
}

type SnapshotTask struct {
	Kind   string  `json:"kind"`
	Text   string  `json:"text"`
	Status string  `json:"status,omitempty"`
	DueAt  *string `json:"dueAt,omitempty"`
}

type SnapshotLine struct {
	Speaker string `json:"speaker"`
	Text    string `json:"text"`
	At      string `json:"at"`
}

// CreateInput is what the owner picked.
type CreateInput struct {
	IncludeSummary bool     `json:"includeSummary"`
	IncludeTasks   bool     `json:"includeTasks"`
	SegmentIDs     []string `json:"segmentIds"`
	HideNames      bool     `json:"hideNames"`
	// ExpiresInHours is 0 for a link that works until it is stopped.
	ExpiresInHours int  `json:"expiresInHours"`
	RequireCode    bool `json:"requireCode"`
}

// Link is one shared link as its owner sees it.
type Link struct {
	ID             string  `json:"id"`
	ConversationID string  `json:"conversationId,omitempty"`
	MemoryID       string  `json:"memoryId,omitempty"`
	Title          string  `json:"title"`
	Path           string  `json:"path"`
	URL            string  `json:"url,omitempty"`
	Code           *string `json:"code,omitempty"`
	ExpiresAt      *string `json:"expiresAt"`
	RevokedAt      *string `json:"revokedAt"`
	Locked         bool    `json:"locked"`
	Active         bool    `json:"active"`
	Parts          Parts   `json:"parts"`
	ViewCount      int     `json:"viewCount"`
	LastViewedAt   *string `json:"lastViewedAt"`
	CreatedAt      string  `json:"createdAt"`
}

type Parts struct {
	Summary bool `json:"summary"`
	Tasks   int  `json:"tasks"`
	Lines   int  `json:"lines"`
}

type Service struct {
	DB  *dbx.DB
	Cfg func() config.Config
	Log *slog.Logger
	Now func() time.Time
}

func (s *Service) now() time.Time {
	if s.Now != nil {
		return s.Now().UTC()
	}
	return time.Now().UTC()
}

func stamp(t time.Time) string { return t.UTC().Format("2006-01-02T15:04:05.000Z") }

func validation(msg string) error {
	return httperr.New(http.StatusBadRequest, "VALIDATION_ERROR", msg)
}

var errNotFound = httperr.New(http.StatusNotFound, "NOT_FOUND", "Shared link not found.")

// Target is what a link is made from: one moment, or one memory, which may
// span several moments. Exactly one is set.
type Target struct {
	ConversationID string
	MemoryID       string // the memory's public id
}

// source is a resolved target: its own text plus the SQL that selects the
// transcript lines that belong to it.
type source struct {
	conversationID *string
	memoryID       *int64
	title          string
	summary        string
	startedAt      string
	endedAt        string
	topics         []string
	lineCond       string
	lineArgs       []any
}

func (s *Service) resolve(ctx context.Context, userID string, t Target) (source, error) {
	t.ConversationID = strings.TrimSpace(t.ConversationID)
	t.MemoryID = strings.TrimSpace(t.MemoryID)
	switch {
	case t.MemoryID != "":
		var src source
		var id int64
		err := s.DB.R.QueryRowContext(ctx, `SELECT id, title_en, summary_en, started_at, ended_at FROM memories
			WHERE public_id=? AND user_id=?`, t.MemoryID, userID).Scan(&id, &src.title, &src.summary, &src.startedAt, &src.endedAt)
		if errors.Is(err, sql.ErrNoRows) {
			return source{}, httperr.New(http.StatusNotFound, "NOT_FOUND", "Memory not found.")
		}
		if err != nil {
			return source{}, err
		}
		src.memoryID = &id
		rows, err := s.DB.R.QueryContext(ctx, `SELECT topic FROM memory_topics WHERE memory_id=? ORDER BY topic`, id)
		if err != nil {
			return source{}, err
		}
		var topics []string
		for rows.Next() {
			var topic string
			if rows.Scan(&topic) == nil {
				topics = append(topics, topic)
			}
		}
		rows.Close()
		src.topics = ai.UniqueTopics(topics)
		src.lineCond = `(ts.id IN (SELECT segment_id FROM memory_sources WHERE memory_id=? AND segment_id IS NOT NULL)
			OR ts.conversation_id IN (SELECT conversation_id FROM memory_sources WHERE memory_id=? AND conversation_id IS NOT NULL))`
		src.lineArgs = []any{id, id}
		return src, nil
	case t.ConversationID != "":
		var src source
		var title, summary sql.NullString
		var topicsJSON string
		err := s.DB.R.QueryRowContext(ctx, `SELECT title_en, summary_en, started_at, ended_at, topics_json
			FROM conversations WHERE id=? AND user_id=?`, t.ConversationID, userID).
			Scan(&title, &summary, &src.startedAt, &src.endedAt, &topicsJSON)
		if errors.Is(err, sql.ErrNoRows) {
			return source{}, httperr.New(http.StatusNotFound, "NOT_FOUND", "Moment not found.")
		}
		if err != nil {
			return source{}, err
		}
		id := t.ConversationID
		src.conversationID = &id
		src.title, src.summary = title.String, summary.String
		var topics []string
		if json.Unmarshal([]byte(topicsJSON), &topics) == nil {
			src.topics = ai.UniqueTopics(topics)
		}
		src.lineCond = `ts.conversation_id=?`
		src.lineArgs = []any{id}
		return src, nil
	default:
		return source{}, validation("Pick a moment to share.")
	}
}

// Create stores a new link for one of the user's moments or memories.
func (s *Service) Create(ctx context.Context, userID string, target Target, in CreateInput) (Link, error) {
	if in.ExpiresInHours < 0 || in.ExpiresInHours > 24*366 {
		return Link{}, validation("A link can work for at most a year.")
	}
	ids := uniqueIDs(in.SegmentIDs)
	if len(ids) > MaxLines {
		return Link{}, validation(fmt.Sprintf("Pick at most %d lines.", MaxLines))
	}
	if !in.IncludeSummary && !in.IncludeTasks && len(ids) == 0 {
		return Link{}, validation("Pick at least one part of the moment to share.")
	}
	src, err := s.resolve(ctx, userID, target)
	if err != nil {
		return Link{}, err
	}

	snap := Snapshot{
		Title:     strings.TrimSpace(src.title),
		StartedAt: src.startedAt,
		EndedAt:   src.endedAt,
	}
	if snap.Title == "" {
		snap.Title = "A moment"
	}
	if in.IncludeSummary {
		snap.Summary = strings.TrimSpace(src.summary)
		snap.Topics = src.topics
	}
	countArgs := append([]any{userID}, src.lineArgs...)
	if err := s.DB.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM transcript_segments ts WHERE ts.user_id=? AND `+src.lineCond,
		countArgs...).Scan(&snap.TotalLines); err != nil {
		return Link{}, err
	}
	if in.IncludeTasks {
		tasks, err := s.tasksOf(ctx, userID, src)
		if err != nil {
			return Link{}, err
		}
		snap.Tasks = tasks
	}
	if len(ids) > 0 {
		lines, err := s.linesOf(ctx, userID, src, ids, in.HideNames)
		if err != nil {
			return Link{}, err
		}
		if len(lines) != len(ids) {
			return Link{}, validation("Some picked lines are not part of this moment any more. Pick them again.")
		}
		snap.Lines = lines
	}
	if in.IncludeTasks && !in.IncludeSummary && len(snap.Tasks) == 0 && len(snap.Lines) == 0 {
		return Link{}, validation("This moment has no tasks or promises yet. Pick something else to share.")
	}
	if !in.HideNames {
		var username string
		if s.DB.R.QueryRowContext(ctx, `SELECT username FROM users WHERE id=?`, userID).Scan(&username) == nil {
			snap.SharedBy = username
		}
	}

	var live int
	if err := s.DB.R.QueryRowContext(ctx, `SELECT COUNT(*) FROM moment_shares WHERE user_id=? AND revoked_at IS NULL
		AND (expires_at IS NULL OR expires_at > ?)`, userID, stamp(s.now())).Scan(&live); err != nil {
		return Link{}, err
	}
	if live >= MaxLinksPerUser {
		return Link{}, httperr.New(http.StatusConflict, "TOO_MANY_SHARES", "You have too many shared links. Stop sharing some before making new ones.")
	}

	token, err := crypto.RandomToken(tokenBytes)
	if err != nil {
		return Link{}, err
	}
	var code *string
	if in.RequireCode {
		c, err := randomCode()
		if err != nil {
			return Link{}, err
		}
		code = &c
	}
	var expires *string
	if in.ExpiresInHours > 0 {
		e := stamp(s.now().Add(time.Duration(in.ExpiresInHours) * time.Hour))
		expires = &e
	}
	raw, err := json.Marshal(snap)
	if err != nil {
		return Link{}, err
	}
	id := uuid.NewString()
	if _, err := s.DB.W.ExecContext(ctx, `INSERT INTO moment_shares (id, user_id, conversation_id, memory_id, token, access_code, snapshot_json, expires_at, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`, id, userID, src.conversationID, src.memoryID, token, code, string(raw), expires, stamp(s.now())); err != nil {
		return Link{}, err
	}
	return s.Get(ctx, userID, id)
}

// ShareableLines lists the transcript lines that can be picked for target.
func (s *Service) ShareableLines(ctx context.Context, userID string, target Target, limit int) ([]ShareableLine, error) {
	src, err := s.resolve(ctx, userID, target)
	if err != nil {
		return nil, err
	}
	args := append([]any{userID}, src.lineArgs...)
	args = append(args, limit)
	rows, err := s.DB.R.QueryContext(ctx, `SELECT ts.public_id, ts.text, ts.started_at, `+speakerCols+`
		FROM transcript_segments ts WHERE ts.user_id=? AND `+src.lineCond+` ORDER BY ts.started_at, ts.id LIMIT ?`, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []ShareableLine{}
	for rows.Next() {
		var l ShareableLine
		var cluster string
		var name, label sql.NullString
		if err := rows.Scan(&l.ID, &l.Text, &l.At, &cluster, &name, &label); err != nil {
			return nil, err
		}
		l.Text = strings.TrimSpace(l.Text)
		if v := strings.TrimSpace(name.String); v != "" {
			l.Speaker = v
		} else if v := strings.TrimSpace(label.String); v != "" {
			l.Speaker = v
		}
		if l.Text != "" {
			out = append(out, l)
		}
	}
	return out, rows.Err()
}

// ShareableLine is a line the owner can pick.
type ShareableLine struct {
	ID      string `json:"id"`
	Text    string `json:"text"`
	Speaker string `json:"speaker,omitempty"`
	At      string `json:"at"`
}

const speakerCols = `COALESCE(ts.speaker_cluster_id,''),
		(SELECT v.display_name FROM speaker_turns st JOIN voiceprints v ON v.id=st.voiceprint_id
		  WHERE st.chunk_id=ts.chunk_id AND st.cluster_id=ts.speaker_cluster_id AND st.start_ms<=ts.chunk_start_ms AND st.end_ms>=ts.chunk_end_ms LIMIT 1),
		(SELECT cs.local_label FROM conversation_speakers cs WHERE cs.conversation_id=ts.conversation_id AND cs.cluster_id=ts.speaker_cluster_id LIMIT 1)`

func uniqueIDs(in []string) []string {
	seen := map[string]bool{}
	out := []string{}
	for _, id := range in {
		id = strings.TrimSpace(id)
		if id == "" || seen[id] {
			continue
		}
		seen[id] = true
		out = append(out, id)
	}
	return out
}

func randomCode() (string, error) {
	limit := big.NewInt(1)
	for i := 0; i < codeDigits; i++ {
		limit.Mul(limit, big.NewInt(10))
	}
	n, err := cryptorand.Int(cryptorand.Reader, limit)
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%0*d", codeDigits, n.Int64()), nil
}

func (s *Service) tasksOf(ctx context.Context, userID string, src source) ([]SnapshotTask, error) {
	scope := `JOIN mini_memory_sources mms ON mms.mini_memory_id = mm.id
		JOIN transcript_segments ts ON ts.id = mms.segment_id
		WHERE mm.user_id=? AND ` + src.lineCond
	args := append([]any{userID}, src.lineArgs...)
	if src.memoryID != nil {
		scope = `WHERE mm.user_id=? AND mm.memory_id=?`
		args = []any{userID, *src.memoryID}
	}
	rows, err := s.DB.R.QueryContext(ctx, `SELECT DISTINCT mm.id, mm.kind, mm.text_en, COALESCE(mm.status,''), mm.due_at
		FROM mini_memories mm `+scope+` AND mm.kind IN ('task','promise')
		  AND COALESCE(mm.status,'') <> 'cancelled'
		ORDER BY mm.id`, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []SnapshotTask{}
	for rows.Next() {
		var id int64
		var t SnapshotTask
		var due sql.NullString
		if err := rows.Scan(&id, &t.Kind, &t.Text, &t.Status, &due); err != nil {
			return nil, err
		}
		if due.Valid && due.String != "" {
			t.DueAt = &due.String
		}
		out = append(out, t)
	}
	return out, rows.Err()
}

func (s *Service) linesOf(ctx context.Context, userID string, src source, ids []string, hideNames bool) ([]SnapshotLine, error) {
	args := append([]any{userID}, src.lineArgs...)
	ph := make([]string, len(ids))
	for i, id := range ids {
		ph[i] = "?"
		args = append(args, id)
	}
	rows, err := s.DB.R.QueryContext(ctx, `SELECT ts.text, ts.started_at, `+speakerCols+`
		FROM transcript_segments ts
		WHERE ts.user_id=? AND `+src.lineCond+` AND ts.public_id IN (`+strings.Join(ph, ",")+`)
		ORDER BY ts.started_at, ts.id`, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []SnapshotLine{}
	anon := map[string]string{}
	for rows.Next() {
		var l SnapshotLine
		var cluster string
		var name, label sql.NullString
		if err := rows.Scan(&l.Text, &l.At, &cluster, &name, &label); err != nil {
			return nil, err
		}
		l.Text = strings.TrimSpace(l.Text)
		switch {
		case hideNames:
			key := cluster
			if key == "" {
				key = "unknown"
			}
			if _, ok := anon[key]; !ok {
				anon[key] = fmt.Sprintf("Speaker %d", len(anon)+1)
			}
			l.Speaker = anon[key]
		case strings.TrimSpace(name.String) != "":
			l.Speaker = strings.TrimSpace(name.String)
		case strings.TrimSpace(label.String) != "":
			l.Speaker = strings.TrimSpace(label.String)
		default:
			l.Speaker = "Speaker"
		}
		out = append(out, l)
	}
	return out, rows.Err()
}

const linkCols = `id, COALESCE(conversation_id,''), COALESCE((SELECT public_id FROM memories WHERE memories.id=moment_shares.memory_id),''), token, access_code, snapshot_json, expires_at, revoked_at, failed_attempts, view_count, last_viewed_at, created_at`

func (s *Service) scanLink(sc interface{ Scan(...any) error }) (Link, error) {
	var l Link
	var token, snapRaw string
	var code, expires, revoked, viewed sql.NullString
	var failed int
	if err := sc.Scan(&l.ID, &l.ConversationID, &l.MemoryID, &token, &code, &snapRaw, &expires, &revoked, &failed, &l.ViewCount, &viewed, &l.CreatedAt); err != nil {
		return Link{}, err
	}
	var snap Snapshot
	_ = json.Unmarshal([]byte(snapRaw), &snap)
	l.Title = snap.Title
	l.Path = "/s/" + token
	if base := strings.TrimRight(s.publicURL(), "/"); base != "" {
		l.URL = base + l.Path
	}
	if code.Valid {
		l.Code = &code.String
	}
	if expires.Valid {
		l.ExpiresAt = &expires.String
	}
	if revoked.Valid {
		l.RevokedAt = &revoked.String
	}
	if viewed.Valid {
		l.LastViewedAt = &viewed.String
	}
	l.Locked = code.Valid && failed >= MaxCodeAttempts
	l.Active = !revoked.Valid && !l.Locked && (!expires.Valid || expires.String > stamp(s.now()))
	l.Parts = Parts{Summary: snap.Summary != "", Tasks: len(snap.Tasks), Lines: len(snap.Lines)}
	return l, nil
}

func (s *Service) publicURL() string {
	if s.Cfg == nil {
		return ""
	}
	return s.Cfg().PublicURL
}

// Get returns one of the user's links.
func (s *Service) Get(ctx context.Context, userID, id string) (Link, error) {
	l, err := s.scanLink(s.DB.R.QueryRowContext(ctx, `SELECT `+linkCols+` FROM moment_shares WHERE id=? AND user_id=?`, id, userID))
	if errors.Is(err, sql.ErrNoRows) {
		return Link{}, errNotFound
	}
	return l, err
}

// List returns the user's links, newest first, optionally for one moment or memory.
func (s *Service) List(ctx context.Context, userID string, t Target) ([]Link, error) {
	q := `SELECT ` + linkCols + ` FROM moment_shares WHERE user_id=?`
	args := []any{userID}
	if t.ConversationID != "" {
		q += ` AND conversation_id=?`
		args = append(args, t.ConversationID)
	}
	if t.MemoryID != "" {
		q += ` AND memory_id=(SELECT id FROM memories WHERE public_id=? AND user_id=?)`
		args = append(args, t.MemoryID, userID)
	}
	rows, err := s.DB.R.QueryContext(ctx, q+` ORDER BY created_at DESC, id DESC LIMIT 1000`, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Link{}
	for rows.Next() {
		l, err := s.scanLink(rows)
		if err != nil {
			return nil, err
		}
		out = append(out, l)
	}
	return out, rows.Err()
}

// Revoke stops a link. Opening it afterwards shows that it is gone.
func (s *Service) Revoke(ctx context.Context, userID, id string) error {
	res, err := s.DB.W.ExecContext(ctx, `UPDATE moment_shares SET revoked_at=COALESCE(revoked_at, ?) WHERE id=? AND user_id=?`,
		stamp(s.now()), id, userID)
	if err != nil {
		return err
	}
	if n, _ := res.RowsAffected(); n == 0 {
		return errNotFound
	}
	return nil
}

// Open outcomes for a visitor.
type OpenState int

const (
	OpenGone OpenState = iota
	OpenNeedsCode
	OpenWrongCode
	OpenLocked
	OpenOK
)

// Open resolves a token for a visitor. code is empty on the first visit.
func (s *Service) Open(ctx context.Context, token, code string, submitted bool) (OpenState, *Snapshot, error) {
	token = strings.TrimSpace(token)
	if token == "" || len(token) > 64 {
		return OpenGone, nil, nil
	}
	var id, snapRaw string
	var access, expires, revoked sql.NullString
	var failed int
	err := s.DB.R.QueryRowContext(ctx, `SELECT id, access_code, snapshot_json, expires_at, revoked_at, failed_attempts
		FROM moment_shares WHERE token=?`, token).Scan(&id, &access, &snapRaw, &expires, &revoked, &failed)
	if errors.Is(err, sql.ErrNoRows) {
		return OpenGone, nil, nil
	}
	if err != nil {
		return OpenGone, nil, err
	}
	now := s.now()
	if revoked.Valid || (expires.Valid && expires.String <= stamp(now)) {
		return OpenGone, nil, nil
	}
	if access.Valid {
		if failed >= MaxCodeAttempts {
			return OpenLocked, nil, nil
		}
		if !submitted {
			return OpenNeedsCode, nil, nil
		}
		if !crypto.TimingSafeStringEqual(normalizeCode(code), access.String) {
			if _, err := s.DB.W.ExecContext(ctx, `UPDATE moment_shares SET failed_attempts=failed_attempts+1 WHERE id=?`, id); err != nil {
				return OpenGone, nil, err
			}
			if failed+1 >= MaxCodeAttempts {
				return OpenLocked, nil, nil
			}
			return OpenWrongCode, nil, nil
		}
	}
	var snap Snapshot
	if err := json.Unmarshal([]byte(snapRaw), &snap); err != nil {
		return OpenGone, nil, err
	}
	if _, err := s.DB.W.ExecContext(ctx, `UPDATE moment_shares SET view_count=view_count+1, last_viewed_at=? WHERE id=?`, stamp(now), id); err != nil && s.Log != nil {
		s.Log.Warn("shares: could not count a view", "err", err)
	}
	return OpenOK, &snap, nil
}

func normalizeCode(code string) string {
	var b strings.Builder
	for _, r := range code {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	return b.String()
}
