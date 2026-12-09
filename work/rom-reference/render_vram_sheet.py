#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Render the dumped VRAM as a tile sheet with the dumped CRAM palette, so the
character/NPC tiles can be found by eye and their tile indices read off."""
from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent


def md_color(word: int) -> tuple[int, int, int]:
    r = (word & 0x7) * 255 // 7
    g = ((word >> 3) & 0x7) * 255 // 7
    b = ((word >> 6) & 0x7) * 255 // 7
    return r, g, b


def decode_tile(tile: bytes) -> list[list[int]]:
    rows = []
    for y in range(8):
        line = []
        for x in range(8):
            bit = 7 - x
            value = 0
            for plane in range(4):
                value |= ((tile[plane * 8 + y] >> bit) & 1) << plane
            line.append(value)
        rows.append(line)
    return rows


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--vram", default="vram_probe/vram.bin")
    ap.add_argument("--cram", default="vram_probe/cram.bin")
    ap.add_argument("--palette", type=int, default=0)
    ap.add_argument("--out", default="vram_probe/sheet.png")
    args = ap.parse_args()

    vram = (ROOT / args.vram).read_bytes()
    cram = (ROOT / args.cram).read_bytes()
    palette = []
    for i in range(16):
        word = cram[(args.palette * 16 + i) * 2] << 8 | cram[(args.palette * 16 + i) * 2 + 1]
        palette.append(md_color(word))

    count = len(vram) // 32
    cols = 16
    rows = (count + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 8, rows * 8), (24, 20, 16))
    pixels = sheet.load()
    for index in range(count):
        tile = vram[index * 32:(index + 1) * 32]
        art = decode_tile(tile)
        cx = (index % cols) * 8
        cy = (index // cols) * 8
        for y in range(8):
            for x in range(8):
                value = art[y][x]
                if value == 0:
                    continue
                pixels[cx + x, cy + y] = palette[value]
    out = ROOT / args.out
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.Resampling.NEAREST).save(out)
    print("wrote", out, "tiles", count)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
