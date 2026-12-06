package auth

import (
	"context"

	"github.com/NeoLabs-Systems/neolabs-go/servicemail"
)

// serviceMailer sends with the mail setup current at send time, so choosing
// a NeoRouter mailbox in the admin page applies without a restart.
type serviceMailer struct{ s *Service }

func (m serviceMailer) Send(ctx context.Context, to string, msg servicemail.Message) error {
	return m.s.ServiceSender(ctx).Send(ctx, to, msg)
}

// ServiceSender is the sender service mail goes out with right now: through
// the NeoRouter mailbox chosen in the admin page (or NEORECALL_EMAIL_NEOROUTER_MAILBOX)
// while NeoRouter is connected, otherwise SMTP from the environment.
func (s *Service) ServiceSender(ctx context.Context) servicemail.Sender {
	c := s.cfg().Mail
	if s.NeoRouterMailbox != nil {
		if id := s.NeoRouterMailbox(ctx); id != "" {
			c.NeoRouterMailbox = id
		}
	}
	sender := servicemail.Sender{Cfg: c, HTTPClient: s.MailHTTP}
	if c.NeoRouterMailbox == "" {
		return sender
	}
	if s.NeoRouter != nil {
		if base, key := s.NeoRouter(ctx); key != "" {
			sender.Cfg.Enabled = true
			sender.NeoRouter = func(context.Context) (string, string) { return base, key }
			return sender
		}
	}
	// NeoRouter is not connected: SMTP from the environment, if set, is used.
	sender.Cfg.NeoRouterMailbox = ""
	sender.Cfg.Enabled = c.Host != "" && c.From != ""
	return sender
}

// mailer is the Mailer set on the service, or the one following the current
// mail setup.
func (s *Service) mailer() servicemail.Mailer {
	if s.Mailer != nil {
		return s.Mailer
	}
	return serviceMailer{s}
}

// mailEnabled reports whether service mail can be sent at all.
func (s *Service) mailEnabled(ctx context.Context) bool {
	return s.ServiceSender(ctx).Cfg.Enabled
}

// SendTestMail sends a short message to the address so an admin can check
// the mail setup.
func (s *Service) SendTestMail(ctx context.Context, to string) error {
	if !s.mailEnabled(ctx) {
		return servicemail.ErrNotConfigured
	}
	return s.mailer().Send(ctx, to, servicemail.Message{
		Subject: "NeoRecall test email", Title: "Email works",
		Intro: "This is a test from your NeoRecall server. Password resets and email confirmations will be sent the same way.",
	})
}
