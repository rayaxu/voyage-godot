#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把指定场景与指定消息区间并排打印，便于逐页对齐。

    python align_scene.py --scenes seville,bacchus --from 87 --to 169
"""
from __future__ import annotations

import argparse
import io
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
CATALOG = ROOT / "voyage-catalog" / "data"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--captain", default="otto")
    ap.add_argument("--scenes", default="seville,bacchus")
    ap.add_argument("--from", dest="start", type=int, default=87)
    ap.add_argument("--to", dest="end", type=int, default=169)
    ap.add_argument("--out", default="")
    args = ap.parse_args()

    table = json.loads((CATALOG / f"{args.captain}_dialogue.json").read_text(encoding="utf-8"))
    scenes = json.loads((CATALOG / "story_zh.json").read_text(encoding="utf-8"))["captains"][args.captain]["lines"]
    buf = io.StringIO()
    for name in args.scenes.split(","):
        name = name.strip()
        rows = table.get(name, [])
        buf.write(f"--- {name} ({len(rows)} 页) ---\n")
        for index, text in enumerate(rows):
            buf.write(f"  [{index:2d}] {text[:110]}\n")
    buf.write(f"\n--- story_zh {args.captain} {args.start:04d}-{args.end:04d} ---\n")
    for row in scenes[args.start:args.end + 1]:
        buf.write(f"{row['id']} {row['speaker']}\t{row['text'][:110]}\n")
    out = Path(args.out) if args.out else ROOT / "work" / "asset-audit" / "shots" / "align_dump.txt"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(buf.getvalue(), encoding="utf-8")
    print("wrote", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
