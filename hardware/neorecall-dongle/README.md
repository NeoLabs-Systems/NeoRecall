# NeoRecall Dongle

A plug-and-play USB audio device that passes audio both ways between a computer and a Bluetooth
headset. It also sends both audio streams over BLE to the NeoRecall phone app, which records,
transcribes and processes them with AI. The computer needs no extra software.

The ESP-IDF firmware (USB UAC2 headset + Bluetooth Classic A2DP/HFP bridge + Omi BLE capture + BLE OTA + guided boot-mode flasher) lives in [`firmware/`](firmware/README.md).

```
Computer  <-- USB -->  Dongle  <-- Bluetooth Classic -->  Headset
                         |
                         +-- BLE --> NeoRecall app
```

## Hardware

- **Radio module:** ESP32-S31-WROOM-1-N16R16V for USB, Bluetooth Classic and BLE
- **Power:** a TLV62569 buck converter turns the 5 V from USB into about 3.3 V
- **USB protection:** USBLC6-2SC6 protects D+, D- and VBUS against ESD
- **USB connection:** a soldered 5-wire cable (J1), with 5.1 k on CC for USB-C
- **Programming:** 6 pogo contacts on the back (J2)
- **Board:** 22 x 42 x 1.6 mm, all parts on the top side

## BOM

| Ref | Qty | Value / part | Package | Purpose |
|---|---|---|---|---|
| U1 | 1 | ESP32-S31-WROOM-1-N16R16V | module | radio, USB, audio |
| U2 | 1 | TLV62569DBVR | SOT-23-5 | 3.3 V regulator |
| U3 | 1 | USBLC6-2SC6 | SOT-23-6 | ESD protection |
| L1 | 1 | 2.2 uH | 3 x 3 mm (CKCS3015) | regulator inductor |
| C1, C4 | 2 | 10 uF | 0805 | input, 3V3 |
| C2 | 1 | 22 uF | 0805 | regulator output |
| C3, C5 | 2 | 1 uF | 0805 | EN delay, 3V3 |
| C6 | 1 | 100 nF | 0805 | 3V3 decoupling |
| R1 | 1 | 5.1 k | 0805 | USB-C CC |
| R2, R3, R4 | 3 | 10 k | 0805 | pull-ups: EN, IO60, BOOT |
| R5 | 1 | 100 k | 0805 | regulator feedback |
| R6 | 1 | 22 k | 0805 | regulator feedback |
| J1 | 1 | 5-wire USB cable | through holes, 2.54 mm | connection to the computer |

J2 is bare contact pads, so nothing is fitted there.

- **J1 from pin 1:** 5V, D-, D+, GND, CC
- **J2 from pin 1:** 3V3, GND, BOOT, EN, TX, RX

When ordering: the board file states no voltage ratings or tolerances. Recommended are X5R/X7R
capacitors rated 10 V or more, 1 % resistors for R5 and R6, and an inductor rated 2 A or more.

## Flashing

No adapter is needed: short BOOT to GND (J2) while plugging in the USB cable, then flash over that
cable (USB OTG download mode, for example `idf.py dfu` and `idf.py dfu-flash`). This matches the
board's wiring and Espressif's preliminary datasheet but has not been tried on a board yet; UART on
J2 is the fallback.

## Files

- `neorecall_dongle.kicad_pcb`: the board
- `mount/stencil-jig.stl` / `.step`: solder paste jig with corner stops for the 70 x 98 mm stencil
- `mount/stencil-jig-no-edges.stl` / `.step`: the same jig without the stops
- `mount/placement-frame.stl` / `.step`: optional guide for placing the ESP32 module; drops into the
  corner stops of `stencil-jig` after pasting and placing the small parts (print flat face down, no
  supports; not test-fitted yet)
- `case/case-base.stl` / `.step`, `case/case-lid.stl` / `.step`: snap-fit case, 52 x 26.4 x 8.6 mm

## Case

Print in PETG at 0.2 mm layers with a 0.4 mm nozzle and no supports: base floor down, lid top down.
Solder the cable to J1, tie a small cable tie round it just inside the cable exit as a pull stop, lay
the board in the base and click the lid on. Open it with a fingernail at the antenna end; flashing
needs the case open. The cable exit is drawn for a 3.5 mm cable. The case has not been printed or
test-fitted yet.
