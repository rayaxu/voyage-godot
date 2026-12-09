#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Record what the ROM shows over time, with no guesswork about timing.

Every --step frames the frame is captured, reduced to a brightness signature and
kept only if it is not a black/blank screen. Use the printed table to pick the
frames worth looking at, then reproduce them with play.py.

    python timeline_probe.py --until 3000 --start-every 300
"""
from __future__ import annotations

import argparse
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)


def signature(player) -> tuple[int, int]:
    from PIL import Image

    player.capture = True
    player.run(1)
    player.capture = False
    img: Image.Image = player.screen
    gray = img.convert("L")
    histogram = gray.histogram()
    total = sum(histogram)
    mean = sum(i * count for i, count in enumerate(histogram)) / max(total, 1)
    lit = sum(histogram[40:])
    return int(mean), lit


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=os.path.join(HERE, "..", "rom-local",
                                                  "Daikoukai Jidai II (Japan).md"))
    ap.add_argument("--out", default=os.path.join(HERE, "timeline"))
    ap.add_argument("--until", type=int, default=3000)
    ap.add_argument("--step", type=int, default=20)
    ap.add_argument("--start-every", type=int, default=300)
    ap.add_argument("--first-start", type=int, default=1300)
    args = ap.parse_args()

    from play import Player

    os.makedirs(args.out, exist_ok=True)
    rom_zip = os.path.join(args.out, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)
    next_start = args.first_start
    try:
        frame = 0
        while frame < args.until:
            if frame >= next_start and args.start_every > 0:
                player.run(8, "start")
                player.run(2)
                frame += 10
                next_start += args.start_every
                print(f"--- START pressed at {frame} ---")
                continue
            player.run(args.step)
            frame += args.step
            mean, lit = signature(player)
            if lit > 500:
                path = os.path.join(args.out, f"f{frame:05d}.png")
                player.snapshot(path)
                print(f"{frame:5d} mean={mean:3d} lit={lit:6d}")
            else:
                print(f"{frame:5d} mean={mean:3d} lit={lit:6d} (blank)")
        print("frames", player.frames)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
