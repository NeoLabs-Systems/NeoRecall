/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Initializes the BLE OTA backend and starts the bootloader rollback
 * confirmation timer (if booted from a pending OTA image).
 */
void nr_ota_ble_init(void);

/** Handle an ASCII command written to the BLE OTA Control characteristic. */
void nr_ota_ble_on_control(const uint8_t *data, size_t len,
                           char *reply, size_t reply_cap);

/** Handle a raw binary chunk written to the BLE OTA Data characteristic. */
bool nr_ota_ble_on_data(const uint8_t *data, size_t len,
                        char *err_reply, size_t err_reply_cap);

/** Called on BLE disconnect so an incomplete OTA never holds flash open. */
void nr_ota_ble_on_disconnect(void);

/** True while an OTA transfer is in progress (pauses audio notifications). */
bool nr_ota_ble_in_progress(void);

#ifdef __cplusplus
}
#endif
