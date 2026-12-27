/* SPDX-License-Identifier: MIT */
#pragma once

#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Starts the BLE capture mixer/encoder task.
 * Mixes PC playback (downmixed to 16 kHz mono) + Bluetooth headset mic (16 kHz
 * mono), encodes 20 ms frames (Opus FS320 or PCM8), and streams them over the
 * Omi BLE audio service whenever a NeoRecall client is subscribed.
 */
esp_err_t nr_capture_init(void);

/** Feeds 48 kHz stereo PCM from the PC (USB speaker) into the capture mixer. */
void nr_capture_push_pc_stereo48(const int16_t *stereo48, size_t stereo_frames);

/** Feeds 16 kHz mono PCM from the BT headset mic (HFP) into the capture mixer. */
void nr_capture_push_mic_mono16(const int16_t *mono16, size_t samples);

#ifdef __cplusplus
}
#endif
