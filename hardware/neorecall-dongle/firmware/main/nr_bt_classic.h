/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "core/nr_ctl_proto.h"
#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    /** Called when BT Classic inquiry finds an audio headset/speaker. */
    void (*on_scan_result)(const uint8_t mac[6], int rssi, const char *name);
    /** Called whenever connection/A2DP/HFP/scan state changes. */
    void (*on_state_change)(void);
    /** Called with 16 kHz mono PCM from the Bluetooth headset microphone (HFP). */
    void (*on_headset_mic_16k)(const int16_t *mono16, size_t samples);
} nr_bt_classic_hooks_t;

esp_err_t nr_bt_classic_init(const nr_bt_classic_hooks_t *hooks);

/** Feeds 48 kHz stereo PCM from the PC (USB speaker) into the BT audio path. */
void nr_bt_classic_push_usb_speaker(const int16_t *stereo48, size_t stereo_frames);

/** Reads 48 kHz mono PCM from the BT headset mic for the USB microphone. */
void nr_bt_classic_pull_usb_mic(int16_t *mono48_out, size_t frames);

/** Periodic supervisor tick (~100 ms): handles auto-reconnect & A2DP/HFP switch. */
void nr_bt_classic_tick(void);

/* Control operations triggered over BLE */
void nr_bt_classic_scan_start(void);
void nr_bt_classic_scan_stop(void);
void nr_bt_classic_connect(const uint8_t mac[6]);
void nr_bt_classic_disconnect(void);
void nr_bt_classic_forget(void);
void nr_bt_classic_set_mode(nr_audio_mode_t mode);

/** Populates the BT fields of `st`. */
void nr_bt_classic_fill_status(nr_dongle_status_t *st);

#ifdef __cplusplus
}
#endif
