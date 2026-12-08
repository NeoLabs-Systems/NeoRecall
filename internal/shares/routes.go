package shares

import (
	"log/slog"
	"net/http"
	"time"

	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neorecall/internal/auth"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
)

// Visitors may open shared pages at most this often per address.
const (
	publicRateWindow = time.Minute
	publicRateLimit  = 60
	maxFormBytes     = 4 << 10
)

type Routes struct {
	Svc     *Service
	Auth    *auth.Authenticator
	Log     *slog.Logger
	limiter *httperr.Limiter
}

func (rt *Routes) Mount(mux *http.ServeMux) {
	reqAuth := rt.Auth.RequireAuth
	read := func(h http.HandlerFunc) http.Handler {
		return reqAuth(rt.Auth.RequireScope("recordings:read", h))
	}
	write := func(h http.HandlerFunc) http.Handler {
		return reqAuth(rt.Auth.RequireScope("recordings:write", h))
	}
	rt.limiter = httperr.NewLimiter(publicRateWindow, publicRateLimit, "RATE_LIMITED", func(r *http.Request) string {
		trust := false
		if rt.Svc != nil && rt.Svc.Cfg != nil {
			trust = rt.Svc.Cfg().TrustProxy
		}
		return "share:" + httperr.ClientIP(r, trust)
	})

	mux.Handle("POST /api/v1/conversations/{id}/shares", write(rt.handleCreate))
	mux.Handle("GET /api/v1/conversations/{id}/shares", read(rt.handleListForConversation))
	mux.Handle("GET /api/v1/shares", read(rt.handleList))
	mux.Handle("DELETE /api/v1/shares/{id}", write(rt.handleRevoke))

	mux.HandleFunc("GET /s/{token}", rt.handlePublic)
	mux.HandleFunc("POST /s/{token}", rt.handlePublic)
}

func (rt *Routes) handleCreate(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	var in CreateInput
	if err := httperr.DecodeJSON(r, &in); err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	link, err := rt.Svc.Create(r.Context(), a.UserID, r.PathValue("id"), in)
	if err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	httpx.WriteJSON(w, http.StatusCreated, link)
}

func (rt *Routes) handleListForConversation(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	items, err := rt.Svc.List(r.Context(), a.UserID, r.PathValue("id"))
	if err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": items})
}

func (rt *Routes) handleList(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	items, err := rt.Svc.List(r.Context(), a.UserID, r.URL.Query().Get("conversationId"))
	if err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"items": items})
}

func (rt *Routes) handleRevoke(w http.ResponseWriter, r *http.Request) {
	a := auth.FromContext(r.Context())
	if err := rt.Svc.Revoke(r.Context(), a.UserID, r.PathValue("id")); err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"success": true})
}

func (rt *Routes) handlePublic(w http.ResponseWriter, r *http.Request) {
	if rt.limiter != nil && !rt.limiter.Allow(w, r, rt.Log) {
		return
	}
	token := r.PathValue("token")
	submitted := r.Method == http.MethodPost
	code := ""
	if submitted {
		r.Body = http.MaxBytesReader(w, r.Body, maxFormBytes)
		if err := r.ParseForm(); err != nil {
			renderPublic(w, http.StatusBadRequest, gonePage())
			return
		}
		code = r.PostForm.Get("code")
	}
	state, snap, err := rt.Svc.Open(r.Context(), token, code, submitted)
	if err != nil {
		if rt.Log != nil {
			rt.Log.Error("shares: open failed", "err", err)
		}
		renderPublic(w, http.StatusInternalServerError, gonePage())
		return
	}
	switch state {
	case OpenOK:
		renderPublic(w, http.StatusOK, momentPage(snap))
	case OpenNeedsCode:
		renderPublic(w, http.StatusOK, codePage(token, ""))
	case OpenWrongCode:
		renderPublic(w, http.StatusUnauthorized, codePage(token, "That code didn’t match. Check it with the person who shared the link."))
	case OpenLocked:
		renderPublic(w, http.StatusForbidden, lockedPage())
	default:
		renderPublic(w, http.StatusNotFound, gonePage())
	}
}
