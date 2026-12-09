#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Find the name-entry cursor: report the red highlight box position for each
probe press, so the grid and the カナ/英数/記号/決定 column can be mapped.

    python name_probe4.py
"""
from __future__ import annotations

import hashlib
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)
sys.path.insert(0, HERE)

from story_driver import classify, features  # noqa: E402

OUT = os.path.join(HERE, "name_probe4")


def red_box(img) -> tuple[int, int, int, int] | None:
    width, height = img.size
    pixels = img.load()
    left = width
    top = height
    right = -1
    bottom = -1
    for y in range(0, height):
        for x in range(0, width):
            r, g, b = pixels[x, y][:3]
            if r > 130 and g < 90 and b < 90:
                left = min(left, x)
                top = min(top, y)
                right = max(right, x)
                bottom = max(bottom, y)
    if right < 0:
        return None
    return left, top, right, bottom


def main() -> int:
    from play import Player

    os.makedirs(OUT, exist_ok=True)
    rom = os.path.join(HERE, "..", "rom-local", "Daikoukai Jidai II (Japan).md")
    rom_zip = os.path.join(OUT, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(rom, os.path.basename(rom))

    player = Player(rom_zip)

    def grab(tag: str) -> dict:
        player.capture = True
        player.run(1)
        player.capture = False
        img = player.screen
        sample = features(img)
        box = red_box(img)
        player.snapshot(os.path.join(OUT, f"{tag}_f{player.frames:05d}.png"))
        print(f"{tag:12s} f{player.frames:6d} {classify(sample):9s} box={box}")
        return sample

    try:
        player.run(1300)
        seen: set[str] = set()
        pages = 0
        for step in range(200):
            player.run(14)
            player.capture = True
            player.run(1)
            player.capture = False
            img = player.screen
            kind = classify(features(img))
            digest = hashlib.md5(img.tobytes()).hexdigest()
            if kind == "dialogue" and digest not in seen:
                seen.add(digest)
                pages += 1
            if pages >= 3:
                break
            button = "md_c" if kind in ("dialogue", "menu", "select") else "start"
            player.run(6, button)
        print("name screen at", player.frames)
        grab("00_base")
        sequence = (["md_c"] + ["left"] * 3 + ["up"] * 3 + ["up"] * 3
                    + ["md_c"] + ["down"] * 3 + ["right"] * 2)
        for index, button in enumerate(sequence):
            player.run(8, button)
            player.run(40)
            grab(f"{index + 1:02d}_{button}")
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
