package backup

import (
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"testing/iotest"
)

func TestFailedCopyDoesNotPublishPartialBytes(t *testing.T) {
	dir := t.TempDir()
	dst := filepath.Join(dir, "finished.nrbak")
	failure := errors.New("source unavailable")
	for _, existing := range []bool{false, true} {
		if existing {
			if err := os.WriteFile(dst, []byte("previous"), 0o600); err != nil {
				t.Fatal(err)
			}
		}
		reader := io.MultiReader(strings.NewReader("partial"), iotest.ErrReader(failure))
		if err := publishCopy(reader, dst); !errors.Is(err, failure) {
			t.Fatalf("unexpected copy error: %v", err)
		}
		got, err := os.ReadFile(dst)
		if existing {
			if err != nil || string(got) != "previous" {
				t.Fatalf("prior artifact changed: %q, %v", got, err)
			}
		} else if !errors.Is(err, os.ErrNotExist) {
			t.Fatalf("failed artifact published: %q, %v", got, err)
		}
	}
	staged, err := filepath.Glob(filepath.Join(dir, ".neorecall-copy-*"))
	if err != nil || len(staged) != 0 {
		t.Fatalf("incomplete staging files: %v, %v", staged, err)
	}
	if err := publishCopy(strings.NewReader("finished"), dst); err != nil {
		t.Fatal(err)
	}
	if got, err := os.ReadFile(dst); err != nil || string(got) != "finished" {
		t.Fatalf("completed artifact: %q, %v", got, err)
	}
}
