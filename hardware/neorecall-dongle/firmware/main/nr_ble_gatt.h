/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/**
 * BLE GATT Server (dual-mode Bluedroid):
 *
 * 1. Omi Audio Service (19b10000-e8f2-537e-4f6c-d104768a1214)
 *    - Audio Data  (19b10001-...): Notify, Omi 3-byte header + Opus/PCM8 frame
 *    - Audio Codec (19b10002-...): Read, 21 (Opus FS320) or 1 (PCM8)
 *
 * 2. NeoRecall Dongle Control & OTA Service (6e4d1000-9b3f-4f2a-8d21-1c7a5f0b9e11)
 *    - Status      (6e4d1001-...): Read + Notify (compact JSON)
 *    - Control     (6e4d1002-...): Write (ASCII commands)
 *    - Scan Result (6e4d1003-...): Notify (JSON per discovered BT audio device)
 *    - OTA Control (6e4d1004-...): Write + Notify (BEGIN/COMMIT/ABORT/STATUS)
 *    - OTA Data    (6e4d1005-...): Write Without Response (raw firmware chunks)
 */
typedef struct {
    void (*on_control_write)(const uint8_t *data, size_t len);
    void (*on_ota_control_write)(const uint8_t *data, size_t len,
                                 char *reply, size_t reply_cap);
    bool (*on_ota_data_write)(const uint8_t *data, size_t len,
                              char *err_reply, size_t err_reply_cap);
    void (*on_disconnect)(void);
    size_t (*format_status)(char *out, size_t out_cap);
} nr_ble_gatt_hooks_t;

esp_err_t nr_ble_gatt_init(const nr_ble_gatt_hooks_t *hooks);

/** True if a BLE client (NeoRecall app) is subscribed to audio notifications. */
bool nr_ble_gatt_audio_subscribed(void);

/** Negotiated ATT payload size (MTU - 3), at least 20. */
size_t nr_ble_gatt_max_payload(void);

/** Sends one Omi audio packet notification if a client is subscribed. */
bool nr_ble_gatt_notify_audio(const uint8_t *packet, size_t len);

/** Pushes a fresh status JSON notification if subscribed. */
void nr_ble_gatt_notify_status(void);

/** Pushes a BT Classic scan result JSON notification if subscribed. */
void nr_ble_gatt_notify_scan_item(const char *json, size_t len);

#ifdef __cplusplus
}
#endif
