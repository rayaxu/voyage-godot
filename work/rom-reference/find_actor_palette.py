#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Locate the captain sprite sheet in the ROM by its palette.

The 16x16 walking sprite uses eight colours. Each maps to a Mega Drive 9-bit
colour word; a sprite sheet usually sits next to (or right after) its palette, so
finding runs of those words in ROM narrows the search enormously.

    python find_actor_palette.py
"""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"

COLOURS = [
    (32, 32, 32), (65, 68, 205), (98, 32, 32), (139, 137, 238),
    (172, 137, 65), (205, 32, 0), (238, 206, 139), (238, 238, 238),
]


def to_word(rgb: tuple[int, int, int]) -> int:
    r, g, b = (min(7, max(0, round(channel * 7 / 255))) for channel in rgb)
    return (b << 6) | (g << 3) | r


def main() -> int:
    data = ROM.read_bytes()
    words = {to_word(c): c for c in COLOURS}
    hits = []
    for word, rgb in words.items():
        pattern = word.to_bytes(2, "big")
        start = 0
        found = []
        while True:
            pos = data.find(pattern, start)
            if pos < 0:
                break
            found.append(pos)
            start = pos + 1
        hits.append((rgb, word, found))
        print(f"{rgb} -> {word:04X}: {len(found)} raw hits")

    # 统计「窗口内出现我们颜色的密集区」：每 64 字节滑窗里命中数
    positions = sorted(pos for _, _, found in hits for pos in found)
    clusters = []
    index = 0
    while index < len(positions):
        start = positions[index]
        end = start
        while index < len(positions) and positions[index] - end <= 32:
            end = positions[index]
            index += 1
        if end - start >= 8:
            clusters.append((start, end, end - start))
    clusters.sort(key=lambda item: item[2], reverse=True)
    print("clusters (start, end, span):")
    for cluster in clusters[:12]:
        print(f"  0x{cluster[0]:06X} - 0x{cluster[1]:06X}  span {cluster[2]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
