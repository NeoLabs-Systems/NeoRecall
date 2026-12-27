/* SPDX-License-Identifier: MIT */
#include "nr_capture.h"

#include <string.h>

#include "core/nr_dsp.h"
#include "core/nr_omi_packet.h"
#include "core/nr_ring.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nr_ble_gatt.h"
#include "nr_ota_ble.h"
#include "sdkconfig.h"

#if defined(CONFIG_NR_DONGLE_BLE_CODEC_OPUS)
#include "esp_audio_enc.h"
#include "esp_opus_enc.h"
#endif

static const char *TAG = "nr_capture";

#define CAPTURE_RING_SAMPLES 4096 /* 256 ms @ 16 kHz mono */
#define FRAME_SAMPLES_16K    320  /* 20 ms @ 16 kHz mono */

static int16_t s_pc_storage[CAPTURE_RING_SAMPLES];
static int16_t s_mic_storage[CAPTURE_RING_SAMPLES];
static nr_ring_t s_pc_ring;
static nr_ring_t s_mic_ring;
static nr_omi_packetizer_t s_packetizer;

static void emit_ble_packet(const uint8_t *packet, size_t len, void *ctx) {
    (void)ctx;
    nr_ble_gatt_notify_audio(packet, len);
}

static void capture_task(void *arg) {
    (void)arg;

#if defined(CONFIG_NR_DONGLE_BLE_CODEC_OPUS)
    esp_opus_enc_config_t opus_cfg = {
        .sample_rate      = ESP_AUDIO_SAMPLE_RATE_16K,
        .channel          = ESP_AUDIO_MONO,
        .bits_per_sample  = ESP_AUDIO_BIT16,
        .bitrate          = CONFIG_NR_DONGLE_OPUS_BITRATE,
        .frame_duration   = ESP_OPUS_ENC_FRAME_DURATION_20_MS,
        .application_mode = ESP_OPUS_ENC_APPLICATION_VOIP,
        .complexity       = 2,
        .enable_fec       = false,
        .enable_dtx       = false,
        .enable_vbr       = true,
    };
    esp_audio_enc_handle_t opus = NULL;
    int enc_in_size = 0;
    int enc_out_size = 0;
    esp_audio_err_t aerr = esp_opus_enc_open(&opus_cfg, sizeof(opus_cfg), &opus);
    if (aerr != ESP_AUDIO_ERR_OK || !opus) {
        ESP_LOGE(TAG, "esp_opus_enc_open failed: %d", aerr);
        vTaskDelete(NULL);
        return;
    }
    esp_opus_enc_get_frame_size(opus, &enc_in_size, &enc_out_size);
    ESP_LOGI(TAG, "Opus encoder ready (16 kHz mono 20 ms, %d bps, in=%d out=%d)",
             CONFIG_NR_DONGLE_OPUS_BITRATE, enc_in_size, enc_out_size);
#else
    ESP_LOGI(TAG, "PCM8 encoder ready (8 kHz mono u8, Omi codec 1)");
#endif

    int16_t pc_frame[FRAME_SAMPLES_16K];
    int16_t mic_frame[FRAME_SAMPLES_16K];
    int16_t mix_frame[FRAME_SAMPLES_16K];
    uint8_t encoded[256];

    bool was_streaming = false;
    TickType_t last_wake = xTaskGetTickCount();

    for (;;) {
        vTaskDelayUntil(&last_wake, pdMS_TO_TICKS(20));

        bool active = nr_ble_gatt_audio_subscribed() && !nr_ota_ble_in_progress();
        if (!active) {
            if (was_streaming) {
                nr_ring_reset(&s_pc_ring);
                nr_ring_reset(&s_mic_ring);
                nr_omi_packetizer_init(&s_packetizer);
                was_streaming = false;
            }
            continue;
        }
        was_streaming = true;

        size_t got_pc  = nr_ring_read_or_zero(&s_pc_ring, pc_frame, FRAME_SAMPLES_16K);
        size_t got_mic = nr_ring_read_or_zero(&s_mic_ring, mic_frame, FRAME_SAMPLES_16K);
        if (got_pc == 0 && got_mic == 0) {
            /* Nothing playing and mic silent: still emit valid silence frame
             * so Omi's packet timeline stays continuous while subscribed. */
            memset(mix_frame, 0, sizeof(mix_frame));
        } else {
            nr_dsp_mix_mono16(pc_frame, mic_frame, mix_frame, FRAME_SAMPLES_16K);
        }

        size_t out_len = 0;
#if defined(CONFIG_NR_DONGLE_BLE_CODEC_OPUS)
        esp_audio_enc_in_frame_t in_f = {
            .buffer = (uint8_t *)mix_frame,
            .len    = sizeof(mix_frame),
        };
        esp_audio_enc_out_frame_t out_f = {
            .buffer = encoded,
            .len    = sizeof(encoded),
        };
        if (esp_opus_enc_process(opus, &in_f, &out_f) == ESP_AUDIO_ERR_OK) {
            out_len = out_f.encoded_bytes;
        }
#else
        out_len = nr_dsp_mono16_to_pcm8_8k(mix_frame, FRAME_SAMPLES_16K, encoded);
#endif

        if (out_len > 0) {
            nr_omi_packetize(&s_packetizer, encoded, out_len,
                             nr_ble_gatt_max_payload(), emit_ble_packet, NULL);
        }
    }
}

esp_err_t nr_capture_init(void) {
    nr_ring_init(&s_pc_ring, s_pc_storage, CAPTURE_RING_SAMPLES);
    nr_ring_init(&s_mic_ring, s_mic_storage, CAPTURE_RING_SAMPLES);
    nr_omi_packetizer_init(&s_packetizer);

    /* Opus needs ~40 KB stack; pin to Core 1 to keep Core 0 free for USB/BT. */
#if defined(CONFIG_NR_DONGLE_BLE_CODEC_OPUS)
    const uint32_t stack_bytes = 49152;
#else
    const uint32_t stack_bytes = 6144;
#endif
    BaseType_t ok = xTaskCreatePinnedToCore(
        capture_task, "nr_capture", stack_bytes, NULL, 5, NULL, 1);
    return ok == pdPASS ? ESP_OK : ESP_ERR_NO_MEM;
}

void nr_capture_push_pc_stereo48(const int16_t *stereo48, size_t stereo_frames) {
    if (!stereo48 || stereo_frames < 3) return;
    if (!nr_ble_gatt_audio_subscribed() || nr_ota_ble_in_progress()) return;

    int16_t mono16[256];
    size_t pos = 0;
    while (pos + 3 <= stereo_frames) {
        size_t batch = stereo_frames - pos;
        if (batch > 256 * 3) batch = 256 * 3;
        batch -= (batch % 3);
        size_t n16 = nr_dsp_stereo48_to_mono16(&stereo48[pos * 2], batch, mono16);
        nr_ring_write(&s_pc_ring, mono16, n16);
        pos += batch;
    }
}

void nr_capture_push_mic_mono16(const int16_t *mono16, size_t samples) {
    if (!mono16 || samples == 0) return;
    if (!nr_ble_gatt_audio_subscribed() || nr_ota_ble_in_progress()) return;
    nr_ring_write(&s_mic_ring, mono16, samples);
}
