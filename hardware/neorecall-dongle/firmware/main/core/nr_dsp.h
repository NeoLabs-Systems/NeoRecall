/* SPDX-License-Identifier: MIT */
#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Saturating clamp to int16_t range.
 */
static inline int16_t nr_dsp_clamp16(int32_t v) {
    if (v > 32767) return 32767;
    if (v < -32768) return -32768;
    return (int16_t)v;
}

/**
 * Downmixes interleaved 48 kHz stereo PCM16 to 16 kHz mono PCM16 using a
 * 3-tap boxcar average (anti-aliasing low-pass + 3:1 decimation).
 *
 * `stereo_frames` is the number of L/R sample pairs (must be a multiple of 3;
 * any remainder < 3 frames is ignored).
 * Returns the number of mono 16 kHz samples written to `mono_out`.
 */
size_t nr_dsp_stereo48_to_mono16(const int16_t *stereo_in,
                                 size_t stereo_frames,
                                 int16_t *mono_out);

/**
 * Downsamples 16 kHz mono PCM16 to 8 kHz unsigned 8-bit PCM (centered at 128),
 * matching the Omi PCM8 format decoded by NeoRecall's WearableAudioDecoder.
 * Returns the number of output bytes written (`mono16_samples / 2`).
 */
size_t nr_dsp_mono16_to_pcm8_8k(const int16_t *mono16_in,
                                size_t mono16_samples,
                                uint8_t *pcm8_out);

/**
 * Upsamples 8 kHz mono PCM16 (HFP CVSD) to 16 kHz mono PCM16 via linear
 * interpolation. `prev_sample` carries continuity across chunk boundaries.
 * Returns `in_samples * 2`.
 */
size_t nr_dsp_mono8_to_mono16(const int16_t *in8,
                              size_t in_samples,
                              int16_t *out16,
                              int16_t *prev_sample);

/**
 * Upsamples 16 kHz mono PCM16 (HFP mSBC) to 48 kHz mono PCM16 (USB UAC mic)
 * via 3x linear interpolation. `prev_sample` carries continuity across chunks.
 * Returns `in_samples * 3`.
 */
size_t nr_dsp_mono16_to_mono48(const int16_t *in16,
                               size_t in_samples,
                               int16_t *out48,
                               int16_t *prev_sample);

/**
 * Downsamples 16 kHz mono PCM16 to 8 kHz mono PCM16 (for HFP CVSD TX).
 * Returns `in_samples / 2`.
 */
size_t nr_dsp_mono16_to_mono8(const int16_t *in16,
                              size_t in_samples,
                              int16_t *out8);

/**
 * Mixes two mono 16 kHz streams (e.g. PC playback + headset mic) into `out`
 * with saturating addition. Either input pointer may be NULL (treated as 0).
 */
void nr_dsp_mix_mono16(const int16_t *a,
                       const int16_t *b,
                       int16_t *out,
                       size_t samples);

/**
 * Stateful linear resampler for stereo PCM16 (e.g. 48000 Hz -> 44100 Hz for
 * A2DP sinks that negotiate 44.1 kHz SBC).
 */
typedef struct {
    uint32_t in_rate;
    uint32_t out_rate;
    uint32_t phase_fp; /* Q16.16 fractional input position */
    int16_t last_l;
    int16_t last_r;
} nr_resampler_stereo_t;

void nr_resampler_stereo_init(nr_resampler_stereo_t *rs,
                              uint32_t in_rate,
                              uint32_t out_rate);

/**
 * Resamples `in_frames` stereo pairs into `out` (up to `out_cap_frames`).
 * Returns the number of stereo frames written to `out`.
 */
size_t nr_resampler_stereo_process(nr_resampler_stereo_t *rs,
                                   const int16_t *in,
                                   size_t in_frames,
                                   int16_t *out,
                                   size_t out_cap_frames);

#ifdef __cplusplus
}
#endif
