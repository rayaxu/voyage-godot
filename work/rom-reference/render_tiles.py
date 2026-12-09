#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Render decompressed ROM blocks as 4bpp tile sheets so they can be eyeballed.

    python render_tiles.py --rom "..." --table 0x14CCDA --index 0 --out ship.png
"""
from __future__ import annotations

import argparse
import io
import os
import struct
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from probe_tables import decode  # noqa: E402

# Mega Drive CRAM is 9-bit BGR; this is the standard 16-step ramp used when no
# palette is known, kept close to the console's mid-range colours.
RAMP = [
    (0, 0, 0), (34, 34, 34), (68, 68, 68), (102, 102, 102),
    (136, 136, 136), (170, 170, 170), (204, 204, 204), (238, 238, 238),
    (102, 34, 34), (170, 68, 68), (68, 102, 34), (136, 170, 68),
    (34, 68, 136), (68, 136, 204), (136, 102, 34), (238, 204, 102),
]


def render(blob: bytes, columns: int = 16, scale: int = 2) -> Image.Image:
    tiles = len(blob) // 32
    rows = (tiles + columns - 1) // columns
    image = Image.new("RGB", (columns * 8, max(1, rows) * 8), (0, 0, 0))
    pixels = image.load()
    for t in range(tiles):
        base = t * 32
        ox = (t % columns) * 8
        oy = (t // columns) * 8
        for y in range(8):
            for x in range(8):
                byte = blob[base + y * 4 + x // 2]
                ink = (byte >> 4) if x % 2 == 0 else (byte & 15)
                pixels[ox + x, oy + y] = RAMP[ink]
    if scale != 1:
        image = image.resize((image.width * scale, image.height * scale), Image.NEAREST)
    return image


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--table", required=True, help="hex offset of the pointer table")
    ap.add_argument("--index", type=int, default=0)
    ap.add_argument("--columns", type=int, default=16)
    ap.add_argument("--scale", type=int, default=2)
    ap.add_argument("--raw", help="write the decoded bytes here too")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    table = int(args.table, 0)
    addr = struct.unpack_from(">I", rom, table + args.index * 4)[0]
    blob = decode(rom, addr)
    print(f"table {table:06X}[{args.index}] -> {addr:06X}, {len(blob)} bytes, {len(blob)//32} tiles")
    if args.raw:
        io.open(args.raw, "wb").write(blob)
    render(blob, args.columns, args.scale).save(args.out)
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
