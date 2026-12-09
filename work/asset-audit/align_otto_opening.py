#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 Otto 开篇的 otto_dialogue.json 场景与 story_zh 消息编号并排打印，便于对齐。"""
from __future__ import annotations

import io
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
CATALOG = ROOT / "voyage-catalog" / "data"
OUT = ROOT / "work" / "asset-audit" / "shots" / "otto_align.txt"

SCENES = ["commission", "simpleton", "pier", "matthew", "matthew_win",
          "matthew_loss", "matthew_draw", "matthew_joins"]


def main() -> int:
    scenes = json.loads((CATALOG / "otto_dialogue.json").read_text(encoding="utf-8"))
    if "data" in scenes and isinstance(scenes["data"], dict):
        scenes = scenes["data"]
    lines = json.loads((CATALOG / "story_zh.json").read_text(encoding="utf-8"))["captains"]["otto"]["lines"]
    buf = io.StringIO()
    buf.write("=== otto_dialogue.json 开篇场景 ===\n")
    for name in SCENES:
        rows = scenes.get(name, [])
        buf.write(f"--- {name} ({len(rows)}) ---\n")
        for index, text in enumerate(rows):
            buf.write(f"  [{index:2d}] {text[:100]}\n")
    buf.write("\n=== story_zh otto 0000-0086 ===\n")
    for row in lines[:87]:
        buf.write(f"{row['id']} {row['speaker']}\t{row['text'][:100]}\n")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(buf.getvalue(), encoding="utf-8")
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
