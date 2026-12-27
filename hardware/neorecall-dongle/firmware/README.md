# NeoRecall Dongle Firmware

ESP-IDF firmware for the **NeoRecall Dongle** (`ESP32-S31-WROOM-1-N16R8V` — 16 MB flash, 8 MB PSRAM, Bluetooth Classic + BLE, USB 2.0 OTG, no buttons or LEDs).

## What it does

1. **USB Headset (`nr_usb_uac`)** — Enumerates on the PC (macOS, Windows, Linux) as a standard UAC2 full-duplex USB headset (48 kHz 16-bit stereo speaker + 48 kHz 16-bit mono mic) over the USB OTG pins (54/55). No laptop driver required.
2. **Bluetooth Classic Headphone Bridge (`nr_bt_classic`)** — Forwards PC audio to paired Bluetooth headphones over **A2DP Source** (stereo playback, automatic 48 → 44.1 kHz resampling) and switches automatically to **HFP Audio Gateway** (bidirectional voice, mSBC 16 kHz / CVSD 8 kHz) whenever the PC opens the USB microphone (e.g. a call or meeting). Remembers the last headphones in NVS and auto-reconnects on boot.
3. **NeoRecall App BLE Audio Stream (`nr_capture` + `nr_ble_gatt`)** — Mixes **both directions** (PC playback + headset microphone) at 16 kHz mono, encodes 20 ms **Opus** frames (`~24 kbps`, ~3 KB/s so BLE airtime never starves Bluetooth Classic), and streams them over the standard **Omi BLE Audio Service** (`19b10000-e8f2-537e-4f6c-d104768a1214`, codec id `21` / `opusFs320`). The existing NeoRecall Flutter app discovers and transcribes it out of the box.
4. **BLE Control & Verified A/B OTA (`nr_ota_ble`)** — Because the board has no buttons or LEDs, headphone pairing and firmware updates happen over BLE (`6e4d1000-9b3f-4f2a-8d21-1c7a5f0b9e11`). Every OTA image is SHA-256 verified before committing to the inactive 4 MB slot (`ota_0`/`ota_1`), and the bootloader automatically rolls back if a new image fails to stay healthy for 60 seconds.

---

## Build & First Flash

Requires **ESP-IDF v6.0+** (the release line that supports `esp32s31`).

```bash
cd hardware/neorecall-dongle/firmware
idf.py set-target esp32s31
idf.py build
idf.py -p /dev/YOUR-SERIAL-JTAG-PORT flash monitor
```

Connect the dongle's own cable (J1) for power, and wire a second cut USB cable's GND / D− / D+ to back test pads **TP1 / TP2 / TP3** (USB Serial/JTAG). Console logs also go over USB Serial/JTAG so USB OTG stays dedicated to UAC2 audio.

> **Fallback codec:** If you ever need to build without `espressif/esp_audio_codec`, run `idf.py menuconfig` → *NeoRecall Dongle* → *BLE audio capture codec* → **PCM8 8 kHz mono (Omi codec 1)**.

---

## Headphone Pairing & BLE OTA

After the first flash you never need the test pads again. Use `tools/dongle_ctl.py` (requires `pip install bleak`):

```bash
# Check status
python3 tools/dongle_ctl.py status

# Put your headphones into pairing mode, then scan & connect
python3 tools/dongle_ctl.py scan
python3 tools/dongle_ctl.py connect AA:BB:CC:DD:EE:FF

# Push a firmware update over BLE (SHA-256 verified, auto-rollback protected)
python3 tools/dongle_ctl.py ota build/neorecall_dongle.bin
```

---

## Host Unit Tests

The platform-independent core (`main/core/`: lock-free ring buffer, resamplers/mixer, Omi BLE packetizer, control protocol, and OTA state machine) builds and runs natively on macOS/Linux with any C11 compiler:

```bash
cd hardware/neorecall-dongle/firmware
cc -std=c11 -Wall -Wextra -Werror -I main/core \
  main/core/nr_ring.c \
  main/core/nr_dsp.c \
  main/core/nr_omi_packet.c \
  main/core/nr_ctl_proto.c \
  main/core/nr_ota_proto.c \
  tests/test_core.c -o /tmp/nr_dongle_test && /tmp/nr_dongle_test
```

---

## Layout

```
firmware/
  CMakeLists.txt           ESP-IDF project root
  partitions.csv           16 MB A/B OTA partition table (ota_0 / ota_1, 4 MB each)
  sdkconfig.defaults       ESP32-S31 dual-mode BT + UAC2 + rollback defaults
  main/
    app_main.c             Boot orchestration & 100 ms supervisor loop
    nr_config.*            NVS persistence (paired headset MAC/name, mode)
    nr_usb_uac.*           USB 2.0 OTG UAC2 headset (48 kHz stereo out + mono in)
    nr_bt_classic.*        Bluedroid A2DP Source + HFP AG + GAP scan + auto-switch
    nr_ble_gatt.*          Bluedroid BLE GATT (Omi Audio + Dongle Control/OTA)
    nr_capture.*           Core-1 20 ms mixer + Opus/PCM8 encoder -> BLE stream
    nr_ota_ble.*           esp_ota_ops + mbedtls_sha256 + 60 s rollback confirm
    core/                  Pure C11, host-testable core modules
      nr_ring.*            Lock-free SPSC PCM16 ring buffer
      nr_dsp.*             Decimator, upsamplers, 48->44.1 resampler, mixer
      nr_omi_packet.*      Omi 3-byte BLE frame packetizer
      nr_ctl_proto.*       BLE control command parser & JSON formatters
      nr_ota_proto.*       BLE OTA protocol & SHA-256 verification state machine
  tools/
    dongle_ctl.py          Bleak CLI for status, headphone pairing, and BLE OTA
  tests/
    test_core.c            Host C11 unit tests for all core modules
```
