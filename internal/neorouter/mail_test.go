package neorouter_test

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/dbx"
	"github.com/NeoLabs-Systems/neolabs-go/servicemail"
	"github.com/NeoLabs-Systems/neorecall/internal/auth"
	"github.com/NeoLabs-Systems/neorecall/internal/config"
	"github.com/NeoLabs-Systems/neorecall/internal/crypto"
	"github.com/NeoLabs-Systems/neorecall/internal/neorouter"
	"github.com/NeoLabs-Systems/neorecall/internal/schema"
)

// fakeRouter answers the NeoRouter mail API for one key.
type fakeRouter struct {
	mu   sync.Mutex
	sent []map[string]any
	auth []string
	off  bool // the email extension is turned off
}

func (f *fakeRouter) turnMailOff(off bool) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.off = off
}

// startSMTP is a plain-text SMTP server that hands over each message it gets.
func startSMTP(t *testing.T) (port int, received <-chan string) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = ln.Close() })
	out := make(chan string, 4)
	serve := func(c net.Conn) {
		defer c.Close()
		in := bufio.NewScanner(c)
		reply := func(line string) { _, _ = io.WriteString(c, line+"\r\n") }
		reply("220 fake ESMTP")
		for in.Scan() {
			switch verb := strings.ToUpper(strings.Fields(in.Text() + " x")[0]); verb {
			case "DATA":
				reply("354 go on")
				var msg strings.Builder
				for in.Scan() && in.Text() != "." {
					msg.WriteString(in.Text() + "\n")
				}
				out <- msg.String()
				reply("250 ok")
			case "QUIT":
				reply("221 bye")
				return
			default:
				reply("250 ok")
			}
		}
	}
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go serve(c)
		}
	}()
	return ln.Addr().(*net.TCPAddr).Port, out
}

func (f *fakeRouter) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	f.mu.Lock()
	f.auth = append(f.auth, r.Header.Get("Authorization"))
	off := f.off
	f.mu.Unlock()
	if off {
		w.WriteHeader(http.StatusForbidden)
		_, _ = w.Write([]byte(`{"error":{"code":"EXTENSION_OFF","message":"Email is turned off for this account.","details":{"extension":"mail"}}}`))
		return
	}
	switch {
	case r.Method == "GET" && r.URL.Path == "/v1/mail/mailboxes":
		_, _ = w.Write([]byte(`{"mailboxes":[
			{"id":"mb_send","name":"Service","emailAddress":"service@example.com","displayName":"NeoRecall","permissions":["read","send"]},
			{"id":"mb_read","name":"Inbox","emailAddress":"me@example.com","displayName":"","permissions":["read"]}]}`))
	case r.Method == "POST" && r.URL.Path == "/v1/mail/mailboxes/mb_send/send":
		var body map[string]any
		_ = json.NewDecoder(r.Body).Decode(&body)
		f.mu.Lock()
		f.sent = append(f.sent, body)
		f.mu.Unlock()
		_, _ = w.Write([]byte(`{"ok":true}`))
	default:
		w.WriteHeader(http.StatusNotFound)
		_, _ = w.Write([]byte(`{"error":{"code":"NOT_FOUND","message":"not found"}}`))
	}
}

func TestServiceMailThroughANeoRouterMailbox(t *testing.T) {
	ctx := context.Background()
	home := t.TempDir()
	cfg, err := config.Load(func(k string) string {
		switch k {
		case "NEORECALL_HOME":
			return home
		case "NEORECALL_PUBLIC_URL":
			return "https://recall.example"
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
	cfgFn := func() config.Config { return cfg }
	keyFn := func() ([]byte, error) { return crypto.MasterKey(cfg.Paths.SecretKey) }
	log := slog.New(slog.NewTextHandler(io.Discard, nil))

	router := &fakeRouter{}
	mock := httptest.NewServer(router)
	defer mock.Close()

	nrSvc := &neorouter.Service{DB: db, Cfg: cfgFn, MasterKey: keyFn, HTTP: mock.Client(), Log: log}
	authSvc := auth.NewService(db, cfgFn, keyFn)
	authSvc.NeoRouterMailbox, authSvc.NeoRouter, authSvc.MailHTTP = nrSvc.Mailbox, nrSvc.MailConnection, mock.Client()
	authn := &auth.Authenticator{Service: authSvc, Log: log}
	mux := http.NewServeMux()
	auth.NewRoutes(authSvc, authn, log).Mount(mux)
	(&neorouter.Routes{Svc: nrSvc, Auth: authn, Log: log}).Mount(mux)

	email := "admin@example.com"
	_, session, err := authSvc.Register(ctx, "admin1", &email, "Orchid-Tram-58-Lagoon", auth.RequestContext{})
	if err != nil {
		t.Fatal(err)
	}
	call := func(method, path, body string) (int, map[string]any, string) {
		t.Helper()
		req := httptest.NewRequest(method, path, strings.NewReader(body))
		req.Header.Set("Authorization", "Bearer "+session.Token)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, req)
		out := map[string]any{}
		_ = json.Unmarshal(rec.Body.Bytes(), &out)
		return rec.Code, out, rec.Body.String()
	}

	if code, out, _ := call("GET", "/api/v1/admin/neorouter/email", ""); code != 200 || out["connected"] != false {
		t.Fatal(code, out)
	}
	if code, _, _ := call("PUT", "/api/v1/admin/neorouter/email", `{"mailbox":"mb_send"}`); code != 400 {
		t.Fatal("a mailbox was chosen without NeoRouter:", code)
	}
	if authSvc.PasswordResetAvailable() {
		t.Fatal("password reset offered without any mail setup")
	}

	if err := nrSvc.ApplyConnection(ctx, mock.URL+"/v1", "nr-secret-key"); err != nil {
		t.Fatal(err)
	}
	code, out, raw := call("GET", "/api/v1/admin/neorouter/email", "")
	if code != 200 || out["connected"] != true || out["mailbox"] != nil || out["smtpConfigured"] != false {
		t.Fatal(code, out)
	}
	if boxes, _ := out["mailboxes"].([]any); len(boxes) != 1 || boxes[0].(map[string]any)["id"] != "mb_send" {
		t.Fatal("only sendable mailboxes should be listed:", out["mailboxes"])
	}
	if strings.Contains(raw, "nr-secret-key") {
		t.Fatal("the NeoRouter key leaked")
	}

	if code, _, _ := call("PUT", "/api/v1/admin/neorouter/email", `{"mailbox":"mb_read"}`); code != 400 {
		t.Fatal("a read-only mailbox was accepted:", code)
	}
	if code, out, _ := call("PUT", "/api/v1/admin/neorouter/email", `{"mailbox":"mb_send"}`); code != 200 || out["mailbox"] != "mb_send" {
		t.Fatal(code, out)
	}
	if !authSvc.PasswordResetAvailable() {
		t.Fatal("password reset not offered with a NeoRouter mailbox")
	}

	if code, out, _ := call("POST", "/api/v1/admin/neorouter/email/test", ""); code != 200 || out["sentTo"] != email {
		t.Fatal(code, out)
	}
	router.mu.Lock()
	if len(router.sent) != 1 {
		router.mu.Unlock()
		t.Fatal("expected one send, got", len(router.sent))
	}
	sent := router.sent[0]
	if to, _ := sent["to"].([]any); len(to) != 1 || to[0] != email || sent["saveToSent"] != false {
		t.Fatal("unexpected send:", sent)
	}
	for _, h := range router.auth {
		if h != "Bearer nr-secret-key" {
			t.Fatal("unexpected authorization:", h)
		}
	}
	router.mu.Unlock()

	// With NeoRouter's email extension off the admin learns why, and the
	// chosen mailbox is kept for when it is on again.
	router.turnMailOff(true)
	code, out, _ = call("GET", "/api/v1/admin/neorouter/email", "")
	if code != 200 || out["mailOff"] != true || out["mailbox"] != "mb_send" || !strings.Contains(out["error"].(string), "Extensions") {
		t.Fatal(code, out)
	}
	if code, _, raw := call("PUT", "/api/v1/admin/neorouter/email", `{"mailbox":"mb_send"}`); code != 409 || !strings.Contains(raw, "NEOROUTER_MAIL_OFF") {
		t.Fatal("choosing a mailbox while email is off:", code, raw)
	}
	if code, _, raw := call("POST", "/api/v1/admin/neorouter/email/test", ""); code != 409 || !strings.Contains(raw, "NEOROUTER_MAIL_OFF") {
		t.Fatal("test email while email is off and SMTP is not set:", code, raw)
	}
	if err := authSvc.SendTestMail(ctx, email); !errors.Is(err, servicemail.ErrNotConfigured) {
		t.Fatal("account emails should see that no email is set up:", err)
	}

	// SMTP from the environment steps in while it is off.
	port, received := startSMTP(t)
	withoutSMTP := cfg.Mail
	cfg.Mail.Host, cfg.Mail.Port, cfg.Mail.From, cfg.Mail.RequireTLS = "127.0.0.1", port, "smtp@example.com", false
	if code, out, _ := call("POST", "/api/v1/admin/neorouter/email/test", ""); code != 200 || out["sentTo"] != email {
		t.Fatal("SMTP did not step in:", code, out)
	}
	if msg := <-received; !strings.Contains(msg, "smtp@example.com") {
		t.Fatal("unexpected SMTP message:", msg)
	}

	// Once it is on again the mailbox is used, with nothing to set up.
	router.turnMailOff(false)
	if code, _, _ := call("POST", "/api/v1/admin/neorouter/email/test", ""); code != 200 {
		t.Fatal(code)
	}
	router.mu.Lock()
	if len(router.sent) != 2 || len(received) != 0 {
		t.Error("the mailbox was not used again:", len(router.sent), len(received))
	}
	router.mu.Unlock()
	cfg.Mail = withoutSMTP

	if code, _, _ := call("PUT", "/api/v1/admin/neorouter/email", `{"mailbox":null}`); code != 200 || nrSvc.Mailbox(ctx) != "" {
		t.Fatal("the choice was not cleared:", code)
	}
	if code, _, _ := call("POST", "/api/v1/admin/neorouter/email/test", ""); code != 400 {
		t.Fatal("a test email was sent without any mail setup:", code)
	}

	if err := nrSvc.SetMailbox(ctx, "mb_send"); err != nil {
		t.Fatal(err)
	}
	if err := nrSvc.Disconnect(ctx); err != nil {
		t.Fatal(err)
	}
	if nrSvc.Mailbox(ctx) != "" || authSvc.PasswordResetAvailable() {
		t.Fatal("the mailbox outlived the NeoRouter connection")
	}
}
