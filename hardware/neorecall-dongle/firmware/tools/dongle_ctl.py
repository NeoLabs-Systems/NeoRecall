#!/usr/bin/env python3
"""Simple BLE companion CLI for NeoRecall Dongle (status, headphone pairing, BLE OTA).

Requires: pip install bleak

Examples:
    python3 tools/dongle_ctl.py status
    python3 tools/dongle_ctl.py scan
    python3 tools/dongle_ctl.py connect AA:BB:CC:DD:EE:FF
    python3 tools/dongle_ctl.py mode auto
    python3 tools/dongle_ctl.py ota build/neorecall_dongle.bin
"""

from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import sys
from pathlib import Path

from bleak import BleakClient, BleakScanner

UUID_OMI_SVC     = "19b10000-e8f2-537e-4f6c-d104768a1214"
UUID_CTL_STATUS  = "6e4d1001-9b3f-4f2a-8d21-1c7a5f0b9e11"
UUID_CTL_CMD     = "6e4d1002-9b3f-4f2a-8d21-1c7a5f0b9e11"
UUID_CTL_SCAN    = "6e4d1003-9b3f-4f2a-8d21-1c7a5f0b9e11"
UUID_OTA_CONTROL = "6e4d1004-9b3f-4f2a-8d21-1c7a5f0b9e11"
UUID_OTA_DATA    = "6e4d1005-9b3f-4f2a-8d21-1c7a5f0b9e11"


async def find_dongle(name_filter: str, timeout: float = 8.0):
    print(f"Scanning BLE for '{name_filter}'...", file=sys.stderr)
    devices = await BleakScanner.discover(timeout=timeout, return_adv=True)
    for dev, adv in devices.values():
        uuids = [u.lower() for u in (adv.service_uuids or [])]
        name = dev.name or adv.local_name or ""
        if name_filter.lower() in name.lower() or UUID_OMI_SVC in uuids:
            return dev
    raise SystemExit(f"No NeoRecall Dongle found within {timeout:.0f}s.")


async def cmd_status(client: BleakClient) -> None:
    raw = await client.read_gatt_char(UUID_CTL_STATUS)
    text = raw.decode("utf-8", errors="replace")
    try:
        print(json.dumps(json.loads(text), indent=2))
    except json.JSONDecodeError:
        print(text)


async def cmd_scan(client: BleakClient, duration: float) -> None:
    seen: dict[str, dict] = {}

    def on_scan(_sender, data: bytearray) -> None:
        try:
            item = json.loads(data.decode("utf-8"))
        except Exception:
            return
        mac = item.get("mac", "")
        if mac and (mac not in seen or (item.get("name") and not seen[mac].get("name"))):
            seen[mac] = item
            print(f"  {mac}  RSSI {item.get('rssi', '?'):>4}  {item.get('name', '')}")

    await client.start_notify(UUID_CTL_SCAN, on_scan)
    await client.write_gatt_char(UUID_CTL_CMD, b"scan", response=True)
    print(f"Scanning Bluetooth Classic audio devices for {duration:.0f}s...")
    await asyncio.sleep(duration)
    await client.write_gatt_char(UUID_CTL_CMD, b"scan_stop", response=True)
    await client.stop_notify(UUID_CTL_SCAN)


async def cmd_simple(client: BleakClient, text: str) -> None:
    await client.write_gatt_char(UUID_CTL_CMD, text.encode("utf-8"), response=True)
    await asyncio.sleep(0.3)
    await cmd_status(client)


async def cmd_ota(client: BleakClient, bin_path: Path, chunk_size: int) -> None:
    image = bin_path.read_bytes()
    sha256_hex = hashlib.sha256(image).hexdigest()
    reply_queue: asyncio.Queue[str] = asyncio.Queue()

    def on_reply(_sender, data: bytearray) -> None:
        reply_queue.put_nowait(data.decode("utf-8", errors="replace"))

    await client.start_notify(UUID_OTA_CONTROL, on_reply)

    begin_cmd = f"BEGIN {len(image)} {sha256_hex}".encode("utf-8")
    await client.write_gatt_char(UUID_OTA_CONTROL, begin_cmd, response=True)
    reply = await asyncio.wait_for(reply_queue.get(), timeout=10.0)
    if not reply.startswith("OK"):
        raise SystemExit(f"OTA BEGIN rejected: {reply}")

    print(f"Uploading {bin_path.name} ({len(image)} bytes, sha256={sha256_hex[:12]}...)...")
    sent = 0
    for offset in range(0, len(image), chunk_size):
        chunk = image[offset : offset + chunk_size]
        await client.write_gatt_char(UUID_OTA_DATA, chunk, response=False)
        sent += len(chunk)
        # Small pace every 8 KB so BLE TX queue stays healthy across platforms.
        if (sent // chunk_size) % 32 == 0:
            await asyncio.sleep(0.02)
            pct = (sent * 100) // len(image)
            print(f"\r  {sent}/{len(image)} bytes ({pct}%)", end="", flush=True)
        if not reply_queue.empty():
            err = reply_queue.get_nowait()
            raise SystemExit(f"\nOTA aborted by dongle: {err}")

    print(f"\r  {sent}/{len(image)} bytes (100%)")
    await client.write_gatt_char(UUID_OTA_CONTROL, b"COMMIT", response=True)
    reply = await asyncio.wait_for(reply_queue.get(), timeout=15.0)
    print(f"Dongle reply: {reply}")
    if not reply.startswith("OK"):
        raise SystemExit(1)


async def main_async(args: argparse.Namespace) -> None:
    dev = await find_dongle(args.name)
    async with BleakClient(dev) as client:
        if args.cmd == "status":
            await cmd_status(client)
        elif args.cmd == "scan":
            await cmd_scan(client, args.duration)
        elif args.cmd == "connect":
            await cmd_simple(client, f"connect {args.mac}")
        elif args.cmd == "mode":
            await cmd_simple(client, f"mode {args.mode}")
        elif args.cmd in ("disconnect", "forget", "reboot"):
            await cmd_simple(client, args.cmd)
        elif args.cmd == "ota":
            await cmd_ota(client, Path(args.file), args.chunk)


def main() -> None:
    p = argparse.ArgumentParser(description="NeoRecall Dongle BLE control & OTA tool")
    p.add_argument("--name", default="NeoRecall Dongle", help="BLE device name prefix")
    sub = p.add_subparsers(dest="cmd", required=True)

    sub.add_parser("status", help="Read dongle status JSON")

    p_scan = sub.add_parser("scan", help="Scan for Bluetooth Classic headphones")
    p_scan.add_argument("--duration", type=float, default=10.0)

    p_conn = sub.add_parser("connect", help="Pair and connect BT headphones by MAC")
    p_conn.add_argument("mac", help="Headphone MAC (AA:BB:CC:DD:EE:FF)")

    sub.add_parser("disconnect", help="Disconnect current headphones")
    sub.add_parser("forget", help="Disconnect and erase saved headphones")

    p_mode = sub.add_parser("mode", help="Set audio routing mode")
    p_mode.add_argument("mode", choices=["auto", "a2dp", "hfp"])

    sub.add_parser("reboot", help="Reboot the dongle")

    p_ota = sub.add_parser("ota", help="Update dongle firmware over BLE")
    p_ota.add_argument("file", help="Path to neorecall_dongle.bin")
    p_ota.add_argument("--chunk", type=int, default=240, help="BLE write chunk bytes")

    args = p.parse_args()
    asyncio.run(main_async(args))


if __name__ == "__main__":
    main()
