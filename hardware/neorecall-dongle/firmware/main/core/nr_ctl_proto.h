/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    NR_CTL_CMD_INVALID = 0,
    NR_CTL_CMD_STATUS,
    NR_CTL_CMD_SCAN_START,
    NR_CTL_CMD_SCAN_STOP,
    NR_CTL_CMD_CONNECT,
    NR_CTL_CMD_DISCONNECT,
    NR_CTL_CMD_FORGET,
    NR_CTL_CMD_MODE,
    NR_CTL_CMD_REBOOT,
} nr_ctl_cmd_kind_t;

typedef enum {
    NR_AUDIO_MODE_AUTO = 0, /* A2DP when idle/playback, HFP SCO when USB mic active */
    NR_AUDIO_MODE_A2DP = 1, /* Force A2DP stereo output only */
    NR_AUDIO_MODE_HFP  = 2, /* Force HFP bidirectional voice */
} nr_audio_mode_t;

typedef struct {
    nr_ctl_cmd_kind_t kind;
    uint8_t mac[6];
    nr_audio_mode_t mode;
} nr_ctl_cmd_t;

typedef struct {
    bool bt_connected;
    bool a2dp_streaming;
    bool hfp_active;
    bool scanning;
    bool usb_spk_active;
    bool usb_mic_active;
    bool ble_streaming;
    nr_audio_mode_t mode;
    uint8_t bt_mac[6];
    char bt_name[64];
    char fw_version[32];
} nr_dongle_status_t;

bool nr_ctl_parse_mac(const char *str, uint8_t mac_out[6]);
void nr_ctl_format_mac(const uint8_t mac[6], char out[18]);

/**
 * Parses an ASCII control command written to the BLE Control characteristic.
 * Whitespace and trailing CR/LF are tolerated.
 */
bool nr_ctl_parse_cmd(const char *data, size_t len, nr_ctl_cmd_t *out);

/**
 * Formats a compact JSON status payload (fits inside a single 244-byte BLE packet).
 * Returns the number of bytes written (excluding NUL), or 0 on error.
 */
size_t nr_ctl_format_status_json(const nr_dongle_status_t *st,
                                 char *out,
                                 size_t out_cap);

/**
 * Formats a compact JSON scan-result entry for a discovered BT Classic device.
 */
size_t nr_ctl_format_scan_item_json(const uint8_t mac[6],
                                    int rssi,
                                    const char *name,
                                    char *out,
                                    size_t out_cap);

const char *nr_audio_mode_str(nr_audio_mode_t mode);

#ifdef __cplusplus
}
#endif
