#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Reach the name-entry screen the same way story_driver.py does, then try one
input at a time until the screen is left, capturing every attempt.

    python name_probe2.py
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

OUT = os.path.join(HERE, "name_probe2")


def main() -> int:
    from play import Player

    os.makedirs(OUT, exist_ok=True)
    rom = os.path.join(HERE, "..", "rom-local", "Daikoukai Jidai II (Japan).md")
    rom_zip = os.path.join(OUT, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(rom, os.path.basename(rom))

    player = Player(rom_zip)

    def grab(tag: str) -> tuple[str, dict]:
        player.capture = True
        player.run(1)
        player.capture = False
        img = player.screen
        digest = hashlib.md5(img.tobytes()).hexdigest()
        sample = features(img)
        player.snapshot(os.path.join(OUT, f"{tag}_f{player.frames:05d}.png"))
        print(f"{tag:14s} f{player.frames:6d} {classify(sample):9s} "
              f"parch={sample['parchment']:.3f} md5={digest[:10]}")
        return digest, sample

    try:
        player.run(1300)
        seen: set[str] = set()
        pages = 0
        for step in range(200):
            player.run(14)
            digest, sample = grab("scan") if False else (None, None)
            player.capture = True
            player.run(1)
            player.capture = False
            img = player.screen
            kind = classify(features(img))
            page_digest = hashlib.md5(img.tobytes()).hexdigest()
            if kind == "dialogue" and page_digest not in seen:
                seen.add(page_digest)
                pages += 1
                img.resize((img.width * 3, img.height * 3)).save(
                    os.path.join(OUT, f"page{pages:02d}_f{player.frames:05d}.png"))
                print(f"page {pages} at frame {player.frames}")
            if pages >= 3:
                break
            button = "md_c" if kind in ("dialogue", "menu", "select") else "start"
            player.run(6, button)
        print("reached name screen at", player.frames)
        grab("00_reached")

        attempts = [
            ("01_start", ["start"]),
            ("02_a", ["md_a"]),
            ("03_b", ["md_b"]),
            ("04_down_c", ["down", "md_c"]),
            ("05_start_c", ["start", "md_c"]),
            ("06_c_c", ["md_c", "md_c"]),
        ]
        for tag, buttons in attempts:
            for button in buttons:
                player.run(8, button)
                player.run(12)
            player.run(40)
            digest, sample = grab(tag)
            if sample["parchment"] < 0.02:
                print(tag, "left the screen")
                break
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
