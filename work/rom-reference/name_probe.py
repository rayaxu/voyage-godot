#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Work out how the ROM's name-entry screen is operated.

The opening for a new captain asks for a first and last name on a kana grid.
story_driver.py presses C there forever, so this probe walks to the screen and
then tries one input at a time, capturing after each, so the behaviour can be
read off the pictures.

    python name_probe.py
"""
from __future__ import annotations

import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)

OUT = os.path.join(HERE, "name_probe")


def main() -> int:
    from play import Player

    os.makedirs(OUT, exist_ok=True)
    rom = os.path.join(HERE, "..", "rom-local", "Daikoukai Jidai II (Japan).md")
    rom_zip = os.path.join(OUT, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(rom, os.path.basename(rom))

    player = Player(rom_zip)

    def shot(tag: str) -> None:
        path = os.path.join(OUT, f"{tag}_f{player.frames:05d}.png")
        player.snapshot(path)
        print("shot", tag, player.frames)

    try:
        player.run(1300)
        for step in range(90):
            player.run(6, "md_c")
            player.run(14)
        shot("00_reached")

        for tag, button, hold, wait in (
            ("01_start", "start", 8, 60),
            ("02_a", "md_a", 8, 60),
            ("03_b", "md_b", 8, 60),
        ):
            player.run(hold, button)
            player.run(wait)
            shot(tag)

        for tag, button in (("04_down", "down"), ("05_down", "down"), ("06_right", "right"),
                            ("07_c", "md_c"), ("08_c", "md_c")):
            player.run(8, button)
            player.run(45)
            shot(tag)

        player.run(8, "md_c")
        player.run(45)
        shot("09_c")
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
