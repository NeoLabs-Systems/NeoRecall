package ai

import (
	"slices"
	"testing"
)

func TestUniqueTopicsKeepsTheFirstSpellingOfEachTag(t *testing.T) {
	got := UniqueTopics([]string{"NeoCloud", " Neo Cloud ", "neo-cloud", "Off White", "Off-White", "", "  ", "Begrüßung", "begrüßung", "S3"})
	want := []string{"NeoCloud", "Off White", "Begrüßung", "S3"}
	if !slices.Equal(got, want) {
		t.Fatalf("UniqueTopics = %q, want %q", got, want)
	}
}

func TestValidationDropsRepeatedTagsBeforeTheCap(t *testing.T) {
	out := ConsolidationOutput{ConversationSections: []ConversationSection{{
		TitleEn: "t", SummaryEn: "s", SourceSegmentIDs: []string{"a"},
		Topics: []string{"NeoCloud", "Neo Cloud", "backups"},
	}}}
	if err := ValidateAndNormalizeConsolidation(&out); err != nil {
		t.Fatal(err)
	}
	if got := out.ConversationSections[0].Topics; !slices.Equal(got, []string{"NeoCloud", "backups"}) {
		t.Fatalf("topics = %q", got)
	}
}
