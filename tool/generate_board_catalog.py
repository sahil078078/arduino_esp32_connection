"""Regenerate the board catalog using the releases used by the phone compiler."""

import argparse
import json
import re
import urllib.request
from pathlib import Path


ARDUINO = "https://raw.githubusercontent.com/arduino"
SOURCES = {
    "avr": f"{ARDUINO}/ArduinoCore-avr/1.8.8/boards.txt",
    "megaavr": f"{ARDUINO}/ArduinoCore-megaavr/1.8.8/boards.txt",
    "renesas_uno": f"{ARDUINO}/ArduinoCore-renesas/1.6.0/boards.txt",
    "mbed": f"{ARDUINO}/ArduinoCore-mbed/4.6.0/boards.txt",
    "esp32": "https://raw.githubusercontent.com/espressif/arduino-esp32/3.3.6/boards.txt",
}
PLATFORMS = {
    "arduino:avr": ("1.8.8", "avr", None),
    "arduino:megaavr": ("1.8.8", "megaavr", None),
    "arduino:renesas_uno": ("1.6.0", "renesas_uno", "minima unor4wifi nanor4"),
    "esp32:esp32": ("3.3.6", "esp32", None),
}
for family, boards in {
    "nano": "nano33ble nanorp2040connect",
    "giga": "giga",
    "rp2040": "pico",
    "opta": "opta",
    "portenta": "envie_m7 portenta_x8",
    "nicla": "nicla_sense nicla_voice nicla_vision",
    "edge": "edge_control",
}.items():
    PLATFORMS[f"arduino:mbed_{family}"] = ("4.6.0", "mbed", boards)

LABELS = {
    "uno": "Arduino Uno",
    "esp32doit-devkit-v1": "ESP32 DevKit V1",
    **{f"esp32{chip.lower()}": f"ESP32-{chip} Dev Module" for chip in ("S2", "S3", "C3", "C6")},
}


def properties(data):
    return dict(
        line.split("=", 1)
        for line in data.decode("utf-8-sig").splitlines()
        if "=" in line and not line.lstrip().startswith("#")
    )


def boards_for(core, source, allowed, props):
    for key, name in props.items():
        if not re.fullmatch(r"[A-Za-z0-9_-]+\.name", key):
            continue
        board = key.split(".")[0]
        if (allowed and board not in allowed.split()) or props.get(f"{board}.hide") == "true":
            continue
        chip = props.get(f"{board}.build.mcu", "")
        upload = "export"
        if source == "avr" and board in ("uno", "unomini", "nano"):
            upload = "avr"
        elif source == "avr" and board == "mega":
            upload = "mega"
        elif source == "esp32":
            tool = props.get(f"{board}.upload.tool.default", props.get(f"{board}.upload.tool"))
            if tool == "esptool_py" and chip in {"esp32", "esp32s2", "esp32s3", "esp32c3", "esp32c6"}:
                upload = "esp"

        entry = {"name": LABELS.get(board, name.strip()), "fqbn": f"{core}:{board}", "chip": chip, "upload": upload}
        if source == "esp32":
            address = props.get(f"{board}.build.bootloader_addr", "0x1000").strip()
            entry["bootOffset"] = int(address, 0) if re.fullmatch(r"0x[0-9a-fA-F]+", address) else 4096
            entry["flash"] = props.get(f"{board}.build.flash_size", "").strip()
            expected = 0x1000 if chip in {"esp32", "esp32s2"} else 0
            if entry["bootOffset"] != expected:
                entry["upload"] = "export"
        for menu in ("cpu", "FlashSize", "PartitionScheme", "CDCOnBoot", "USBMode", "PinNumbers"):
            prefix = f"{board}.menu.{menu}."
            choices = {
                item.removeprefix(prefix): value.strip()
                for item, value in props.items()
                if item.startswith(prefix) and "." not in item.removeprefix(prefix)
            }
            if len(choices) > 1:
                entry.setdefault("menus", {})[menu] = {"label": props.get(f"menu.{menu}", menu), "choices": choices}
        yield entry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-dir", type=Path, help="Use locally saved boards.txt files named by source key.")
    args = parser.parse_args()
    sources = {}
    for name, url in SOURCES.items():
        if args.source_dir is None:
            with urllib.request.urlopen(url, timeout=30) as response:
                inputs = response.read()
        else:
            inputs = (args.source_dir / f"{name}.txt").read_bytes()
        sources[name] = properties(inputs)
    boards = [
        board
        for core, (_, source, allowed) in PLATFORMS.items()
        for board in boards_for(core, source, allowed, sources[source])
    ]
    boards.sort(key=lambda item: (item["fqbn"].startswith("esp32:"), item["name"].casefold()))
    catalog = {"cores": {core: value[0] for core, value in PLATFORMS.items()}, "boards": boards}
    output = Path(__file__).resolve().parents[1] / "assets/toolchain/boards.json"
    output.write_text(json.dumps(catalog, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"Wrote {len(boards)} board profiles to {output}.")


if __name__ == "__main__":
    main()
