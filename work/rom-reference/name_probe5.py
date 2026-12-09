#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Try the obvious reading of the name screen: the left column is a vertical
mode list (カナ / ひらがな / 漢字 / 英数 / 記号 / 決定), so walk down to 決定 and
confirm. Reports the red highlight box after each press.

    python name_probe5.py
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

OUT = os.path.join(HERE, "name_probe5")


def red_box(img) -> tuple[int, int, int, int] | None:
    width, height = img.size
    pixels = img.load()
    left, top, right, bottom = width, height, -1, -1
    for y in range(0, height, 2):
        for x in range(0, width, 2):
            r, g, b = pixels[x, y][:3]
            if r > 80 and r < 160 and g < 60 and b < 60:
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
        player.snapshot(os.path.join(OUT, f"{tag}_f{player.frames:05d}.png"))
        print(f"{tag:14s} f{player.frames:6d} {classify(sample):9s} "
              f"parch={sample['parchment']:.3f} box={red_box(img)}")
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

        for index in range(5):
            player.run(8, "down")
            player.run(35)
            grab(f"down{index + 1}")
        player.run(8, "md_c")
        player.run(60)
        sample = grab("confirm")
        for index in range(6):
            player.run(20, "md_c")
            player.run(40)
            grab(f"after{index + 1}")
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
