#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Capture the boot sequence frame by frame so the emulator harness can be
trusted before any reverse engineering rides on it."""
from __future__ import annotations

import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)

OUT = os.path.join(HERE, "boot_probe")


def main() -> int:
    from play import Player

    os.makedirs(OUT, exist_ok=True)
    rom = os.path.join(HERE, "..", "rom-local", "Daikoukai Jidai II (Japan).md")
    rom_zip = os.path.join(OUT, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(rom, os.path.basename(rom))

    player = Player(rom_zip)
    try:
        marks = [30, 120, 300, 600, 900, 1200]
        done = 0
        for mark in marks:
            player.run(mark - done)
            done = mark
            player.snapshot(os.path.join(OUT, f"f{mark:04d}.png"))
            print("captured", mark)
        player.run(30, "start")
        player.run(120)
        player.snapshot(os.path.join(OUT, "start_0150.png"))
        player.run(240)
        player.snapshot(os.path.join(OUT, "start_0390.png"))
        print("frames", player.frames)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
