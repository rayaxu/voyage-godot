#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Render the 120 KB block as 16x16 glyphs to test whether it is the font.

Mega Drive 4bpp planar: each 8x8 tile is 32 bytes, a 16x16 character is four
tiles (top-left, top-right, bottom-left, bottom-right).

    python render_font.py
"""
from __future__ import annotations

import io
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
BLOCK = os.path.join(HERE, "dialogue", "block.bin")
TILE = 32
CHAR = 16
COLS = 32


def main() -> int:
    if not os.path.exists(BLOCK):
        print("block.bin missing; run dump_dialogue.py first")
        return 1
    blob = io.open(BLOCK, "rb").read()
    tiles = len(blob) // TILE
    chars = tiles // 4
    rows = (chars + COLS - 1) // COLS
    print(f"{len(blob)} bytes -> {tiles} tiles -> {chars} glyphs")

    image = Image.new("RGB", (COLS * CHAR, rows * CHAR), (0, 0, 0))
    pixels = image.load()
    for c in range(chars):
        ox = (c % COLS) * CHAR
        oy = (c // COLS) * CHAR
        for quad in range(4):
            base = (c * 4 + quad) * TILE
            qx = (quad % 2) * 8
            qy = (quad // 2) * 8
            for y in range(8):
                for x in range(8):
                    b = blob[base + y * 4 + x // 2]
                    ink = (b >> 4) if x % 2 == 0 else (b & 15)
                    level = min(255, ink * 17)
                    pixels[ox + qx + x, oy + qy + y] = (level, level, level)

    out = os.path.join(HERE, "font_probe.png")
    image.save(out)
    print("->", out, image.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
