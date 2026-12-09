#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Map the name-entry screen's cursor so a name can be typed and accepted.

Reaches the screen the way story_driver.py does, then applies one press at a
time, capturing each state so cursor movement can be read off the pictures.

    python name_probe3.py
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

OUT = os.path.join(HERE, "name_probe3")


def main() -> int:
    from play import Player

    os.makedirs(OUT, exist_ok=True)
    rom = os.path.join(HERE, "..", "rom-local", "Daikoukai Jidai II (Japan).md")
    rom_zip = os.path.join(OUT, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(rom, os.path.basename(rom))

    player = Player(rom_zip)

    def grab(tag: str) -> None:
        player.capture = True
        player.run(1)
        player.capture = False
        img = player.screen
        digest = hashlib.md5(img.tobytes()).hexdigest()
        sample = features(img)
        player.snapshot(os.path.join(OUT, f"{tag}_f{player.frames:05d}.png"))
        print(f"{tag:12s} f{player.frames:6d} {classify(sample):9s} md5={digest[:10]}")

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

        for index, button in enumerate(["left"] * 5 + ["down"] * 4 + ["md_c", "md_c"]):
            player.run(8, button)
            player.run(40)
            grab(f"{index + 1:02d}_{button}")
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
