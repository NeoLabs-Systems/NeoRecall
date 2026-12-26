package neorouter

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/httpx"
	"github.com/NeoLabs-Systems/neolabs-go/servicemail"
	"github.com/NeoLabs-Systems/neorecall/internal/audit"
	"github.com/NeoLabs-Systems/neorecall/internal/auth"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
)

// keyMailbox holds the NeoRouter mailbox service mail is sent from; unset
// means SMTP from the environment.
const keyMailbox = "email.neorouter_mailbox"

// codeMailOff is NeoRouter with its email extension switched off.
const (
	codeMailOff    = "NEOROUTER_MAIL_OFF"
	messageMailOff = "Email is turned off in NeoRouter. Turn it on there under Extensions."
)

// MailConnection is the live connection for servicemail: the API base and
// key, or empty strings when NeoRouter is not connected.
func (s *Service) MailConnection(ctx context.Context) (baseURL, key string) {
	conn, err := s.Get(ctx)
	if err != nil || conn == nil {
		return "", ""
	}
	return conn.APIBase, conn.APIKey
}

// HTTPClient is the client NeoRouter is reached with.
func (s *Service) HTTPClient() *http.Client { return s.httpClient() }

// Mailbox is the NeoRouter mailbox chosen for service mail, "" for none.
func (s *Service) Mailbox(ctx context.Context) string {
	if s.DB == nil {
		return ""
	}
	var raw, id string
	if err := s.DB.R.QueryRowContext(ctx, `SELECT value_json FROM app_settings WHERE key=?`, keyMailbox).Scan(&raw); err != nil {
		return ""
	}
	if json.Unmarshal([]byte(raw), &id) != nil {
		return ""
	}
	return id
}

// SetMailbox chooses the NeoRouter mailbox for service mail; "" goes back to
// the server settings.
func (s *Service) SetMailbox(ctx context.Context, id string) error {
	if id == "" {
		_, err := s.DB.W.ExecContext(ctx, `DELETE FROM app_settings WHERE key=?`, keyMailbox)
		return err
	}
	b, _ := json.Marshal(id)
	_, err := s.DB.W.ExecContext(ctx, `INSERT INTO app_settings (key, value_json) VALUES (?, ?)
		ON CONFLICT(key) DO UPDATE SET value_json=excluded.value_json, updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now')`, keyMailbox, string(b))
	return err
}

// MailboxOption is a mailbox as the admin page lists it.
type MailboxOption struct {
	ID           string `json:"id"`
	Name         string `json:"name"`
	EmailAddress string `json:"emailAddress"`
	DisplayName  string `json:"displayName"`
}

// SendableMailboxes lists the mailboxes this app's key may send from.
func (s *Service) SendableMailboxes(ctx context.Context, conn *Connection) ([]MailboxOption, error) {
	boxes, err := servicemail.SendableNeoRouterMailboxes(ctx, s.httpClient(), conn.APIBase, conn.APIKey)
	if err != nil {
		return nil, err
	}
	out := make([]MailboxOption, 0, len(boxes))
	for _, m := range boxes {
		out = append(out, MailboxOption{ID: m.ID, Name: m.Name, EmailAddress: m.EmailAddress, DisplayName: m.DisplayName})
	}
	return out, nil
}

// handleEmail reports the service mail choice and the mailboxes to pick from.
// The key never leaves the server.
func (rt *Routes) handleEmail(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	conn, _ := rt.Svc.Get(ctx)
	smtp := rt.Svc.cfg().Mail
	out := map[string]any{
		"connected":      conn != nil,
		"mailbox":        nil,
		"mailboxes":      []MailboxOption{},
		"mailOff":        false,
		"error":          nil,
		"smtpConfigured": smtp.Host != "" && smtp.From != "",
	}
	if id := rt.Svc.Mailbox(ctx); id != "" {
		out["mailbox"] = id
	}
	if conn != nil {
		boxes, err := rt.Svc.SendableMailboxes(ctx, conn)
		if errors.Is(err, servicemail.ErrNeoRouterMailOff) {
			out["mailOff"] = true
			out["error"] = messageMailOff
		} else if err != nil {
			out["error"] = "NeoRouter could not list its mailboxes. Try again later."
			rt.Log.Warn("NeoRouter mailboxes could not be listed", "error", err)
		} else {
			out["mailboxes"] = boxes
		}
	}
	httpx.WriteJSON(w, http.StatusOK, out)
}

func (rt *Routes) handleSetEmail(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	a := auth.FromContext(ctx)
	var body struct {
		Mailbox *string `json:"mailbox"`
	}
	if err := httperr.DecodeJSON(r, &body); err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	id := ""
	if body.Mailbox != nil {
		id = strings.TrimSpace(*body.Mailbox)
	}
	if id != "" {
		conn, _ := rt.Svc.Get(ctx)
		if conn == nil {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "NEOROUTER_NOT_CONNECTED", "Connect NeoRouter first."))
			return
		}
		boxes, err := rt.Svc.SendableMailboxes(ctx, conn)
		if errors.Is(err, servicemail.ErrNeoRouterMailOff) {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusConflict, codeMailOff, messageMailOff))
			return
		}
		if err != nil {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadGateway, "NEOROUTER_UNREACHABLE", "NeoRouter could not list its mailboxes. Try again later."))
			return
		}
		found := false
		for _, m := range boxes {
			found = found || m.ID == id
		}
		if !found {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "VALIDATION_ERROR", "NeoRouter does not let this app send from that mailbox."))
			return
		}
	}
	if err := rt.Svc.SetMailbox(ctx, id); err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	_ = audit.Record(ctx, rt.Svc.DB, audit.Entry{
		ActorType: "admin", ActorID: a.UserID, Action: "email_sender_updated", IPAddress: httperr.ClientIP(r, false),
		Metadata: map[string]any{"neorouterMailbox": id},
	})
	var mailbox any
	if id != "" {
		mailbox = id
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"mailbox": mailbox})
}

// handleTestEmail sends a test message to the admin's own address.
func (rt *Routes) handleTestEmail(w http.ResponseWriter, r *http.Request) {
	ctx := r.Context()
	a := auth.FromContext(ctx)
	svc := rt.Auth.Service
	user, err := svc.FindUserByID(ctx, a.UserID)
	if err != nil {
		httperr.WriteError(w, r, rt.Log, err)
		return
	}
	if user == nil || user.Email == nil || *user.Email == "" {
		httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "EMAIL_MISSING", "Add an email address to your account first."))
		return
	}
	if err := svc.SendTestMail(ctx, *user.Email); err != nil {
		if errors.Is(err, servicemail.ErrNeoRouterMailOff) {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusConflict, codeMailOff, messageMailOff))
			return
		}
		if errors.Is(err, servicemail.ErrNotConfigured) {
			httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadRequest, "EMAIL_NOT_CONFIGURED", "Email is not set up on this server."))
			return
		}
		rt.Log.Warn("test email failed", "error", err)
		httperr.WriteError(w, r, rt.Log, httperr.New(http.StatusBadGateway, "EMAIL_SEND_FAILED", "The test email could not be sent."))
		return
	}
	httpx.WriteJSON(w, http.StatusOK, map[string]any{"sentTo": *user.Email})
}
