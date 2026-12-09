#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Dump a ROM region as an 8x8 tile sheet (4bpp planar, grayscale by index) so a
sprite sheet can be spotted by eye before the palette is known.

    python dump_rom_tiles.py --start 0x94000 --length 0x2400 --out region.png
"""
from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"

SHADE = [(24, 20, 16), (60, 54, 46), (96, 86, 72), (130, 118, 100), (165, 150, 125),
         (196, 180, 150), (222, 208, 176), (255, 246, 224)] + [(90, 120, 190)] * 8


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--start", default="0x94000")
    ap.add_argument("--length", default="0x2400")
    ap.add_argument("--cols", type=int, default=16)
    ap.add_argument("--out", default="region.png")
    args = ap.parse_args()

    start = int(args.start, 0)
    length = int(args.length, 0)
    data = ROM.read_bytes()[start:start + length]
    count = len(data) // 32
    rows = (count + args.cols - 1) // args.cols
    sheet = Image.new("RGB", (args.cols * 8, rows * 8), (24, 20, 16))
    pixels = sheet.load()
    for index in range(count):
        tile = data[index * 32:(index + 1) * 32]
        for y in range(8):
            for x in range(8):
                bit = 7 - x
                value = 0
                for plane in range(4):
                    value |= ((tile[plane * 8 + y] >> bit) & 1) << plane
                pixels[(index % args.cols) * 8 + x, (index // args.cols) * 8 + y] = SHADE[value]
    out = ROOT / "work" / "rom-reference" / args.out
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.Resampling.NEAREST).save(out)
    print("wrote", out, "tiles", count, "from", hex(start))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
