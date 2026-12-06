package auth_test

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/NeoLabs-Systems/neorecall/internal/auth"
)

// TestBrowserSessionCookie covers the cookie the landing page reads to send a
// signed-in visitor to the app: set from a live session, cleared on sign-out,
// never accepted by the API.
func TestBrowserSessionCookie(t *testing.T) {
	mux, db, svc, _ := setupTestStack(t)
	srv := httptest.NewServer(mux)
	defer srv.Close()

	res, err := http.Post(srv.URL+"/api/v1/auth/register", "application/json",
		strings.NewReader(`{"username":"alice","email":"alice@example.com","password":"Orchid-Tram-58-Lagoon"}`))
	if err != nil || res.StatusCode != http.StatusCreated {
		t.Fatalf("register: %v %v", res, err)
	}
	var reg struct {
		User    auth.User         `json:"user"`
		Session auth.SessionToken `json:"session"`
	}
	_ = json.NewDecoder(res.Body).Decode(&reg)
	res.Body.Close()

	send := func(method, path, token string, cookie *http.Cookie) *http.Response {
		t.Helper()
		req, _ := http.NewRequest(method, srv.URL+path, nil)
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		if cookie != nil {
			req.AddCookie(cookie)
		}
		res, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		res.Body.Close()
		return res
	}
	signedIn := func(cookie *http.Cookie) bool {
		r := httptest.NewRequest(http.MethodGet, "/", nil)
		if cookie != nil {
			r.AddCookie(cookie)
		}
		return svc.SignedIn(r)
	}

	if res := send("PUT", "/api/v1/auth/browser-session", "", nil); res.StatusCode != http.StatusUnauthorized {
		t.Fatalf("without a session: %d", res.StatusCode)
	}
	res = send("PUT", "/api/v1/auth/browser-session", reg.Session.Token, nil)
	if res.StatusCode != http.StatusNoContent || len(res.Cookies()) != 1 {
		t.Fatalf("set: %d %v", res.StatusCode, res.Cookies())
	}
	cookie := res.Cookies()[0]
	if cookie.Name != "neorecall.sid" || cookie.Value != reg.Session.Token || !cookie.HttpOnly {
		t.Fatalf("cookie: %+v", cookie)
	}
	if !signedIn(cookie) || signedIn(nil) || signedIn(&http.Cookie{Name: "neorecall.sid", Value: "nrs_forged"}) {
		t.Fatal("only a live session's cookie is signed in")
	}
	if res := send("GET", "/api/v1/auth/me", "", cookie); res.StatusCode != http.StatusUnauthorized {
		t.Fatalf("cookie used as a credential: %d", res.StatusCode)
	}

	if _, err := db.W.Exec(`UPDATE users SET disabled_at = '2026-01-01T00:00:00Z' WHERE id = ?`, reg.User.ID); err != nil {
		t.Fatal(err)
	}
	if signedIn(cookie) {
		t.Fatal("a disabled account is not signed in")
	}
	if _, err := db.W.Exec(`UPDATE users SET disabled_at = NULL WHERE id = ?`, reg.User.ID); err != nil {
		t.Fatal(err)
	}

	res = send("POST", "/api/v1/auth/logout", reg.Session.Token, nil)
	if res.StatusCode != http.StatusNoContent || len(res.Cookies()) != 1 || res.Cookies()[0].MaxAge >= 0 {
		t.Fatalf("logout clears the cookie: %d %v", res.StatusCode, res.Cookies())
	}
	if signedIn(cookie) {
		t.Fatal("an ended session is not signed in")
	}
	if res := send("DELETE", "/api/v1/auth/browser-session", "", nil); res.StatusCode != http.StatusNoContent {
		t.Fatalf("clear: %d", res.StatusCode)
	}
}
