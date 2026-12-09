#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Draw the five non-Portuguese port crests in the same 22x26 shield style.

Only `crest_portugal.png` shipped with the port UI, so the other nations are drawn
here in the Mega Drive palette (warm ink outline + gold rim) rather than extracted
from the ROM.

    python make_crests.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "voyage-catalog" / "port_ui" / "assets" / "ui"
SHOTS = ROOT / "work" / "asset-audit" / "shots"

W, H = 22, 26
INK = (38, 26, 18, 255)
GOLD = (217, 178, 95, 255)
GOLD_HI = (242, 220, 155, 255)
PAPER = (248, 243, 226, 255)

SHIELD_POINTS = [(1, 5), (20, 5), (20, 14), (11, 24), (1, 14)]


def shield_mask() -> Image.Image:
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon(SHIELD_POINTS, fill=255)
    return mask


def paint(design: str) -> Image.Image:
    body = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(body)
    if design == "spain":
        draw.rectangle([0, 0, W, H], fill=(196, 60, 48, 255))
        for y in range(5, 25, 4):
            draw.rectangle([2, y, 19, y + 1], fill=(232, 196, 84, 255))
        draw.rectangle([2, 11, 9, 17], fill=(232, 196, 84, 255))
        draw.rectangle([12, 11, 19, 17], fill=(196, 60, 48, 255))
    elif design == "england":
        draw.rectangle([0, 0, W, H], fill=PAPER)
        draw.rectangle([9, 4, 12, 25], fill=(186, 46, 40, 255))
        draw.rectangle([1, 12, 20, 15], fill=(186, 46, 40, 255))
    elif design == "italy":
        draw.rectangle([1, 4, 7, 25], fill=(44, 122, 74, 255))
        draw.rectangle([8, 4, 13, 25], fill=PAPER)
        draw.rectangle([14, 4, 20, 25], fill=(186, 46, 40, 255))
    elif design == "netherlands":
        draw.rectangle([1, 4, 20, 11], fill=(186, 46, 40, 255))
        draw.rectangle([1, 12, 20, 17], fill=PAPER)
        draw.rectangle([1, 18, 20, 25], fill=(56, 78, 160, 255))
    elif design == "ottoman":
        draw.rectangle([0, 0, W, H], fill=(44, 122, 74, 255))
        draw.ellipse([4, 8, 15, 19], fill=PAPER)
        draw.ellipse([7, 8, 18, 19], fill=(44, 122, 74, 255))
        draw.polygon([(16, 11), (17, 13), (19, 13), (17, 15), (18, 17),
                      (16, 16), (14, 17), (15, 15), (13, 13), (15, 13)], fill=GOLD_HI)

    body.putalpha(shield_mask())
    # 金边 + 墨线轮廓
    rim = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(rim).line(SHIELD_POINTS + [SHIELD_POINTS[0]], fill=GOLD, width=1)
    edge = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(edge).line([(x, y - 1) for x, y in SHIELD_POINTS] + [(SHIELD_POINTS[0][0], SHIELD_POINTS[0][1] - 1)],
                              fill=INK, width=1)
    result = Image.alpha_composite(edge, body)
    result = Image.alpha_composite(result, rim)
    # 王冠
    draw = ImageDraw.Draw(result)
    draw.rectangle([6, 1, 15, 3], fill=GOLD)
    draw.rectangle([6, 3, 15, 4], fill=INK)
    for x in (7, 10, 13):
        draw.point((x, 0), fill=GOLD_HI)
    return result


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    SHOTS.mkdir(parents=True, exist_ok=True)
    for name, design in {
        "crest_spain": "spain",
        "crest_england": "england",
        "crest_italy": "italy",
        "crest_netherlands": "netherlands",
        "crest_ottoman": "ottoman",
    }.items():
        image = paint(design)
        image.save(OUT / f"{name}.png")
        image.resize((W * 8, H * 8), Image.Resampling.NEAREST).save(SHOTS / f"{name}_zoom.png")
        print("wrote", name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
