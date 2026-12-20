package embeddings

// DocumentFilter selects the same eligible documents for keyword and semantic
// ranking. From is inclusive; To is exclusive. Empty bounds are unrestricted.
type DocumentFilter struct {
	Kinds []string
	From  string
	To    string
}

// Clause builds conditions for the search_documents table aliased as d.
// Values are always carried separately as SQLite bind parameters.
func (f DocumentFilter) Clause() (string, []any) {
	var clause string
	var args []any
	if len(f.Kinds) > 0 {
		clause = " AND d.kind IN (" + placeholders(len(f.Kinds)) + ")"
		for _, k := range f.Kinds {
			args = append(args, k)
		}
	}
	if f.From != "" {
		clause += " AND d.occurred_at>=?"
		args = append(args, f.From)
	}
	if f.To != "" {
		clause += " AND d.occurred_at<?"
		args = append(args, f.To)
	}
	return clause, args
}
