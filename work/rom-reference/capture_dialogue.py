#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Walk the JP ROM from power-on into a scenario and capture every dialogue
page that a START press produces.

The title/menu timing comes from timeline_probe.py: START at 1300 and 1600
lands on the title menu, START at 1900 picks NEW GAME, and from there each
START advances one text page.

    python capture_dialogue.py --presses 60 --out dialogue_pages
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
    ap.add_argument("--out", default=os.path.join(HERE, "dialogue_pages"))
    ap.add_argument("--presses", type=int, default=60)
    ap.add_argument("--wait", type=int, default=45)
    ap.add_argument("--menu-wait", type=int, default=200)
    ap.add_argument("--confirm", default="md_a")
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
        for mark in (1300, 1600, 1900):
            player.run(8, "start")
            player.run(args.menu_wait)
            print("menu step at", player.frames)
        player.run(6, args.confirm)
        player.run(60)
        player.snapshot(os.path.join(args.out, "confirm.png"))
        print("confirmed at", player.frames)
        for step in range(args.presses):
            player.run(6, "start")
            player.run(args.wait)
            path = os.path.join(args.out, f"page_{step:03d}_f{player.frames:05d}.png")
            player.snapshot(path)
            digest = hashlib.md5(open(path, "rb").read()).hexdigest()
            if digest in seen:
                os.remove(path)
                print(f"{step:3d} f{player.frames:5d} duplicate of {seen[digest]}")
                continue
            seen[digest] = step
            saved += 1
            print(f"{step:3d} f{player.frames:5d} saved {os.path.basename(path)}")
        print("distinct frames", saved)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
