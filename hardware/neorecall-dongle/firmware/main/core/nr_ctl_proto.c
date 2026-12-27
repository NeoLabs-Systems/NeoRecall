/* SPDX-License-Identifier: MIT */
#include "nr_ctl_proto.h"

#include <ctype.h>
#include <stdio.h>
#include <string.h>

static int hex_nibble(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

bool nr_ctl_parse_mac(const char *str, uint8_t mac_out[6]) {
    if (!str || !mac_out) return false;
    for (int i = 0; i < 6; i++) {
        int hi = hex_nibble(str[i * 3]);
        int lo = hex_nibble(str[i * 3 + 1]);
        if (hi < 0 || lo < 0) return false;
        mac_out[i] = (uint8_t)((hi << 4) | lo);
        if (i < 5 && str[i * 3 + 2] != ':') return false;
    }
    char tail = str[17];
    return tail == '\0' || isspace((unsigned char)tail);
}

void nr_ctl_format_mac(const uint8_t mac[6], char out[18]) {
    snprintf(out, 18, "%02X:%02X:%02X:%02X:%02X:%02X",
             mac[0], mac[1], mac[2], mac[3], mac[4], mac[5]);
}

const char *nr_audio_mode_str(nr_audio_mode_t mode) {
    switch (mode) {
    case NR_AUDIO_MODE_A2DP: return "a2dp";
    case NR_AUDIO_MODE_HFP:  return "hfp";
    case NR_AUDIO_MODE_AUTO:
    default:                 return "auto";
    }
}

bool nr_ctl_parse_cmd(const char *data, size_t len, nr_ctl_cmd_t *out) {
    if (!data || !out || len == 0 || len >= 128) return false;
    memset(out, 0, sizeof(*out));

    char buf[128];
    memcpy(buf, data, len);
    buf[len] = '\0';

    /* Trim leading/trailing whitespace. */
    char *s = buf;
    while (*s && isspace((unsigned char)*s)) s++;
    size_t slen = strlen(s);
    while (slen > 0 && isspace((unsigned char)s[slen - 1])) {
        s[--slen] = '\0';
    }
    if (slen == 0) return false;

    if (strcmp(s, "status") == 0) {
        out->kind = NR_CTL_CMD_STATUS;
        return true;
    }
    if (strcmp(s, "scan") == 0) {
        out->kind = NR_CTL_CMD_SCAN_START;
        return true;
    }
    if (strcmp(s, "scan_stop") == 0) {
        out->kind = NR_CTL_CMD_SCAN_STOP;
        return true;
    }
    if (strcmp(s, "disconnect") == 0) {
        out->kind = NR_CTL_CMD_DISCONNECT;
        return true;
    }
    if (strcmp(s, "forget") == 0) {
        out->kind = NR_CTL_CMD_FORGET;
        return true;
    }
    if (strcmp(s, "reboot") == 0) {
        out->kind = NR_CTL_CMD_REBOOT;
        return true;
    }
    if (strncmp(s, "connect ", 8) == 0) {
        const char *arg = s + 8;
        while (*arg && isspace((unsigned char)*arg)) arg++;
        if (strlen(arg) == 17 && nr_ctl_parse_mac(arg, out->mac)) {
            out->kind = NR_CTL_CMD_CONNECT;
            return true;
        }
        return false;
    }
    if (strncmp(s, "mode ", 5) == 0) {
        const char *arg = s + 5;
        while (*arg && isspace((unsigned char)*arg)) arg++;
        if (strcmp(arg, "auto") == 0) {
            out->kind = NR_CTL_CMD_MODE;
            out->mode = NR_AUDIO_MODE_AUTO;
            return true;
        }
        if (strcmp(arg, "a2dp") == 0) {
            out->kind = NR_CTL_CMD_MODE;
            out->mode = NR_AUDIO_MODE_A2DP;
            return true;
        }
        if (strcmp(arg, "hfp") == 0) {
            out->kind = NR_CTL_CMD_MODE;
            out->mode = NR_AUDIO_MODE_HFP;
            return true;
        }
        return false;
    }

    return false;
}

static void json_escape(const char *src, char *dst, size_t dst_cap) {
    if (!dst || dst_cap == 0) return;
    if (!src) {
        dst[0] = '\0';
        return;
    }
    size_t w = 0;
    for (size_t i = 0; src[i] != '\0' && w + 2 < dst_cap; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c == '"' || c == '\\') {
            if (w + 2 >= dst_cap) break;
            dst[w++] = '\\';
            dst[w++] = (char)c;
        } else if (c >= 0x20 && c < 0x7F) {
            dst[w++] = (char)c;
        } else {
            dst[w++] = ' ';
        }
    }
    dst[w] = '\0';
}

size_t nr_ctl_format_status_json(const nr_dongle_status_t *st,
                                 char *out,
                                 size_t out_cap) {
    if (!st || !out || out_cap == 0) return 0;

    char mac_str[18];
    nr_ctl_format_mac(st->bt_mac, mac_str);

    char name_esc[96];
    char fw_esc[48];
    json_escape(st->bt_name, name_esc, sizeof(name_esc));
    json_escape(st->fw_version, fw_esc, sizeof(fw_esc));

    int n = snprintf(
        out, out_cap,
        "{\"bt\":%s,\"a2dp\":%s,\"hfp\":%s,\"scan\":%s,"
        "\"uspk\":%s,\"umic\":%s,\"ble\":%s,\"mode\":\"%s\","
        "\"mac\":\"%s\",\"name\":\"%s\",\"fw\":\"%s\"}",
        st->bt_connected ? "true" : "false",
        st->a2dp_streaming ? "true" : "false",
        st->hfp_active ? "true" : "false",
        st->scanning ? "true" : "false",
        st->usb_spk_active ? "true" : "false",
        st->usb_mic_active ? "true" : "false",
        st->ble_streaming ? "true" : "false",
        nr_audio_mode_str(st->mode),
        mac_str,
        name_esc,
        fw_esc);
    if (n < 0 || (size_t)n >= out_cap) return 0;
    return (size_t)n;
}

size_t nr_ctl_format_scan_item_json(const uint8_t mac[6],
                                    int rssi,
                                    const char *name,
                                    char *out,
                                    size_t out_cap) {
    if (!mac || !out || out_cap == 0) return 0;

    char mac_str[18];
    nr_ctl_format_mac(mac, mac_str);

    char name_esc[96];
    json_escape(name ? name : "", name_esc, sizeof(name_esc));

    int n = snprintf(
        out, out_cap,
        "{\"mac\":\"%s\",\"rssi\":%d,\"name\":\"%s\"}",
        mac_str, rssi, name_esc);
    if (n < 0 || (size_t)n >= out_cap) return 0;
    return (size_t)n;
}
