/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    NR_OTA_IDLE = 0,
    NR_OTA_RECEIVING,
    NR_OTA_COMMITTED,
    NR_OTA_ERROR,
} nr_ota_state_t;

/**
 * Storage & hashing backend for the BLE OTA state machine.
 * Wired to esp_ota_ops + mbedtls_sha256 on ESP32-S31, and to an in-memory
 * implementation in host unit tests.
 */
typedef struct {
    void *ctx;
    size_t max_image_size;
    bool (*begin)(void *ctx, size_t image_size);
    bool (*write)(void *ctx, const uint8_t *data, size_t len);
    bool (*finish_sha256)(void *ctx, uint8_t sha256_out[32]);
    bool (*commit)(void *ctx);
    void (*abort)(void *ctx);
} nr_ota_backend_t;

typedef struct {
    nr_ota_backend_t backend;
    nr_ota_state_t state;
    size_t expected_size;
    size_t received_size;
    uint8_t expected_sha256[32];
} nr_ota_session_t;

void nr_ota_session_init(nr_ota_session_t *s, const nr_ota_backend_t *backend);

/**
 * Handles an ASCII control command written to the OTA Control characteristic:
 *   - "BEGIN <size_bytes> <64_hex_sha256>"
 *   - "COMMIT"
 *   - "ABORT"
 *   - "STATUS"
 *
 * Writes a short human-readable response ("OK ...", "ERR ...") into `reply`.
 * Returns true if the command succeeded.
 */
bool nr_ota_handle_control(nr_ota_session_t *s,
                           const char *cmd,
                           size_t cmd_len,
                           char *reply,
                           size_t reply_cap);

/**
 * Handles a raw binary firmware chunk written to the OTA Data characteristic.
 * Returns true on success; on error transitions to NR_OTA_ERROR and aborts
 * the backend so partial images are never left dangling.
 */
bool nr_ota_handle_data(nr_ota_session_t *s,
                        const uint8_t *data,
                        size_t len,
                        char *err_reply,
                        size_t err_reply_cap);

void nr_ota_reset(nr_ota_session_t *s);

#ifdef __cplusplus
}
#endif
