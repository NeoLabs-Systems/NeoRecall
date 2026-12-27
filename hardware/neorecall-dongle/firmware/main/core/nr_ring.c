/* SPDX-License-Identifier: MIT */
#include "nr_ring.h"

#include <string.h>

static bool is_pow2(size_t n) {
    return n >= 2 && (n & (n - 1)) == 0;
}

bool nr_ring_init(nr_ring_t *rb, int16_t *storage, size_t capacity_pow2) {
    if (!rb || !storage || !is_pow2(capacity_pow2)) {
        return false;
    }
    rb->buf = storage;
    rb->cap = capacity_pow2;
    rb->mask = capacity_pow2 - 1;
    atomic_init(&rb->r, 0);
    atomic_init(&rb->w, 0);
    atomic_init(&rb->overruns, 0);
    return true;
}

void nr_ring_reset(nr_ring_t *rb) {
    if (!rb) return;
    atomic_store_explicit(&rb->r, 0, memory_order_release);
    atomic_store_explicit(&rb->w, 0, memory_order_release);
    atomic_store_explicit(&rb->overruns, 0, memory_order_relaxed);
}

size_t nr_ring_available(const nr_ring_t *rb) {
    size_t w = atomic_load_explicit(&rb->w, memory_order_acquire);
    size_t r = atomic_load_explicit(&rb->r, memory_order_acquire);
    return w - r;
}

size_t nr_ring_free(const nr_ring_t *rb) {
    return rb->cap - nr_ring_available(rb);
}

size_t nr_ring_write(nr_ring_t *rb, const int16_t *samples, size_t count) {
    if (!rb || !samples || count == 0) return 0;

    size_t w = atomic_load_explicit(&rb->w, memory_order_relaxed);
    size_t r = atomic_load_explicit(&rb->r, memory_order_acquire);
    size_t free_slots = rb->cap - (w - r);

    size_t to_write = count;
    if (to_write > free_slots) {
        to_write = free_slots;
        atomic_fetch_add_explicit(&rb->overruns, 1, memory_order_relaxed);
    }
    if (to_write == 0) return 0;

    size_t idx = w & rb->mask;
    size_t first = rb->cap - idx;
    if (first > to_write) first = to_write;

    memcpy(&rb->buf[idx], samples, first * sizeof(int16_t));
    if (to_write > first) {
        memcpy(&rb->buf[0], &samples[first], (to_write - first) * sizeof(int16_t));
    }

    atomic_store_explicit(&rb->w, w + to_write, memory_order_release);
    return to_write;
}

size_t nr_ring_read(nr_ring_t *rb, int16_t *out, size_t count) {
    if (!rb || !out || count == 0) return 0;

    size_t r = atomic_load_explicit(&rb->r, memory_order_relaxed);
    size_t w = atomic_load_explicit(&rb->w, memory_order_acquire);
    size_t avail = w - r;

    size_t to_read = count < avail ? count : avail;
    if (to_read == 0) return 0;

    size_t idx = r & rb->mask;
    size_t first = rb->cap - idx;
    if (first > to_read) first = to_read;

    memcpy(out, &rb->buf[idx], first * sizeof(int16_t));
    if (to_read > first) {
        memcpy(&out[first], &rb->buf[0], (to_read - first) * sizeof(int16_t));
    }

    atomic_store_explicit(&rb->r, r + to_read, memory_order_release);
    return to_read;
}

size_t nr_ring_read_or_zero(nr_ring_t *rb, int16_t *out, size_t count) {
    size_t got = nr_ring_read(rb, out, count);
    if (got < count) {
        memset(&out[got], 0, (count - got) * sizeof(int16_t));
    }
    return got;
}

uint32_t nr_ring_overruns(const nr_ring_t *rb) {
    return (uint32_t)atomic_load_explicit(&rb->overruns, memory_order_relaxed);
}
