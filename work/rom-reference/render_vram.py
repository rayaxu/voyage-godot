#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Render VRAM and the VDP planes out of a Genesis Plus GX state file.

Offsets come from core/state.c + core/vdp_ctrl.c (memcpy order, no padding):

    vram  @ 0x12425  (0x10000)
    cram  @ 0x22425  (0x80)
    vsram @ 0x224A5  (0x80)
    reg   @ 0x22525  (0x20)

    python render_vram.py --state layout_probe/state.bin --out out_dir
"""
from __future__ import annotations

import argparse
import os

from PIL import Image

OFF_VRAM = 0x12425
OFF_CRAM = 0x22425


def tile_pixels(tile: bytes) -> list[list[int]]:
    rows = []
    for y in range(8):
        row = []
        for x in range(8):
            bit = 7 - x
            value = 0
            for plane in range(4):
                value |= ((tile[plane * 8 + y] >> bit) & 1) << plane
            row.append(value)
        rows.append(row)
    return rows


def md_palette(cram: bytes) -> list[tuple[int, int, int]]:
    out = []
    for index in range(16):
        word = cram[index * 2] << 8 | cram[index * 2 + 1]
        red = (word >> 1) & 7
        green = (word >> 5) & 7
        blue = (word >> 9) & 7
        out.append((red * 36, green * 36, blue * 36))
    return out


def gray_palette() -> list[tuple[int, int, int]]:
    return [(0, 0, 0)] + [(min(255, 60 + 25 * i),) * 3 for i in range(1, 16)]


def render_sheet(vram: bytes, palette, first: int, count: int, path: str,
                 columns: int = 32, scale: int = 3) -> None:
    rows = (count + columns - 1) // columns
    img = Image.new("RGB", (columns * 8, rows * 8), (0, 0, 0))
    pixels = img.load()
    for cell in range(count):
        index = first + cell
        start = index * 32
        if start + 32 > len(vram):
            break
        tile = tile_pixels(vram[start:start + 32])
        cx = (cell % columns) * 8
        cy = (cell // columns) * 8
        for y in range(8):
            for x in range(8):
                pixels[cx + x, cy + y] = palette[tile[y][x]]
    img.resize((img.width * scale, img.height * scale), Image.Resampling.NEAREST).save(path)


def render_plane(vram: bytes, cram: bytes, plane_at: int, path: str,
                 columns: int = 64, rows: int = 28, scale: int = 3) -> None:
    palette = md_palette(cram)
    if all(color == (0, 0, 0) for color in palette[1:]):
        palette = gray_palette()
    palette = palette * 4  # four palette lines of 16 entries
    img = Image.new("RGB", (columns * 8, rows * 8), (0, 0, 0))
    pixels = img.load()
    for cy in range(rows):
        for cx in range(columns):
            offset = plane_at + (cy * columns + cx) * 2
            word = vram[offset] << 8 | vram[offset + 1]
            tile = word & 0x7FF
            palette_line = (word >> 13) & 3
            flip_x = bool(word & 0x0800)
            flip_y = bool(word & 0x1000)
            start = tile * 32
            if start + 32 > len(vram):
                continue
            glyph = tile_pixels(vram[start:start + 32])
            for y in range(8):
                for x in range(8):
                    sx = 7 - x if flip_x else x
                    sy = 7 - y if flip_y else y
                    value = glyph[sy][sx]
                    if not value:
                        continue
                    color = palette[palette_line * 16 + value]
                    pixels[cx * 8 + x, cy * 8 + y] = color
    img.resize((img.width * scale, img.height * scale), Image.Resampling.NEAREST).save(path)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--plane-a", type=lambda v: int(v, 0), default=0xC000)
    ap.add_argument("--plane-b", type=lambda v: int(v, 0), default=0xE000)
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    blob = open(args.state, "rb").read()
    vram = blob[OFF_VRAM:OFF_VRAM + 0x10000]
    cram = blob[OFF_CRAM:OFF_CRAM + 0x80]
    print("vram distinct", len(set(vram)), "nonzero", sum(1 for b in vram if b))
    print("cram", cram[:32].hex())

    palette = md_palette(cram)
    if all(color == (0, 0, 0) for color in palette[1:]):
        print("cram empty -> grayscale palette")
        palette = gray_palette()

    for start in range(0, 0x10000, 0x800):
        render_sheet(vram, palette, start // 32, 64,
                     os.path.join(args.out, f"tiles_{start:04X}.png"), columns=16, scale=4)
    render_plane(vram, cram, args.plane_a, os.path.join(args.out, "plane_a.png"))
    render_plane(vram, cram, args.plane_b, os.path.join(args.out, "plane_b.png"))
    print("->", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
