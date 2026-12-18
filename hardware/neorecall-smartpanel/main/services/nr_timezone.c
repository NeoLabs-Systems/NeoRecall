// SPDX-License-Identifier: MIT
#include "nr_timezone.h"

#include <stdio.h>
#include <string.h>

// Common IANA -> POSIX TZ strings with full DST rules (from research). Covers
// the large majority of users; unknown zones fall back to a fixed offset.
static const struct { const char *iana; const char *posix; } TZ_TABLE[] = {
    { "UTC", "UTC0" },
    { "Europe/Berlin", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Paris", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Madrid", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Rome", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Amsterdam", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Vienna", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Zurich", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/London", "GMT0BST,M3.5.0/1,M10.5.0" },
    { "Europe/Lisbon", "WET0WEST,M3.5.0/1,M10.5.0" },
    { "Europe/Athens", "EET-2EEST,M3.5.0/3,M10.5.0/4" },
    { "Europe/Helsinki", "EET-2EEST,M3.5.0/3,M10.5.0/4" },
    { "Europe/Warsaw", "CET-1CEST,M3.5.0,M10.5.0/3" },
    { "Europe/Moscow", "MSK-3" },
    { "America/New_York", "EST5EDT,M3.2.0,M11.1.0" },
    { "America/Chicago", "CST6CDT,M3.2.0,M11.1.0" },
    { "America/Denver", "MST7MDT,M3.2.0,M11.1.0" },
    { "America/Los_Angeles", "PST8PDT,M3.2.0,M11.1.0" },
    { "America/Phoenix", "MST7" },
    { "America/Sao_Paulo", "<-03>3" },
    { "America/Toronto", "EST5EDT,M3.2.0,M11.1.0" },
    { "Asia/Kolkata", "IST-5:30" },
    { "Asia/Shanghai", "CST-8" },
    { "Asia/Tokyo", "JST-9" },
    { "Asia/Singapore", "<+08>-8" },
    { "Asia/Dubai", "<+04>-4" },
    { "Australia/Sydney", "AEST-10AEDT,M10.1.0,M4.1.0/3" },
    { "Pacific/Auckland", "NZST-12NZDT,M9.5.0,M4.1.0/3" },
};

void nr_geo_posix_tz(const char *iana, int offset_seconds, char *out, size_t out_len)
{
    if (iana && iana[0]) {
        for (size_t i = 0; i < sizeof(TZ_TABLE) / sizeof(TZ_TABLE[0]); i++) {
            if (strcmp(iana, TZ_TABLE[i].iana) == 0) { snprintf(out, out_len, "%s", TZ_TABLE[i].posix); return; }
        }
    }
    // Fixed-offset fallback (no DST). POSIX offset sign is inverted from UTC.
    int minutes = offset_seconds / 60;
    const char label_sign = minutes < 0 ? '-' : '+';
    const char *posix_sign = minutes > 0 ? "-" : "";
    if (minutes < 0) minutes = -minutes;
    int hh = minutes / 60, mm = minutes % 60;
    if (mm) {
        snprintf(out, out_len, "<%c%02d%02d>%s%d:%02d",
                 label_sign, hh, mm, posix_sign, hh, mm);
    } else {
        snprintf(out, out_len, "<%c%02d>%s%d", label_sign, hh, posix_sign, hh);
    }
}
