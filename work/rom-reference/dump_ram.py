#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Boot the JP MD ROM in Genesis Plus GX and dump its RAM.

Static analysis of the ROM turned up no dialogue text, so the remaining path is
to let the game run and read what it puts in memory. This is the probe: load,
run N frames, dump system RAM and VRAM, and look for katakana runs.

    python dump_ram.py --frames 600
"""
from __future__ import annotations

import argparse
import io
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)

KANA = set(range(0xA1, 0xE0))


def kana_runs(blob: bytes, min_len: int = 6):
    runs = []
    i = 0
    while i < len(blob):
        if blob[i] in KANA:
            j = i
            while j < len(blob) and blob[j] in KANA:
                j += 1
            if j - i >= min_len:
                runs.append((i, j - i))
            i = j
        else:
            i += 1
    return runs


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=r"D:\ai\_rom\Daikoukai Jidai II (Japan).md")
    ap.add_argument("--frames", type=int, default=600)
    ap.add_argument("--out", default=os.path.join(HERE, "ram_dump"))
    args = ap.parse_args()

    from play import Player  # noqa: E402  (needs the core next to it)

    rom_zip = os.path.join(args.out, "rom.zip")
    os.makedirs(args.out, exist_ok=True)
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)
    try:
        player.run(args.frames)
        ram = player.lib.retro_get_memory_data(2)   # RETRO_MEMORY_SYSTEM_RAM
        size = player.lib.retro_get_memory_size(2)
        print(f"frames {player.frames} | system ram {size} bytes")
        if not ram:
            print("no RAM pointer")
            return 1
        import ctypes
        blob = ctypes.string_at(ram, size)
        io.open(os.path.join(args.out, "system_ram.bin"), "wb").write(blob)
        runs = kana_runs(blob)
        print(f"kana runs >=6: {len(runs)}")
        for off, length in runs[:12]:
            print(f"  {off:04X} {length:3d} {blob[off:off+length].decode('cp932', 'replace')}")
        player.snapshot(os.path.join(args.out, "frame.png"))
        print("->", args.out)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
