#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Find VRAM and CRAM inside a Genesis Plus GX libretro savestate by content,
not by trusting a source revision.

Boots the JP ROM to a frame where Japanese text is on screen, serialises the
machine, then:

  * prints the embedded state version string;
  * scans every 128-byte window for a valid 16-colour Mega Drive palette
    (unused bits must be clear) -> that pins CRAM;
  * scores every candidate 64 KB window as VRAM: read the plane A nametable at
    window+0xC000 and count how many referenced tiles actually contain pixels.

    python scan_state_layout.py --frames 1200
"""
from __future__ import annotations

import argparse
import ctypes
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)

CRAM_UNUSED_MASK = 0xF111  # bits 0,4,8,12..15 are not part of an MD colour


def palette_score(blob: bytes, off: int) -> int:
    words = [blob[off + i * 2] << 8 | blob[off + i * 2 + 1] for i in range(16)]
    if all(word == 0 for word in words):
        return 0
    if any(word & CRAM_UNUSED_MASK for word in words):
        return 0
    return 16


def tile_nonzero(window: bytes, tile: int) -> bool:
    start = tile * 32
    if start + 32 > len(window):
        return False
    return any(window[start:start + 32])


def plane_score(window: bytes, plane_at: int = 0xC000) -> int:
    """Count plane entries that point at tiles with actual pixels."""
    hits = 0
    total = 0
    for cell in range(0x700):
        off = plane_at + cell * 2
        if off + 2 > len(window):
            break
        word = window[off] << 8 | window[off + 1]
        tile = word & 0x7FF
        total += 1
        if tile_nonzero(window, tile):
            hits += 1
    return hits


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--frames", type=int, default=1200)
    ap.add_argument("--rom", default=os.path.join(HERE, "..", "rom-local",
                                                  "Daikoukai Jidai II (Japan).md"))
    ap.add_argument("--out", default=os.path.join(HERE, "layout_probe"))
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
        if not player.lib.retro_serialize(buf, size):
            print("serialize failed")
            return 1
        blob = bytes(buf.raw)
        open(os.path.join(args.out, "state.bin"), "wb").write(blob)
        player.snapshot(os.path.join(args.out, "screen.png"))

        print("state size", hex(len(blob)))
        print("version string", blob[:16])

        palettes = []
        for off in range(0, len(blob) - 0x80, 2):
            if palette_score(blob, off) == 16:
                palettes.append(off)
        print(f"valid 16-colour palette windows: {len(palettes)}")
        for off in palettes[:16]:
            words = [blob[off + i * 2] << 8 | blob[off + i * 2 + 1] for i in range(4)]
            print(f"  cram? @{off:06X} words {[hex(w) for w in words]}")

        scored = []
        for off in range(0, len(blob) - 0x10000, 0x200):
            window = blob[off:off + 0x10000]
            scored.append((plane_score(window), off))
        scored.sort(reverse=True)
        print("top VRAM candidates (plane hits, offset):")
        for hits, off in scored[:12]:
            print(f"  {off:06X} planeA_hits={hits}")
        print("->", args.out)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
