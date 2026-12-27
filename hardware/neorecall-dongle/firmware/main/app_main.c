/* SPDX-License-Identifier: MIT */
#include <string.h>

#include "core/nr_ctl_proto.h"
#include "esp_app_desc.h"
#include "esp_bt.h"
#include "esp_bt_main.h"
#include "esp_err.h"
#include "esp_log.h"
#include "esp_system.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nr_ble_gatt.h"
#include "nr_bt_classic.h"
#include "nr_capture.h"
#include "nr_config.h"
#include "nr_ota_ble.h"
#include "nr_usb_uac.h"
#include "nvs_flash.h"
#include "sdkconfig.h"

static const char *TAG = "nr_dongle";

/* ---- Audio routing glue -------------------------------------------------- */
static void on_usb_speaker_pcm(const int16_t *stereo48, size_t stereo_frames) {
    nr_bt_classic_push_usb_speaker(stereo48, stereo_frames);
    nr_capture_push_pc_stereo48(stereo48, stereo_frames);
}

static void on_usb_mic_request(int16_t *mono48_out, size_t frames) {
    nr_bt_classic_pull_usb_mic(mono48_out, frames);
}

static void on_headset_mic_16k(const int16_t *mono16, size_t samples) {
    nr_capture_push_mic_mono16(mono16, samples);
}

/* ---- Status & BLE control glue ------------------------------------------- */
static size_t format_status_json(char *out, size_t out_cap) {
    nr_dongle_status_t st;
    memset(&st, 0, sizeof(st));
    nr_bt_classic_fill_status(&st);
    st.usb_spk_active = nr_usb_uac_speaker_active();
    st.usb_mic_active = nr_usb_uac_mic_active();
    st.ble_streaming  = nr_ble_gatt_audio_subscribed();

    const esp_app_desc_t *desc = esp_app_get_description();
    strlcpy(st.fw_version, desc ? desc->version : "dev", sizeof(st.fw_version));

    return nr_ctl_format_status_json(&st, out, out_cap);
}

static void on_bt_scan_result(const uint8_t mac[6], int rssi, const char *name) {
    char json[192];
    size_t n = nr_ctl_format_scan_item_json(mac, rssi, name, json, sizeof(json));
    if (n > 0) {
        nr_ble_gatt_notify_scan_item(json, n);
    }
}

static void on_bt_state_change(void) {
    nr_ble_gatt_notify_status();
}

static void on_ble_control_write(const uint8_t *data, size_t len) {
    nr_ctl_cmd_t cmd;
    if (!nr_ctl_parse_cmd((const char *)data, len, &cmd)) {
        ESP_LOGW(TAG, "Ignored invalid BLE control command (%zu bytes)", len);
        return;
    }

    switch (cmd.kind) {
    case NR_CTL_CMD_STATUS:
        nr_ble_gatt_notify_status();
        break;
    case NR_CTL_CMD_SCAN_START:
        nr_bt_classic_scan_start();
        break;
    case NR_CTL_CMD_SCAN_STOP:
        nr_bt_classic_scan_stop();
        break;
    case NR_CTL_CMD_CONNECT:
        nr_bt_classic_connect(cmd.mac);
        break;
    case NR_CTL_CMD_DISCONNECT:
        nr_bt_classic_disconnect();
        break;
    case NR_CTL_CMD_FORGET:
        nr_bt_classic_forget();
        break;
    case NR_CTL_CMD_MODE:
        nr_bt_classic_set_mode(cmd.mode);
        break;
    case NR_CTL_CMD_REBOOT:
        ESP_LOGI(TAG, "Reboot requested via BLE control");
        esp_restart();
        break;
    default:
        break;
    }
}

static void init_nvs(void) {
    esp_err_t err = nvs_flash_init();
    if (err == ESP_ERR_NVS_NO_FREE_PAGES || err == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        ESP_ERROR_CHECK(nvs_flash_erase());
        err = nvs_flash_init();
    }
    ESP_ERROR_CHECK(err);
}

static void init_bluetooth_dual_mode(void) {
    esp_bt_controller_config_t bt_cfg = BT_CONTROLLER_INIT_CONFIG_DEFAULT();
    ESP_ERROR_CHECK(esp_bt_controller_init(&bt_cfg));
    ESP_ERROR_CHECK(esp_bt_controller_enable(ESP_BT_MODE_BTDM));
    ESP_ERROR_CHECK(esp_bluedroid_init());
    ESP_ERROR_CHECK(esp_bluedroid_enable());
}

void app_main(void) {
    const esp_app_desc_t *desc = esp_app_get_description();
    ESP_LOGI(TAG, "NeoRecall Dongle booting (fw=%s)", desc ? desc->version : "dev");

    init_nvs();
    nr_config_init();
    nr_ota_ble_init();

    /* 1. Start USB UAC2 headset immediately so the PC enumerates cleanly. */
    nr_usb_uac_hooks_t uac_hooks = {
        .on_usb_speaker_pcm = on_usb_speaker_pcm,
        .on_usb_mic_request = on_usb_mic_request,
    };
    ESP_ERROR_CHECK(nr_usb_uac_init(&uac_hooks));

    /* 2. Bring up dual-mode Bluetooth (Classic A2DP/HFP + BLE GATT). */
    init_bluetooth_dual_mode();

    nr_bt_classic_hooks_t bt_hooks = {
        .on_scan_result     = on_bt_scan_result,
        .on_state_change    = on_bt_state_change,
        .on_headset_mic_16k = on_headset_mic_16k,
    };
    ESP_ERROR_CHECK(nr_bt_classic_init(&bt_hooks));

    nr_ble_gatt_hooks_t ble_hooks = {
        .on_control_write     = on_ble_control_write,
        .on_ota_control_write = nr_ota_ble_on_control,
        .on_ota_data_write    = nr_ota_ble_on_data,
        .on_disconnect        = nr_ota_ble_on_disconnect,
        .format_status        = format_status_json,
    };
    ESP_ERROR_CHECK(nr_ble_gatt_init(&ble_hooks));

    /* 3. Start the 20 ms dual-direction capture mixer & encoder task. */
    ESP_ERROR_CHECK(nr_capture_init());

    ESP_LOGI(TAG, "Ready.");

    /* 4. Lightweight supervisor loop (100 ms tick). */
    for (;;) {
        nr_bt_classic_tick();
        vTaskDelay(pdMS_TO_TICKS(100));
    }
}
