#!/usr/bin/env python3
"""Geführter Einrichtungs- & Flash-Assistent für den NeoRecall Dongle.

Für Nicht-Entwickler gedacht: erklärt Schritt für Schritt, welche Kabel wohin
gehören, erkennt den USB-Port automatisch, flasht die Firmware (per Kabel beim
ersten Mal oder kabellos per Bluetooth-OTA danach) und koppelt auf Wunsch
direkt die Bluetooth-Kopfhörer.

Starten:
    python3 tools/flash_dongle.py
"""

from __future__ import annotations

import argparse
import glob
import hashlib
import json
import platform
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

FIRMWARE_DIR = Path(__file__).resolve().parent.parent
BUILD_DIR = FIRMWARE_DIR / "build"
DEFAULT_BIN = BUILD_DIR / "neorecall_dongle.bin"
DONGLE_CTL = Path(__file__).resolve().parent / "dongle_ctl.py"
MANIFEST_URL = (
    "https://github.com/NeoLabs-Systems/NeoRecall/releases/download/"
    "dongle-firmware-latest/manifest.json"
)

PAD_DIAGRAM = r"""
  Rückseite des NeoRecall Dongle (Gehäuse offen, USB-Kabel J1 zeigt nach unten):

         ┌─────────────────────────┐
         │      (Antenne oben)     │
         │                         │
         │   Reihe A (Flash-Kabel):│
         │   (TP1)  (TP2)  (TP3)   │
         │    GND    D-     D+     │
         │   schwarz weiß   grün   │
         │                         │
         │   Reihe B (nur Notfall):│
         │          (TP4)  (TP5)  (TP6)
         │          BOOT    EN    3V3
         │                         │
         │   [  J1: eigenes Kabel ]│
         └─────────────────────────┘

  WICHTIG beim 2. USB-Kabel (Flash-Kabel):
    • Schwarz (GND)  -> TP1
    • Weiß    (D-)   -> TP2
    • Grün    (D+)   -> TP3
    • Rot     (5V)   -> NICHT anschließen! (Strom kommt über das eigene Kabel J1)
"""


def hr() -> None:
    print("─" * 68)


def ask(prompt: str, default: str = "") -> str:
    suffix = f" [{default}]" if default else ""
    try:
        val = input(f"{prompt}{suffix}: ").strip()
    except (EOFError, KeyboardInterrupt):
        print("\nAbgebrochen.")
        raise SystemExit(130)
    return val if val else default


def wait_enter(msg: str = "Drücke Enter zum Fortfahren...") -> None:
    try:
        input(f"\n-> {msg}")
    except (EOFError, KeyboardInterrupt):
        print("\nAbgebrochen.")
        raise SystemExit(130)


def list_serial_ports() -> set[str]:
    system = platform.system()
    if system == "Darwin":
        return set(glob.glob("/dev/cu.usbmodem*") + glob.glob("/dev/cu.usbserial*"))
    if system == "Linux":
        return set(glob.glob("/dev/ttyACM*") + glob.glob("/dev/ttyUSB*"))
    if system == "Windows":
        try:
            import serial.tools.list_ports  # type: ignore

            return {p.device for p in serial.tools.list_ports.comports()}
        except Exception:
            return set()
    return set()


def detect_port_interactively() -> str:
    hr()
    print("SCHRITT 1: Kabel vorbereiten")
    print(PAD_DIAGRAM)
    print("Bitte das Flash-Kabel (TP1/TP2/TP3) jetzt noch NICHT in den PC stecken.")
    wait_enter("Enter drücken, sobald das Flash-Kabel noch getrennt ist...")

    before = list_serial_ports()

    print("\nSCHRITT 2: Dongle anschließen")
    print("  1. Stecke das eigene USB-C-Kabel des Dongles (J1) in den PC (Strom).")
    print("  2. Verbinde TP1 (GND), TP2 (D-) und TP3 (D+) mit dem Flash-Kabel am PC.")
    wait_enter("Enter drücken, sobald beides verbunden ist...")

    for _ in range(15):
        after = list_serial_ports()
        added = sorted(after - before)
        if added:
            port = added[0]
            print(f"\nGefundener Port: {port}")
            return port
        time.sleep(0.3)

    print("\nKein neuer USB-Port erkannt.")
    print("Tipp (Download-Modus erzwingen):")
    print("  1. Halte TP4 (BOOT) kurz mit einem Draht an TP1 (GND).")
    print("  2. Tippe kurz TP5 (EN) an TP1 (GND) an.")
    print("  3. Lasse TP4 (BOOT) wieder los.")
    wait_enter("Enter drücken, um erneut zu suchen...")

    after = list_serial_ports()
    added = sorted(after - before)
    if added:
        print(f"\nGefundener Port: {added[0]}")
        return added[0]

    all_ports = sorted(after)
    if all_ports:
        print("\nVerfügbare Ports auf diesem Computer:")
        for idx, p in enumerate(all_ports, 1):
            print(f"  {idx}) {p}")
        choice = ask("Nummer wählen oder Port-Pfad eingeben", "1")
        if choice.isdigit() and 1 <= int(choice) <= len(all_ports):
            return all_ports[int(choice) - 1]
        return choice

    return ask("Port-Pfad manuell eingeben (z. B. /dev/cu.usbmodem101)")


def _run_esptool(esptool: str, port: str, write_args: list[str], boot_mode: bool) -> None:
    """Runs esptool, supporting both auto-reset and manual TP4/TP5 boot mode."""
    before_modes = ["no_reset"] if boot_mode else ["default_reset", "no_reset"]
    for idx, before in enumerate(before_modes):
        cmd = [
            esptool,
            "--chip", "esp32s31",
            "--port", port,
            "--baud", "460800",
            "--before", before,
            "--after", "hard_reset",
            "write_flash",
            *write_args,
        ]
        res = subprocess.run(cmd)
        if res.returncode == 0:
            return
        if idx + 1 < len(before_modes):
            print("\nAuto-Reset fehlgeschlagen — versuche direkt im Boot-Modus (--before no_reset)...")
            print("Falls noch nicht geschehen: TP4 (BOOT) an TP1 (GND) halten, TP5 (EN) kurz antippen, TP4 loslassen.")
            wait_enter("Enter drücken, sobald der Dongle im Boot-Modus ist...")
    raise SystemExit("Flashen fehlgeschlagen. Bitte Verkabelung (TP1–TP3) und Boot-Modus (TP4+TP5) prüfen.")


def flash_via_usb(port: str, bin_path: Path | None, *, boot_mode: bool = False) -> None:
    idf = shutil.which("idf.py")
    esptool = shutil.which("esptool.py") or shutil.which("esptool")

    if bin_path is None and idf and not boot_mode:
        print("\nBaue und flashe Firmware mit ESP-IDF (target: esp32s31)...")
        if not (FIRMWARE_DIR / "sdkconfig").exists():
            subprocess.run([idf, "-C", str(FIRMWARE_DIR), "set-target", "esp32s31"], check=True)
        subprocess.run([idf, "-C", str(FIRMWARE_DIR), "-p", port, "flash"], check=True)
        return

    # If a local ESP-IDF build exists with flash_args, flash the full image set (bootloader + partition table + app).
    flash_args_file = BUILD_DIR / "flash_args"
    if bin_path is None and flash_args_file.exists() and esptool:
        print("\nFlashe komplettes lokales Build (Bootloader + Partitionstabelle + App)...")
        raw = flash_args_file.read_text(encoding="utf-8").split()
        resolved = [
            str((BUILD_DIR / tok).resolve()) if tok.endswith(".bin") else tok
            for tok in raw
        ]
        _run_esptool(esptool, port, resolved, boot_mode)
        return

    # If no local file was supplied, fetch the prebuilt 0x0 factory image from GitHub.
    if bin_path is None:
        if not esptool:
            print("\nFehler: 'esptool' ist nicht installiert.")
            print("Installiere es einmalig mit:  pip install esptool")
            raise SystemExit(1)
        bin_path = download_latest_release(factory=True)

    if not bin_path.exists():
        print(f"\nDatei nicht gefunden: {bin_path}")
        raise SystemExit(1)

    if not esptool:
        print("\nFehler: 'esptool' ist nicht installiert.")
        print("Installiere es einmalig mit:  pip install esptool")
        raise SystemExit(1)

    # Factory images include bootloader + partition table and flash at 0x0;
    # standalone app images flash to ota_0 at 0x20000.
    offset = "0x0" if "factory" in bin_path.name.lower() else "0x20000"
    print(f"\nFlashe {bin_path.name} ab {offset} auf {port}...")
    _run_esptool(esptool, port, [offset, str(bin_path)], boot_mode)


def download_latest_release(*, factory: bool = False) -> Path:
    print("\nLade aktuelle Firmware-Informationen von GitHub...")
    with urllib.request.urlopen(MANIFEST_URL, timeout=15) as resp:
        manifest = json.loads(resp.read().decode("utf-8"))
    version = manifest["version"]
    url_key = "factory_url" if factory else "url"
    sha_key = "factory_sha256" if factory else "sha256"
    if url_key not in manifest or sha_key not in manifest:
        raise SystemExit(f"Manifest enthält kein '{url_key}'. Bitte zuerst ein Release bauen lassen.")
    expected_sha = manifest[sha_key].lower()
    url = manifest[url_key]
    kind = "Factory-Image (0x0)" if factory else "OTA-Image"
    print(f"Gefundene Version: v{version} ({kind}) — lade herunter...")
    with urllib.request.urlopen(url, timeout=60) as resp:
        data = resp.read()
    actual_sha = hashlib.sha256(data).hexdigest().lower()
    if actual_sha != expected_sha:
        raise SystemExit(
            f"Prüfsummenfehler! Erwartet {expected_sha[:12]}, erhalten {actual_sha[:12]}."
        )
    suffix = "_factory" if factory else ""
    out = Path(tempfile.gettempdir()) / f"neorecall_dongle_{version}{suffix}.bin"
    out.write_bytes(data)
    print(f"Download & SHA-256-Prüfung erfolgreich ({len(data)} Bytes).")
    return out


def flash_via_ble(bin_path: Path) -> None:
    if not bin_path.exists():
        print(f"\nDatei nicht gefunden: {bin_path}")
        raise SystemExit(1)
    print(f"\nStarte kabelloses Bluetooth-Update mit {bin_path.name}...")
    print("Bitte den Dongle per USB-C am PC eingesteckt lassen und nicht abziehen.")
    subprocess.run([sys.executable, str(DONGLE_CTL), "ota", str(bin_path)], check=True)


def pair_headphones_flow() -> None:
    hr()
    print("Bluetooth-Kopfhörer koppeln")
    print("Versetze deine Kopfhörer jetzt in den Pairing-Modus (meist Power-Taste gedrückt halten).")
    wait_enter("Enter drücken, um nach Kopfhörern zu suchen...")
    subprocess.run([sys.executable, str(DONGLE_CTL), "scan"], check=True)
    mac = ask("\nMAC-Adresse der gewünschten Kopfhörer eingeben (z. B. AA:BB:CC:DD:EE:FF, leer = überspringen)")
    if mac:
        subprocess.run([sys.executable, str(DONGLE_CTL), "connect", mac], check=True)
        print("\nFertig! Deine Kopfhörer sind gespeichert und verbinden sich ab jetzt automatisch.")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Benutzerfreundlicher Flash- & Setup-Assistent für den NeoRecall Dongle"
    )
    parser.add_argument("--bin", type=Path, default=None, help="Pfad zu einer fertigen neorecall_dongle.bin")
    parser.add_argument("--port", default=None, help="USB-Port direkt angeben (überspringt Erkennung)")
    parser.add_argument("--ble", action="store_true", help="Direkt kabellos per BLE-OTA updaten")
    parser.add_argument("--online", action="store_true", help="Neueste Firmware automatisch laden & per BLE updaten")
    parser.add_argument("--boot-mode", action="store_true", help="Direkt im manuellen Boot-Modus (TP4+TP5, --before no_reset) flashen")
    args = parser.parse_args()

    hr()
    print("  NeoRecall Dongle — Einrichtungs- & Flash-Assistent")
    hr()

    if args.online:
        flash_via_ble(download_latest_release())
        print("\nUpdate erfolgreich! Der Dongle startet neu.")
        return

    if args.ble:
        target_bin = args.bin or DEFAULT_BIN
        flash_via_ble(target_bin)
        return

    print("Wie möchtest du den Dongle flashen?")
    print("  1) Erst-Flash per USB-Kabel (über Test-Pads TP1–TP3 auf der Rückseite)")
    print("  2) Kabelloses Online-Update per Bluetooth (lädt automatisch die neueste Version)")
    print("  3) Kabelloses Update aus lokaler .bin-Datei per Bluetooth")
    print("  4) Nur Bluetooth-Kopfhörer koppeln")
    mode = ask("Auswahl", "1")

    if mode == "4":
        pair_headphones_flow()
        return

    if mode == "2":
        flash_via_ble(download_latest_release())
        print("\nUpdate erfolgreich! Der Dongle startet neu.")
        return

    if mode == "3":
        default_str = str(args.bin or DEFAULT_BIN)
        chosen = Path(ask("Pfad zur Firmware-Datei (.bin)", default_str))
        flash_via_ble(chosen)
        print("\nUpdate erfolgreich! Der Dongle startet neu.")
        return

    port = args.port or detect_port_interactively()
    flash_via_usb(port, args.bin, boot_mode=args.boot_mode)

    hr()
    print("Erst-Flash erfolgreich!")
    print("Du kannst das Flash-Kabel (TP1–TP3) jetzt entfernen und das Gehäuse schließen.")
    print("Alle zukünftigen Updates funktionieren kabellos über die NeoRecall App oder BLE.")

    if ask("\nMöchtest du jetzt direkt Bluetooth-Kopfhörer koppeln? (j/n)", "j").lower().startswith("j"):
        pair_headphones_flow()


if __name__ == "__main__":
    main()
