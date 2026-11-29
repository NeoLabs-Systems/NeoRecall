package auth

import (
	"net/http"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/landing"
)

// browserCookie keeps a copy of the web client's session token so the landing
// page can tell a signed-in visitor and send them to the app
// (landing.RedirectSignedIn). Only SignedIn reads it: the API takes bearer
// tokens from the Authorization header alone.
var browserCookie = landing.TokenCookie{Name: "neorecall.sid"}

// SignedIn reports whether r carries the browser cookie of a live session whose
// account exists and is enabled.
func (s *Service) SignedIn(r *http.Request) bool {
	token := browserCookie.Token(r)
	return token != "" && s.AuthenticateSessionToken(r.Context(), token) != nil
}

// handleRememberBrowser stores the caller's session token in the browser
// cookie. The web client calls it after signing in and on every start.
func (rt *Routes) handleRememberBrowser(w http.ResponseWriter, r *http.Request) {
	ttlMs := rt.Svc.cfg().SessionTTLMs
	if ttlMs <= 0 {
		ttlMs = 30 * 24 * 60 * 60 * 1000
	}
	browserCookie.Set(w, r, BearerToken(r), time.Now().Add(time.Duration(ttlMs)*time.Millisecond))
	w.WriteHeader(http.StatusNoContent)
}

// handleForgetBrowser removes the browser cookie; it needs no session, so a
// client whose session already ended can still drop it.
func (rt *Routes) handleForgetBrowser(w http.ResponseWriter, r *http.Request) {
	browserCookie.Clear(w, r)
	w.WriteHeader(http.StatusNoContent)
}
