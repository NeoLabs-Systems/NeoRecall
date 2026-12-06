package auth

import (
	"context"
	"database/sql"
	"fmt"
	"net/http"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/account"
	"github.com/NeoLabs-Systems/neolabs-go/userid"
	"github.com/NeoLabs-Systems/neorecall/internal/audit"
	"github.com/NeoLabs-Systems/neorecall/internal/crypto"
	"github.com/NeoLabs-Systems/neorecall/internal/httperr"
	"github.com/google/uuid"
)

type sessionRevoker struct{ s *Service }

func (r sessionRevoker) DestroyForUser(ctx context.Context, userID string) error {
	return r.s.LogoutAll(ctx, userID)
}

// AdminHandlers builds the shared neolabs-go/account admin provisioning
// handlers wired to NeoRecall's users table, sessions, and audit log.
func (s *Service) AdminHandlers() *account.AdminHandlers {
	prov := &account.AdminProvisioner{
		DB:            s.DB.W,
		Directory:     Directory{DB: s.DB},
		Revoker:       sessionRevoker{s},
		RequireEmail:  false,
		LoginLinkPath: "/app/",
		HashPassword:  crypto.HashPassword,
		ValidatePassword: func(password string, in account.CreateUserInput) error {
			return ValidateNewPassword(password, in.Username, in.Email)
		},
		InsertUser: func(ctx context.Context, in account.CreateUserInput, hash string, mustChange bool) (account.Account, any, error) {
			role := "user"
			if in.Admin {
				role = "admin"
			}
			mustFlag := 0
			if mustChange {
				mustFlag = 1
			}
			id := uuid.NewString()
			tx, err := s.DB.W.BeginTx(ctx, nil)
			if err != nil {
				return account.Account{}, nil, fmt.Errorf("auth: begin admin create: %w", err)
			}
			defer tx.Rollback()
			var exists int
			if err := tx.QueryRowContext(ctx, `SELECT 1 FROM users WHERE username = ? COLLATE NOCASE`, in.Username).Scan(&exists); err == nil {
				return account.Account{}, nil, account.ErrUsernameTaken
			} else if err != sql.ErrNoRows {
				return account.Account{}, nil, err
			}
			if in.Email != "" {
				if err := tx.QueryRowContext(ctx, `SELECT 1 FROM users WHERE email = ? COLLATE NOCASE`, in.Email).Scan(&exists); err == nil {
					return account.Account{}, nil, account.ErrEmailTaken
				} else if err != sql.ErrNoRows {
					return account.Account{}, nil, err
				}
			}
			if _, err := tx.ExecContext(ctx,
				`INSERT INTO users (id, username, email, password_hash, role, must_change_password) VALUES (?, ?, ?, ?, ?, ?)`,
				id, in.Username, nullableStr(in.Email), hash, role, mustFlag); err != nil {
				return account.Account{}, nil, fmt.Errorf("auth: admin insert user: %w", err)
			}
			if err := tx.Commit(); err != nil {
				return account.Account{}, nil, err
			}
			u, err := s.FindUserByID(ctx, id)
			if err != nil {
				return account.Account{}, nil, err
			}
			return account.Account{
				ID:       userid.ID(u.ID),
				Username: u.Username,
				Email:    in.Email,
				Admin:    u.Role == "admin",
			}, u, nil
		},
		SetPassword: func(ctx context.Context, id userid.ID, hash string, mustChange bool) error {
			mustFlag := 0
			if mustChange {
				mustFlag = 1
			}
			res, err := s.DB.W.ExecContext(ctx,
				`UPDATE users SET password_hash = ?, must_change_password = ? WHERE id = ?`,
				hash, mustFlag, string(id))
			if err != nil {
				return err
			}
			n, err := res.RowsAffected()
			if err != nil {
				return err
			}
			if n == 0 {
				return account.ErrNotFound
			}
			return nil
		},
		OnAudit: func(ctx context.Context, ev account.AdminEvent) {
			_ = audit.Record(ctx, s.DB, audit.Entry{
				ActorType:      "admin",
				ActorID:        string(ev.ActorID),
				AffectedUserID: string(ev.SubjectID),
				Action:         string(ev.Action),
				Metadata:       ev.Detail,
			})
		},
	}
	return &account.AdminHandlers{
		Provisioner: prov,
		Identify: func(r *http.Request) (userid.ID, bool) {
			a := FromContext(r.Context())
			if a == nil {
				return "", false
			}
			return userid.ID(a.UserID), true
		},
		WriteError: func(w http.ResponseWriter, r *http.Request, err error) {
			httperr.WriteError(w, r, nil, httpError(err))
		},
		Origin: func(r *http.Request) string {
			scheme := "http"
			if r.TLS != nil || (s.cfg().TrustProxy && strings.EqualFold(r.Header.Get("X-Forwarded-Proto"), "https")) {
				scheme = "https"
			}
			return scheme + "://" + r.Host
		},
		CreateSession: func(ctx context.Context, r *http.Request, a account.Account) (any, error) {
			var has2FA bool
			if err := s.DB.R.QueryRowContext(ctx, `SELECT EXISTS(SELECT 1 FROM user_two_factor WHERE user_id = ? AND pending = 0)`, string(a.ID)).Scan(&has2FA); err != nil {
				return nil, err
			}
			if has2FA {
				return nil, httperr.New(http.StatusUnauthorized, "TWO_FACTOR_REQUIRED", "A two-factor authentication code is required.")
			}
			u, err := s.FindUserByID(ctx, string(a.ID))
			if err != nil || u == nil {
				return nil, account.ErrLoginLinkInvalid
			}
			_, _ = s.DB.W.ExecContext(ctx, `UPDATE users SET last_login_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ?`, u.ID)
			sess, err := s.CreateSession(ctx, u.ID, RequestContext{
				IPAddress: httperr.ClientIP(r, s.cfg().TrustProxy),
				UserAgent: r.Header.Get("User-Agent"),
			})
			if err != nil {
				return nil, err
			}
			return map[string]any{"user": u, "session": sess}, nil
		},
	}
}
