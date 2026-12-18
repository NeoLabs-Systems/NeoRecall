// SPDX-License-Identifier: MIT
#include <assert.h>
#include "../main/services/nr_weather_snapshot.h"

int main(void)
{
    nr_weather_cache_t cache = {0};
    uint32_t dashboard = 0, other_reader = 0;
    nr_weather_t rendered = {0};
    assert(!nr_weather_read_since(&cache, &dashboard, &rendered));

    nr_weather_t reading = {.valid = true, .weather_code = 0, .temp = 12, .is_day = true};
    nr_weather_publish(&cache, &reading);
    assert(nr_weather_read_since(&cache, &dashboard, &rendered));
    assert(rendered.temp == 12 && rendered.is_day);
    assert(!nr_weather_read_since(&cache, &dashboard, &rendered));

    // Two clear forecasts can still describe different temperatures and sunlight.
    reading.temp = 8;
    reading.today_min = 4;
    reading.is_day = false;
    nr_weather_publish(&cache, &reading);
    assert(nr_weather_read_since(&cache, &dashboard, &rendered));
    assert(rendered.weather_code == 0 && rendered.temp == 8 && rendered.today_min == 4);
    assert(!rendered.is_day && !nr_weather_read_since(&cache, &dashboard, &rendered));
    assert(nr_weather_read_since(&cache, &other_reader, &rendered));
    return 0;
}
