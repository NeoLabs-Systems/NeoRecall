// SPDX-License-Identifier: MIT
// Plain snapshot state; the weather service synchronizes access from multiple tasks.
#pragma once

#include <stdbool.h>
#include <stdint.h>

typedef enum {
    NR_WX_CLEAR = 0, NR_WX_CLOUDY, NR_WX_RAIN, NR_WX_SNOW, NR_WX_THUNDER, NR_WX_FOG,
} nr_wx_cat_t;

typedef struct {
    bool valid;
    int64_t fetched_epoch_ms;
    float temp;                // current temperature, in the configured unit
    float apparent;
    int humidity;              // %
    int weather_code;          // WMO
    bool is_day;
    float wind;                // in the configured unit
    float today_min, today_max;
    nr_wx_cat_t category;
    char desc[40];             // short German description
    char units_temp[4];        // "°C" / "°F"
    int utc_offset_seconds;
    char tz_abbr[8];
} nr_weather_t;

typedef struct {
    nr_weather_t latest;
    uint32_t revision;
} nr_weather_cache_t;

static inline void nr_weather_publish(nr_weather_cache_t *cache, const nr_weather_t *reading)
{
    cache->latest = *reading;
    ++cache->revision;
}

static inline bool nr_weather_read_since(const nr_weather_cache_t *cache,
                                         uint32_t *seen, nr_weather_t *out)
{
    if (!cache->latest.valid || *seen == cache->revision) return false;
    *out = cache->latest;
    *seen = cache->revision;
    return true;
}
