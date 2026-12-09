#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Cut the townsfolk sprites out of an emulator capture and make them transparent.

The capture has the town terrain behind the sprite, so after cropping to 24x32
source pixels the border is flood-filled (stopping at the black outline) and
turned transparent. Right-facing is the mirrored left-facing sprite, as on the
Mega Drive.

    python crop_townsfolk.py
"""
from __future__ import annotations

from collections import deque
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent
CATALOG = ROOT.parent.parent / "voyage-catalog" / "art" / "actors"
PAGE = ROOT / "story_pages" / "p020_f06864.png"
OUTLINE = (32, 32, 32)

# (box in capture pixels, output name)
# 抓帧是 4 倍放大（256x224 画面 → 1024x896），所以 64x64 抓帧像素 = 16x16 源像素，
# 和主角 art/actors/*.png 同一尺寸——之前按 2 倍算成 24x32，才显得比主角大一圈。
CROPS = {
    "npc_town_down": (33, 606, 97, 670),
    "npc_town_left": (362, 544, 426, 608),
}


def cut(image: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    crop = image.crop(box).resize((16, 16), Image.Resampling.NEAREST).convert("RGBA")
    pixels = crop.load()
    width, height = crop.size
    seen = [[False] * height for _ in range(width)]
    queue: deque[tuple[int, int]] = deque()
    for x in range(width):
        for y in (0, height - 1):
            queue.append((x, y))
    for y in range(height):
        for x in (0, width - 1):
            queue.append((x, y))
    while queue:
        x, y = queue.popleft()
        if x < 0 or y < 0 or x >= width or y >= height or seen[x][y]:
            continue
        seen[x][y] = True
        r, g, b, a = pixels[x, y]
        if (r, g, b) == OUTLINE or a == 0:
            continue  # 黑描边是角色的一部分，也是背景的边界
        pixels[x, y] = (r, g, b, 0)
        queue.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return crop


def main() -> int:
    image = Image.open(PAGE).convert("RGB")
    for name, box in CROPS.items():
        sprite = cut(image, box)
        sprite.save(CATALOG / f"{name}.png")
        zoom = sprite.resize((16 * 12, 16 * 12), Image.Resampling.NEAREST)
        zoom.save(ROOT.parent.parent / "work" / "asset-audit" / "shots" / f"{name}_zoom.png")
        print("wrote", name)
    left = Image.open(CATALOG / "npc_town_left.png")
    left.transpose(Image.Transpose.FLIP_LEFT_RIGHT).save(CATALOG / "npc_town_right.png")
    Image.open(CATALOG / "npc_town_down.png").save(CATALOG / "npc_town_up.png")
    print("wrote mirrored right + placeholder up")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
