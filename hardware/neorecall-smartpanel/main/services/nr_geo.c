// SPDX-License-Identifier: MIT
#include "nr_geo.h"
#include "nr_timezone.h"

#include <string.h>
#include <stdio.h>

#include "esp_log.h"
#include "cJSON.h"

#include "net/nr_http.h"
#include "config/nr_config.h"
#include "util/nr_util.h"

static const char *TAG = "nr_geo";

esp_err_t nr_geo_autolocate(void)
{
    nr_http_result_t res;
    if (nr_http_get("https://ipwho.is/", false, 12000, &res) != ESP_OK || res.status != 200 || !res.body) {
        nr_http_result_free(&res);
        ESP_LOGW(TAG, "IP geolocation request failed");
        return ESP_FAIL;
    }
    cJSON *j = cJSON_Parse(res.body);
    nr_http_result_free(&res);
    if (!j) return ESP_FAIL;

    esp_err_t err = ESP_FAIL;
    cJSON *ok = cJSON_GetObjectItem(j, "success");
    cJSON *lat = cJSON_GetObjectItem(j, "latitude");
    cJSON *lon = cJSON_GetObjectItem(j, "longitude");
    if ((!ok || cJSON_IsTrue(ok)) && cJSON_IsNumber(lat) && cJSON_IsNumber(lon)) {
        const char *city = "";
        cJSON *c = cJSON_GetObjectItem(j, "city");
        if (cJSON_IsString(c)) city = c->valuestring;
        const char *iana = "";
        int offset = 0;
        cJSON *tz = cJSON_GetObjectItem(j, "timezone");
        if (tz) {
            cJSON *id = cJSON_GetObjectItem(tz, "id");
            if (cJSON_IsString(id)) iana = id->valuestring;
            cJSON *off = cJSON_GetObjectItem(tz, "offset");
            if (cJSON_IsNumber(off)) offset = off->valueint;
        }
        char posix[64];
        nr_geo_posix_tz(iana, offset, posix, sizeof(posix));
        nr_config_set_location(lat->valuedouble, lon->valuedouble, city, iana, posix);
        ESP_LOGI(TAG, "located: %s (%.3f,%.3f) %s", city, lat->valuedouble, lon->valuedouble, iana);
        err = ESP_OK;
    }
    cJSON_Delete(j);
    return err;
}

esp_err_t nr_geo_from_city(const char *city)
{
    if (!city || !city[0]) return ESP_ERR_INVALID_ARG;
    // The caller's city field holds up to 95 characters, and percent-encoding
    // can triple each one, so both buffers are sized for the fully-escaped
    // worst case rather than for a typical name.
    char url[512];
    // The panel is asked about German cities, so umlauts are the ordinary case
    // rather than an edge one. Encoding only spaces put their raw UTF-8 bytes
    // into the query string, and an ampersand in a name would have ended the
    // parameter early.
    char enc[288];
    nr_url_escape(enc, sizeof(enc), city);
    snprintf(url, sizeof(url), "https://geocoding-api.open-meteo.com/v1/search?name=%s&count=1&language=de&format=json", enc);

    nr_http_result_t res;
    if (nr_http_get(url, false, 12000, &res) != ESP_OK || res.status != 200 || !res.body) {
        nr_http_result_free(&res);
        return ESP_FAIL;
    }
    cJSON *j = cJSON_Parse(res.body);
    nr_http_result_free(&res);
    if (!j) return ESP_FAIL;

    esp_err_t err = ESP_FAIL;
    cJSON *results = cJSON_GetObjectItem(j, "results");
    cJSON *first = results ? cJSON_GetArrayItem(results, 0) : NULL;
    if (first) {
        cJSON *lat = cJSON_GetObjectItem(first, "latitude");
        cJSON *lon = cJSON_GetObjectItem(first, "longitude");
        cJSON *name = cJSON_GetObjectItem(first, "name");
        cJSON *tz = cJSON_GetObjectItem(first, "timezone");
        if (cJSON_IsNumber(lat) && cJSON_IsNumber(lon)) {
            const char *iana = cJSON_IsString(tz) ? tz->valuestring : "";
            char posix[64];
            nr_geo_posix_tz(iana, 0, posix, sizeof(posix));
            nr_config_set_location(lat->valuedouble, lon->valuedouble,
                                   cJSON_IsString(name) ? name->valuestring : city, iana, posix);
            err = ESP_OK;
        }
    }
    cJSON_Delete(j);
    return err;
}
