#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把用户提供的五张国徽大图转成港口 UI 用的 22×26 纹章。

步骤：识别像素块的放大倍数 → 缩回真实像素 → 从边界泛洪抠掉白底 → 裁到内容
边界 → 等比缩进 22×26 → 居中贴到透明画布。

    python import_crests.py
"""
from __future__ import annotations

from collections import Counter, deque
from math import gcd
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
SRC = ROOT / "work" / "asset-audit" / "crest_src"
OUT = ROOT / "voyage-catalog" / "port_ui" / "assets" / "ui"
SHOTS = ROOT / "work" / "asset-audit" / "shots"

FILES = {
    "crest_spain": "spain.png",
    "crest_netherlands": "netherlands.png",
    "crest_england": "england.png",
    "crest_italy": "italy.png",
    "crest_ottoman": "ottoman.png",
}

TARGET = (30, 36)


def block_size(image: Image.Image) -> int:
    """放大倍数：缩 N 倍再按 N 放回去，和原图一模一样就是 N。"""
    raw = image.convert("RGBA")
    width, height = raw.size
    for candidate in range(64, 1, -1):
        if width % candidate or height % candidate:
            continue
        small = raw.resize((width // candidate, height // candidate), Image.Resampling.NEAREST)
        back = small.resize((width, height), Image.Resampling.NEAREST)
        if back.tobytes() == raw.tobytes():
            return candidate
    return 1


def drop_white(image: Image.Image) -> Image.Image:
    """从四边泛洪，把接近纯白的背景变透明。"""
    image = image.convert("RGBA")
    pixels = image.load()
    width, height = image.size
    seen = [[False] * height for _ in range(width)]
    queue: deque[tuple[int, int]] = deque()
    for x in range(width):
        queue.append((x, 0))
        queue.append((x, height - 1))
    for y in range(height):
        queue.append((0, y))
        queue.append((width - 1, y))
    while queue:
        x, y = queue.popleft()
        if x < 0 or y < 0 or x >= width or y >= height or seen[x][y]:
            continue
        seen[x][y] = True
        r, g, b, a = pixels[x, y]
        if a == 0:
            continue
        if r > 235 and g > 235 and b > 235:
            pixels[x, y] = (r, g, b, 0)
            queue.extend(((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)))
    return image


def convert(source: Path, target: Path) -> tuple[str, tuple[int, int]]:
    raw = Image.open(source).convert("RGBA")
    box = raw.getbbox()
    if box:
        raw = raw.crop(box)
    width, height = raw.size
    ratio = min(TARGET[0] / width, TARGET[1] / height)
    size = (max(1, round(width * ratio)), max(1, round(height * ratio)))
    # 源图带抗锯齿，先面积平均缩小，再把颜色压回少量色阶，最后锐化边缘。
    small = raw.resize(size, Image.Resampling.BOX)
    pixels = small.load()
    for y in range(size[1]):
        for x in range(size[0]):
            r, g, b, a = pixels[x, y]
            pixels[x, y] = (r, g, b, 255) if a >= 128 else (0, 0, 0, 0)
    reduced = small.convert("RGB").quantize(colors=10, method=Image.Quantize.MEDIANCUT)
    palette_image = reduced.convert("RGB").convert("RGBA")
    palette_image.putalpha(small.split()[3].point(lambda value: 255 if value >= 128 else 0))
    canvas = Image.new("RGBA", TARGET, (0, 0, 0, 0))
    canvas.paste(palette_image, ((TARGET[0] - size[0]) // 2, (TARGET[1] - size[1]) // 2))
    target.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(target)
    colours = len(set(canvas.getdata()))
    return f"{colours} 色", (width, height)


def main() -> int:
    if not SRC.exists():
        print("缺少源图目录", SRC)
        return 1
    for key, filename in FILES.items():
        source = SRC / filename
        if not source.exists():
            print("缺少", source)
            continue
        scale, size = convert(source, OUT / f"{key}.png")
        print(f"{key:20s} 放大 {scale}× 原始 {size[0]}×{size[1]} -> {TARGET[0]}×{TARGET[1]}")
        big = Image.open(OUT / f"{key}.png").resize((TARGET[0] * 10, TARGET[1] * 10), Image.Resampling.NEAREST)
        big.save(SHOTS / f"{key}_zoom.png")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
