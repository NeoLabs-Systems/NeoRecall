/* SPDX-License-Identifier: MIT */
#include "nr_config.h"

#include <string.h>

#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "nvs.h"
#include "nvs_flash.h"

static const char *TAG = "nr_config";
static const char *NVS_NS = "nr_dongle";

static SemaphoreHandle_t s_mu;
static nr_config_t s_cfg;

void nr_config_init(void) {
    s_mu = xSemaphoreCreateMutex();
    memset(&s_cfg, 0, sizeof(s_cfg));
    s_cfg.mode = NR_AUDIO_MODE_AUTO;

    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READONLY, &h) != ESP_OK) {
        return;
    }

    size_t mac_len = sizeof(s_cfg.headset_mac);
    if (nvs_get_blob(h, "hs_mac", s_cfg.headset_mac, &mac_len) == ESP_OK && mac_len == 6) {
        s_cfg.has_headset = true;
    }

    size_t name_len = sizeof(s_cfg.headset_name);
    if (nvs_get_str(h, "hs_name", s_cfg.headset_name, &name_len) != ESP_OK) {
        s_cfg.headset_name[0] = '\0';
    }

    uint8_t mode_u8 = 0;
    if (nvs_get_u8(h, "mode", &mode_u8) == ESP_OK && mode_u8 <= NR_AUDIO_MODE_HFP) {
        s_cfg.mode = (nr_audio_mode_t)mode_u8;
    }

    nvs_close(h);
    ESP_LOGI(TAG, "Loaded config: has_headset=%d name='%s' mode=%s",
             s_cfg.has_headset, s_cfg.headset_name, nr_audio_mode_str(s_cfg.mode));
}

void nr_config_get(nr_config_t *out) {
    if (!out) return;
    xSemaphoreTake(s_mu, portMAX_DELAY);
    *out = s_cfg;
    xSemaphoreGive(s_mu);
}

void nr_config_set_headset(const uint8_t mac[6], const char *name) {
    if (!mac) return;
    xSemaphoreTake(s_mu, portMAX_DELAY);
    s_cfg.has_headset = true;
    memcpy(s_cfg.headset_mac, mac, 6);
    if (name && name[0] != '\0') {
        strlcpy(s_cfg.headset_name, name, sizeof(s_cfg.headset_name));
    }
    xSemaphoreGive(s_mu);

    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READWRITE, &h) == ESP_OK) {
        nvs_set_blob(h, "hs_mac", mac, 6);
        if (name && name[0] != '\0') {
            nvs_set_str(h, "hs_name", name);
        }
        nvs_commit(h);
        nvs_close(h);
    }
}

void nr_config_clear_headset(void) {
    xSemaphoreTake(s_mu, portMAX_DELAY);
    s_cfg.has_headset = false;
    memset(s_cfg.headset_mac, 0, sizeof(s_cfg.headset_mac));
    s_cfg.headset_name[0] = '\0';
    xSemaphoreGive(s_mu);

    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READWRITE, &h) == ESP_OK) {
        nvs_erase_key(h, "hs_mac");
        nvs_erase_key(h, "hs_name");
        nvs_commit(h);
        nvs_close(h);
    }
}

void nr_config_set_mode(nr_audio_mode_t mode) {
    xSemaphoreTake(s_mu, portMAX_DELAY);
    s_cfg.mode = mode;
    xSemaphoreGive(s_mu);

    nvs_handle_t h;
    if (nvs_open(NVS_NS, NVS_READWRITE, &h) == ESP_OK) {
        nvs_set_u8(h, "mode", (uint8_t)mode);
        nvs_commit(h);
        nvs_close(h);
    }
}
