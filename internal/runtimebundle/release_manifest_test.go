package runtimebundle

import (
	"crypto/ed25519"
	"crypto/rand"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"

	"github.com/NeoLabs-Systems/neolabs-go/cli/release"
)

func TestReleaseManifestSignsTheAppBuilds(t *testing.T) {
	dist := t.TempDir()
	for _, name := range []string{"NeoRecall-macOS-1.2.0.dmg", "NeoRecall-Windows-x64-setup-1.2.0.exe"} {
		if err := os.WriteFile(filepath.Join(dist, name), []byte(name), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	pub, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	der, err := x509.MarshalPKCS8PrivateKey(private)
	if err != nil {
		t.Fatal(err)
	}
	publicKey := base64.StdEncoding.EncodeToString(pub)
	if err := writeReleaseManifest(dist, "v1.2.0", base64.StdEncoding.EncodeToString(der), publicKey); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dist, ReleaseManifestPrefix+"1.2.0.json")
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	sig, err := os.ReadFile(path + ".sig")
	if err != nil {
		t.Fatal(err)
	}
	if ok, err := release.Verify(data, string(sig), publicKey); err != nil || !ok {
		t.Fatalf("signature valid=%v err=%v", ok, err)
	}
	var manifest release.ReleaseManifest
	if err := json.Unmarshal(data, &manifest); err != nil {
		t.Fatal(err)
	}
	if manifest.Version != "1.2.0" || len(manifest.Assets) != 2 {
		t.Fatalf("manifest: %+v", manifest)
	}
}
