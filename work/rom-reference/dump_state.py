#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Serialise the emulator at the title screen and hunt for VRAM inside it.

libretro will not hand over VRAM directly for this core, but retro_serialize
dumps the whole machine state, VRAM included. The title screen already shows
Japanese, so its glyph tiles are resident.

    python dump_state.py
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


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=r"D:\ai\_rom\Daikoukai Jidai II (Japan).md")
    ap.add_argument("--frames", type=int, default=1400)
    ap.add_argument("--out", default=os.path.join(HERE, "ram_dump"))
    args = ap.parse_args()

    from play import Player

    os.makedirs(args.out, exist_ok=True)
    rom_zip = os.path.join(args.out, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)
    try:
        player.run(args.frames)
        size = player.lib.retro_serialize_size()
        buf = ctypes.create_string_buffer(size)
        ok = player.lib.retro_serialize(buf, size)
        print(f"frames {player.frames} | serialize {size} bytes ok={bool(ok)}")
        if not ok:
            return 1
        blob = bytes(buf.raw)
        path = os.path.join(args.out, "state.bin")
        io.open(path, "wb").write(blob)

        # scan for non-trivial 32-byte tile patterns to locate VRAM
        best = []
        for off in range(0, len(blob) - 32, 2):
            chunk = blob[off:off + 32]
            if chunk.count(chunk[0]) == 32:
                continue
            score = len(set(chunk))
            if score >= 8:
                best.append((off, score))
        best.sort(key=lambda item: -item[1])
        print(f"state size {len(blob)}, candidate tile starts: {len(best)}")
        for off, score in best[:10]:
            print(f"   {off:06X} distinct={score} {blob[off:off+16].hex()}")
        player.snapshot(os.path.join(args.out, "state_frame.png"))
        print("->", path)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
