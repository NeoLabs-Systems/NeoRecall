/* SPDX-License-Identifier: MIT */
#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Omi BLE audio packetizer.
 *
 * Matches `OmiFrameAssembler` in NeoRecall's Flutter app
 * (`flutter_app/lib/src/devices/audio_codec_decoder.dart`):
 *   byte 0: packet_id & 0xFF
 *   byte 1: (packet_id >> 8) & 0xFF
 *   byte 2: fragment_index (0 = start of new audio frame, 1..N = continuation)
 *   bytes 3..: encoded audio payload slice
 *
 * `packet_id` increments monotonically by 1 for every BLE notification packet.
 */
#define NR_OMI_HEADER_BYTES 3
#define NR_OMI_MAX_PACKET_BYTES 512

typedef struct {
    uint16_t next_packet_id;
} nr_omi_packetizer_t;

typedef void (*nr_omi_emit_fn)(const uint8_t *packet, size_t len, void *ctx);

void nr_omi_packetizer_init(nr_omi_packetizer_t *p);

/**
 * Splits `frame` into one or more Omi BLE packets fitting inside `max_att_payload`
 * (typically `att_mtu - 3`, minimum 20) and invokes `emit` for each packet.
 * Returns the number of packets emitted.
 */
size_t nr_omi_packetize(nr_omi_packetizer_t *p,
                        const uint8_t *frame,
                        size_t frame_len,
                        size_t max_att_payload,
                        nr_omi_emit_fn emit,
                        void *ctx);

#ifdef __cplusplus
}
#endif
