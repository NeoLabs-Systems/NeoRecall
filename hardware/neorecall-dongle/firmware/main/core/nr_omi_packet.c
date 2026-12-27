/* SPDX-License-Identifier: MIT */
#include "nr_omi_packet.h"

#include <string.h>

void nr_omi_packetizer_init(nr_omi_packetizer_t *p) {
    if (!p) return;
    p->next_packet_id = 0;
}

size_t nr_omi_packetize(nr_omi_packetizer_t *p,
                        const uint8_t *frame,
                        size_t frame_len,
                        size_t max_att_payload,
                        nr_omi_emit_fn emit,
                        void *ctx) {
    if (!p || !frame || frame_len == 0 || !emit) return 0;

    if (max_att_payload <= NR_OMI_HEADER_BYTES) {
        return 0;
    }
    if (max_att_payload > NR_OMI_MAX_PACKET_BYTES) {
        max_att_payload = NR_OMI_MAX_PACKET_BYTES;
    }

    size_t chunk_cap = max_att_payload - NR_OMI_HEADER_BYTES;
    uint8_t pkt[NR_OMI_MAX_PACKET_BYTES];
    size_t offset = 0;
    uint8_t frag_idx = 0;
    size_t emitted = 0;

    while (offset < frame_len) {
        size_t take = frame_len - offset;
        if (take > chunk_cap) take = chunk_cap;

        uint16_t id = p->next_packet_id++;
        pkt[0] = (uint8_t)(id & 0xFFu);
        pkt[1] = (uint8_t)((id >> 8) & 0xFFu);
        pkt[2] = frag_idx;
        memcpy(&pkt[NR_OMI_HEADER_BYTES], &frame[offset], take);

        emit(pkt, NR_OMI_HEADER_BYTES + take, ctx);
        emitted++;
        offset += take;

        /* Prevent fragment index wraparound on absurdly huge frames. */
        if (frag_idx == 255) break;
        frag_idx++;
    }

    return emitted;
}
