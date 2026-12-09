#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Add the 98 original discoveries to the in-game catalogue.

The catalogue (data/expansion.json) already has a `discoveries` category with a
few entries; this appends one record per original village discovery, keyed by
its MD id, quoting the Japanese name read out of the ROM. Descriptions stay
factual: id, Japanese name, what it is used for. No invented history.

    python add_discovery_catalog.py
"""
from __future__ import annotations

import io
import json
import os
import shutil

PROJ = r"D:\ai\voyage-godot\voyage-catalog"
TARGET = os.path.join(PROJ, "data", "expansion.json")
SOURCE_ID = "md_manual"


def main() -> int:
    data = json.load(io.open(TARGET, encoding="utf-8"))
    villages = json.load(io.open(os.path.join(PROJ, "data", "adventure_villages.json"), encoding="utf-8"))
    ja = {int(k): v for k, v in
          json.load(io.open(os.path.join(PROJ, "data", "discovery_names_ja.json"), encoding="utf-8"))["discoveries"].items()}

    records = data["entries"]["discoveries"]
    existing = {r["id"] for r in records}
    added = 0
    for row in villages:
        rid = "md_disc_%d" % int(row["id"])
        if rid in existing:
            continue
        name_ja = str(ja.get(int(row["id"]), {}).get("name_ja", ""))
        parts = ["MD 日版发现物表编号 %d。" % int(row["id"])]
        if name_ja:
            parts.append("日文原名「%s」。" % name_ja)
        else:
            parts.append("日文原名未定位。")
        parts.append("在村落探索获得，向收藏家报告可得冒险声望。")
        records.append({
            "id": rid,
            "name": row["finding"],
            "origin": "MD 日版（CRC32 E040F0DA）发现物表",
            "description": "".join(parts),
            "sources": [SOURCE_ID],
        })
        added += 1

    shutil.copy2(TARGET, TARGET + ".bak")
    json.dump(data, io.open(TARGET, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"discoveries: {len(records)} (added {added})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
