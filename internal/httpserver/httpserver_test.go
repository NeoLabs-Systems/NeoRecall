package httpserver_test

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/NeoLabs-Systems/neorecall/internal/app"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
)

func TestAppWiringHealthMetaStatusCSPAndSPA(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	webDir := t.TempDir()
	landingDir := t.TempDir()

	if err := os.WriteFile(filepath.Join(webDir, "index.html"), []byte(`<!doctype html><html><head><base href="/"></head><body>SPA</body></html>`), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(webDir, "main.dart.js"), []byte("app"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(landingDir, "index.html"), []byte(`<!doctype html><html><head></head><body>LANDING</body></html>`), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(landingDir, "404.html"), []byte(`<h1>Custom 404</h1>`), 0o644); err != nil {
		t.Fatal(err)
	}

	getenv := func(k string) string {
		switch k {
		case "NEORECALL_HOME":
			return home
		case "NEORECALL_WEB_DIR":
			return webDir
		case "NEORECALL_LANDING_DIR":
			return landingDir
		case "ANALYTICS_ENABLED":
			return "false"
		}
		return ""
	}
	cfg, err := config.Load(getenv, home, home)
	if err != nil {
		t.Fatal(err)
	}
	cfg.WebDir = webDir
	cfg.Landing = landingDir

	a, err := app.Open(ctx, app.Options{
		StaticConfig: &cfg,
		Getenv:       getenv,
		Logger:       slog.New(slog.NewTextHandler(io.Discard, nil)),
		Version:      "0.2.0-test",
	})
	if err != nil {
		t.Fatal(err)
	}
	defer a.Close()

	// 1. /health + security headers + CORS
	req := httptest.NewRequest(http.MethodGet, "/health", nil)
	req.Header.Set("Origin", "http://localhost:3000")
	rec := httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("/health=%d %s", rec.Code, rec.Body.String())
	}
	if rec.Header().Get("Content-Security-Policy") == "" || rec.Header().Get("Access-Control-Allow-Origin") != "http://localhost:3000" {
		t.Fatalf("missing security/CORS headers: csp=%q acao=%q", rec.Header().Get("Content-Security-Policy"), rec.Header().Get("Access-Control-Allow-Origin"))
	}

	// 2. /ready (degraded when no worker/AI)
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/ready", nil))
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("/ready=%d expected 503 when not ready", rec.Code)
	}

	// 3. /api/public/status
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/api/public/status", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("/api/public/status=%d", rec.Code)
	}
	var pub struct {
		Product string           `json:"product"`
		History []map[string]any `json:"history"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &pub); err != nil || pub.Product != "NeoRecall" || len(pub.History) != 48 {
		t.Fatalf("unexpected public status: %+v err=%v", pub, err)
	}

	// 4. Register user and call /api/v1/meta & /api/v1/sources
	regBody := `{"username":"alice","password":"Orchid-Tram-58-Lagoon"}`
	req = httptest.NewRequest(http.MethodPost, "/api/v1/auth/register", strings.NewReader(regBody))
	req.Header.Set("Content-Type", "application/json")
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusCreated {
		t.Fatalf("register=%d %s", rec.Code, rec.Body.String())
	}
	var regRes struct {
		Session struct {
			Token string `json:"token"`
		} `json:"session"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &regRes)
	if regRes.Session.Token == "" {
		t.Fatalf("expected token from register: %s", rec.Body.String())
	}

	req = httptest.NewRequest(http.MethodGet, "/api/v1/meta", nil)
	req.Header.Set("Authorization", "Bearer "+regRes.Session.Token)
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"recordingContext":true`) {
		t.Fatalf("/api/v1/meta=%d %s", rec.Code, rec.Body.String())
	}

	// 5. Legacy /admin/api -> 410 and /admin -> 302
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/admin/api/stats", nil))
	if rec.Code != http.StatusGone {
		t.Fatalf("/admin/api/stats=%d expected 410", rec.Code)
	}
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/admin", nil))
	if rec.Code != http.StatusFound || rec.Header().Get("Location") != "/app/" {
		t.Fatalf("/admin=%d loc=%q", rec.Code, rec.Header().Get("Location"))
	}

	// 6. SPA base href rewrite + landing + traversal refusal
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/app/settings", nil))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `<base href="/app/">`) {
		t.Fatalf("/app/settings=%d %s", rec.Code, rec.Body.String())
	}
	// Flutter loads CanvasKit as both a script and WASM fetch, and the font
	// package fetches font files rather than relying only on font-src.
	directives := map[string]string{}
	for _, directive := range strings.Split(rec.Header().Get("Content-Security-Policy"), ";") {
		fields := strings.Fields(directive)
		if len(fields) > 0 {
			directives[fields[0]] = " " + strings.Join(fields[1:], " ") + " "
		}
	}
	for name, origins := range map[string][]string{
		"script-src":  {"https://www.gstatic.com"},
		"connect-src": {"https://www.gstatic.com", "https://fonts.googleapis.com", "https://fonts.gstatic.com"},
	} {
		for _, origin := range origins {
			if !strings.Contains(directives[name], " "+origin+" ") {
				t.Errorf("%s does not allow %s: %q", name, origin, directives[name])
			}
		}
	}
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/app/main.dart.js", nil))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Header().Get("Cache-Control"), "no-store") {
		t.Fatalf("main.dart.js: status=%d headers=%v", rec.Code, rec.Header())
	}
	rec = httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/", nil))
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "LANDING") {
		t.Fatalf("/ landing=%d %s", rec.Code, rec.Body.String())
	}
}

// openTelemetryApp opens a full app with ANALYTICS_ENABLED set to analytics.
func openTelemetryApp(t *testing.T, analytics string) *app.App {
	t.Helper()
	home, webDir, landingDir := t.TempDir(), t.TempDir(), t.TempDir()
	write := func(dir, name, body string) {
		if err := os.WriteFile(filepath.Join(dir, name), []byte(body), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	write(webDir, "index.html", `<!doctype html><html><head><base href="/"></head><body>SPA</body></html>`)
	write(landingDir, "index.html", `<!doctype html><html><head></head><body>LANDING</body></html>`)
	getenv := func(k string) string {
		switch k {
		case "NEORECALL_HOME":
			return home
		case "ANALYTICS_ENABLED":
			return analytics
		case "NEOANALYTICS_ENDPOINT":
			return "http://127.0.0.1:1/never-called"
		}
		return ""
	}
	cfg, err := config.Load(getenv, home, home)
	if err != nil {
		t.Fatal(err)
	}
	cfg.WebDir = webDir
	cfg.Landing = landingDir
	a, err := app.Open(context.Background(), app.Options{
		StaticConfig: &cfg,
		Getenv:       getenv,
		Logger:       slog.New(slog.NewTextHandler(io.Discard, nil)),
		Version:      "0.2.0-test",
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = a.Close() })
	return a
}

func serve(a *app.App, method, path, token, body string) *httptest.ResponseRecorder {
	var rd io.Reader
	if body != "" {
		rd = strings.NewReader(body)
	}
	req := httptest.NewRequest(method, path, rd)
	if body != "" {
		req.Header.Set("Content-Type", "application/json")
	}
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	a.Handler.ServeHTTP(rec, req)
	return rec
}

func register(t *testing.T, a *app.App, user string) string {
	t.Helper()
	rec := serve(a, http.MethodPost, "/api/v1/auth/register", "", `{"username":"`+user+`","password":"Orchid-Tram-58-Lagoon"}`)
	if rec.Code != http.StatusCreated {
		t.Fatalf("register %s=%d %s", user, rec.Code, rec.Body.String())
	}
	var res struct {
		Session struct {
			Token string `json:"token"`
		} `json:"session"`
	}
	_ = json.Unmarshal(rec.Body.Bytes(), &res)
	return res.Session.Token
}

const telemetryTag = `<script defer src="/_neolabs/telemetry.js"></script>`

func TestTelemetryEnabled(t *testing.T) {
	a := openTelemetryApp(t, "")

	for _, path := range []string{"/", "/app/", "/app/settings"} {
		rec := serve(a, http.MethodGet, path, "", "")
		if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), telemetryTag) {
			t.Fatalf("%s=%d should carry the telemetry script: %s", path, rec.Code, rec.Body.String())
		}
		if strings.Contains(rec.Body.String(), "analytics.js") {
			t.Fatalf("%s still loads the old analytics script", path)
		}
		if csp := rec.Header().Get("Content-Security-Policy"); strings.Contains(csp, "data.neo.eu.com") {
			t.Fatalf("browsers must only talk to their own server: %s", csp)
		}
	}

	rec := serve(a, http.MethodGet, "/_neolabs/telemetry.js", "", "")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Header().Get("Content-Type"), "javascript") {
		t.Fatalf("telemetry.js=%d %v", rec.Code, rec.Header())
	}
	rec = serve(a, http.MethodPost, "/_neolabs/telemetry", "", `{"events":[{"name":"web_views","props":{"page":"app"},"count":1}]}`)
	if rec.Code != http.StatusNoContent {
		t.Fatalf("relay=%d %s", rec.Code, rec.Body.String())
	}
	if rec := serve(a, http.MethodGet, "/_neolabs/analytics.js", "", ""); rec.Code == http.StatusOK && strings.Contains(rec.Header().Get("Content-Type"), "javascript") {
		t.Fatal("the Countly script must be gone")
	}

	// The status page is for admins only.
	if rec := serve(a, http.MethodGet, "/api/v1/admin/telemetry", "", ""); rec.Code != http.StatusUnauthorized {
		t.Fatalf("anonymous status=%d", rec.Code)
	}
	admin := register(t, a, "alice")
	rec = serve(a, http.MethodGet, "/api/v1/admin/telemetry", admin, "")
	var st struct {
		Enabled   bool   `json:"enabled"`
		App       string `json:"app"`
		InstallID string `json:"install_id"`
	}
	if rec.Code != http.StatusOK || json.Unmarshal(rec.Body.Bytes(), &st) != nil || !st.Enabled || st.App != "neorecall" || len(st.InstallID) != 26 {
		t.Fatalf("admin status=%d %s", rec.Code, rec.Body.String())
	}
	rec = serve(a, http.MethodPost, "/api/v1/admin/telemetry/reset", admin, "")
	var reset struct {
		InstallID string `json:"install_id"`
	}
	if rec.Code != http.StatusOK || json.Unmarshal(rec.Body.Bytes(), &reset) != nil || reset.InstallID == "" || reset.InstallID == st.InstallID {
		t.Fatalf("reset=%d %s (old %s)", rec.Code, rec.Body.String(), st.InstallID)
	}
	user := register(t, a, "bob")
	if rec := serve(a, http.MethodGet, "/api/v1/admin/telemetry", user, ""); rec.Code != http.StatusForbidden {
		t.Fatalf("non-admin status=%d", rec.Code)
	}
}

func TestTelemetryDisabled(t *testing.T) {
	a := openTelemetryApp(t, "false")
	for _, path := range []string{"/", "/app/"} {
		rec := serve(a, http.MethodGet, path, "", "")
		if rec.Code != http.StatusOK || strings.Contains(rec.Body.String(), "/_neolabs/") {
			t.Fatalf("%s=%d must not load telemetry when disabled: %s", path, rec.Code, rec.Body.String())
		}
	}
	for _, path := range []string{"/_neolabs/telemetry.js", "/_neolabs/telemetry"} {
		method := http.MethodGet
		if path == "/_neolabs/telemetry" {
			method = http.MethodPost
		}
		if rec := serve(a, method, path, "", `{}`); rec.Code != http.StatusNotFound {
			t.Fatalf("%s %s=%d want 404 when disabled", method, path, rec.Code)
		}
	}
	admin := register(t, a, "alice")
	rec := serve(a, http.MethodGet, "/api/v1/admin/telemetry", admin, "")
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"enabled":false`) || !strings.Contains(rec.Body.String(), `"install_id":""`) {
		t.Fatalf("disabled status=%d %s", rec.Code, rec.Body.String())
	}
}
