// SPDX-License-Identifier: MIT
#pragma once

#include <stddef.h>

// Common IANA zones use DST-aware rules. Unknown zones use the supplied
// east-of-UTC offset in seconds; no network or ESP-IDF dependencies.
void nr_geo_posix_tz(const char *iana, int offset_seconds, char *out, size_t out_len);
