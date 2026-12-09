#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Drive the ROM past the title and look for dialogue in RAM.

    python probe_text.py

Each step grabs a frame so the route is verifiable, and every dump reports how
many katakana runs it holds.
"""
from __future__ import annotations

import argparse
import ctypes
import io
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)

KANA = set(range(0xA1, 0xE0))


def runs(blob: bytes, min_len: int = 5):
    out = []
    i = 0
    while i < len(blob):
        if blob[i] in KANA:
            j = i
            while j < len(blob) and blob[j] in KANA:
                j += 1
            if j - i >= min_len:
                out.append((i, j - i))
            i = j
        else:
            i += 1
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=r"D:\ai\_rom\Daikoukai Jidai II (Japan).md")
    ap.add_argument("--out", default=os.path.join(HERE, "ram_dump"))
    args = ap.parse_args()

    from play import Player

    os.makedirs(args.out, exist_ok=True)
    rom_zip = os.path.join(args.out, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)

    def dump(tag: str) -> None:
        player.snapshot(os.path.join(args.out, "shot_%s.png" % tag))
        for kind, label in ((2, "ram"), (3, "vram")):
            addr = player.lib.retro_get_memory_data(kind)
            size = player.lib.retro_get_memory_size(kind)
            if not addr or not size:
                print(f"[{tag}] {label}: unavailable")
                continue
            blob = ctypes.string_at(addr, size)
            io.open(os.path.join(args.out, "%s_%s.bin" % (label, tag)), "wb").write(blob)
            found = runs(blob)
            print(f"[{tag}] {label} {size}B kana_runs(>=5)={len(found)}")
            for off, length in found[:6]:
                print(f"   {off:04X} {length:3d} {blob[off:off+length].decode('cp932', 'replace')}")

    try:
        player.run(1400)
        dump("title")
        player.run(10, "start")
        player.run(120)
        dump("after_start")
        player.run(10, "start")
        player.run(180)
        dump("after_pick")
        player.run(10, "start")
        player.run(240)
        dump("ingame")
    finally:
        player.close()
    print("->", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
