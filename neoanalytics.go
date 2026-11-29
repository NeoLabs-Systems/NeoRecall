// Package neorecall holds files embedded from the repository root.
package neorecall

import _ "embed"

// NeoAnalyticsManifest is neoanalytics.yaml: the complete list of product statistics
// NeoRecall may report to NeoAnalytics.
//
//go:embed neoanalytics.yaml
var NeoAnalyticsManifest []byte
