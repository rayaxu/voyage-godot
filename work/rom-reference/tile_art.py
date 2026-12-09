#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Print ASCII art of the tiles the title screen's plane A points at, so the
tile decoding (bit order, byte order, cell height) can be checked against the
emulator screenshot instead of guessed."""
from __future__ import annotations

import argparse

from PIL import Image

OFF_VRAM = 0x12425


def tile_art(tile: bytes, swap: bool = False) -> list[str]:
    data = bytearray(tile)
    if swap:
        for i in range(0, 32, 2):
            data[i], data[i + 1] = data[i + 1], data[i]
    rows = []
    for y in range(8):
        line = ""
        for x in range(8):
            bit = 7 - x
            value = 0
            for plane in range(4):
                value |= ((data[plane * 8 + y] >> bit) & 1) << plane
            line += " .:-=+*#%@"[value] if value < 10 else "#"
        rows.append(line)
    return rows


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--state", default="layout_probe/state.bin")
    ap.add_argument("--rows", default="6,7,8,9,10,11,12")
    ap.add_argument("--cols", default="4,5,6,7,8,9,10,11,12,13,14")
    ap.add_argument("--screen", default="layout_probe/screen.png")
    args = ap.parse_args()

    blob = open(args.state, "rb").read()
    vram = blob[OFF_VRAM:OFF_VRAM + 0x10000]

    if args.screen:
        img = Image.open(args.screen)
        print("screen size", img.size)

    for row in [int(v) for v in args.rows.split(",")]:
        cells = [int(v) for v in args.cols.split(",")]
        entries = []
        for col in cells:
            off = 0xC000 + (row * 64 + col) * 2
            word = vram[off] << 8 | vram[off + 1]
            entries.append((col, word, word & 0x7FF, (word >> 13) & 3,
                            bool(word & 0x0800), bool(word & 0x1000)))
        print(f"row {row}: " + " | ".join(
            f"c{c}:tile{t:03X},p{p}{',fx' if fx else ''}{',fy' if fy else ''}"
            for c, _w, t, p, fx, fy in entries))

    target = None
    for row, word, tile, pal, fx, fy in []:
        pass

    first_tile = None
    for row in [int(v) for v in args.rows.split(",")]:
        for col in [int(v) for v in args.cols.split(",")]:
            off = 0xC000 + (row * 64 + col) * 2
            word = vram[off] << 8 | vram[off + 1]
            tile = word & 0x7FF
            art = tile_art(vram[tile * 32:(tile + 1) * 32])
            if sum(len(line.strip()) for line in art) == 0:
                continue
            print(f"--- r{row} c{col} tile {tile:03X} (vram {tile * 32:04X})")
            for line in art:
                print("   ", line)
            if first_tile is None:
                first_tile = tile
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
