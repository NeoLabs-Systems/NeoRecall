package backup

import (
	"io"
	"os"
	"path/filepath"
)

// copyPrivate stages in the destination's directory: List must see a completed
// artifact or none, never the temporary bytes of an in-progress copy.
func copyPrivate(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	return publishCopy(in, dst)
}

func publishCopy(in io.Reader, dst string) error {
	staged, err := os.CreateTemp(filepath.Dir(dst), ".neorecall-copy-*")
	if err != nil {
		return err
	}
	defer os.Remove(staged.Name())
	_, copyErr := io.Copy(staged, in)
	if copyErr == nil {
		copyErr = staged.Sync()
	}
	closeErr := staged.Close()
	if copyErr != nil {
		return copyErr
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(staged.Name(), dst)
}
