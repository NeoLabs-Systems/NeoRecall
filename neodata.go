// Package neorecall holds files embedded from the repository root.
package neorecall

import _ "embed"

// NeoDataManifest is neodata.yaml: the complete list of product statistics
// NeoRecall may report to NeoData.
//
//go:embed neodata.yaml
var NeoDataManifest []byte
