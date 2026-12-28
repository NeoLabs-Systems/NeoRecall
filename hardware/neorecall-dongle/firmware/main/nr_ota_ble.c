/* SPDX-License-Identifier: MIT */
#include "nr_ota_ble.h"

#include <string.h>

#include "core/nr_ota_proto.h"
#include "esp_log.h"
#include "esp_ota_ops.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "psa/crypto.h"
#include "sdkconfig.h"

static const char *TAG = "nr_ota_ble";

typedef struct {
    const esp_partition_t *part;
    esp_ota_handle_t handle;
    bool handle_open;
    psa_hash_operation_t sha;
    bool sha_open;
} esp_ota_ctx_t;

static esp_ota_ctx_t s_ctx;
static nr_ota_session_t s_session;
static esp_timer_handle_t s_confirm_timer;
static esp_timer_handle_t s_reboot_timer;

static void ota_ctx_cleanup(esp_ota_ctx_t *c) {
    if (c->handle_open) {
        esp_ota_abort(c->handle);
        c->handle_open = false;
    }
    if (c->sha_open) {
        psa_hash_abort(&c->sha);
        c->sha_open = false;
    }
    c->part = NULL;
}

static bool backend_begin(void *ctx, size_t image_size) {
    esp_ota_ctx_t *c = (esp_ota_ctx_t *)ctx;
    ota_ctx_cleanup(c);

    c->part = esp_ota_get_next_update_partition(NULL);
    if (!c->part) {
        ESP_LOGE(TAG, "No OTA update partition available");
        return false;
    }
    if (image_size > c->part->size) {
        ESP_LOGE(TAG, "Image %zu exceeds partition size %lu",
                 image_size, (unsigned long)c->part->size);
        return false;
    }

    esp_err_t err = esp_ota_begin(c->part, image_size, &c->handle);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "esp_ota_begin failed: %s", esp_err_to_name(err));
        return false;
    }
    c->handle_open = true;

    c->sha = psa_hash_operation_init();
    if (psa_hash_setup(&c->sha, PSA_ALG_SHA_256) != PSA_SUCCESS) {
        ota_ctx_cleanup(c);
        return false;
    }
    c->sha_open = true;

    ESP_LOGI(TAG, "BLE OTA started into partition '%s' (%zu bytes)",
             c->part->label, image_size);
    return true;
}

static bool backend_write(void *ctx, const uint8_t *data, size_t len) {
    esp_ota_ctx_t *c = (esp_ota_ctx_t *)ctx;
    if (!c->handle_open || !c->sha_open) return false;

    if (psa_hash_update(&c->sha, data, len) != PSA_SUCCESS) {
        return false;
    }
    esp_err_t err = esp_ota_write(c->handle, data, len);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "esp_ota_write failed: %s", esp_err_to_name(err));
        return false;
    }
    return true;
}

static bool backend_finish_sha256(void *ctx, uint8_t sha256_out[32]) {
    esp_ota_ctx_t *c = (esp_ota_ctx_t *)ctx;
    if (!c->sha_open) return false;
    size_t hash_len = 0;
    psa_status_t st = psa_hash_finish(&c->sha, sha256_out, 32, &hash_len);
    if (st != PSA_SUCCESS) {
        psa_hash_abort(&c->sha);
    }
    c->sha_open = false;
    return st == PSA_SUCCESS && hash_len == 32;
}

static void reboot_timer_cb(void *arg) {
    (void)arg;
    ESP_LOGI(TAG, "Rebooting into new OTA image");
    esp_restart();
}

static bool backend_commit(void *ctx) {
    esp_ota_ctx_t *c = (esp_ota_ctx_t *)ctx;
    if (!c->handle_open || !c->part) return false;

    esp_err_t err = esp_ota_end(c->handle);
    c->handle_open = false;
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "esp_ota_end failed: %s", esp_err_to_name(err));
        return false;
    }

    err = esp_ota_set_boot_partition(c->part);
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "esp_ota_set_boot_partition failed: %s", esp_err_to_name(err));
        return false;
    }

    ESP_LOGI(TAG, "OTA verified & committed; rebooting in 500 ms");
    if (s_reboot_timer) {
        esp_timer_start_once(s_reboot_timer, 500000);
    } else {
        esp_restart();
    }
    return true;
}

static void backend_abort(void *ctx) {
    ota_ctx_cleanup((esp_ota_ctx_t *)ctx);
    ESP_LOGW(TAG, "BLE OTA aborted");
}

static void confirm_boot_cb(void *arg) {
    (void)arg;
    const esp_partition_t *running = esp_ota_get_running_partition();
    esp_ota_img_states_t state = ESP_OTA_IMG_UNDEFINED;
    if (running && esp_ota_get_state_partition(running, &state) == ESP_OK &&
        state == ESP_OTA_IMG_PENDING_VERIFY) {
        esp_err_t err = esp_ota_mark_app_valid_cancel_rollback();
        ESP_LOGI(TAG, "Confirmed OTA image '%s': %s",
                 running->label, esp_err_to_name(err));
    }
}

void nr_ota_ble_init(void) {
    const esp_partition_t *next = esp_ota_get_next_update_partition(NULL);
    nr_ota_backend_t backend = {
        .ctx            = &s_ctx,
        .max_image_size = next ? next->size : (4u * 1024u * 1024u),
        .begin          = backend_begin,
        .write          = backend_write,
        .finish_sha256  = backend_finish_sha256,
        .commit         = backend_commit,
        .abort          = backend_abort,
    };
    nr_ota_session_init(&s_session, &backend);

    esp_timer_create_args_t reboot_args = {
        .callback = reboot_timer_cb,
        .name     = "ota_reboot",
    };
    esp_timer_create(&reboot_args, &s_reboot_timer);

    const esp_partition_t *running = esp_ota_get_running_partition();
    esp_ota_img_states_t state = ESP_OTA_IMG_UNDEFINED;
    if (running && esp_ota_get_state_partition(running, &state) == ESP_OK &&
        state == ESP_OTA_IMG_PENDING_VERIFY) {
        ESP_LOGW(TAG, "Booted pending OTA image '%s'; confirming in %d s",
                 running->label, CONFIG_NR_DONGLE_OTA_CONFIRM_DELAY_S);
        esp_timer_create_args_t confirm_args = {
            .callback = confirm_boot_cb,
            .name     = "ota_confirm",
        };
        if (esp_timer_create(&confirm_args, &s_confirm_timer) == ESP_OK) {
            esp_timer_start_once(s_confirm_timer,
                                 (uint64_t)CONFIG_NR_DONGLE_OTA_CONFIRM_DELAY_S * 1000000ULL);
        }
    }
}

void nr_ota_ble_on_control(const uint8_t *data, size_t len,
                           char *reply, size_t reply_cap) {
    nr_ota_handle_control(&s_session, (const char *)data, len, reply, reply_cap);
}

bool nr_ota_ble_on_data(const uint8_t *data, size_t len,
                        char *err_reply, size_t err_reply_cap) {
    return nr_ota_handle_data(&s_session, data, len, err_reply, err_reply_cap);
}

void nr_ota_ble_on_disconnect(void) {
    if (s_session.state == NR_OTA_RECEIVING) {
        nr_ota_reset(&s_session);
    }
}

bool nr_ota_ble_in_progress(void) {
    return s_session.state == NR_OTA_RECEIVING;
}
