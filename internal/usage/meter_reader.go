package usage

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"time"

	"github.com/NeoLabs-Systems/neorecall/internal/timeutil"
)

func finiteLimit(v int) *int {
	if v > 0 {
		cp := v
		return &cp
	}
	return nil
}

func resolveLimit(custom sql.NullInt64, inherited *int) *int {
	if !custom.Valid {
		return inherited
	}
	if custom.Int64 > 0 {
		v := int(custom.Int64)
		return &v
	}
	return nil
}

// Both ordinary reads and reservation transactions use the same meter policy.
type meterReader interface {
	QueryContext(context.Context, string, ...any) (*sql.Rows, error)
	QueryRowContext(context.Context, string, ...any) *sql.Row
}

func (s *Service) installDefaults(ctx context.Context, q meterReader) (InstallDefaults, error) {
	c := s.cfg()
	defs := InstallDefaults{
		AITokens4h: c.AITokens4h, AITokensWeekly: c.AITokensWeekly,
		TranscriptionSeconds4h: c.TranscriptionSeconds4h, TranscriptionSecondsWeekly: c.TranscriptionSecondsWeekly,
	}
	values := map[string]*int{
		"aiTokens4h": &defs.AITokens4h, "aiTokensWeekly": &defs.AITokensWeekly,
		"transcriptionSeconds4h": &defs.TranscriptionSeconds4h, "transcriptionSecondsWeekly": &defs.TranscriptionSecondsWeekly,
	}
	rows, err := q.QueryContext(ctx, `SELECT key,value_json FROM app_settings
		WHERE key IN ('aiTokens4h','aiTokensWeekly','transcriptionSeconds4h','transcriptionSecondsWeekly')`)
	if err != nil {
		return InstallDefaults{}, err
	}
	defer rows.Close()
	for rows.Next() {
		var name, raw string
		if err := rows.Scan(&name, &raw); err != nil {
			return InstallDefaults{}, err
		}
		var v *int
		if err := json.Unmarshal([]byte(raw), &v); err != nil || v == nil || *v < 0 {
			return InstallDefaults{}, fmt.Errorf("invalid usage setting %s", name)
		}
		*values[name] = *v
	}
	return defs, rows.Err()
}

type usageRow struct {
	Amount    int
	CreatedAt string
}

func usageRows(ctx context.Context, q meterReader, userID, meter string, d time.Duration) ([]usageRow, error) {
	cutoff := timeutil.FormatISO(time.Now().Add(-d))
	statement := `SELECT CAST((duration_ms + 999) / 1000 AS INTEGER), created_at FROM transcription_usage WHERE user_id=? AND created_at>? ORDER BY created_at ASC`
	if meter == "ai" {
		statement = `SELECT COALESCE(prompt_tokens, 0) + COALESCE(completion_tokens, 0), completed_at FROM ai_requests WHERE user_id=? AND state='succeeded' AND completed_at>? ORDER BY completed_at ASC`
	}
	rows, err := q.QueryContext(ctx, statement, userID, cutoff)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []usageRow
	for rows.Next() {
		var r usageRow
		if err := rows.Scan(&r.Amount, &r.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func reservedAmount(ctx context.Context, q meterReader, userID, meter string) (int, error) {
	var total int
	err := q.QueryRowContext(ctx, `SELECT COALESCE(SUM(amount),0) FROM usage_reservations
		WHERE user_id=? AND meter=? AND expires_at>?`, userID, meter, timeutil.NowISO()).Scan(&total)
	return total, err
}

func nextDecreaseAt(rows []usageRow, d time.Duration, used int, limit *int) *string {
	if limit == nil {
		return nil
	}
	reqExpiry := 1
	if used >= *limit {
		reqExpiry = used - *limit + 1
	}
	toExpire := 0
	for _, r := range rows {
		if r.Amount <= 0 {
			continue
		}
		toExpire += r.Amount
		if toExpire < reqExpiry {
			continue
		}
		if t, err := timeutil.ParseISO(r.CreatedAt); err == nil {
			res := timeutil.FormatISO(t.Add(d))
			return &res
		}
		return nil
	}
	return nil
}

type accountLimits struct{ ai4h, aiW, tr4h, trW sql.NullInt64 }

func meterSnapshot(ctx context.Context, q meterReader, userID, meter string, includeReservations bool, defs InstallDefaults, limits accountLimits) (MeterSnapshot, error) {
	var c4h, cW sql.NullInt64
	var d4h, dW *int
	if meter == "ai" {
		c4h, cW = limits.ai4h, limits.aiW
		d4h, dW = finiteLimit(defs.AITokens4h), finiteLimit(defs.AITokensWeekly)
	} else {
		c4h, cW = limits.tr4h, limits.trW
		d4h, dW = finiteLimit(defs.TranscriptionSeconds4h), finiteLimit(defs.TranscriptionSecondsWeekly)
	}
	lim4 := resolveLimit(c4h, d4h)
	limW := resolveLimit(cW, dW)

	reserved := 0
	if includeReservations {
		var err error
		reserved, err = reservedAmount(ctx, q, userID, meter)
		if err != nil {
			return MeterSnapshot{}, err
		}
	}

	rows4, err := usageRows(ctx, q, userID, meter, windowFourHour)
	if err != nil {
		return MeterSnapshot{}, err
	}
	rowsW, err := usageRows(ctx, q, userID, meter, windowWeekly)
	if err != nil {
		return MeterSnapshot{}, err
	}
	sum := func(rr []usageRow) int {
		tot := reserved
		for _, r := range rr {
			tot += r.Amount
		}
		return tot
	}
	u4, uW := sum(rows4), sum(rowsW)
	rem := func(u int, lim *int) *int {
		if lim == nil {
			return nil
		}
		v := max(0, *lim-u)
		return &v
	}
	r4 := lim4 != nil && u4 >= *lim4
	rW := limW != nil && uW >= *limW
	return MeterSnapshot{
		Limits: LimitsSnapshot{
			FourHour: lim4, Weekly: limW,
			FourHourIsCustom: c4h.Valid, WeeklyIsCustom: cW.Valid,
		},
		Usage:          UsageCounts{FourHour: u4, Weekly: uW},
		Remaining:      WindowMap{FourHour: rem(u4, lim4), Weekly: rem(uW, limW)},
		Reached:        ReachedSnapshot{FourHour: r4, Weekly: rW, Any: r4 || rW},
		NextDecreaseAt: NextDecreaseSnapshot{FourHour: nextDecreaseAt(rows4, windowFourHour, u4, lim4), Weekly: nextDecreaseAt(rowsW, windowWeekly, uW, limW)},
	}, nil
}

func (s *Service) snapshot(ctx context.Context, q meterReader, userID string, includeReservations bool) (Snapshot, error) {
	defs, err := s.installDefaults(ctx, q)
	if err != nil {
		return Snapshot{}, err
	}
	var limits accountLimits
	err = q.QueryRowContext(ctx, `SELECT ai_limit_4h,ai_limit_weekly,transcription_limit_4h,transcription_limit_weekly
		FROM users WHERE id=?`, userID).Scan(&limits.ai4h, &limits.aiW, &limits.tr4h, &limits.trW)
	if err != nil {
		return Snapshot{}, err
	}
	aiSnap, err := meterSnapshot(ctx, q, userID, "ai", includeReservations, defs, limits)
	if err != nil {
		return Snapshot{}, err
	}
	trSnap, err := meterSnapshot(ctx, q, userID, "transcription", includeReservations, defs, limits)
	if err != nil {
		return Snapshot{}, err
	}
	return Snapshot{AI: aiSnap, Transcription: trSnap}, nil
}
