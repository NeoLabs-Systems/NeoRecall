package neorouter_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neorecall/internal/auth"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/crypto"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
	"github.com/NeoLabs-Systems/neorecall/internal/neorouter"
	"github.com/NeoLabs-Systems/neorecall/internal/schema"
)

// Signing in stores the key, and the admin page and search work through it.
func TestConnectOfferAndEmbed(t *testing.T) {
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
	defer db.Close()
	if err := schema.Ensure(ctx, db.W); err != nil {
		t.Fatal(err)
	}

	var origin string
	pinReset := false
	mock := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/oauth/device/code" {
			if r.FormValue("client_id") != "neorecall" || r.FormValue("scope") != "chat transcription embedding" {
				t.Error("unexpected sign-in:", r.Form)
			}
			_, _ = io.WriteString(w, `{"device_code":"dev","user_code":"AB-CD","verification_uri_complete":"`+origin+`/device","interval":1,"expires_in":60}`)
			return
		}
		if r.URL.Path == "/oauth/token" {
			_, _ = io.WriteString(w, `{"access_token":"nr-key"}`)
			return
		}
		if r.Header.Get("Authorization") != "Bearer nr-key" {
			t.Error("unexpected key for", r.URL.Path)
		}
		switch r.Method + " " + r.URL.RequestURI() {
		case "GET /v1/models?type=chat":
			_, _ = io.WriteString(w, `{"data":[{"id":"auto"},{"id":"auto-free:fast"},{"id":"autobahn"},{"id":"m"}],"neorouter":{"not_allowed_for_key":{"free":1,"paid":2}}}`)
		case "GET /v1/models?type=transcription":
			w.WriteHeader(http.StatusForbidden)
			_, _ = io.WriteString(w, `{"error":{"message":"Not for this key.","code":"FORBIDDEN"}}`)
		case "GET /v1/models?type=embedding":
			_, _ = io.WriteString(w, `{"data":[]}`)
		case "POST /v1/embeddings":
			var body map[string]any
			_ = json.NewDecoder(r.Body).Decode(&body)
			if body["dimensions"] != 2.0 || body["input_type"] != "document" {
				t.Error("unexpected embedding request:", body)
			}
			w.Header().Set("x-neorouter-embedding-pin", "e5:2")
			_, _ = io.WriteString(w, `{"model":"host/e5","data":[{"embedding":[3,4]}]}`)
		case "GET /v1/embeddings/pin":
			_, _ = io.WriteString(w, `{"pin":{"canonicalId":"big"}}`)
		case "DELETE /v1/embeddings/pin":
			pinReset = true
			_, _ = io.WriteString(w, `{"reset":true}`)
		default:
			t.Error("unexpected request:", r.Method, r.URL)
			w.WriteHeader(http.StatusNotFound)
		}
	}))
	defer mock.Close()
	origin = mock.URL

	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	svc := &neorouter.Service{
		DB: db, Cfg: func() config.Config { return cfg }, HTTP: mock.Client(), Log: log,
		MasterKey: func() ([]byte, error) { return crypto.MasterKey(cfg.Paths.SecretKey) },
	}
	defer svc.Close()

	var refused *httperr.Error
	if _, err := svc.BeginSignIn(ctx, "u1", "ftp://nope"); !errors.As(err, &refused) || refused.Code != "NEOROUTER_BAD_ADDRESS" {
		t.Fatal("bad address:", err)
	}

	authSvc := auth.NewService(db, svc.Cfg, svc.MasterKey)
	authn := &auth.Authenticator{Service: authSvc, Log: log}
	mux := http.NewServeMux()
	(&neorouter.Routes{Svc: svc, Auth: authn, Log: log}).Mount(mux)
	user, session, err := authSvc.Register(ctx, "admin1", nil, "Orchid-Tram-58-Lagoon", auth.RequestContext{})
	if err != nil {
		t.Fatal(err)
	}
	started, err := svc.BeginSignIn(ctx, user.ID, origin)
	if err != nil || started.UserCode != "AB-CD" || started.URL != origin+"/device" {
		t.Fatal(started, err)
	}
	status := ""
	for deadline := time.Now().Add(10 * time.Second); status != "completed" && time.Now().Before(deadline); time.Sleep(50 * time.Millisecond) {
		req := httptest.NewRequest("GET", "/api/v1/admin/neorouter/connect/"+started.ID, nil)
		req.Header.Set("Authorization", "Bearer "+session.Token)
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, req)
		var out struct{ Status string }
		_ = json.Unmarshal(rec.Body.Bytes(), &out)
		if status = out.Status; rec.Code != 200 || status == "failed" {
			t.Fatal(rec.Code, rec.Body)
		}
	}
	conn, err := svc.Get(ctx)
	if err != nil || conn == nil || conn.APIBase != origin+"/v1" || conn.APIKey != "nr-key" || !conn.Embeddings {
		t.Fatal("connection was not stored:", status, err)
	}

	offer, err := svc.DescribeOffer(ctx, conn)
	if err != nil {
		t.Fatal(err)
	}
	if got := offer.Roles["llm"]; got.Models != 2 || got.Auto != 2 || offer.NotAllowed["llm"] != 3 {
		t.Error("chat offer:", got, offer.NotAllowed)
	}
	if got := offer.Roles["transcription"].Error; got != "NeoRouter: Not for this key." {
		t.Error("transcription offer:", got)
	}

	res, err := svc.Embed(ctx, conn, "text", "passage", 2)
	if err != nil || res.Space != "e5:2" || len(res.Vector) != 2 || res.Vector[0] != 0.6 {
		t.Fatal(res, err)
	}
	wrongSize := &neorouter.RouterError{Code: "NEOROUTER_BAD_EMBEDDING"}
	if svc.ResetUnusedPin(ctx, conn, wrongSize, func(string) bool { return false }) || pinReset {
		t.Error("a pin in use was reset")
	}
	if !svc.ResetUnusedPin(ctx, conn, wrongSize, func(m string) bool { return m == "big" }) || !pinReset {
		t.Error("an unused pin was not reset")
	}

	mock.Close()
	if d := svc.Describe(ctx); d["reachable"] != false || d["unreachableReason"] != "Could not reach NeoRouter at "+origin+"." {
		t.Error("unreachable router:", d)
	}
}
