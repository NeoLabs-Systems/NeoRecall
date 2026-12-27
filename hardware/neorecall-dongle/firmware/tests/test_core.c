/* SPDX-License-Identifier: MIT */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "nr_ctl_proto.h"
#include "nr_dsp.h"
#include "nr_omi_packet.h"
#include "nr_ota_proto.h"
#include "nr_ring.h"

/* ---- 1. Ring buffer tests ------------------------------------------------ */
static void test_ring(void) {
    int16_t storage[8];
    nr_ring_t rb;

    assert(!nr_ring_init(&rb, storage, 6)); /* not power of two */
    assert(nr_ring_init(&rb, storage, 8));
    assert(nr_ring_available(&rb) == 0);
    assert(nr_ring_free(&rb) == 8);

    int16_t in1[5] = {10, 20, 30, 40, 50};
    assert(nr_ring_write(&rb, in1, 5) == 5);
    assert(nr_ring_available(&rb) == 5);

    int16_t out[8] = {0};
    assert(nr_ring_read(&rb, out, 3) == 3);
    assert(out[0] == 10 && out[1] == 20 && out[2] == 30);

    /* Wrap-around write + overrun */
    int16_t in2[7] = {60, 70, 80, 90, 100, 110, 120};
    assert(nr_ring_write(&rb, in2, 7) == 6); /* only 6 slots free */
    assert(nr_ring_overruns(&rb) == 1);

    /* Read all 8 + verify wrap order */
    assert(nr_ring_read(&rb, out, 8) == 8);
    int16_t expected[8] = {40, 50, 60, 70, 80, 90, 100, 110};
    assert(memcmp(out, expected, sizeof(expected)) == 0);

    /* Read-or-zero on underrun */
    int16_t in3[2] = {7, 8};
    assert(nr_ring_write(&rb, in3, 2) == 2);
    memset(out, 0x55, sizeof(out));
    assert(nr_ring_read_or_zero(&rb, out, 5) == 2);
    assert(out[0] == 7 && out[1] == 8 && out[2] == 0 && out[3] == 0 && out[4] == 0);

    nr_ring_reset(&rb);
    assert(nr_ring_available(&rb) == 0);
    assert(nr_ring_overruns(&rb) == 0);
    printf("  [PASS] nr_ring\n");
}

/* ---- 2. DSP tests -------------------------------------------------------- */
static void test_dsp(void) {
    /* 48 kHz stereo -> 16 kHz mono */
    int16_t st48[12] = {
        1000, 2000, 1000, 2000, 1000, 2000, /* avg = 1500 */
        -600, -600, -600, -600, -600, -600, /* avg = -600 */
    };
    int16_t m16[2] = {0};
    assert(nr_dsp_stereo48_to_mono16(st48, 6, m16) == 2);
    assert(m16[0] == 1500 && m16[1] == -600);

    /* 16 kHz mono -> 8 kHz PCM8 */
    int16_t pcm16[4] = {0, 0, 32767, 32767};
    uint8_t pcm8[2] = {0};
    assert(nr_dsp_mono16_to_pcm8_8k(pcm16, 4, pcm8) == 2);
    assert(pcm8[0] == 128);
    assert(pcm8[1] == 255);

    /* 8 kHz -> 16 kHz upsample continuity */
    int16_t in8[2] = {100, 200};
    int16_t out16[4] = {0};
    int16_t prev = 0;
    assert(nr_dsp_mono8_to_mono16(in8, 2, out16, &prev) == 4);
    assert(out16[0] == 50 && out16[1] == 100 && out16[2] == 150 && out16[3] == 200);
    assert(prev == 200);

    /* 16 kHz -> 48 kHz upsample */
    int16_t in16[1] = {300};
    int16_t out48[3] = {0};
    int16_t prev48 = 0;
    assert(nr_dsp_mono16_to_mono48(in16, 1, out48, &prev48) == 3);
    assert(out48[0] == 100 && out48[1] == 200 && out48[2] == 300);

    /* Mix with saturation clamping */
    int16_t a[3] = {30000, -30000, 1000};
    int16_t b[3] = {10000, -10000, -500};
    int16_t mixed[3] = {0};
    nr_dsp_mix_mono16(a, b, mixed, 3);
    assert(mixed[0] == 32767 && mixed[1] == -32768 && mixed[2] == 500);

    /* 48 kHz -> 44.1 kHz stereo resampler rate accuracy over 1 second */
    nr_resampler_stereo_t rs;
    nr_resampler_stereo_init(&rs, 48000, 44100);
    int16_t block_in[480 * 2];
    int16_t block_out[512 * 2];
    for (size_t i = 0; i < 480 * 2; i++) block_in[i] = 1000;
    size_t total_out = 0;
    for (int t = 0; t < 100; t++) {
        total_out += nr_resampler_stereo_process(&rs, block_in, 480, block_out, 512);
    }
    assert(total_out >= 44090 && total_out <= 44110);
    printf("  [PASS] nr_dsp (48k->44.1k produced %zu frames/sec)\n", total_out);
}

/* ---- 3. Omi BLE packetizer tests ----------------------------------------- */
typedef struct {
    uint8_t packets[16][64];
    size_t lens[16];
    size_t count;
} omi_cap_t;

static void omi_capture_cb(const uint8_t *pkt, size_t len, void *ctx) {
    omi_cap_t *c = (omi_cap_t *)ctx;
    assert(c->count < 16 && len <= 64);
    memcpy(c->packets[c->count], pkt, len);
    c->lens[c->count] = len;
    c->count++;
}

static void test_omi_packet(void) {
    nr_omi_packetizer_t p;
    nr_omi_packetizer_init(&p);

    /* 40-byte frame over 20-byte ATT payload (17-byte data slices) -> 3 packets */
    uint8_t frame[40];
    for (size_t i = 0; i < sizeof(frame); i++) frame[i] = (uint8_t)(i + 1);

    omi_cap_t cap = {0};
    size_t n = nr_omi_packetize(&p, frame, sizeof(frame), 20, omi_capture_cb, &cap);
    assert(n == 3 && cap.count == 3);

    /* Verify monotonic packet_id and fragment indices 0, 1, 2 */
    assert(cap.packets[0][0] == 0 && cap.packets[0][1] == 0 && cap.packets[0][2] == 0);
    assert(cap.packets[1][0] == 1 && cap.packets[1][1] == 0 && cap.packets[1][2] == 1);
    assert(cap.packets[2][0] == 2 && cap.packets[2][1] == 0 && cap.packets[2][2] == 2);

    /* Reassemble and compare byte-for-byte */
    uint8_t reassembled[40];
    size_t pos = 0;
    for (size_t i = 0; i < cap.count; i++) {
        size_t dlen = cap.lens[i] - NR_OMI_HEADER_BYTES;
        memcpy(&reassembled[pos], &cap.packets[i][NR_OMI_HEADER_BYTES], dlen);
        pos += dlen;
    }
    assert(pos == sizeof(frame));
    assert(memcmp(reassembled, frame, sizeof(frame)) == 0);

    /* Next frame continues packet_id=3 and resets frag_idx=0 */
    cap.count = 0;
    n = nr_omi_packetize(&p, frame, 10, 64, omi_capture_cb, &cap);
    assert(n == 1 && cap.packets[0][0] == 3 && cap.packets[0][2] == 0);
    printf("  [PASS] nr_omi_packet\n");
}

/* ---- 4. BLE Control protocol tests --------------------------------------- */
static void test_ctl_proto(void) {
    nr_ctl_cmd_t cmd;

    assert(nr_ctl_parse_cmd("scan\r\n", 6, &cmd) && cmd.kind == NR_CTL_CMD_SCAN_START);
    assert(nr_ctl_parse_cmd("scan_stop", 9, &cmd) && cmd.kind == NR_CTL_CMD_SCAN_STOP);
    assert(nr_ctl_parse_cmd("disconnect", 10, &cmd) && cmd.kind == NR_CTL_CMD_DISCONNECT);
    assert(nr_ctl_parse_cmd("forget", 6, &cmd) && cmd.kind == NR_CTL_CMD_FORGET);
    assert(nr_ctl_parse_cmd("reboot", 6, &cmd) && cmd.kind == NR_CTL_CMD_REBOOT);
    assert(nr_ctl_parse_cmd("mode hfp", 8, &cmd) &&
           cmd.kind == NR_CTL_CMD_MODE && cmd.mode == NR_AUDIO_MODE_HFP);

    assert(nr_ctl_parse_cmd("connect aa:bb:cc:dd:ee:ff", 25, &cmd));
    assert(cmd.kind == NR_CTL_CMD_CONNECT);
    uint8_t expect_mac[6] = {0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF};
    assert(memcmp(cmd.mac, expect_mac, 6) == 0);

    assert(!nr_ctl_parse_cmd("connect zz:bb:cc:dd:ee:ff", 25, &cmd));
    assert(!nr_ctl_parse_cmd("mode bogus", 10, &cmd));
    assert(!nr_ctl_parse_cmd("unknown_cmd", 11, &cmd));

    nr_dongle_status_t st = {
        .bt_connected   = true,
        .a2dp_streaming = true,
        .usb_spk_active = true,
        .ble_streaming  = true,
        .mode           = NR_AUDIO_MODE_AUTO,
        .bt_mac         = {0x11, 0x22, 0x33, 0x44, 0x55, 0x66},
        .bt_name        = "AirPods \"Pro\"",
        .fw_version     = "0.1.0",
    };
    char json[256];
    size_t jlen = nr_ctl_format_status_json(&st, json, sizeof(json));
    assert(jlen > 0 && jlen < sizeof(json));
    assert(strstr(json, "\"bt\":true") != NULL);
    assert(strstr(json, "\"mac\":\"11:22:33:44:55:66\"") != NULL);
    assert(strstr(json, "AirPods \\\"Pro\\\"") != NULL);
    printf("  [PASS] nr_ctl_proto\n");
}

/* ---- 5. BLE OTA state machine tests -------------------------------------- */
typedef struct {
    uint8_t buf[1024];
    size_t written;
    bool open;
    bool committed;
    int aborts;
    uint8_t fake_hash[32];
} mock_ota_t;

static bool mock_begin(void *ctx, size_t sz) {
    mock_ota_t *m = (mock_ota_t *)ctx;
    if (sz > sizeof(m->buf)) return false;
    m->written = 0;
    m->open = true;
    m->committed = false;
    return true;
}

static bool mock_write(void *ctx, const uint8_t *data, size_t len) {
    mock_ota_t *m = (mock_ota_t *)ctx;
    if (!m->open || m->written + len > sizeof(m->buf)) return false;
    memcpy(&m->buf[m->written], data, len);
    m->written += len;
    return true;
}

static bool mock_finish_sha(void *ctx, uint8_t out[32]) {
    mock_ota_t *m = (mock_ota_t *)ctx;
    memcpy(out, m->fake_hash, 32);
    return true;
}

static bool mock_commit(void *ctx) {
    mock_ota_t *m = (mock_ota_t *)ctx;
    if (!m->open) return false;
    m->open = false;
    m->committed = true;
    return true;
}

static void mock_abort(void *ctx) {
    mock_ota_t *m = (mock_ota_t *)ctx;
    m->open = false;
    m->aborts++;
}

static void test_ota_proto(void) {
    mock_ota_t mock = {0};
    for (int i = 0; i < 32; i++) mock.fake_hash[i] = (uint8_t)i;
    const char *good_hex =
        "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";
    const char *bad_hex =
        "ff0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f";

    nr_ota_backend_t backend = {
        .ctx            = &mock,
        .max_image_size = sizeof(mock.buf),
        .begin          = mock_begin,
        .write          = mock_write,
        .finish_sha256  = mock_finish_sha,
        .commit         = mock_commit,
        .abort          = mock_abort,
    };
    nr_ota_session_t s;
    nr_ota_session_init(&s, &backend);

    char reply[96];
    char begin_cmd[128];

    /* Happy path */
    snprintf(begin_cmd, sizeof(begin_cmd), "BEGIN 10 %s", good_hex);
    assert(nr_ota_handle_control(&s, begin_cmd, strlen(begin_cmd), reply, sizeof(reply)));
    assert(strcmp(reply, "OK ready") == 0);

    uint8_t chunk1[6] = {1, 2, 3, 4, 5, 6};
    uint8_t chunk2[4] = {7, 8, 9, 10};
    assert(nr_ota_handle_data(&s, chunk1, sizeof(chunk1), reply, sizeof(reply)));
    assert(nr_ota_handle_data(&s, chunk2, sizeof(chunk2), reply, sizeof(reply)));

    assert(nr_ota_handle_control(&s, "COMMIT", 6, reply, sizeof(reply)));
    assert(strcmp(reply, "OK committed") == 0);
    assert(mock.committed && mock.written == 10);

    /* SHA-256 mismatch must reject commit and abort */
    snprintf(begin_cmd, sizeof(begin_cmd), "BEGIN 4 %s", bad_hex);
    assert(nr_ota_handle_control(&s, begin_cmd, strlen(begin_cmd), reply, sizeof(reply)));
    assert(nr_ota_handle_data(&s, chunk2, sizeof(chunk2), reply, sizeof(reply)));
    assert(!nr_ota_handle_control(&s, "COMMIT", 6, reply, sizeof(reply)));
    assert(strcmp(reply, "ERR sha256_mismatch") == 0);
    assert(!mock.committed);

    /* Overflow chunk must abort immediately */
    snprintf(begin_cmd, sizeof(begin_cmd), "BEGIN 4 %s", good_hex);
    assert(nr_ota_handle_control(&s, begin_cmd, strlen(begin_cmd), reply, sizeof(reply)));
    assert(!nr_ota_handle_data(&s, chunk1, sizeof(chunk1), reply, sizeof(reply)));
    assert(strcmp(reply, "ERR overflow") == 0);
    assert(s.state == NR_OTA_ERROR);

    /* Truncated commit must fail */
    snprintf(begin_cmd, sizeof(begin_cmd), "BEGIN 10 %s", good_hex);
    assert(nr_ota_handle_control(&s, begin_cmd, strlen(begin_cmd), reply, sizeof(reply)));
    assert(nr_ota_handle_data(&s, chunk2, sizeof(chunk2), reply, sizeof(reply)));
    assert(!nr_ota_handle_control(&s, "COMMIT", 6, reply, sizeof(reply)));
    assert(strcmp(reply, "ERR size_mismatch") == 0);

    printf("  [PASS] nr_ota_proto\n");
}

int main(void) {
    printf("Running NeoRecall Dongle core tests...\n");
    test_ring();
    test_dsp();
    test_omi_packet();
    test_ctl_proto();
    test_ota_proto();
    printf("All tests passed!\n");
    return 0;
}
