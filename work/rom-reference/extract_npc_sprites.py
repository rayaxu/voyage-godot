#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Calibrate the emulator capture scale and pull the townsfolk sprites out.

The captures are the Mega Drive output upscaled by an integer factor, so the
16-pixel town tile grid appears as a strong period. Find that period, then crop
every green-capped townsfolk at 16x16 source pixels.

    python extract_npc_sprites.py --pages story_pages
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
CAP = (0, 170, 0)          # 百姓的绿帽，全画面只有几十到几百像素
SKIN = (238, 206, 139)
GREY = (205, 206, 205)


def dominant_period(image: np.ndarray, axis: int) -> int:
    """自相关找地砖周期（单位：抓帧像素）。"""
    grey = image.astype(np.int16).sum(axis=2)
    diff = np.abs(np.diff(grey, axis=axis)).mean(axis=1 - axis)
    diff = diff - diff.mean()
    corr = np.correlate(diff, diff, mode="full")[len(diff) - 1:]
    best = 0
    best_score = -1.0
    for period in range(16, 64):
        score = float(corr[period])
        if score > best_score:
            best_score = score
            best = period
    return best


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--page", default="story_pages/p020_f06864.png")
    ap.add_argument("--out", default=str(ROOT.parent.parent / "work" / "asset-audit" / "shots"))
    args = ap.parse_args()

    image = Image.open(ROOT / args.page).convert("RGB")
    array = np.asarray(image)
    period_x = dominant_period(array, axis=1)
    period_y = dominant_period(array, axis=0)
    print("tile period: x=%d y=%d capture pixels" % (period_x, period_y))

    scale = max(1, int(round(period_x / 16.0)))
    print("=> capture scale ~%dx (16 source px = %d capture px)" % (scale, scale * 16))

    # 绿帽像素聚成簇
    mask = np.all(array == np.array(CAP), axis=2)
    ys, xs = np.nonzero(mask)
    print("cap pixels:", len(xs))
    if len(xs) == 0:
        return 1

    # 简易聚类：按 64 像素网格分组后合并相邻组
    cells: dict[tuple[int, int], list[tuple[int, int]]] = {}
    for x, y in zip(xs.tolist(), ys.tolist()):
        cells.setdefault((x // 64, y // 64), []).append((x, y))

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    found = 0
    size = 16 * scale
    for key, points in sorted(cells.items(), key=lambda kv: -len(kv[1])):
        if len(points) < 12:
            continue
        px = [p[0] for p in points]
        py = [p[1] for p in points]
        left, right = min(px), max(px)
        top = min(py)
        # 帽子在头顶：以帽子上沿为基准往下取 16 源像素，左右居中
        centre = (left + right) // 2
        x0 = centre - size // 2
        y0 = top
        crop = image.crop((x0, y0, x0 + size, y0 + size))
        small = crop.resize((16, 16), Image.Resampling.NEAREST)
        big = small.resize((16 * 8, 16 * 8), Image.Resampling.NEAREST)
        path = out_dir / f"probe_townfolk_{found}.png"
        big.save(path)
        small.save(out_dir / f"probe_townfolk16_{found}.png")
        found += 1
        print(f"  cluster ({left},{top}) size={len(points)} -> {path.name}")
        if found >= 6:
            break
    print("wrote", found, "candidates")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
