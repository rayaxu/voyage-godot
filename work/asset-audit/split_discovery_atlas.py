#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Split the discovery icon atlas into one file per discovery.

The atlas art/village_findings.png is a 10x10 grid of 32x32 cells, cell index =
discovery id - 130. Ids are now pinned to the ROM name tables (see
work/rom-reference/map_discoveries.py), so each cell can be named by id and by
the Japanese name read out of the ROM.

    python split_discovery_atlas.py
"""
from __future__ import annotations

import io
import json
import os

from PIL import Image

PROJ = r"D:\ai\voyage-godot\voyage-catalog"
ATLAS = os.path.join(PROJ, "art", "village_findings.png")
OUT_DIR = os.path.join(PROJ, "art", "discoveries")
FIRST_ID = 130
COLS = 10
CELL = 32


def main() -> int:
    atlas = Image.open(ATLAS).convert("RGBA")
    villages = json.load(io.open(os.path.join(PROJ, "data", "adventure_villages.json"), encoding="utf-8"))
    names = {int(row["id"]): row["finding"] for row in villages}
    ja_path = os.path.join(PROJ, "data", "discovery_names_ja.json")
    ja = {}
    if os.path.exists(ja_path):
        ja = {int(k): v.get("name_ja", "") for k, v in
              json.load(io.open(ja_path, encoding="utf-8"))["discoveries"].items()}

    os.makedirs(OUT_DIR, exist_ok=True)
    written = 0
    for discovery_id in sorted(names):
        index = discovery_id - FIRST_ID
        x = (index % COLS) * CELL
        y = (index // COLS) * CELL
        cell = atlas.crop((x, y, x + CELL, y + CELL))
        if cell.getbbox() is None:
            continue
        # keep native 32x32; callers scale with NEAREST where they need it
        cell.save(os.path.join(OUT_DIR, "%d.png" % discovery_id))
        written += 1

    index_rows = []
    for discovery_id in sorted(names):
        path = os.path.join(OUT_DIR, "%d.png" % discovery_id)
        if not os.path.exists(path):
            continue
        index_rows.append({
            "id": discovery_id,
            "name": names[discovery_id],
            "name_ja": ja.get(discovery_id, ""),
            "file": "art/discoveries/%d.png" % discovery_id,
        })
    json.dump({"count": len(index_rows), "note": "由 320x320 图集按 id-130 切分，保持原版 32x32；显示端按需放大",
               "items": index_rows},
              io.open(os.path.join(PROJ, "data", "discovery_icons.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

    print(f"cells written: {written}")
    print(f"ids: {min(names)}..{max(names)}")
    print("->", OUT_DIR)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
