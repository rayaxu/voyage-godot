#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Brute-force advance the JP ROM with the confirm button and keep every frame
that differs from the previous one.

Why this works: on this ROM C confirms (NEW GAME, portrait select) and also
advances a dialogue page, so a steady C cadence walks the opening by itself.
Pages stay on screen for the whole gap, so each one is captured exactly once.

    python auto_advance.py --presses 200 --out auto_pages
"""
from __future__ import annotations

import argparse
import hashlib
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=os.path.join(HERE, "..", "rom-local",
                                                  "Daikoukai Jidai II (Japan).md"))
    ap.add_argument("--out", default=os.path.join(HERE, "auto_pages"))
    ap.add_argument("--presses", type=int, default=200)
    ap.add_argument("--press-frames", type=int, default=6)
    ap.add_argument("--gap", type=int, default=30)
    ap.add_argument("--button", default="md_c")
    args = ap.parse_args()

    from play import Player

    os.makedirs(args.out, exist_ok=True)
    rom_zip = os.path.join(args.out, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)
    seen: dict[str, int] = {}
    saved = 0
    try:
        player.run(1300)
        for step in range(args.presses):
            player.run(args.press_frames, args.button)
            player.run(args.gap)
            path = os.path.join(args.out, f"a{step:03d}_f{player.frames:05d}.png")
            player.snapshot(path)
            digest = hashlib.md5(open(path, "rb").read()).hexdigest()
            if digest in seen:
                os.remove(path)
                continue
            seen[digest] = step
            saved += 1
            print(f"{step:3d} f{player.frames:5d} {os.path.basename(path)}")
        print("distinct", saved)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
