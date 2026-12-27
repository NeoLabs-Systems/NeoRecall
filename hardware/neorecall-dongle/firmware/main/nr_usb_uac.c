/* SPDX-License-Identifier: MIT */
#include "nr_usb_uac.h"

#include <stdatomic.h>
#include <string.h>

#include "esp_log.h"
#include "esp_timer.h"
#include "usb_device_uac.h"

static const char *TAG = "nr_usb_uac";

static nr_usb_uac_hooks_t s_hooks;
static atomic_int_fast64_t s_last_spk_us;
static atomic_int_fast64_t s_last_mic_us;
static atomic_bool s_muted;
static atomic_uint_fast32_t s_volume_pct;

static esp_err_t uac_output_cb(uint8_t *buf, size_t len, void *arg) {
    (void)arg;
    atomic_store_explicit(&s_last_spk_us, esp_timer_get_time(), memory_order_relaxed);

    if (!buf || len < 4 || !s_hooks.on_usb_speaker_pcm) {
        return ESP_OK;
    }

    size_t stereo_frames = len / (2 * sizeof(int16_t));
    if (atomic_load_explicit(&s_muted, memory_order_relaxed)) {
        memset(buf, 0, stereo_frames * 2 * sizeof(int16_t));
    }
    s_hooks.on_usb_speaker_pcm((const int16_t *)buf, stereo_frames);
    return ESP_OK;
}

static esp_err_t uac_input_cb(uint8_t *buf, size_t len, size_t *bytes_read, void *arg) {
    (void)arg;
    atomic_store_explicit(&s_last_mic_us, esp_timer_get_time(), memory_order_relaxed);

    size_t frames = len / sizeof(int16_t);
    if (buf && frames > 0) {
        if (s_hooks.on_usb_mic_request) {
            s_hooks.on_usb_mic_request((int16_t *)buf, frames);
        } else {
            memset(buf, 0, frames * sizeof(int16_t));
        }
    }
    if (bytes_read) {
        *bytes_read = frames * sizeof(int16_t);
    }
    return ESP_OK;
}

static void uac_set_mute_cb(uint32_t mute, void *arg) {
    (void)arg;
    atomic_store_explicit(&s_muted, mute != 0, memory_order_relaxed);
    ESP_LOGI(TAG, "USB mute=%lu", (unsigned long)mute);
}

static void uac_set_volume_cb(uint32_t volume, void *arg) {
    (void)arg;
    atomic_store_explicit(&s_volume_pct, volume, memory_order_relaxed);
    ESP_LOGD(TAG, "USB volume=%lu", (unsigned long)volume);
}

esp_err_t nr_usb_uac_init(const nr_usb_uac_hooks_t *hooks) {
    if (hooks) {
        s_hooks = *hooks;
    }
    atomic_init(&s_last_spk_us, 0);
    atomic_init(&s_last_mic_us, 0);
    atomic_init(&s_muted, false);
    atomic_init(&s_volume_pct, 100);

    uac_device_config_t cfg = {
        .output_cb     = uac_output_cb,
        .input_cb      = uac_input_cb,
        .set_mute_cb   = uac_set_mute_cb,
        .set_volume_cb = uac_set_volume_cb,
        .cb_ctx        = NULL,
    };

    esp_err_t err = uac_device_init(&cfg);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "uac_device_init failed: %s", esp_err_to_name(err));
        return err;
    }
    ESP_LOGI(TAG, "USB UAC2 headset ready (48 kHz stereo out + mono in)");
    return ESP_OK;
}

bool nr_usb_uac_speaker_active(void) {
    int64_t last = atomic_load_explicit(&s_last_spk_us, memory_order_relaxed);
    if (last == 0) return false;
    return (esp_timer_get_time() - last) < 250000;
}

bool nr_usb_uac_mic_active(void) {
    int64_t last = atomic_load_explicit(&s_last_mic_us, memory_order_relaxed);
    if (last == 0) return false;
    return (esp_timer_get_time() - last) < 250000;
}

int64_t nr_usb_uac_mic_idle_ms(void) {
    int64_t last = atomic_load_explicit(&s_last_mic_us, memory_order_relaxed);
    if (last == 0) return INT64_MAX;
    int64_t diff_us = esp_timer_get_time() - last;
    return diff_us > 0 ? (diff_us / 1000) : 0;
}
