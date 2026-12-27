/* SPDX-License-Identifier: MIT */
#include "nr_ota_proto.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static bool parse_sha256_hex(const char *hex, uint8_t out[32]) {
    if (!hex || strlen(hex) != 64) return false;
    for (int i = 0; i < 32; i++) {
        int hi = hex_val(hex[i * 2]);
        int lo = hex_val(hex[i * 2 + 1]);
        if (hi < 0 || lo < 0) return false;
        out[i] = (uint8_t)((hi << 4) | lo);
    }
    return true;
}

static void set_reply(char *reply, size_t cap, const char *msg) {
    if (reply && cap > 0) {
        snprintf(reply, cap, "%s", msg);
    }
}

void nr_ota_session_init(nr_ota_session_t *s, const nr_ota_backend_t *backend) {
    if (!s || !backend) return;
    memset(s, 0, sizeof(*s));
    s->backend = *backend;
    s->state = NR_OTA_IDLE;
}

void nr_ota_reset(nr_ota_session_t *s) {
    if (!s) return;
    if (s->state == NR_OTA_RECEIVING && s->backend.abort) {
        s->backend.abort(s->backend.ctx);
    }
    s->state = NR_OTA_IDLE;
    s->expected_size = 0;
    s->received_size = 0;
    memset(s->expected_sha256, 0, sizeof(s->expected_sha256));
}

bool nr_ota_handle_control(nr_ota_session_t *s,
                           const char *cmd,
                           size_t cmd_len,
                           char *reply,
                           size_t reply_cap) {
    if (!s || !cmd || cmd_len == 0 || cmd_len >= 160) {
        set_reply(reply, reply_cap, "ERR bad_cmd");
        return false;
    }

    char buf[160];
    memcpy(buf, cmd, cmd_len);
    buf[cmd_len] = '\0';

    char *p = buf;
    while (*p && isspace((unsigned char)*p)) p++;
    size_t plen = strlen(p);
    while (plen > 0 && isspace((unsigned char)p[plen - 1])) {
        p[--plen] = '\0';
    }

    if (strcmp(p, "STATUS") == 0) {
        if (reply && reply_cap > 0) {
            const char *st = s->state == NR_OTA_RECEIVING ? "receiving"
                           : s->state == NR_OTA_COMMITTED ? "committed"
                           : s->state == NR_OTA_ERROR     ? "error"
                                                          : "idle";
            snprintf(reply, reply_cap, "OK %s %zu/%zu",
                     st, s->received_size, s->expected_size);
        }
        return true;
    }

    if (strcmp(p, "ABORT") == 0) {
        nr_ota_reset(s);
        set_reply(reply, reply_cap, "OK aborted");
        return true;
    }

    if (strncmp(p, "BEGIN ", 6) == 0) {
        if (s->state == NR_OTA_RECEIVING) {
            nr_ota_reset(s);
        }

        const char *arg = p + 6;
        while (*arg && isspace((unsigned char)*arg)) arg++;
        char *endptr = NULL;
        unsigned long long sz = strtoull(arg, &endptr, 10);
        if (endptr == arg || !isspace((unsigned char)*endptr)) {
            set_reply(reply, reply_cap, "ERR bad_size");
            return false;
        }
        if (sz == 0 || (s->backend.max_image_size > 0 && sz > s->backend.max_image_size)) {
            set_reply(reply, reply_cap, "ERR size_range");
            return false;
        }

        const char *hex = endptr;
        while (*hex && isspace((unsigned char)*hex)) hex++;
        uint8_t sha[32];
        if (!parse_sha256_hex(hex, sha)) {
            set_reply(reply, reply_cap, "ERR bad_sha256");
            return false;
        }

        if (!s->backend.begin || !s->backend.begin(s->backend.ctx, (size_t)sz)) {
            s->state = NR_OTA_ERROR;
            set_reply(reply, reply_cap, "ERR ota_begin");
            return false;
        }

        s->expected_size = (size_t)sz;
        s->received_size = 0;
        memcpy(s->expected_sha256, sha, sizeof(sha));
        s->state = NR_OTA_RECEIVING;
        set_reply(reply, reply_cap, "OK ready");
        return true;
    }

    if (strcmp(p, "COMMIT") == 0) {
        if (s->state != NR_OTA_RECEIVING) {
            set_reply(reply, reply_cap, "ERR not_receiving");
            return false;
        }
        if (s->received_size != s->expected_size) {
            nr_ota_reset(s);
            s->state = NR_OTA_ERROR;
            set_reply(reply, reply_cap, "ERR size_mismatch");
            return false;
        }

        uint8_t actual_sha[32];
        if (!s->backend.finish_sha256 ||
            !s->backend.finish_sha256(s->backend.ctx, actual_sha)) {
            nr_ota_reset(s);
            s->state = NR_OTA_ERROR;
            set_reply(reply, reply_cap, "ERR sha256_fail");
            return false;
        }

        if (memcmp(actual_sha, s->expected_sha256, 32) != 0) {
            nr_ota_reset(s);
            s->state = NR_OTA_ERROR;
            set_reply(reply, reply_cap, "ERR sha256_mismatch");
            return false;
        }

        if (!s->backend.commit || !s->backend.commit(s->backend.ctx)) {
            s->state = NR_OTA_ERROR;
            set_reply(reply, reply_cap, "ERR ota_commit");
            return false;
        }

        s->state = NR_OTA_COMMITTED;
        set_reply(reply, reply_cap, "OK committed");
        return true;
    }

    set_reply(reply, reply_cap, "ERR unknown_cmd");
    return false;
}

bool nr_ota_handle_data(nr_ota_session_t *s,
                        const uint8_t *data,
                        size_t len,
                        char *err_reply,
                        size_t err_reply_cap) {
    if (!s || !data || len == 0) {
        set_reply(err_reply, err_reply_cap, "ERR empty_chunk");
        return false;
    }
    if (s->state != NR_OTA_RECEIVING) {
        set_reply(err_reply, err_reply_cap, "ERR not_receiving");
        return false;
    }
    if (len > s->expected_size - s->received_size) {
        nr_ota_reset(s);
        s->state = NR_OTA_ERROR;
        set_reply(err_reply, err_reply_cap, "ERR overflow");
        return false;
    }
    if (!s->backend.write || !s->backend.write(s->backend.ctx, data, len)) {
        nr_ota_reset(s);
        s->state = NR_OTA_ERROR;
        set_reply(err_reply, err_reply_cap, "ERR flash_write");
        return false;
    }

    s->received_size += len;
    return true;
}
