/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Lock-free single-producer, single-consumer (SPSC) ring buffer for PCM16
 * samples. Capacity must be a power of two.
 *
 * Designed for real-time audio handoff between USB UAC callbacks, Bluetooth
 * Classic A2DP/HFP callbacks, and the BLE capture task without mutexes.
 */
typedef struct {
    int16_t *buf;
    size_t cap;      /* power of two */
    size_t mask;     /* cap - 1 */
    atomic_size_t r; /* read cursor (monotonic) */
    atomic_size_t w; /* write cursor (monotonic) */
    atomic_uint_fast32_t overruns;
} nr_ring_t;

bool nr_ring_init(nr_ring_t *rb, int16_t *storage, size_t capacity_pow2);
void nr_ring_reset(nr_ring_t *rb);

size_t nr_ring_available(const nr_ring_t *rb);
size_t nr_ring_free(const nr_ring_t *rb);

/**
 * Writes up to `count` samples. If the buffer cannot fit all samples, the
 * excess is dropped and `overruns` is incremented (never blocks).
 */
size_t nr_ring_write(nr_ring_t *rb, const int16_t *samples, size_t count);

/**
 * Reads up to `count` samples into `out`. Returns the number of samples read.
 */
size_t nr_ring_read(nr_ring_t *rb, int16_t *out, size_t count);

/**
 * Reads `count` samples into `out`, zero-padding any shortfall so real-time
 * audio sinks always receive a clean buffer on underrun.
 * Returns the number of real (non-zero-padded) samples read.
 */
size_t nr_ring_read_or_zero(nr_ring_t *rb, int16_t *out, size_t count);

uint32_t nr_ring_overruns(const nr_ring_t *rb);

#ifdef __cplusplus
}
#endif
