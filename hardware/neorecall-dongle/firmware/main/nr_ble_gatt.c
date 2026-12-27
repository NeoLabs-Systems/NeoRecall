/* SPDX-License-Identifier: MIT */
#include "nr_ble_gatt.h"

#include <stdatomic.h>
#include <string.h>

#include "esp_bt_defs.h"
#include "esp_gap_ble_api.h"
#include "esp_gatt_common_api.h"
#include "esp_gatts_api.h"
#include "esp_log.h"
#include "sdkconfig.h"

static const char *TAG = "nr_ble_gatt";

#define GATTS_APP_ID_OMI 0
#define GATTS_APP_ID_CTL 1

/* 128-bit UUIDs in little-endian byte order for Bluedroid. */

/* Omi Audio Service: 19b10000-e8f2-537e-4f6c-d104768a1214 */
static const uint8_t UUID_OMI_SVC[16] = {
    0x14, 0x12, 0x8a, 0x76, 0x04, 0xd1, 0x6c, 0x4f,
    0x7e, 0x53, 0xf2, 0xe8, 0x00, 0x00, 0xb1, 0x19,
};
/* 19b10001-e8f2-537e-4f6c-d104768a1214 */
static const uint8_t UUID_OMI_AUDIO_DATA[16] = {
    0x14, 0x12, 0x8a, 0x76, 0x04, 0xd1, 0x6c, 0x4f,
    0x7e, 0x53, 0xf2, 0xe8, 0x01, 0x00, 0xb1, 0x19,
};
/* 19b10002-e8f2-537e-4f6c-d104768a1214 */
static const uint8_t UUID_OMI_AUDIO_CODEC[16] = {
    0x14, 0x12, 0x8a, 0x76, 0x04, 0xd1, 0x6c, 0x4f,
    0x7e, 0x53, 0xf2, 0xe8, 0x02, 0x00, 0xb1, 0x19,
};

/* NeoRecall Dongle Control & OTA Service: 6e4d1000-9b3f-4f2a-8d21-1c7a5f0b9e11 */
static const uint8_t UUID_CTL_SVC[16] = {
    0x11, 0x9e, 0x0b, 0x5f, 0x7a, 0x1c, 0x21, 0x8d,
    0x2a, 0x4f, 0x3f, 0x9b, 0x00, 0x10, 0x4d, 0x6e,
};
static const uint8_t UUID_CTL_STATUS[16] = {
    0x11, 0x9e, 0x0b, 0x5f, 0x7a, 0x1c, 0x21, 0x8d,
    0x2a, 0x4f, 0x3f, 0x9b, 0x01, 0x10, 0x4d, 0x6e,
};
static const uint8_t UUID_CTL_COMMAND[16] = {
    0x11, 0x9e, 0x0b, 0x5f, 0x7a, 0x1c, 0x21, 0x8d,
    0x2a, 0x4f, 0x3f, 0x9b, 0x02, 0x10, 0x4d, 0x6e,
};
static const uint8_t UUID_CTL_SCAN[16] = {
    0x11, 0x9e, 0x0b, 0x5f, 0x7a, 0x1c, 0x21, 0x8d,
    0x2a, 0x4f, 0x3f, 0x9b, 0x03, 0x10, 0x4d, 0x6e,
};
static const uint8_t UUID_OTA_CONTROL[16] = {
    0x11, 0x9e, 0x0b, 0x5f, 0x7a, 0x1c, 0x21, 0x8d,
    0x2a, 0x4f, 0x3f, 0x9b, 0x04, 0x10, 0x4d, 0x6e,
};
static const uint8_t UUID_OTA_DATA[16] = {
    0x11, 0x9e, 0x0b, 0x5f, 0x7a, 0x1c, 0x21, 0x8d,
    0x2a, 0x4f, 0x3f, 0x9b, 0x05, 0x10, 0x4d, 0x6e,
};

static const uint16_t UUID_PRIMARY_SVC = ESP_GATT_UUID_PRI_SERVICE;
static const uint16_t UUID_CHAR_DECL   = ESP_GATT_UUID_CHAR_DECLARE;
static const uint16_t UUID_CCCD        = ESP_GATT_UUID_CHAR_CLIENT_CONFIG;

static const uint8_t PROP_READ       = ESP_GATT_CHAR_PROP_BIT_READ;
static const uint8_t PROP_NOTIFY     = ESP_GATT_CHAR_PROP_BIT_NOTIFY;
static const uint8_t PROP_READ_NOTIF = ESP_GATT_CHAR_PROP_BIT_READ | ESP_GATT_CHAR_PROP_BIT_NOTIFY;
static const uint8_t PROP_WRITE      = ESP_GATT_CHAR_PROP_BIT_WRITE | ESP_GATT_CHAR_PROP_BIT_WRITE_NR;
static const uint8_t PROP_WRITE_NOTF = ESP_GATT_CHAR_PROP_BIT_WRITE | ESP_GATT_CHAR_PROP_BIT_NOTIFY;
static const uint8_t PROP_WRITE_NR   = ESP_GATT_CHAR_PROP_BIT_WRITE_NR;

#if defined(CONFIG_NR_DONGLE_BLE_CODEC_OPUS)
static uint8_t s_omi_codec_id = 21; /* WearableAudioCodec.opusFs320 */
#else
static uint8_t s_omi_codec_id = 1;  /* WearableAudioCodec.pcm8 */
#endif

static uint8_t s_cccd_zero[2] = {0x00, 0x00};
static uint8_t s_dummy_val[1] = {0x00};

/* Attribute table indices for Omi service. */
enum {
    OMI_IDX_SVC,
    OMI_IDX_DATA_CHAR,
    OMI_IDX_DATA_VAL,
    OMI_IDX_DATA_CCCD,
    OMI_IDX_CODEC_CHAR,
    OMI_IDX_CODEC_VAL,
    OMI_IDX_NB,
};

static const esp_gatts_attr_db_t s_omi_db[OMI_IDX_NB] = {
    [OMI_IDX_SVC] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_PRIMARY_SVC, ESP_GATT_PERM_READ,
         sizeof(UUID_OMI_SVC), sizeof(UUID_OMI_SVC), (uint8_t *)UUID_OMI_SVC}
    },
    [OMI_IDX_DATA_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_NOTIFY}
    },
    [OMI_IDX_DATA_VAL] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_OMI_AUDIO_DATA, ESP_GATT_PERM_READ,
         512, sizeof(s_dummy_val), s_dummy_val}
    },
    [OMI_IDX_DATA_CCCD] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CCCD,
         ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE,
         sizeof(s_cccd_zero), sizeof(s_cccd_zero), s_cccd_zero}
    },
    [OMI_IDX_CODEC_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_READ}
    },
    [OMI_IDX_CODEC_VAL] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_OMI_AUDIO_CODEC, ESP_GATT_PERM_READ,
         1, 1, &s_omi_codec_id}
    },
};

/* Attribute table indices for Control & OTA service. */
enum {
    CTL_IDX_SVC,
    CTL_IDX_STATUS_CHAR,
    CTL_IDX_STATUS_VAL,
    CTL_IDX_STATUS_CCCD,
    CTL_IDX_CMD_CHAR,
    CTL_IDX_CMD_VAL,
    CTL_IDX_SCAN_CHAR,
    CTL_IDX_SCAN_VAL,
    CTL_IDX_SCAN_CCCD,
    CTL_IDX_OTA_CTL_CHAR,
    CTL_IDX_OTA_CTL_VAL,
    CTL_IDX_OTA_CTL_CCCD,
    CTL_IDX_OTA_DATA_CHAR,
    CTL_IDX_OTA_DATA_VAL,
    CTL_IDX_NB,
};

static const esp_gatts_attr_db_t s_ctl_db[CTL_IDX_NB] = {
    [CTL_IDX_SVC] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_PRIMARY_SVC, ESP_GATT_PERM_READ,
         sizeof(UUID_CTL_SVC), sizeof(UUID_CTL_SVC), (uint8_t *)UUID_CTL_SVC}
    },
    [CTL_IDX_STATUS_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_READ_NOTIF}
    },
    [CTL_IDX_STATUS_VAL] = {
        {ESP_GATT_RSP_BY_APP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_CTL_STATUS, ESP_GATT_PERM_READ,
         256, sizeof(s_dummy_val), s_dummy_val}
    },
    [CTL_IDX_STATUS_CCCD] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CCCD,
         ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE,
         sizeof(s_cccd_zero), sizeof(s_cccd_zero), s_cccd_zero}
    },
    [CTL_IDX_CMD_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_WRITE}
    },
    [CTL_IDX_CMD_VAL] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_CTL_COMMAND, ESP_GATT_PERM_WRITE,
         128, sizeof(s_dummy_val), s_dummy_val}
    },
    [CTL_IDX_SCAN_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_NOTIFY}
    },
    [CTL_IDX_SCAN_VAL] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_CTL_SCAN, ESP_GATT_PERM_READ,
         256, sizeof(s_dummy_val), s_dummy_val}
    },
    [CTL_IDX_SCAN_CCCD] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CCCD,
         ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE,
         sizeof(s_cccd_zero), sizeof(s_cccd_zero), s_cccd_zero}
    },
    [CTL_IDX_OTA_CTL_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_WRITE_NOTF}
    },
    [CTL_IDX_OTA_CTL_VAL] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_OTA_CONTROL,
         ESP_GATT_PERM_WRITE | ESP_GATT_PERM_READ,
         160, sizeof(s_dummy_val), s_dummy_val}
    },
    [CTL_IDX_OTA_CTL_CCCD] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CCCD,
         ESP_GATT_PERM_READ | ESP_GATT_PERM_WRITE,
         sizeof(s_cccd_zero), sizeof(s_cccd_zero), s_cccd_zero}
    },
    [CTL_IDX_OTA_DATA_CHAR] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_16, (uint8_t *)&UUID_CHAR_DECL, ESP_GATT_PERM_READ,
         1, 1, (uint8_t *)&PROP_WRITE_NR}
    },
    [CTL_IDX_OTA_DATA_VAL] = {
        {ESP_GATT_AUTO_RSP},
        {ESP_UUID_LEN_128, (uint8_t *)UUID_OTA_DATA, ESP_GATT_PERM_WRITE,
         512, sizeof(s_dummy_val), s_dummy_val}
    },
};

static nr_ble_gatt_hooks_t s_hooks;

static uint16_t s_omi_handles[OMI_IDX_NB];
static uint16_t s_ctl_handles[CTL_IDX_NB];
static esp_gatt_if_t s_omi_if = ESP_GATT_IF_NONE;
static esp_gatt_if_t s_ctl_if = ESP_GATT_IF_NONE;

static atomic_bool s_connected;
static atomic_uint_fast16_t s_conn_id;
static atomic_uint_fast16_t s_mtu;
static atomic_bool s_audio_notify;
static atomic_bool s_status_notify;
static atomic_bool s_scan_notify;
static atomic_bool s_ota_notify;

static esp_ble_adv_params_t s_adv_params = {
    .adv_int_min       = 0x40, /* 40 ms */
    .adv_int_max       = 0x80, /* 80 ms */
    .adv_type          = ADV_TYPE_IND,
    .own_addr_type     = BLE_ADDR_TYPE_PUBLIC,
    .channel_map       = ADV_CHNL_ALL,
    .adv_filter_policy = ADV_FILTER_ALLOW_SCAN_ANY_CON_ANY,
};

static esp_ble_adv_data_t s_adv_data = {
    .set_scan_rsp        = false,
    .include_name        = false,
    .include_txpower     = true,
    .flag                = ESP_BLE_ADV_FLAG_GEN_DISC | ESP_BLE_ADV_FLAG_BREDR_NOT_SPT,
    .service_uuid_len    = sizeof(UUID_OMI_SVC),
    .p_service_uuid      = (uint8_t *)UUID_OMI_SVC,
};

static esp_ble_adv_data_t s_scan_rsp_data = {
    .set_scan_rsp        = true,
    .include_name        = true,
    .include_txpower     = false,
};

static uint8_t s_adv_cfg_done = 0;

static void start_advertising(void) {
    esp_ble_gap_start_advertising(&s_adv_params);
}

static void gap_ble_cb(esp_gap_ble_cb_event_t event, esp_ble_gap_cb_param_t *param) {
    switch (event) {
    case ESP_GAP_BLE_ADV_DATA_SET_COMPLETE_EVT:
        s_adv_cfg_done |= 0x01;
        if (s_adv_cfg_done == 0x03) start_advertising();
        break;
    case ESP_GAP_BLE_SCAN_RSP_DATA_SET_COMPLETE_EVT:
        s_adv_cfg_done |= 0x02;
        if (s_adv_cfg_done == 0x03) start_advertising();
        break;
    case ESP_GAP_BLE_ADV_START_COMPLETE_EVT:
        if (param->adv_start_cmpl.status != ESP_BT_STATUS_SUCCESS) {
            ESP_LOGE(TAG, "BLE adv start failed: %d", param->adv_start_cmpl.status);
        } else {
            ESP_LOGI(TAG, "BLE advertising active (%s)", CONFIG_NR_DONGLE_DEVICE_NAME);
        }
        break;
    default:
        break;
    }
}

static void send_ota_reply(const char *reply) {
    if (!reply || !reply[0]) return;
    if (!atomic_load(&s_connected) || !atomic_load(&s_ota_notify)) return;
    esp_ble_gatts_send_indicate(
        s_ctl_if, atomic_load(&s_conn_id),
        s_ctl_handles[CTL_IDX_OTA_CTL_VAL],
        (uint16_t)strlen(reply), (uint8_t *)reply, false);
}

static void gatts_cb(esp_gatts_cb_event_t event,
                     esp_gatt_if_t gatts_if,
                     esp_ble_gatts_cb_param_t *param) {
    switch (event) {
    case ESP_GATTS_REG_EVT:
        if (param->reg.app_id == GATTS_APP_ID_OMI) {
            s_omi_if = gatts_if;
            esp_ble_gap_set_device_name(CONFIG_NR_DONGLE_DEVICE_NAME);
            esp_ble_gap_config_adv_data(&s_adv_data);
            esp_ble_gap_config_adv_data(&s_scan_rsp_data);
            esp_ble_gatts_create_attr_tab(s_omi_db, gatts_if, OMI_IDX_NB, 0);
        } else if (param->reg.app_id == GATTS_APP_ID_CTL) {
            s_ctl_if = gatts_if;
            esp_ble_gatts_create_attr_tab(s_ctl_db, gatts_if, CTL_IDX_NB, 0);
        }
        break;

    case ESP_GATTS_CREAT_ATTR_TAB_EVT:
        if (param->add_attr_tab.status != ESP_GATT_OK) {
            ESP_LOGE(TAG, "create_attr_tab failed: %d", param->add_attr_tab.status);
            break;
        }
        if (gatts_if == s_omi_if && param->add_attr_tab.num_handle == OMI_IDX_NB) {
            memcpy(s_omi_handles, param->add_attr_tab.handles, sizeof(s_omi_handles));
            esp_ble_gatts_start_service(s_omi_handles[OMI_IDX_SVC]);
        } else if (gatts_if == s_ctl_if && param->add_attr_tab.num_handle == CTL_IDX_NB) {
            memcpy(s_ctl_handles, param->add_attr_tab.handles, sizeof(s_ctl_handles));
            esp_ble_gatts_start_service(s_ctl_handles[CTL_IDX_SVC]);
        }
        break;

    case ESP_GATTS_CONNECT_EVT:
        if (gatts_if == s_omi_if) {
            atomic_store(&s_conn_id, param->connect.conn_id);
            atomic_store(&s_mtu, 23);
            atomic_store(&s_connected, true);
            ESP_LOGI(TAG, "BLE client connected (conn_id=%u)", param->connect.conn_id);
        }
        break;

    case ESP_GATTS_DISCONNECT_EVT:
        if (gatts_if == s_omi_if) {
            atomic_store(&s_connected, false);
            atomic_store(&s_audio_notify, false);
            atomic_store(&s_status_notify, false);
            atomic_store(&s_scan_notify, false);
            atomic_store(&s_ota_notify, false);
            ESP_LOGI(TAG, "BLE client disconnected (reason=0x%02x)",
                     param->disconnect.reason);
            if (s_hooks.on_disconnect) s_hooks.on_disconnect();
            start_advertising();
        }
        break;

    case ESP_GATTS_MTU_EVT:
        atomic_store(&s_mtu, param->mtu.mtu);
        ESP_LOGI(TAG, "BLE MTU negotiated: %u", param->mtu.mtu);
        break;

    case ESP_GATTS_READ_EVT:
        if (gatts_if == s_ctl_if &&
            param->read.handle == s_ctl_handles[CTL_IDX_STATUS_VAL]) {
            esp_gatt_rsp_t rsp;
            memset(&rsp, 0, sizeof(rsp));
            rsp.attr_value.handle = param->read.handle;
            if (s_hooks.format_status) {
                size_t n = s_hooks.format_status(
                    (char *)rsp.attr_value.value, sizeof(rsp.attr_value.value));
                rsp.attr_value.len = (uint16_t)n;
            }
            esp_ble_gatts_send_response(gatts_if, param->read.conn_id,
                                        param->read.trans_id, ESP_GATT_OK, &rsp);
        }
        break;

    case ESP_GATTS_WRITE_EVT: {
        uint16_t h = param->write.handle;
        const uint8_t *v = param->write.value;
        size_t len = param->write.len;

        if (gatts_if == s_omi_if && h == s_omi_handles[OMI_IDX_DATA_CCCD] && len == 2) {
            bool en = (v[0] & 0x01) != 0;
            atomic_store(&s_audio_notify, en);
            ESP_LOGI(TAG, "Omi audio notifications %s", en ? "ON" : "OFF");
        } else if (gatts_if == s_ctl_if) {
            if (h == s_ctl_handles[CTL_IDX_STATUS_CCCD] && len == 2) {
                atomic_store(&s_status_notify, (v[0] & 0x01) != 0);
            } else if (h == s_ctl_handles[CTL_IDX_SCAN_CCCD] && len == 2) {
                atomic_store(&s_scan_notify, (v[0] & 0x01) != 0);
            } else if (h == s_ctl_handles[CTL_IDX_OTA_CTL_CCCD] && len == 2) {
                atomic_store(&s_ota_notify, (v[0] & 0x01) != 0);
            } else if (h == s_ctl_handles[CTL_IDX_CMD_VAL] && s_hooks.on_control_write) {
                s_hooks.on_control_write(v, len);
            } else if (h == s_ctl_handles[CTL_IDX_OTA_CTL_VAL] && s_hooks.on_ota_control_write) {
                char reply[96] = {0};
                s_hooks.on_ota_control_write(v, len, reply, sizeof(reply));
                send_ota_reply(reply);
            } else if (h == s_ctl_handles[CTL_IDX_OTA_DATA_VAL] && s_hooks.on_ota_data_write) {
                char err_reply[96] = {0};
                if (!s_hooks.on_ota_data_write(v, len, err_reply, sizeof(err_reply))) {
                    send_ota_reply(err_reply);
                }
            }
        }
        break;
    }

    default:
        break;
    }
}

esp_err_t nr_ble_gatt_init(const nr_ble_gatt_hooks_t *hooks) {
    if (hooks) s_hooks = *hooks;

    atomic_init(&s_connected, false);
    atomic_init(&s_conn_id, 0);
    atomic_init(&s_mtu, 23);
    atomic_init(&s_audio_notify, false);
    atomic_init(&s_status_notify, false);
    atomic_init(&s_scan_notify, false);
    atomic_init(&s_ota_notify, false);

    esp_ble_gatt_set_local_mtu(512);
    esp_ble_gap_register_callback(gap_ble_cb);
    esp_ble_gatts_register_callback(gatts_cb);

    esp_err_t err = esp_ble_gatts_app_register(GATTS_APP_ID_OMI);
    if (err != ESP_OK) return err;
    err = esp_ble_gatts_app_register(GATTS_APP_ID_CTL);
    if (err != ESP_OK) return err;

    ESP_LOGI(TAG, "BLE GATT services registered (Omi Audio + Dongle Control/OTA)");
    return ESP_OK;
}

bool nr_ble_gatt_audio_subscribed(void) {
    return atomic_load_explicit(&s_connected, memory_order_relaxed) &&
           atomic_load_explicit(&s_audio_notify, memory_order_relaxed);
}

size_t nr_ble_gatt_max_payload(void) {
    uint16_t mtu = atomic_load_explicit(&s_mtu, memory_order_relaxed);
    return mtu > 23 ? (size_t)(mtu - 3) : 20u;
}

bool nr_ble_gatt_notify_audio(const uint8_t *packet, size_t len) {
    if (!packet || len == 0 || !nr_ble_gatt_audio_subscribed()) return false;
    esp_err_t err = esp_ble_gatts_send_indicate(
        s_omi_if, atomic_load(&s_conn_id),
        s_omi_handles[OMI_IDX_DATA_VAL],
        (uint16_t)len, (uint8_t *)packet, false);
    return err == ESP_OK;
}

void nr_ble_gatt_notify_status(void) {
    if (!atomic_load(&s_connected) || !atomic_load(&s_status_notify) || !s_hooks.format_status) {
        return;
    }
    char json[256];
    size_t n = s_hooks.format_status(json, sizeof(json));
    if (n > 0) {
        esp_ble_gatts_send_indicate(
            s_ctl_if, atomic_load(&s_conn_id),
            s_ctl_handles[CTL_IDX_STATUS_VAL],
            (uint16_t)n, (uint8_t *)json, false);
    }
}

void nr_ble_gatt_notify_scan_item(const char *json, size_t len) {
    if (!json || len == 0) return;
    if (!atomic_load(&s_connected) || !atomic_load(&s_scan_notify)) return;
    esp_ble_gatts_send_indicate(
        s_ctl_if, atomic_load(&s_conn_id),
        s_ctl_handles[CTL_IDX_SCAN_VAL],
        (uint16_t)len, (uint8_t *)json, false);
}
