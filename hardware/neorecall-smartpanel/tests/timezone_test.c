// SPDX-License-Identifier: MIT
#define _POSIX_C_SOURCE 200809L
#include "nr_timezone.h"

#include <stdio.h>
#include <stdlib.h>
#include <time.h>

static int check_clock(const char *zone, int offset, time_t noon, int hour, int minute)
{
    char tz[64];
    nr_geo_posix_tz(zone, offset, tz, sizeof(tz));
    if (setenv("TZ", tz, 1) != 0) return 1;
    tzset();
    struct tm wall;
    if (!localtime_r(&noon, &wall)) return 1;
    if (wall.tm_hour == hour && wall.tm_min == minute) return 0;
    fprintf(stderr, "%s: got %02d:%02d, want %02d:%02d (TZ=%s)\n",
            zone, wall.tm_hour, wall.tm_min, hour, minute, tz);
    return 1;
}

int main(void)
{
    // Noon UTC on January 1 and July 1, 2024.
    const time_t winter = 1704110400, summer = 1719835200;
    int errors = 0;
    errors += check_clock("Asia/Kathmandu", 20700, winter, 17, 45);
    errors += check_clock("Australia/Eucla", 31500, winter, 20, 45);
    errors += check_clock("America/St_Johns", -12600, winter, 8, 30);
    errors += check_clock("Not/InTable", 1800, winter, 12, 30);
    errors += check_clock("Not/InTable", -1800, winter, 11, 30);
    errors += check_clock("Not/InTable", 14400, winter, 16, 0);
    errors += check_clock("Not/InTable", 0, winter, 12, 0);
    errors += check_clock("Europe/Berlin", 0, winter, 13, 0);
    errors += check_clock("Europe/Berlin", 0, summer, 14, 0);
    return errors != 0;
}
