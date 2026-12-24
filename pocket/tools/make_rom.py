#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build the single .rom file of each game for the Analogue Pocket core.

    python3 make_rom.py <folder with your MAME zips> [-o <SD card root or output folder>]

The .mra files in releases/ are the only description of the ROM layout (the same
file the MiSTer core loads). The results go to Assets/ikariwarriors/common/.
No ROMs are distributed: you need your own MAME sets.
"""
import argparse
import sys
import xml.etree.ElementTree as ET
import zipfile
import zlib
from pathlib import Path

RELEASES = Path(__file__).resolve().parents[2] / "releases"
GAMES = {                                   # output file: .mra
    "ikari.rom": "Ikari Warriors.mra",
    "ikarijp.rom": "_alternatives/_Ikari Warriors/Ikari Warriors JP.mra",
    "victroad.rom": "Victory Road.mra",
    "dogosoke.rom": "_alternatives/_Victory Road/Dogou Souken.mra",
}


def read_zips(folder, names):
    """{crc: data} and {file name: data} of the zips of one game (clone first)."""
    by_crc, by_name, found = {}, {}, []
    for zname in names:
        path = folder / zname
        if not path.is_file():
            continue
        found.append(zname)
        with zipfile.ZipFile(path) as z:
            for info in z.infolist():
                if info.is_dir():
                    continue
                data = z.read(info)
                by_crc.setdefault(zlib.crc32(data), data)
                by_name.setdefault(Path(info.filename).name.lower(), data)
    return by_crc, by_name, found


def build(mra, folder):
    rom = ET.parse(mra).getroot().find("rom[@index='0']")
    zips = rom.get("zip").split("|")
    by_crc, by_name, found = read_zips(folder, zips)
    if not found:
        return None, [f"none of {', '.join(zips)} found"]
    out, missing = bytearray(), []
    for part in rom:
        if part.tag != "part":
            raise ValueError(f"{mra.name}: <{part.tag}> is not supported")
        name = part.get("name")
        if name is None:                    # literal bytes, maybe repeated
            data = bytes.fromhex("".join((part.text or "").split()))
            out += data * int(part.get("repeat", "1"), 0)
            continue
        crc = part.get("crc")
        data = by_crc.get(int(crc, 16)) if crc else None
        if data is None and not crc:
            data = by_name.get(name.lower())
        if data is None:
            missing.append(f"{name} (crc {crc})")
            continue
        out += data
    return (None if missing else bytes(out)), missing


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("zips", type=Path, help="folder with ikari.zip, victroad.zip, ...")
    ap.add_argument("-o", "--out", type=Path, default=Path("."), help="SD card root (default: here)")
    args = ap.parse_args()

    dest = args.out / "Assets" / "ikariwarriors" / "common"
    built = 0
    for target, mra in GAMES.items():
        data, problems = build(RELEASES / mra, args.zips)
        if data is None:
            print(f"{target}: not built: {', '.join(problems)}")
            continue
        dest.mkdir(parents=True, exist_ok=True)
        (dest / target).write_bytes(data)
        built += 1
        print(f"{target}: {len(data):#x} bytes, crc32 {zlib.crc32(data):08x}")
    return 0 if built else 1


if __name__ == "__main__":
    sys.exit(main())
