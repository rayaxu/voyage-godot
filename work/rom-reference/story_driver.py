#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Self-driving capture of the JP ROM's dialogue pages.

The ROM cycles through attract screens that need START, while menus and
dialogue advance with C. Instead of hard-coding frame counts, each step grabs
the frame, classifies it, and presses the button that state actually wants:

    parchment box      -> dialogue page   (save once the text stops typing, press C)
    brown background   -> character select (press C)
    green menu text    -> title menu      (press C)
    anything else      -> attract screen  (press START)

A page is only saved after two consecutive identical frames, so the typewriter
animation does not fill the atlas with half-drawn pages.

    python story_driver.py --max-steps 600 --out story_pages
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)


def features(img) -> dict[str, float]:
    width, height = img.size
    pixels = img.load()
    parchment = green = brown = blue_logo = 0
    sampled = 0
    for y in range(0, height, 2):
        for x in range(0, width, 2):
            r, g, b = pixels[x, y][:3]
            sampled += 1
            if r > 230 and g > 220 and 140 < b < 220 and r > b + 40:
                parchment += 1
            elif g > 140 and r < 150 and b < 150:
                green += 1
            elif 110 < r < 205 and 60 < g < 145 and 20 < b < 100 and r > g > b:
                brown += 1
            elif b > 140 and b > r + 60 and g < 160:
                blue_logo += 1
    sampled = max(sampled, 1)
    return {
        "parchment": parchment / sampled,
        "green": green / sampled,
        "brown": brown / sampled,
        "blue": blue_logo / sampled,
    }


def classify(sample: dict[str, float]) -> str:
    if sample["parchment"] > 0.08:
        return "dialogue"
    if sample["brown"] > 0.35:
        return "select"
    if sample["green"] > 0.004 and sample["blue"] < 0.02:
        return "menu"
    if sample["blue"] > 0.02:
        return "attract"
    return "blank"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=os.path.join(HERE, "..", "rom-local",
                                                  "Daikoukai Jidai II (Japan).md"))
    ap.add_argument("--out", default=os.path.join(HERE, "story_pages"))
    ap.add_argument("--max-steps", type=int, default=600)
    ap.add_argument("--frames", type=int, default=14)
    ap.add_argument("--scale", type=int, default=4)
    ap.add_argument("--button", default="md_c")
    args = ap.parse_args()

    from play import Player
    from PIL import Image

    os.makedirs(args.out, exist_ok=True)
    rom_zip = os.path.join(args.out, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)
    seen: dict[str, int] = {}
    saved = 0
    last_digest = ""
    stable = 0
    current_saved = False
    stuck = 0
    log: list[dict] = []
    kind_counts: dict[str, int] = {}
    try:
        for step in range(args.max_steps):
            player.run(args.frames)
            player.capture = True
            player.run(1)
            player.capture = False
            img = player.screen
            if img is None:
                continue
            kind = classify(features(img))
            kind_counts[kind] = kind_counts.get(kind, 0) + 1
            digest = hashlib.md5(img.tobytes()).hexdigest()
            button = "start"
            if kind == "dialogue":
                stable = stable + 1 if digest == last_digest else 0
                stuck = stuck + 1 if digest == last_digest else 0
                if stable >= 1 and not current_saved and digest not in seen:
                    seen[digest] = step
                    saved += 1
                    current_saved = True
                    name = f"p{saved:03d}_f{player.frames:05d}.png"
                    big = img.resize((img.width * args.scale, img.height * args.scale),
                                     Image.Resampling.NEAREST)
                    big.save(os.path.join(args.out, name))
                    print(f"{step:4d} f{player.frames:6d} page {saved:3d} {name}")
                if stable >= 1:
                    button = args.button
                    current_saved = False
            elif kind in ("menu", "select"):
                button = args.button
                current_saved = False
                stuck = 0
            else:
                current_saved = False
                stuck = 0
            last_digest = digest
            if stuck >= 4:
                # A page that never advances: the captain's name entry.
                print(f"{step:4d} f{player.frames:6d} name screen -> type and confirm")
                player.run(90)
                for _ in range(5):
                    player.run(10, "down")
                    player.run(30)
                player.run(10, "md_c")
                player.run(60)
                for _ in range(5):
                    player.run(10, "down")
                    player.run(30)
                player.run(10, "md_c")
                player.run(90)
                stuck = 0
                continue
            log.append({"step": step, "frame": player.frames, "kind": kind,
                        "button": button, "digest": digest[:12]})
            player.run(6, button)
        with open(os.path.join(args.out, "driver_log.json"), "w", encoding="utf-8") as handle:
            json.dump(log, handle, ensure_ascii=False, indent=1)
        print("pages saved", saved, kind_counts, "frames", player.frames)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
