/* SPDX-License-Identifier: MIT */
#include "nr_dsp.h"

#include <string.h>

size_t nr_dsp_stereo48_to_mono16(const int16_t *stereo_in,
                                 size_t stereo_frames,
                                 int16_t *mono_out) {
    if (!stereo_in || !mono_out) return 0;
    size_t out_n = stereo_frames / 3;
    for (size_t i = 0; i < out_n; i++) {
        const int16_t *p = &stereo_in[i * 6];
        int32_t sum = (int32_t)p[0] + p[1] + p[2] + p[3] + p[4] + p[5];
        mono_out[i] = nr_dsp_clamp16(sum / 6);
    }
    return out_n;
}

size_t nr_dsp_mono16_to_pcm8_8k(const int16_t *mono16_in,
                                size_t mono16_samples,
                                uint8_t *pcm8_out) {
    if (!mono16_in || !pcm8_out) return 0;
    size_t out_n = mono16_samples / 2;
    for (size_t i = 0; i < out_n; i++) {
        int32_t avg = ((int32_t)mono16_in[i * 2] + (int32_t)mono16_in[i * 2 + 1]) / 2;
        int32_t u8 = (avg >> 8) + 128;
        if (u8 < 0) u8 = 0;
        if (u8 > 255) u8 = 255;
        pcm8_out[i] = (uint8_t)u8;
    }
    return out_n;
}

size_t nr_dsp_mono8_to_mono16(const int16_t *in8,
                              size_t in_samples,
                              int16_t *out16,
                              int16_t *prev_sample) {
    if (!in8 || !out16 || in_samples == 0) return 0;
    int32_t prev = prev_sample ? *prev_sample : in8[0];
    for (size_t i = 0; i < in_samples; i++) {
        int32_t cur = in8[i];
        out16[i * 2]     = (int16_t)((prev + cur) / 2);
        out16[i * 2 + 1] = (int16_t)cur;
        prev = cur;
    }
    if (prev_sample) *prev_sample = (int16_t)prev;
    return in_samples * 2;
}

size_t nr_dsp_mono16_to_mono48(const int16_t *in16,
                               size_t in_samples,
                               int16_t *out48,
                               int16_t *prev_sample) {
    if (!in16 || !out48 || in_samples == 0) return 0;
    int32_t prev = prev_sample ? *prev_sample : in16[0];
    for (size_t i = 0; i < in_samples; i++) {
        int32_t cur = in16[i];
        out48[i * 3]     = (int16_t)((2 * prev + cur) / 3);
        out48[i * 3 + 1] = (int16_t)((prev + 2 * cur) / 3);
        out48[i * 3 + 2] = (int16_t)cur;
        prev = cur;
    }
    if (prev_sample) *prev_sample = (int16_t)prev;
    return in_samples * 3;
}

size_t nr_dsp_mono16_to_mono8(const int16_t *in16,
                              size_t in_samples,
                              int16_t *out8) {
    if (!in16 || !out8) return 0;
    size_t out_n = in_samples / 2;
    for (size_t i = 0; i < out_n; i++) {
        int32_t avg = ((int32_t)in16[i * 2] + (int32_t)in16[i * 2 + 1]) / 2;
        out8[i] = nr_dsp_clamp16(avg);
    }
    return out_n;
}

void nr_dsp_mix_mono16(const int16_t *a,
                       const int16_t *b,
                       int16_t *out,
                       size_t samples) {
    if (!out || samples == 0) return;
    if (a && b) {
        for (size_t i = 0; i < samples; i++) {
            out[i] = nr_dsp_clamp16((int32_t)a[i] + (int32_t)b[i]);
        }
    } else if (a) {
        memcpy(out, a, samples * sizeof(int16_t));
    } else if (b) {
        memcpy(out, b, samples * sizeof(int16_t));
    } else {
        memset(out, 0, samples * sizeof(int16_t));
    }
}

void nr_resampler_stereo_init(nr_resampler_stereo_t *rs,
                              uint32_t in_rate,
                              uint32_t out_rate) {
    if (!rs) return;
    rs->in_rate = in_rate ? in_rate : 48000;
    rs->out_rate = out_rate ? out_rate : 48000;
    rs->phase_fp = 0;
    rs->last_l = 0;
    rs->last_r = 0;
}

size_t nr_resampler_stereo_process(nr_resampler_stereo_t *rs,
                                   const int16_t *in,
                                   size_t in_frames,
                                   int16_t *out,
                                   size_t out_cap_frames) {
    if (!rs || !in || !out || in_frames == 0 || out_cap_frames == 0) return 0;

    if (rs->in_rate == rs->out_rate) {
        size_t n = in_frames < out_cap_frames ? in_frames : out_cap_frames;
        memcpy(out, in, n * 2 * sizeof(int16_t));
        rs->last_l = in[(n - 1) * 2];
        rs->last_r = in[(n - 1) * 2 + 1];
        return n;
    }

    /* Q16.16 step = in_rate / out_rate */
    uint32_t step_fp = (uint32_t)(((uint64_t)rs->in_rate << 16) / rs->out_rate);
    uint64_t limit_fp = (uint64_t)in_frames << 16;
    uint64_t pos_fp = rs->phase_fp;
    size_t produced = 0;

    while (pos_fp < limit_fp && produced < out_cap_frames) {
        size_t idx = (size_t)(pos_fp >> 16);
        uint32_t frac = (uint32_t)(pos_fp & 0xFFFFu);

        int32_t l0 = (idx == 0) ? rs->last_l : in[(idx - 1) * 2];
        int32_t r0 = (idx == 0) ? rs->last_r : in[(idx - 1) * 2 + 1];
        int32_t l1 = in[idx * 2];
        int32_t r1 = in[idx * 2 + 1];

        int32_t l = l0 + (int32_t)(((int64_t)(l1 - l0) * frac) >> 16);
        int32_t r = r0 + (int32_t)(((int64_t)(r1 - r0) * frac) >> 16);

        out[produced * 2]     = nr_dsp_clamp16(l);
        out[produced * 2 + 1] = nr_dsp_clamp16(r);
        produced++;
        pos_fp += step_fp;
    }

    rs->last_l = in[(in_frames - 1) * 2];
    rs->last_r = in[(in_frames - 1) * 2 + 1];
    rs->phase_fp = (uint32_t)(pos_fp - limit_fp);
    return produced;
}
