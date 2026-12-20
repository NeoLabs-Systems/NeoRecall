// SPDX-License-Identifier: MIT
// Keyless weather via Open-Meteo. One HTTPS call yields the current conditions,
// today's high/low, and the local UTC offset — all rendered on the dashboard.
// Runs entirely on-device; the backend is never involved (per the goal).
#pragma once

#include "nr_common.h"
#include "nr_weather_snapshot.h"

#ifdef __cplusplus
extern "C" {
#endif

esp_err_t nr_weather_init(void);
// Returns the latest valid reading once per revision, independently per reader.
bool nr_weather_read_update(uint32_t *seen, nr_weather_t *out);
void nr_weather_refresh_now(void);   // e.g. after the location changes

// Map a WMO code to a category + short German description.
nr_wx_cat_t nr_weather_map(int code, char *desc, size_t desc_len);

#ifdef __cplusplus
}
#endif
