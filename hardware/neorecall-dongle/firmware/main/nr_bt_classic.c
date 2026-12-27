/* SPDX-License-Identifier: MIT */
#include "nr_bt_classic.h"

#include <stdatomic.h>
#include <string.h>

#include "core/nr_dsp.h"
#include "core/nr_ring.h"
#include "esp_a2dp_api.h"
#include "esp_bt_defs.h"
#include "esp_bt_device.h"
#include "esp_bt_main.h"
#include "esp_gap_bt_api.h"
#include "esp_hf_ag_api.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "nr_config.h"
#include "nr_usb_uac.h"
#include "sdkconfig.h"

static const char *TAG = "nr_bt_classic";

/* Ring buffer sizes (power of two, int16_t samples). */
#define A2DP_RING_SAMPLES   16384 /* ~170 ms of 48 kHz stereo */
#define HFP_TX_RING_SAMPLES  4096 /* ~256 ms of 16 kHz mono */
#define USB_MIC_RING_SAMPLES 8192 /* ~170 ms of 48 kHz mono */

static int16_t s_a2dp_storage[A2DP_RING_SAMPLES];
static int16_t s_hfp_tx_storage[HFP_TX_RING_SAMPLES];
static int16_t s_usb_mic_storage[USB_MIC_RING_SAMPLES];

static nr_ring_t s_a2dp_ring;
static nr_ring_t s_hfp_tx_ring;
static nr_ring_t s_usb_mic_ring;

static nr_resampler_stereo_t s_a2dp_rs;
static int16_t s_cvsd_up_prev;
static int16_t s_mic48_up_prev;

static nr_bt_classic_hooks_t s_hooks;

static atomic_bool s_a2dp_connected;
static atomic_bool s_a2dp_streaming;
static atomic_bool s_hfp_slc_connected;
static atomic_bool s_hfp_audio_connected;
static atomic_bool s_hfp_wideband; /* true = 16 kHz mSBC, false = 8 kHz CVSD */
static atomic_bool s_scanning;
static atomic_bool s_reconnect_enabled;

static uint8_t s_peer_mac[6];
static char s_peer_name[64];
static int64_t s_last_reconnect_us;

static void notify_state(void) {
    if (s_hooks.on_state_change) {
        s_hooks.on_state_change();
    }
}

/* ---- A2DP Source data callback (called by Bluedroid media task) ---------- */
static int32_t a2dp_data_cb(uint8_t *data, int32_t len) {
    if (!data || len <= 0) return 0;

    size_t req_frames = (size_t)len / (2 * sizeof(int16_t));
    int16_t *out = (int16_t *)data;

    if (s_a2dp_rs.in_rate == s_a2dp_rs.out_rate) {
        nr_ring_read_or_zero(&s_a2dp_ring, out, req_frames * 2);
        return (int32_t)(req_frames * 2 * sizeof(int16_t));
    }

    /* Pull slightly more 48 kHz frames when resampling to 44.1 kHz. */
    size_t produced = 0;
    int16_t tmp[256 * 2];
    while (produced < req_frames) {
        size_t need = req_frames - produced;
        size_t pull = need > 256 ? 256 : need;
        size_t got = nr_ring_read(&s_a2dp_ring, tmp, pull * 2) / 2;
        if (got == 0) {
            memset(&out[produced * 2], 0, (req_frames - produced) * 2 * sizeof(int16_t));
            break;
        }
        produced += nr_resampler_stereo_process(&s_a2dp_rs, tmp, got,
                                                &out[produced * 2],
                                                req_frames - produced);
    }
    return (int32_t)(req_frames * 2 * sizeof(int16_t));
}

static void a2dp_cb(esp_a2d_cb_event_t event, esp_a2d_cb_param_t *param) {
    switch (event) {
    case ESP_A2D_CONNECTION_STATE_EVT: {
        esp_a2d_connection_state_t st = param->conn_stat.state;
        ESP_LOGI(TAG, "A2DP conn state=%d", st);
        if (st == ESP_A2D_CONNECTION_STATE_CONNECTED) {
            atomic_store(&s_a2dp_connected, true);
            memcpy(s_peer_mac, param->conn_stat.remote_bda, 6);
            nr_config_set_headset(s_peer_mac, s_peer_name);
            /* Bluedroid A2DP source defaults to 44.1 kHz SBC; resample from 48 kHz. */
            nr_resampler_stereo_init(&s_a2dp_rs, 48000, 44100);
            nr_ring_reset(&s_a2dp_ring);
            esp_a2d_media_ctrl(ESP_A2D_MEDIA_CTRL_CHECK_SRC_RDY);
            /* Also bring up HFP SLC so we can switch to voice calls smoothly. */
            if (!atomic_load(&s_hfp_slc_connected)) {
                esp_hf_ag_slc_connect(s_peer_mac);
            }
        } else if (st == ESP_A2D_CONNECTION_STATE_DISCONNECTED) {
            atomic_store(&s_a2dp_connected, false);
            atomic_store(&s_a2dp_streaming, false);
        }
        notify_state();
        break;
    }
    case ESP_A2D_AUDIO_STATE_EVT: {
        bool started = (param->audio_stat.state == ESP_A2D_AUDIO_STATE_STARTED);
        atomic_store(&s_a2dp_streaming, started);
        ESP_LOGI(TAG, "A2DP audio state=%d", param->audio_stat.state);
        notify_state();
        break;
    }
    case ESP_A2D_MEDIA_CTRL_ACK_EVT: {
        if (param->media_ctrl_stat.cmd == ESP_A2D_MEDIA_CTRL_CHECK_SRC_RDY &&
            param->media_ctrl_stat.status == ESP_A2D_MEDIA_CTRL_ACK_SUCCESS) {
            if (!atomic_load(&s_hfp_audio_connected)) {
                esp_a2d_media_ctrl(ESP_A2D_MEDIA_CTRL_START);
            }
        }
        break;
    }
    default:
        break;
    }
}

/* ---- HFP Audio Gateway (bidirectional voice over HCI SCO) ---------------- */
static void hfp_incoming_data_cb(const uint8_t *buf, uint32_t sz) {
    if (!buf || sz < 2) return;

    const int16_t *pcm = (const int16_t *)buf;
    size_t samples = sz / sizeof(int16_t);

    int16_t mono16[480];
    size_t n16 = 0;

    if (atomic_load_explicit(&s_hfp_wideband, memory_order_relaxed)) {
        if (samples > 480) samples = 480;
        memcpy(mono16, pcm, samples * sizeof(int16_t));
        n16 = samples;
    } else {
        if (samples > 240) samples = 240;
        n16 = nr_dsp_mono8_to_mono16(pcm, samples, mono16, &s_cvsd_up_prev);
    }

    if (s_hooks.on_headset_mic_16k && n16 > 0) {
        s_hooks.on_headset_mic_16k(mono16, n16);
    }

    /* Upsample 16 kHz -> 48 kHz mono for the USB UAC microphone. */
    size_t pos = 0;
    int16_t mono48[160 * 3];
    while (pos < n16) {
        size_t chunk = n16 - pos;
        if (chunk > 160) chunk = 160;
        size_t n48 = nr_dsp_mono16_to_mono48(&mono16[pos], chunk, mono48, &s_mic48_up_prev);
        nr_ring_write(&s_usb_mic_ring, mono48, n48);
        pos += chunk;
    }
}

static uint32_t hfp_outgoing_data_cb(uint8_t *buf, uint32_t sz) {
    if (!buf || sz < 2) return 0;

    int16_t *out = (int16_t *)buf;
    size_t req_samples = sz / sizeof(int16_t);

    if (atomic_load_explicit(&s_hfp_wideband, memory_order_relaxed)) {
        nr_ring_read_or_zero(&s_hfp_tx_ring, out, req_samples);
    } else {
        int16_t tmp16[240];
        size_t written = 0;
        while (written < req_samples) {
            size_t need8 = req_samples - written;
            if (need8 > 120) need8 = 120;
            nr_ring_read_or_zero(&s_hfp_tx_ring, tmp16, need8 * 2);
            nr_dsp_mono16_to_mono8(tmp16, need8 * 2, &out[written]);
            written += need8;
        }
    }
    return (uint32_t)(req_samples * sizeof(int16_t));
}

static void hfp_ag_cb(esp_hf_cb_event_t event, esp_hf_cb_param_t *param) {
    switch (event) {
    case ESP_HF_CONNECTION_STATE_EVT: {
        bool slc = (param->conn_stat.state == ESP_HF_CONNECTION_STATE_SLC_CONNECTED);
        atomic_store(&s_hfp_slc_connected, slc);
        ESP_LOGI(TAG, "HFP conn state=%d", param->conn_stat.state);
        if (param->conn_stat.state == ESP_HF_CONNECTION_STATE_DISCONNECTED) {
            atomic_store(&s_hfp_audio_connected, false);
        }
        notify_state();
        break;
    }
    case ESP_HF_AUDIO_STATE_EVT: {
        esp_hf_audio_state_t st = param->audio_stat.state;
        bool active = (st == ESP_HF_AUDIO_STATE_CONNECTED ||
                       st == ESP_HF_AUDIO_STATE_CONNECTED_MSBC);
        atomic_store(&s_hfp_audio_connected, active);
        atomic_store(&s_hfp_wideband, st == ESP_HF_AUDIO_STATE_CONNECTED_MSBC);
        if (active) {
            nr_ring_reset(&s_hfp_tx_ring);
            nr_ring_reset(&s_usb_mic_ring);
            s_cvsd_up_prev = 0;
            s_mic48_up_prev = 0;
        }
        ESP_LOGI(TAG, "HFP SCO state=%d (wideband=%d)",
                 st, (int)atomic_load(&s_hfp_wideband));
        notify_state();
        break;
    }
    default:
        break;
    }
}

/* ---- GAP discovery & SSP Just-Works pairing ------------------------------ */
static bool is_audio_cod(uint32_t cod) {
    /* Major Service Class bit 21 = Audio, bit 18 = Rendering, or Major Device = Audio/Video (4). */
    bool audio_svc = (cod & (1u << 21)) != 0 || (cod & (1u << 18)) != 0;
    uint32_t major_dev = (cod >> 8) & 0x1Fu;
    return audio_svc || (major_dev == 0x04);
}

static void gap_bt_cb(esp_bt_gap_cb_event_t event, esp_bt_gap_cb_param_t *param) {
    switch (event) {
    case ESP_BT_GAP_DISC_RES_EVT: {
        uint32_t cod = 0;
        int rssi = -127;
        char name[64] = {0};

        for (int i = 0; i < param->disc_res.num_prop; i++) {
            esp_bt_gap_dev_prop_t *p = &param->disc_res.prop[i];
            if (p->type == ESP_BT_GAP_DEV_PROP_COD && p->len >= 4) {
                cod = *(uint32_t *)p->val;
            } else if (p->type == ESP_BT_GAP_DEV_PROP_RSSI && p->len >= 1) {
                rssi = *(int8_t *)p->val;
            } else if (p->type == ESP_BT_GAP_DEV_PROP_BDNAME && p->val && p->len > 0) {
                size_t copy = (size_t)p->len < sizeof(name) - 1 ? (size_t)p->len : sizeof(name) - 1;
                memcpy(name, p->val, copy);
                name[copy] = '\0';
            } else if (p->type == ESP_BT_GAP_DEV_PROP_EIR && p->val && name[0] == '\0') {
                uint8_t eir_len = 0;
                uint8_t *eir_name = esp_bt_gap_resolve_eir_data(
                    (uint8_t *)p->val, ESP_BT_EIR_TYPE_CMPL_LOCAL_NAME, &eir_len);
                if (!eir_name) {
                    eir_name = esp_bt_gap_resolve_eir_data(
                        (uint8_t *)p->val, ESP_BT_EIR_TYPE_SHORT_LOCAL_NAME, &eir_len);
                }
                if (eir_name && eir_len > 0) {
                    size_t copy = eir_len < sizeof(name) - 1 ? eir_len : sizeof(name) - 1;
                    memcpy(name, eir_name, copy);
                    name[copy] = '\0';
                }
            }
        }

        if (is_audio_cod(cod) && s_hooks.on_scan_result) {
            s_hooks.on_scan_result(param->disc_res.bda, rssi, name);
        }
        if (memcmp(param->disc_res.bda, s_peer_mac, 6) == 0 && name[0] != '\0') {
            strlcpy(s_peer_name, name, sizeof(s_peer_name));
        }
        break;
    }
    case ESP_BT_GAP_DISC_STATE_CHANGED_EVT: {
        bool started = (param->disc_st_chg.state == ESP_BT_GAP_DISCOVERY_STARTED);
        atomic_store(&s_scanning, started);
        notify_state();
        break;
    }
    case ESP_BT_GAP_CFM_REQ_EVT:
        /* Headless dongle: auto-confirm SSP Just-Works pairing. */
        esp_bt_gap_ssp_confirm_reply(param->cfm_req.bda, true);
        break;
    case ESP_BT_GAP_PIN_REQ_EVT: {
        esp_bt_pin_code_t pin = {'0', '0', '0', '0'};
        esp_bt_gap_pin_reply(param->pin_req.bda, true, 4, pin);
        break;
    }
    case ESP_BT_GAP_READ_REMOTE_NAME_EVT:
        if (param->read_rmt_name.stat == ESP_BT_STATUS_SUCCESS &&
            param->read_rmt_name.rmt_name[0] != '\0') {
            strlcpy(s_peer_name, (const char *)param->read_rmt_name.rmt_name,
                    sizeof(s_peer_name));
            nr_config_set_headset(s_peer_mac, s_peer_name);
            notify_state();
        }
        break;
    default:
        break;
    }
}

esp_err_t nr_bt_classic_init(const nr_bt_classic_hooks_t *hooks) {
    if (hooks) s_hooks = *hooks;

    nr_ring_init(&s_a2dp_ring, s_a2dp_storage, A2DP_RING_SAMPLES);
    nr_ring_init(&s_hfp_tx_ring, s_hfp_tx_storage, HFP_TX_RING_SAMPLES);
    nr_ring_init(&s_usb_mic_ring, s_usb_mic_storage, USB_MIC_RING_SAMPLES);
    nr_resampler_stereo_init(&s_a2dp_rs, 48000, 44100);

    nr_config_t cfg;
    nr_config_get(&cfg);
    if (cfg.has_headset) {
        memcpy(s_peer_mac, cfg.headset_mac, 6);
        strlcpy(s_peer_name, cfg.headset_name, sizeof(s_peer_name));
        atomic_store(&s_reconnect_enabled, true);
    }

    esp_bt_gap_register_callback(gap_bt_cb);

    /* SSP NoInputNoOutput (Just Works) for headless pairing. */
    esp_bt_io_cap_t iocap = ESP_BT_IO_CAP_NONE;
    esp_bt_gap_set_security_param(ESP_BT_SP_IOCAP_MODE, &iocap, sizeof(iocap));

    esp_a2d_register_callback(a2dp_cb);
    esp_a2d_source_register_data_callback(a2dp_data_cb);
    esp_err_t err = esp_a2d_source_init();
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "esp_a2d_source_init failed: %s", esp_err_to_name(err));
        return err;
    }

    esp_hf_ag_register_callback(hfp_ag_cb);
    esp_hf_ag_register_data_callback(hfp_incoming_data_cb, hfp_outgoing_data_cb);
    err = esp_hf_ag_init();
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "esp_hf_ag_init failed: %s", esp_err_to_name(err));
        return err;
    }

    esp_bt_gap_set_scan_mode(ESP_BT_CONNECTABLE, ESP_BT_NON_DISCOVERABLE);
    ESP_LOGI(TAG, "Bluetooth Classic (A2DP Source + HFP AG) initialized");
    return ESP_OK;
}

void nr_bt_classic_push_usb_speaker(const int16_t *stereo48, size_t stereo_frames) {
    if (!stereo48 || stereo_frames == 0) return;

    if (atomic_load_explicit(&s_hfp_audio_connected, memory_order_relaxed)) {
        int16_t mono16[256];
        size_t pos = 0;
        while (pos + 3 <= stereo_frames) {
            size_t batch = stereo_frames - pos;
            if (batch > 256 * 3) batch = 256 * 3;
            batch -= (batch % 3);
            size_t n16 = nr_dsp_stereo48_to_mono16(&stereo48[pos * 2], batch, mono16);
            nr_ring_write(&s_hfp_tx_ring, mono16, n16);
            pos += batch;
        }
        esp_hf_ag_outgoing_data_ready();
    } else if (atomic_load_explicit(&s_a2dp_streaming, memory_order_relaxed)) {
        nr_ring_write(&s_a2dp_ring, stereo48, stereo_frames * 2);
    }
}

void nr_bt_classic_pull_usb_mic(int16_t *mono48_out, size_t frames) {
    if (!mono48_out || frames == 0) return;
    if (!atomic_load_explicit(&s_hfp_audio_connected, memory_order_relaxed)) {
        memset(mono48_out, 0, frames * sizeof(int16_t));
        return;
    }
    nr_ring_read_or_zero(&s_usb_mic_ring, mono48_out, frames);
}

void nr_bt_classic_tick(void) {
    nr_config_t cfg;
    nr_config_get(&cfg);

    bool a2dp_conn = atomic_load(&s_a2dp_connected);
    bool hfp_slc   = atomic_load(&s_hfp_slc_connected);
    bool hfp_sco   = atomic_load(&s_hfp_audio_connected);
    bool scanning  = atomic_load(&s_scanning);

    /* 1. Gentle auto-reconnect to the saved headset every 6 seconds. */
    if (!a2dp_conn && !scanning && cfg.has_headset && atomic_load(&s_reconnect_enabled)) {
        int64_t now = esp_timer_get_time();
        if (now - s_last_reconnect_us > 6000000LL) {
            s_last_reconnect_us = now;
            ESP_LOGI(TAG, "Auto-reconnecting to saved headset");
            esp_a2d_source_connect(cfg.headset_mac);
        }
        return;
    }

    /* 2. Automatic A2DP <-> HFP SCO switching based on USB microphone demand. */
    if (!a2dp_conn && !hfp_slc) return;

    bool want_hfp = false;
    if (cfg.mode == NR_AUDIO_MODE_HFP) {
        want_hfp = true;
    } else if (cfg.mode == NR_AUDIO_MODE_A2DP) {
        want_hfp = false;
    } else {
        /* AUTO: open HFP SCO when PC activates the USB mic; hold briefly after close. */
        if (nr_usb_uac_mic_active()) {
            want_hfp = true;
        } else if (hfp_sco && nr_usb_uac_mic_idle_ms() < CONFIG_NR_DONGLE_HFP_IDLE_HOLD_MS) {
            want_hfp = true;
        }
    }

    if (want_hfp && !hfp_sco && hfp_slc) {
        if (atomic_load(&s_a2dp_streaming)) {
            esp_a2d_media_ctrl(ESP_A2D_MEDIA_CTRL_SUSPEND);
        }
        esp_hf_ag_audio_connect(s_peer_mac);
    } else if (!want_hfp && hfp_sco) {
        esp_hf_ag_audio_disconnect(s_peer_mac);
        if (a2dp_conn && !atomic_load(&s_a2dp_streaming)) {
            esp_a2d_media_ctrl(ESP_A2D_MEDIA_CTRL_START);
        }
    }
}

void nr_bt_classic_scan_start(void) {
    ESP_LOGI(TAG, "Starting BT Classic inquiry");
    esp_bt_gap_start_discovery(ESP_BT_INQ_MODE_GENERAL_INQUIRY, 10, 0);
}

void nr_bt_classic_scan_stop(void) {
    esp_bt_gap_cancel_discovery();
}

void nr_bt_classic_connect(const uint8_t mac[6]) {
    if (!mac) return;
    esp_bt_gap_cancel_discovery();
    memcpy(s_peer_mac, mac, 6);
    s_peer_name[0] = '\0';
    atomic_store(&s_reconnect_enabled, true);
    nr_config_set_headset(mac, NULL);
    esp_bt_gap_read_remote_name((uint8_t *)mac);
    esp_a2d_source_connect((uint8_t *)mac);
}

void nr_bt_classic_disconnect(void) {
    atomic_store(&s_reconnect_enabled, false);
    if (atomic_load(&s_hfp_audio_connected)) {
        esp_hf_ag_audio_disconnect(s_peer_mac);
    }
    if (atomic_load(&s_hfp_slc_connected)) {
        esp_hf_ag_slc_disconnect(s_peer_mac);
    }
    if (atomic_load(&s_a2dp_connected)) {
        esp_a2d_source_disconnect(s_peer_mac);
    }
}

void nr_bt_classic_forget(void) {
    nr_bt_classic_disconnect();
    esp_bt_gap_remove_bond_device(s_peer_mac);
    memset(s_peer_mac, 0, sizeof(s_peer_mac));
    s_peer_name[0] = '\0';
    nr_config_clear_headset();
    notify_state();
}

void nr_bt_classic_set_mode(nr_audio_mode_t mode) {
    nr_config_set_mode(mode);
    notify_state();
}

void nr_bt_classic_fill_status(nr_dongle_status_t *st) {
    if (!st) return;
    nr_config_t cfg;
    nr_config_get(&cfg);

    st->bt_connected   = atomic_load(&s_a2dp_connected) || atomic_load(&s_hfp_slc_connected);
    st->a2dp_streaming = atomic_load(&s_a2dp_streaming);
    st->hfp_active     = atomic_load(&s_hfp_audio_connected);
    st->scanning       = atomic_load(&s_scanning);
    st->mode           = cfg.mode;
    memcpy(st->bt_mac, cfg.has_headset ? cfg.headset_mac : s_peer_mac, 6);
    strlcpy(st->bt_name,
            s_peer_name[0] ? s_peer_name : cfg.headset_name,
            sizeof(st->bt_name));
}
