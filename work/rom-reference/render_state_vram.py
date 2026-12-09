#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Render suspicious 64 KB windows of the serialised state as tile sheets.

The 68K RAM sits at 0x10 inside the state (verified by matching the live dump),
so the VDP memories must follow it. This tries the plausible offsets and writes
one PNG per window so the font can be spotted by eye.

    python render_state_vram.py
"""
from __future__ import annotations

import io
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
STATE = os.path.join(HERE, "ram_dump", "state.bin")
RAM_AT = 0x10
RAM_SIZE = 65536
WINDOWS = [0x13010, 0x14010, 0x15010, 0x16010, 0x1E010, 0x22010]
COLS = 32


def render(blob: bytes, cols: int = COLS) -> Image.Image:
    tiles = len(blob) // 32
    rows = (tiles + cols - 1) // cols
    image = Image.new("RGB", (cols * 8, max(1, rows) * 8), (0, 0, 0))
    pixels = image.load()
    for t in range(tiles):
        base = t * 32
        ox = (t % cols) * 8
        oy = (t // cols) * 8
        for y in range(8):
            for x in range(8):
                b = blob[base + y * 4 + x // 2]
                ink = (b >> 4) if x % 2 == 0 else (b & 15)
                level = min(255, ink * 17)
                pixels[ox + x, oy + y] = (level, level, level)
    return image


def main() -> int:
    state = io.open(STATE, "rb").read()
    print(f"state {len(state)} bytes")
    for offset in WINDOWS:
        if offset + 0x10000 > len(state):
            continue
        blob = state[offset:offset + 0x10000]
        distinct = len(set(blob))
        out = os.path.join(HERE, "vram_%06X.png" % offset)
        render(blob).save(out)
        print(f"  {offset:06X} distinct={distinct:3d} -> {os.path.basename(out)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
