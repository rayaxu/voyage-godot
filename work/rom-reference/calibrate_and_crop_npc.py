#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Calibrate the emulator capture scale on the town map only, then crop townsfolk.

Whole-frame autocorrelation is fooled by the dialogue box and the black border, so
this measures the tile pitch by self-similarity on a strip of plain ground, and
only then crops every green-capped townsfolk at 16x16 source pixels.

    python calibrate_and_crop_npc.py --page story_pages/p020_f06864.png
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
CAP_COLOUR = (0, 170, 0)  # 百姓的绿帽
SHOTS = ROOT.parent.parent / "work" / "asset-audit" / "shots"


def game_area(array: np.ndarray) -> tuple[int, int, int, int]:
    """黑边之内、游戏画面所在的矩形。"""
    grey = array.sum(axis=2)
    cols = np.nonzero(grey.any(axis=0))[0]
    rows = np.nonzero(grey.any(axis=1))[0]
    return int(cols[0]), int(rows[0]), int(cols[-1]), int(rows[-1])


def best_pitch(block: np.ndarray, low: int = 12, high: int = 80) -> tuple[int, int]:
    """自相似性最强（差异最小）的位移，返回 (主周期, 次周期)。"""
    scores = []
    for shift in range(low, high):
        a = block[:, shift:].astype(np.int16)
        b = block[:, :-shift].astype(np.int16)
        scores.append((float(np.abs(a - b).mean()), shift))
    scores.sort()
    best = scores[0][1]
    second = next(shift for score, shift in scores if shift != best and shift % best != 0)
    return best, second


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--page", default="story_pages/p020_f06864.png")
    ap.add_argument("--out", default=str(SHOTS))
    args = ap.parse_args()

    image = Image.open(ROOT / args.page).convert("RGB")
    array = np.asarray(image)
    x0, y0, x1, y1 = game_area(array)
    print("game area:", (x0, y0, x1, y1), "size", (x1 - x0 + 1, y1 - y0 + 1))

    # 只取画面下半部的纯地面（对白框在上半部）
    strip = array[y0 + (y1 - y0) * 2 // 3:y1, x0:x1]
    pitch, alt = best_pitch(strip)
    print("tile pitch:", pitch, "alt:", alt, "-> scale", pitch / 16.0)

    scale = max(1, int(round(pitch / 16.0)))
    if scale * 16 != pitch:
        print("warning: pitch", pitch, "is not a multiple of 16")
    size = 16 * scale

    mask = np.all(array == np.array(CAP_COLOUR), axis=2)
    ys, xs = np.nonzero(mask)
    cells: dict[tuple[int, int], list[tuple[int, int]]] = {}
    for x, y in zip(xs.tolist(), ys.tolist()):
        cells.setdefault((x // 64, y // 64), []).append((x, y))
    print("cap pixel clusters:", len(cells))

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    written = 0
    for key, points in sorted(cells.items(), key=lambda kv: -len(kv[1])):
        if len(points) < 20:
            continue
        px = [p[0] for p in points]
        py = [p[1] for p in points]
        centre = (min(px) + max(px)) // 2
        top = min(py)
        box = (centre - size // 2, top, centre + size // 2, top + size)
        crop = image.crop(box)
        small = crop.resize((16, 16), Image.Resampling.NEAREST)
        zoom = small.resize((16 * 10, 16 * 10), Image.Resampling.NEAREST)
        zoom.save(out_dir / f"npc_candidate_{written}.png")
        small.save(out_dir / f"npc_candidate16_{written}.png")
        print(f"  ({box}) px={len(points)} -> npc_candidate16_{written}.png")
        written += 1
        if written >= 6:
            break
    print("wrote", written)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
