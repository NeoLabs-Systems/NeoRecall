// Package neorouter is NeoRecall's NeoRouter connection: where it is stored,
// which kinds of work go through it and the admin routes. Addresses, the
// sign-in and the API client are the shared neolabs-go/neorouter.
package neorouter

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"net/http"
	"regexp"
	"strings"
	"sync"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/apperr"
	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	router "github.com/NeoLabs-Systems/neolabs-go/neorouter"
	"github.com/NeoLabs-Systems/neolabs-go/ssrf"
	"github.com/NeoLabs-Systems/neorecall/internal/audit"
	"github.com/NeoLabs-Systems/neorecall/internal/auth"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/crypto"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
)

const (
	ProviderID = router.ProviderID

	keyConnection = "neorouter.connection"
	keyAPIKey     = "neorouter.api_key"
)

// roles are the kinds of work NeoRecall can send through a NeoRouter.
var roles = router.Roles{
	{Name: "llm", Kind: router.KindChat},
	{Name: "transcription", Kind: router.KindTranscription},
	{Name: "embeddings", Kind: router.KindEmbedding},
}

var (
	AllRoles = roles.Names()
	autoRe   = regexp.MustCompile(`^auto(-(free|plan|paid))?(:|$)`)
)

func IsAutoModel(id string) bool {
	return autoRe.MatchString(id)
}

// Connection is the server's NeoRouter and whether it makes the search vectors.
type Connection struct {
	router.Connection
	Embeddings bool
}

type WorkloadAdapter interface {
	IsNeoRouter(ctx context.Context, workload string) bool
	SetNeoRouter(ctx context.Context, workload string) error
	ClearOverride(ctx context.Context, workload string) error
}

type RoleOffer struct {
	Models int    `json:"models"`
	Auto   int    `json:"auto"`
	Error  string `json:"error,omitempty"`
}

type Offer struct {
	Roles      map[string]RoleOffer `json:"roles"`
	NotAllowed map[string]int       `json:"notAllowed"`
}

type Service struct {
	DB        *dbx.DB
	Cfg       func() config.Config
	MasterKey func() ([]byte, error)
	HTTP      *http.Client
	Workloads WorkloadAdapter
	OnReindex func(ctx context.Context) error
	Log       *slog.Logger

	clientOnce sync.Once
	shared     *router.Client
}

// client is the shared NeoRouter client.
func (s *Service) client() *router.Client {
	s.clientOnce.Do(func() {
		s.shared = router.New(router.Options{
			ClientID: "neorecall", AppName: "NeoRecall", Roles: roles, HTTPClient: s.HTTP, Log: s.Log,
		})
	})
	return s.shared
}

// Close ends pending sign-ins; call it before the database closes.
func (s *Service) Close() { s.client().Close() }

func (s *Service) requestTimeout() time.Duration {
	return time.Duration(max(1000, s.cfg().NeoRouterRequestTimeoutMs)) * time.Millisecond
}

func (s *Service) cfg() config.Config {
	if s.Cfg != nil {
		return s.Cfg()
	}
	return config.Config{}
}

func (s *Service) httpClient() *http.Client {
	if s.HTTP != nil {
		return s.HTTP
	}
	return ssrf.NewClient(ssrf.Options{Timeout: 30 * time.Second})
}

func (s *Service) Get(ctx context.Context) (*Connection, error) {
	if s.DB == nil {
		return nil, nil
	}
	var connRaw, keyRaw string
	if err := s.DB.R.QueryRowContext(ctx, `SELECT value_json FROM app_settings WHERE key=?`, keyConnection).Scan(&connRaw); err != nil {
		return nil, nil
	}
	if err := s.DB.R.QueryRowContext(ctx, `SELECT value_json FROM app_settings WHERE key=?`, keyAPIKey).Scan(&keyRaw); err != nil {
		return nil, nil
	}
	var stored struct {
		APIBase    string `json:"apiBase"`
		Embeddings bool   `json:"embeddings"`
	}
	var encKey string
	if json.Unmarshal([]byte(connRaw), &stored) != nil || stored.APIBase == "" || json.Unmarshal([]byte(keyRaw), &encKey) != nil || encKey == "" {
		return nil, nil
	}
	mk, err := s.MasterKey()
	if err != nil {
		return nil, err
	}
	apiKey, err := crypto.DecryptString(mk, encKey)
	if err != nil {
		return nil, err
	}
	// An admin connects it for the whole server, so it may be on the home network.
	conn := router.Connect(router.ScopeServer, stored.APIBase, apiKey, nil)
	if conn == nil {
		return nil, nil
	}
	return &Connection{Connection: *conn, Embeddings: stored.Embeddings}, nil
}

func (s *Service) Save(ctx context.Context, apiBase, apiKey string, embeddings bool) error {
	mk, err := s.MasterKey()
	if err != nil {
		return err
	}
	enc, err := crypto.EncryptString(mk, apiKey)
	if err != nil {
		return err
	}
	cb, _ := json.Marshal(map[string]any{"apiBase": apiBase, "embeddings": embeddings})
	kb, _ := json.Marshal(enc)
	tx, err := s.DB.W.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	upsert := `INSERT INTO app_settings (key, value_json) VALUES (?, ?)
		ON CONFLICT(key) DO UPDATE SET value_json=excluded.value_json, updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now')`
	if _, err := tx.ExecContext(ctx, upsert, keyConnection, string(cb)); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, upsert, keyAPIKey, string(kb)); err != nil {
		return err
	}
	return tx.Commit()
}

func (s *Service) SetEmbeddings(ctx context.Context, enabled bool) error {
	var connRaw string
	if err := s.DB.R.QueryRowContext(ctx, `SELECT value_json FROM app_settings WHERE key=?`, keyConnection).Scan(&connRaw); err != nil {
		return nil
	}
	var m map[string]any
	if json.Unmarshal([]byte(connRaw), &m) != nil {
		return nil
	}
	m["embeddings"] = enabled
	b, _ := json.Marshal(m)
	_, err := s.DB.W.ExecContext(ctx, `INSERT INTO app_settings (key, value_json) VALUES (?, ?)
		ON CONFLICT(key) DO UPDATE SET value_json=excluded.value_json, updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now')`, keyConnection, string(b))
	return err
}

func (s *Service) Clear(ctx context.Context) error {
	_, err := s.DB.W.ExecContext(ctx, `DELETE FROM app_settings WHERE key IN (?, ?)`, keyConnection, keyAPIKey)
	return err
}

// RouterError is a failed NeoRouter request, worded for the admin page.
type RouterError struct {
	Code    string
	Status  int
	Message string
	Err     error
}

func (e *RouterError) Error() string { return e.Message }
func (e *RouterError) Unwrap() error { return e.Err }

// routerError words an error of the shared client.
func routerError(conn *Connection, err error) error {
	if err == nil {
		return nil
	}
	var api *router.APIError
	if !errors.As(err, &api) {
		return &RouterError{Code: "NEOROUTER_UNREACHABLE", Message: fmt.Sprintf("Could not reach NeoRouter at %s.", conn.Origin()), Err: err}
	}
	code := "NEOROUTER_HTTP_ERROR"
	switch {
	case router.ExtensionOff(err):
		code = "NEOROUTER_EXTENSION_OFF"
	case api.Status == http.StatusUnauthorized || api.Status == http.StatusForbidden:
		code = "NEOROUTER_KEY_REJECTED"
	}
	return &RouterError{Code: code, Status: api.Status, Message: api.Error(), Err: err}
}

// call sends one request and reads its JSON answer into out.
func (s *Service) call(ctx context.Context, conn *Connection, method, path string, body, out any) (http.Header, error) {
	raw, header, err := s.client().Call(ctx, &conn.Connection, path, router.CallOptions{Method: method, Body: body, Timeout: s.requestTimeout()})
	if err != nil {
		return header, routerError(conn, err)
	}
	if err := json.Unmarshal(raw, out); err != nil {
		return header, &RouterError{Code: "NEOROUTER_BAD_ANSWER", Message: "NeoRouter sent an answer that could not be read.", Err: err}
	}
	return header, nil
}

// ModelList lists the models of a kind (router.KindChat, …).
func (s *Service) ModelList(ctx context.Context, conn *Connection, kind string) (router.ModelList, error) {
	ctx, cancel := context.WithTimeout(ctx, s.requestTimeout())
	defer cancel()
	list, err := s.client().ModelList(ctx, &conn.Connection, kind)
	return list, routerError(conn, err)
}

type EmbedResult struct {
	Vector []float32
	Space  string
}

// Embed asks for the dimensions the search index stores, which the shared
// client's Embed has no way to do.
func (s *Service) Embed(ctx context.Context, conn *Connection, text, inputType string, dims int) (EmbedResult, error) {
	it := "query"
	if inputType == "passage" {
		it = "document"
	}
	var answer struct {
		Model string `json:"model"`
		Data  []struct {
			Embedding []float64 `json:"embedding"`
		} `json:"data"`
	}
	hdr, err := s.call(ctx, conn, http.MethodPost, "/embeddings", map[string]any{
		"model":      "auto",
		"input":      text,
		"dimensions": dims,
		"input_type": it,
	}, &answer)
	if err != nil {
		return EmbedResult{}, err
	}
	var rawVec []float64
	if len(answer.Data) > 0 {
		rawVec = answer.Data[0].Embedding
	}
	if len(rawVec) != dims {
		return EmbedResult{}, &RouterError{
			Code:    "NEOROUTER_BAD_EMBEDDING",
			Message: fmt.Sprintf("NeoRouter returned %d embedding dimensions; %d are required.", len(rawVec), dims),
		}
	}
	vec := make([]float32, dims)
	var normSq float64
	for i, f := range rawVec {
		vec[i] = float32(f)
		normSq += f * f
	}
	norm := math.Sqrt(normSq)
	if norm == 0 {
		norm = 1
	}
	for i := range vec {
		vec[i] = float32(float64(vec[i]) / norm)
	}
	space := strings.TrimSpace(hdr.Get("x-neorouter-embedding-pin"))
	if space == "" {
		space = answer.Model
	}
	if space == "" {
		space = "auto"
	}
	return EmbedResult{Vector: vec, Space: space}, nil
}

func (s *Service) ResetUnusedPin(ctx context.Context, conn *Connection, embedErr error, unused func(model string) bool) bool {
	var re *RouterError
	if embedErr == nil {
		return false
	}
	isWrongSize := (errors.As(embedErr, &re) && re.Code == "NEOROUTER_BAD_EMBEDDING") ||
		strings.Contains(embedErr.Error(), "dimensions instead of")
	if !isWrongSize {
		return false
	}
	var tied struct {
		Pin struct {
			Model string `json:"canonicalId"`
		} `json:"pin"`
	}
	if _, err := s.call(ctx, conn, http.MethodGet, "/embeddings/pin", nil, &tied); err != nil || tied.Pin.Model == "" || !unused(tied.Pin.Model) {
		return false
	}
	var cleared struct {
		Reset bool `json:"reset"`
	}
	_, err := s.call(ctx, conn, http.MethodDelete, "/embeddings/pin", nil, &cleared)
	return err == nil && cleared.Reset
}

// DescribeOffer counts the router's models per role. Unlike the shared offer it
// tells auto models apart and says why a role failed, as the admin page shows.
func (s *Service) DescribeOffer(ctx context.Context, conn *Connection) (Offer, error) {
	offer := Offer{Roles: map[string]RoleOffer{}, NotAllowed: map[string]int{}}
	for _, role := range roles {
		list, err := s.ModelList(ctx, conn, role.Kind)
		if err != nil {
			var re *RouterError
			if errors.As(err, &re) && re.Code == "NEOROUTER_UNREACHABLE" {
				return Offer{}, err
			}
			offer.Roles[role.Name] = RoleOffer{Error: err.Error()}
			offer.NotAllowed[role.Name] = 0
			continue
		}
		autoCount := 0
		for _, m := range list.Models {
			if IsAutoModel(m.ID) {
				autoCount++
			}
		}
		offer.Roles[role.Name] = RoleOffer{Models: len(list.Models) - autoCount, Auto: autoCount}
		offer.NotAllowed[role.Name] = list.NotAllowed.Total()
	}
	return offer, nil
}

func (s *Service) ActiveRoles(ctx context.Context) []string {
	conn, err := s.Get(ctx)
	if err != nil || conn == nil {
		return []string{}
	}
	var active []string
	for _, role := range AllRoles {
		if role == "embeddings" {
			if conn.Embeddings {
				active = append(active, role)
			}
			continue
		}
		if s.Workloads != nil && s.Workloads.IsNeoRouter(ctx, role) {
			active = append(active, role)
		}
	}
	if active == nil {
		return []string{}
	}
	return active
}

func (s *Service) setRole(ctx context.Context, role string, on bool) error {
	if role == "embeddings" {
		conn, _ := s.Get(ctx)
		was := conn != nil && conn.Embeddings
		if err := s.SetEmbeddings(ctx, on); err != nil {
			return err
		}
		if was != on && s.OnReindex != nil {
			_ = s.OnReindex(ctx)
		}
		return nil
	}
	if s.Workloads == nil {
		return nil
	}
	isRouter := s.Workloads.IsNeoRouter(ctx, role)
	if on && !isRouter {
		return s.Workloads.SetNeoRouter(ctx, role)
	}
	if !on && isRouter {
		return s.Workloads.ClearOverride(ctx, role)
	}
	return nil
}

func (s *Service) ApplyConnection(ctx context.Context, apiBase, apiKey string) error {
	conn, _ := s.Get(ctx)
	curEmb := conn != nil && conn.Embeddings
	if err := s.Save(ctx, apiBase, apiKey, curEmb); err != nil {
		return err
	}
	// Mailbox access belongs to the key, so a new key starts on server settings.
	_ = s.SetMailbox(ctx, "")
	for _, role := range AllRoles {
		if err := s.setRole(ctx, role, true); err != nil {
			return err
		}
	}
	return nil
}

func (s *Service) UpdateRoles(ctx context.Context, wanted []string) ([]string, error) {
	if conn, _ := s.Get(ctx); conn == nil {
		return nil, httperr.New(http.StatusBadRequest, "NEOROUTER_NOT_CONNECTED", "NeoRouter is not connected.")
	}
	set := make(map[string]bool, len(wanted))
	for _, r := range wanted {
		set[r] = true
	}
	for _, role := range AllRoles {
		if err := s.setRole(ctx, role, set[role]); err != nil {
			return nil, err
		}
	}
	return s.ActiveRoles(ctx), nil
}

func (s *Service) Disconnect(ctx context.Context) error {
	if conn, _ := s.Get(ctx); conn == nil {
		return nil
	}
	for _, role := range AllRoles {
		_ = s.setRole(ctx, role, false)
	}
	_ = s.SetMailbox(ctx, "")
	return s.Clear(ctx)
}

// BeginSignIn starts "Connect NeoRouter"; once approved, the connection is
// saved and takes every role.
func (s *Service) BeginSignIn(ctx context.Context, userID, address string) (router.SignInStarted, error) {
	started, err := s.client().BeginSignIn(ctx, router.SignIn{
		Owner: userID, Scope: router.ScopeServer, Address: address,
		Save: func(ctx context.Context, conn *router.Connection) error {
			return s.ApplyConnection(ctx, conn.APIBase, conn.APIKey)
		},
	})
	if e, ok := apperr.As(err); ok {
		return started, httperr.New(e.Status, e.Code, e.Message)
	}
	return started, err
}

func (s *Service) Describe(ctx context.Context) map[string]any {
	conn, _ := s.Get(ctx)
	if conn == nil {
		return map[string]any{
			"connected":         false,
			"address":           nil,
			"roles":             []string{},
			"offer":             nil,
			"reachable":         false,
			"unreachableReason": nil,
		}
	}
	var offerAny any
	var reason any
	offer, err := s.DescribeOffer(ctx, conn)
	if err != nil {
		reason = err.Error()
	} else {
		offerAny = offer
	}
	return map[string]any{
		"connected":         true,
		"address":           conn.Origin(),
		"roles":             s.ActiveRoles(ctx),
		"offer":             offerAny,
		"reachable":         offerAny != nil,
		"unreachableReason": reason,
	}
}

type Routes struct {
	Svc  *Service
	Auth *auth.Authenticator
	Log  *slog.Logger
}

// Mount mounts routes under /api/v1/admin/neorouter*.
func (rt *Routes) Mount(mux *http.ServeMux) {
	admin := func(h http.HandlerFunc) http.Handler {
		return rt.Auth.RequireAuth(rt.Auth.RequireAdmin(h))
	}
	mux.Handle("GET /api/v1/admin/neorouter", admin(rt.handleDescribe))
	mux.Handle("GET /api/v1/admin/neorouter/", admin(rt.handleDescribe))
	mux.Handle("POST /api/v1/admin/neorouter/connect", admin(rt.handleConnect))
	mux.Handle("GET /api/v1/admin/neorouter/connect/{id}", admin(rt.handleConnectStatus))
	mux.Handle("PUT /api/v1/admin/neorouter/roles", admin(rt.handleRoles))
	mux.Handle("GET /api/v1/admin/neorouter/email", admin(rt.handleEmail))
	mux.Handle("PUT /api/v1/admin/neorouter/email", admin(rt.handleSetEmail))
	mux.Handle("POST /api/v1/admin/neorouter/email/test", admin(rt.handleTestEmail))
	mux.Handle("DELETE /api/v1/admin/neorouter", admin(rt.handleDisconnect))
	mux.Handle("DELETE /api/v1/admin/neorouter/", admin(rt.handleDisconnect))
}

func (rt *Routes) handleDescribe(w http.ResponseWriter, r *http.Request) {
	out := rt.Svc.Describe(r.Context())
	out["allRoles"] = AllRoles
	httpx.WriteJSON(w, http.StatusOK, out)
}

func (rt *Routes) handleConnect(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	var body struct {
		Address string `json:"address"`
	}
	if err := httperr.DecodeJSON(r, &body); err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	addr := strings.TrimSpace(body.Address)
	if addr == "" || len(addr) > 2048 {
		httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "VALIDATION_ERROR", "address is required."))
		return
	}
	started, err := rt.Svc.BeginSignIn(r.Context(), a.UserID, addr)
	if err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	_ = audit.Record(r.Context(), rt.Svc.DB, audit.Entry{
		ActorType: "admin", ActorID: a.UserID, Action: "neorouter_connect_started", IPAddress: httperr.ClientIP(r, false),
	})
	httpx.WriteJSON(w, http.StatusOK, started)
}

func (rt *Routes) handleConnectStatus(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	res, ok := rt.Svc.client().SignInStatus(r.PathValue("id"), a.UserID)
	if !ok {
		httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusNotFound, "NEOROUTER_SIGN_IN_EXPIRED", "This sign-in expired. Start again."))
		return
	}
	if res.Status == router.SignInCompleted {
		_ = audit.Record(r.Context(), rt.Svc.DB, audit.Entry{
			ActorType: "admin", ActorID: a.UserID, Action: "neorouter_connected", IPAddress: httperr.ClientIP(r, false),
		})
	}
	httpx.WriteJSON(w, http.StatusOK, res)
}

func (rt *Routes) handleRoles(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	var body struct {
		Roles []string `json:"roles"`
	}
	if err := httperr.DecodeJSON(r, &body); err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	allowed := map[string]bool{"llm": true, "transcription": true, "embeddings": true}
	if len(body.Roles) > len(AllRoles) {
		httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "VALIDATION_ERROR", "Too many roles."))
		return
	}
	for _, rl := range body.Roles {
		if !allowed[rl] {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "VALIDATION_ERROR", "Invalid NeoRouter role: "+rl))
			return
		}
	}
	active, err := rt.Svc.UpdateRoles(r.Context(), body.Roles)
	if err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	_ = audit.Record(r.Context(), rt.Svc.DB, audit.Entry{
		ActorType: "admin", ActorID: a.UserID, Action: "neorouter_roles_updated", IPAddress: httperr.ClientIP(r, false),
		Metadata: map[string]any{"roles": active},
	})
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"roles": active})
}

func (rt *Routes) handleDisconnect(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	_ = rt.Svc.Disconnect(r.Context())
	_ = audit.Record(r.Context(), rt.Svc.DB, audit.Entry{
		ActorType: "admin", ActorID: a.UserID, Action: "neorouter_disconnected", IPAddress: httperr.ClientIP(r, false),
	})
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"success": true})
}
