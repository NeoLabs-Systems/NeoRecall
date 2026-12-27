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
 * Callbacks registered by the audio router to exchange PCM with the USB UAC2
 * headset (48 kHz 16-bit stereo speaker from PC, 48 kHz 16-bit mono mic to PC).
 */
typedef struct {
    void (*on_usb_speaker_pcm)(const int16_t *stereo48, size_t stereo_frames);
    void (*on_usb_mic_request)(int16_t *mono48_out, size_t frames);
} nr_usb_uac_hooks_t;

esp_err_t nr_usb_uac_init(const nr_usb_uac_hooks_t *hooks);

/** True if the PC has sent speaker audio within the last ~250 ms. */
bool nr_usb_uac_speaker_active(void);

/** True if the PC has polled microphone audio within the last ~250 ms. */
bool nr_usb_uac_mic_active(void);

/** Milliseconds since the last USB microphone read from the host. */
int64_t nr_usb_uac_mic_idle_ms(void);

#ifdef __cplusplus
}
#endif
