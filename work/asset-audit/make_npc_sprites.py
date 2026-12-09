#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Make three townsfolk sprite sets in the MD palette.

The ROM's own town-NPC sheet has not been extracted yet, so these start from the
captain's 16x16 walking sprite and only swap the tunic colours to the same
Mega Drive palette. They are placeholders with a known upgrade path: drop the
real `art/actors/npc_<id>_<dir>.png` files in and the UI picks them up.

    python make_npc_sprites.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

CATALOG = Path(__file__).resolve().parent.parent.parent / "voyage-catalog"
SRC = CATALOG / "art" / "actors"
DIRECTIONS = ("down", "up", "left", "right")

# 主角的蓝衣两档 → 三种百姓配色（都取自 MD 调色板的近似值）。
SWAPS = {
    "npc_sailor": {(65, 68, 205): (32, 101, 132), (139, 137, 238): (101, 165, 198)},
    "npc_merchant": {(65, 68, 205): (140, 86, 32), (139, 137, 238): (198, 150, 101)},
    "npc_guard": {(65, 68, 205): (101, 101, 132), (139, 137, 238): (165, 165, 198)},
}


def main() -> int:
    made = 0
    for name, swaps in SWAPS.items():
        for direction in DIRECTIONS:
            source = SRC / f"joao_{direction}.png"
            if not source.exists():
                print("missing", source)
                continue
            image = Image.open(source).convert("RGBA")
            pixels = image.load()
            for y in range(image.height):
                for x in range(image.width):
                    r, g, b, a = pixels[x, y]
                    if a == 0:
                        continue
                    mapped = swaps.get((r, g, b))
                    if mapped:
                        pixels[x, y] = (*mapped, 255)
            target = SRC / f"{name}_{direction}.png"
            image.save(target)
            made += 1
    print("wrote", made, "sprites to", SRC)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
