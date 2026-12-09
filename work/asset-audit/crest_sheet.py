#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把六国纹章拼成一张对照图（含中文标签），用于肉眼检查。

    python crest_sheet.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent.parent
UI = ROOT / "voyage-catalog" / "port_ui" / "assets" / "ui"
OUT = ROOT / "work" / "asset-audit" / "shots" / "crest_sheet.png"

ORDER = [
    ("crest_portugal", "葡萄牙", "UI 原带"),
    ("crest_spain", "西班牙", "卡斯蒂利亚·莱昂"),
    ("crest_ottoman", "奥斯曼", "花押 tughra"),
    ("crest_england", "英格兰", "法兰西·英格兰"),
    ("crest_italy", "意大利", "圣马可飞狮"),
    ("crest_netherlands", "荷兰", "金地红狮"),
]

FONTS = [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\simhei.ttf", r"C:\Windows\Fonts\simsun.ttc"]


def load_font(size: int) -> ImageFont.FreeTypeFont:
    for path in FONTS:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def main() -> int:
    scale = 5
    crest_w, crest_h = 30 * 5, 36 * 5
    cell_w, cell_h = 180, 250
    sheet = Image.new("RGB", (cell_w * 3, cell_h * 2), (34, 29, 22))
    draw = ImageDraw.Draw(sheet)
    title_font = load_font(20)
    body_font = load_font(15)
    for index, (key, name, note) in enumerate(ORDER):
        crest = Image.open(UI / f"{key}.png").convert("RGBA")
        big = crest.resize((crest_w, crest_h), Image.Resampling.NEAREST)
        col, row = index % 3, index // 3
        x = col * cell_w + (cell_w - crest_w) // 2
        y = row * cell_h + 18
        sheet.paste(big, (x, y), big)
        draw.text((col * cell_w + 18, y + crest_h + 10), name, font=title_font, fill=(240, 226, 190))
        draw.text((col * cell_w + 18, y + crest_h + 38), note, font=body_font, fill=(178, 166, 138))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(OUT)
    print("wrote", OUT, sheet.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
