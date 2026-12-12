package httperr

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func TestWriteErrorSkipsLogWhenClientHungUp(t *testing.T) {
	var buf bytes.Buffer
	log := slog.New(slog.NewTextHandler(&buf, nil))

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/conversations/timeline", nil).WithContext(ctx)
	WriteError(httptest.NewRecorder(), req, log, errors.New("sqlite3: interrupted"))
	if buf.Len() != 0 {
		t.Fatalf("a request the client cancelled was logged: %s", buf.String())
	}

	req = httptest.NewRequest(http.MethodGet, "/api/v1/conversations/timeline", nil)
	WriteError(httptest.NewRecorder(), req, log, errors.New("disk full"))
	if !strings.Contains(buf.String(), "request failed") {
		t.Fatalf("a real server error was not logged: %q", buf.String())
	}
}
