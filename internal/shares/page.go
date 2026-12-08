package shares

import (
	"crypto/rand"
	"encoding/base64"
	"fmt"
	"html"
	"net/http"
	"strings"
	"time"
)

func esc(s string) string { return html.EscapeString(s) }

// page is a rendered body plus whether it needs the small script that shows
// times in the visitor's own time zone.
type page struct {
	title string
	body  string
}

func renderPublic(w http.ResponseWriter, status int, p page) {
	nonceBytes := make([]byte, 16)
	_, _ = rand.Read(nonceBytes)
	nonce := base64.RawStdEncoding.EncodeToString(nonceBytes)
	h := w.Header()
	h.Set("Cache-Control", "no-store, max-age=0")
	h.Set("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-"+nonce+"'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'")
	h.Set("Referrer-Policy", "no-referrer")
	h.Set("X-Robots-Tag", "noindex, nofollow, noarchive")
	h.Set("X-Content-Type-Options", "nosniff")
	h.Set("Content-Type", "text/html; charset=utf-8")
	w.WriteHeader(status)
	_, _ = fmt.Fprintf(w, shellTemplate, esc(p.title), p.body, nonce)
}

const shellTemplate = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow"><title>%s · NeoRecall</title><style>
:root{color-scheme:dark light;--bg:#0E1511;--card:#171F1A;--well:#121A15;--ink:#ECEFE5;--ink2:#AEB7A6;--ink3:#838D7D;--line:rgba(224,240,224,.08);--line2:rgba(224,240,224,.14);--gold:#E1B052;--gold2:#EAC272;--goldWash:rgba(225,176,82,.14);--goldInk:#14110A;--sage:#84BA87;--danger:#E07A7A;--sans:Geist,ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;--mono:"Geist Mono",ui-monospace,SFMono-Regular,Menlo,monospace}
@media (prefers-color-scheme: light){:root{--bg:#F4F1E8;--card:#FDFCF8;--well:#F8F5EC;--ink:#1C2117;--ink2:#49503F;--ink3:#7E8470;--line:rgba(28,33,23,.10);--line2:rgba(28,33,23,.16);--gold:#B07D2B;--gold2:#C8943F;--goldWash:rgba(176,125,43,.12);--goldInk:#FDFCF8;--sage:#5E6B4C;--danger:#B4434F}}
*{box-sizing:border-box}html{-webkit-text-size-adjust:100%%}body{margin:0;min-height:100vh;background:var(--bg);color:var(--ink);font-family:var(--sans);-webkit-font-smoothing:antialiased}
main{max-width:680px;margin:0 auto;padding:28px 20px 48px;display:flex;flex-direction:column;gap:20px}
.brand{display:flex;align-items:center;gap:8px;font-size:13px}.brand b{font-weight:700}.brand span{color:var(--ink3)}
.mark{width:28px;height:28px;border-radius:9px;background:var(--goldWash);display:grid;place-items:center}
h1{margin:0;font-size:clamp(24px,4vw,30px);line-height:1.2;font-weight:800;letter-spacing:-.01em}
h2{margin:0;font-size:12px;font-weight:700;color:var(--ink2);text-transform:uppercase;letter-spacing:.06em}
.meta{font-size:13px;color:var(--ink2)}.by{font-size:12.5px;color:var(--ink3)}
.summary{margin:0;font-size:15.5px;line-height:1.65}
section{display:flex;flex-direction:column;gap:10px}
.card{border-radius:16px;background:var(--card);border:1px solid var(--line)}
.row{padding:12px 14px;border-top:1px solid var(--line)}.row:first-child{border-top:0}
.who{font-family:var(--mono);font-size:11.5px;color:var(--ink3)}.said{font-size:15px;line-height:1.55;margin-top:3px;overflow-wrap:anywhere}
.task{display:flex;gap:10px;align-items:flex-start}.box{flex:none;width:18px;height:18px;margin-top:2px;border-radius:6px;border:1.5px solid var(--line2);display:grid;place-items:center}
.done .box{background:var(--sage);border-color:var(--sage)}.done .txt{color:var(--ink3);text-decoration:line-through}
.txt{font-size:14.5px;line-height:1.5}.kind{font-family:var(--mono);font-size:10.5px;letter-spacing:.08em;text-transform:uppercase;color:var(--ink3);margin-top:2px}
.chips{display:flex;flex-wrap:wrap;gap:6px}.chip{padding:4px 10px;border-radius:999px;border:1px solid var(--line2);font-size:12.5px;color:var(--ink2)}
.note{font-size:12.5px;line-height:1.5;color:var(--ink3)}.rule{height:1px;background:var(--line)}
.panel{padding:22px 20px;border-radius:18px;border:1px solid var(--line2);background:var(--well);display:flex;flex-direction:column;gap:10px;align-items:flex-start}
.panel b{font-size:17px}.panel p{margin:0;font-size:14px;line-height:1.55;color:var(--ink2)}
label{font-size:13px;font-weight:700}input{width:100%%;max-width:240px;padding:12px 14px;border-radius:12px;border:1px solid var(--line2);background:var(--card);color:var(--ink);font:600 20px var(--mono);letter-spacing:.3em;outline:none}
input:focus-visible{border-color:var(--gold);box-shadow:0 0 0 3px var(--goldWash)}
button{min-height:44px;padding:0 20px;border-radius:999px;border:0;background:var(--gold);color:var(--goldInk);font:700 14px var(--sans);cursor:pointer}button:hover{background:var(--gold2)}button:focus-visible{outline:2px solid var(--gold2);outline-offset:2px}
.err{color:var(--danger);font-size:13.5px}
</style></head><body><main>
<div class="brand"><div class="mark" aria-hidden="true"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" style="color:var(--gold)"><path d="M4 19V5l8 6 8-6v14"/></svg></div><b>NeoRecall</b><span>· shared moment</span></div>
%s
</main><script nonce="%s">(function(){try{var d=new Intl.DateTimeFormat(undefined,{weekday:'long',year:'numeric',month:'short',day:'numeric'});var t=new Intl.DateTimeFormat(undefined,{hour:'numeric',minute:'2-digit'});var s=new Intl.DateTimeFormat(undefined,{year:'numeric',month:'short',day:'numeric'});document.querySelectorAll('time[datetime]').forEach(function(el){var v=new Date(el.getAttribute('datetime'));if(isNaN(v))return;var f=el.getAttribute('data-f');el.textContent=f==='t'?t.format(v):f==='d'?s.format(v):d.format(v)+' · '+t.format(v);});}catch(e){}})();</script></body></html>`

func parseStamp(v string) (time.Time, bool) {
	for _, layout := range []string{time.RFC3339Nano, "2006-01-02T15:04:05.000Z", time.RFC3339} {
		if t, err := time.Parse(layout, v); err == nil {
			return t.UTC(), true
		}
	}
	return time.Time{}, false
}

// timeTag renders a time in UTC, which the page script replaces with the
// visitor's local time. f is "" (date and time), "t" (time) or "d" (date).
func timeTag(v, f string) string {
	t, ok := parseStamp(v)
	if !ok {
		return ""
	}
	text := t.Format("Monday, Jan 2, 2006 · 15:04 UTC")
	switch f {
	case "t":
		text = t.Format("15:04 UTC")
	case "d":
		text = t.Format("Jan 2, 2006")
	}
	attr := ""
	if f != "" {
		attr = ` data-f="` + f + `"`
	}
	return `<time datetime="` + esc(t.Format(time.RFC3339)) + `"` + attr + `>` + esc(text) + `</time>`
}

func durationText(start, end string) string {
	a, ok1 := parseStamp(start)
	b, ok2 := parseStamp(end)
	if !ok1 || !ok2 || !b.After(a) {
		return ""
	}
	mins := int(b.Sub(a).Round(time.Minute) / time.Minute)
	switch {
	case mins < 1:
		return "under a minute"
	case mins < 60:
		return fmt.Sprintf("%d min", mins)
	default:
		h, m := mins/60, mins%60
		if m == 0 {
			return fmt.Sprintf("%d h", h)
		}
		return fmt.Sprintf("%d h %d min", h, m)
	}
}

func momentPage(s *Snapshot) page {
	var b strings.Builder
	sharer := "the person who shared it"
	if s.SharedBy != "" {
		sharer = s.SharedBy
	}
	b.WriteString(`<header style="display:flex;flex-direction:column;gap:8px"><h1>` + esc(s.Title) + `</h1><div class="meta">` + timeTag(s.StartedAt, ""))
	if d := durationText(s.StartedAt, s.EndedAt); d != "" {
		b.WriteString(` · ` + esc(d))
	}
	b.WriteString(`</div>`)
	if s.SharedBy != "" {
		b.WriteString(`<div class="by">Shared by ` + esc(s.SharedBy) + `</div>`)
	}
	b.WriteString(`</header>`)

	if s.Summary != "" {
		b.WriteString(`<p class="summary">` + esc(s.Summary) + `</p>`)
	}
	if len(s.Topics) > 0 {
		b.WriteString(`<div class="chips" aria-label="Topics">`)
		for _, t := range s.Topics {
			b.WriteString(`<span class="chip">` + esc(t) + `</span>`)
		}
		b.WriteString(`</div>`)
	}
	if len(s.Tasks) > 0 {
		b.WriteString(`<section><h2>Tasks and promises</h2><div class="card">`)
		for _, t := range s.Tasks {
			done := t.Status == "completed"
			cls := "row task"
			if done {
				cls += " done"
			}
			mark := ""
			state := "Open"
			if done {
				state = "Done"
				mark = `<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="#0E1511" stroke-width="3" aria-hidden="true"><path d="M5 12l5 5 9-10"/></svg>`
			}
			kind := "Task"
			if t.Kind == "promise" {
				kind = "Promise"
			}
			due := ""
			if t.DueAt != nil {
				due = ` · due ` + timeTag(*t.DueAt, "d")
			}
			b.WriteString(`<div class="` + cls + `"><span class="box" role="img" aria-label="` + state + `">` + mark + `</span><div><div class="txt">` + esc(t.Text) + `</div><div class="kind">` + kind + due + `</div></div></div>`)
		}
		b.WriteString(`</div></section>`)
	}
	if len(s.Lines) > 0 {
		b.WriteString(`<section><h2>From the conversation</h2><div class="card">`)
		for _, l := range s.Lines {
			b.WriteString(`<div class="row"><div class="who">` + esc(l.Speaker) + ` · ` + timeTag(l.At, "t") + `</div><div class="said">` + esc(l.Text) + `</div></div>`)
		}
		b.WriteString(`</div>`)
		if s.TotalLines > len(s.Lines) {
			noun := "lines"
			if len(s.Lines) == 1 {
				noun = "line"
			}
			b.WriteString(fmt.Sprintf(`<div class="note">%d %s picked from a longer conversation.</div>`, len(s.Lines), noun))
		}
		b.WriteString(`</section>`)
	}
	b.WriteString(`<div class="rule"></div><div class="note">This page only shows what ` + esc(sharer) + ` chose to share. It isn’t listed anywhere, and it stops working when the link expires or they stop sharing.</div>`)
	return page{title: s.Title, body: b.String()}
}

func codePage(token, errMsg string) page {
	errHTML := ""
	if errMsg != "" {
		errHTML = `<div class="err" role="alert">` + esc(errMsg) + `</div>`
	}
	body := `<form class="panel" method="post" action="/s/` + esc(token) + `" autocomplete="off">` +
		`<b>Enter the code to open this moment</b><p>The person who shared this link gave you a 6-digit code with it.</p>` + errHTML +
		`<label for="code">Code</label><input id="code" name="code" inputmode="numeric" pattern="[0-9 ]*" maxlength="12" autocomplete="one-time-code" required autofocus>` +
		`<button type="submit">Open moment</button></form>`
	return page{title: "Shared moment", body: body}
}

func lockedPage() page {
	return page{title: "Shared moment", body: `<div class="panel" role="alert"><b>This link is locked</b><p>The code was entered wrongly too many times. Ask the person who shared it for a new link.</p></div>`}
}

func gonePage() page {
	return page{title: "Shared moment", body: `<div class="panel"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true" style="color:var(--ink2)"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg><b>This shared moment isn’t available anymore</b><p>The link expired or the person who shared it stopped sharing. Ask them for a new link.</p></div>`}
}
