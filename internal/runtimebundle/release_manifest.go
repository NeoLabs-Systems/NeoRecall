package runtimebundle

import (
	"path/filepath"
	"strings"

	"github.com/NeoLabs-Systems/neolabs-go/cli/release"
	"github.com/NeoLabs-Systems/neorecall/internal/signing"
)

// ReleaseManifestPrefix names the signed list of a release's app downloads,
// which the apps check an update against before installing it.
const ReleaseManifestPrefix = "neorecall-release-manifest-"

// WriteReleaseManifest digests every app build in dir and writes the signed
// manifest next to them.
func WriteReleaseManifest(dir, version, privateKey string) error {
	publicKey, err := signing.PublicKey()
	if err != nil {
		return err
	}
	return writeReleaseManifest(dir, version, privateKey, publicKey)
}

func writeReleaseManifest(dir, version, privateKey, publicKey string) error {
	version = strings.TrimPrefix(version, "v")
	manifest, err := release.NewReleaseManifest(1, version, dir, ReleaseManifestPrefix)
	if err != nil {
		return err
	}
	data, err := release.Serialize(manifest)
	if err != nil {
		return err
	}
	return release.WriteSigned(filepath.Join(dir, ReleaseManifestPrefix+version+".json"), data, privateKey, publicKey)
}
