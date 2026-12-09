#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Check that the profile prompt 「名前を変えますか？」 can be answered いいえ,
which skips the name-entry grid entirely.

Reaches the prompt (page 2 of the opening), presses RIGHT then C, then walks on
with C and reports every distinct page.

    python prompt_probe.py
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

OUT = os.path.join(HERE, "prompt_probe")


def corner_parchment(img) -> float:
    width, height = img.size
    pixels = img.load()
    hits = 0
    sampled = 0
    for y in range(int(height * 0.74), int(height * 0.98), 2):
        for x in range(int(width * 0.68), int(width * 0.99), 2):
            r, g, b = pixels[x, y][:3]
            sampled += 1
            if r > 230 and g > 220 and 140 < b < 220 and r > b + 40:
                hits += 1
    return hits / max(sampled, 1)


def main() -> int:
    from play import Player

    os.makedirs(OUT, exist_ok=True)
    rom = os.path.join(HERE, "..", "rom-local", "Daikoukai Jidai II (Japan).md")
    rom_zip = os.path.join(OUT, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(rom, os.path.basename(rom))

    player = Player(rom_zip)

    def grab(tag: str) -> float:
        player.capture = True
        player.run(1)
        player.capture = False
        img = player.screen
        sample = features(img)
        corner = corner_parchment(img)
        player.snapshot(os.path.join(OUT, f"{tag}_f{player.frames:05d}.png"))
        print(f"{tag:10s} f{player.frames:6d} {classify(sample):9s} "
              f"parch={sample['parchment']:.3f} corner={corner:.3f}")
        return corner

    try:
        player.run(1300)
        seen: set[str] = set()
        pages = 0
        prompt_frame = None
        for step in range(120):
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
                print(f"page {pages} at f{player.frames} corner={corner_parchment(img):.3f}")
                if corner_parchment(img) > 0.25:
                    prompt_frame = player.frames
                    break
            button = "md_c" if kind in ("dialogue", "menu", "select") else "start"
            player.run(6, button)
        print("prompt at", prompt_frame)
        grab("00_prompt")
        player.run(8, "right")
        player.run(30)
        grab("01_right")
        player.run(8, "md_c")
        player.run(60)
        grab("02_confirm")
        for index in range(10):
            player.run(8, "md_c")
            player.run(50)
            grab(f"step{index + 1}")
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
