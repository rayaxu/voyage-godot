#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""生成 data/story_stages.json：解析「MD JP / scenario X / msg AAAA–BBBB / 段名」表。

源表: work/rom-reference/md_text/story_ranges.txt（62 行，2026-12-10 版）
- 段名带「〔粗分〕」的是粗分主题，切点未逐条核成事件边界 → JSON 里 coarse=true 并保留原标记；
- 奥托 0000–0086 是逐条核过的事件段 → coarse=false；
- 触发顺序（order）一律留空，表只描述文本存放顺序。
校验：每个 scenario 的区间必须首尾相接、无空号、无重叠、总数等于剧本行数。

    python build_story_stages.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
MD = ROOT.parent / "rom-reference" / "md_text"
RANGES = MD / "story_ranges.txt"
STORY = ROOT.parent.parent / "voyage-catalog" / "data" / "story_zh.json"
OUT = ROOT.parent.parent / "voyage-catalog" / "data" / "story_stages.json"

CAPTAINS = {0: "joao", 1: "catalina", 2: "otto", 3: "ernst", 4: "pietro", 5: "ali", 128: "guild"}
COARSE_MARK = "〔粗分〕"
LINE = re.compile(r"^MD JP / scenario (\d+) / msg (\d{4})[–-](\d{4}) / (.+)$")


def main() -> int:
    if not RANGES.exists():
        print("missing", RANGES)
        return 1
    story = json.loads(STORY.read_text(encoding="utf-8"))
    counts = {name: data["count"] for name, data in story["captains"].items()}

    stages: dict[str, list[dict]] = {}
    problems = 0
    for raw in RANGES.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line:
            continue
        match = LINE.match(line)
        if not match:
            print("!! 无法解析:", line[:60])
            problems += 1
            continue
        scenario, start, end, title = int(match.group(1)), int(match.group(2)), int(match.group(3)), match.group(4).strip()
        captain = CAPTAINS.get(scenario)
        if captain is None:
            print("!! 未知 scenario", scenario)
            problems += 1
            continue
        stages.setdefault(captain, []).append({
            "from": start,
            "to": end,
            "title": title,
            "coarse": title.startswith(COARSE_MARK),
            "order": None,
        })

    # 连续性 / 覆盖率校验
    for captain, rows in stages.items():
        rows.sort(key=lambda r: r["from"])
        expected = 0
        for row in rows:
            if row["from"] != expected:
                kind = "空号" if row["from"] > expected else "重叠"
                print(f"!! {captain} {row['from']:04d} 处{kind}（应为 {expected:04d}）")
                problems += 1
            expected = row["to"] + 1
        if expected != counts.get(captain, -1):
            print(f"!! {captain} 覆盖到 {expected}，剧本有 {counts.get(captain)} 条")
            problems += 1
        coarse = sum(1 for r in rows if r["coarse"])
        print(f"{captain:9s} {len(rows):2d} 段（粗分 {coarse:2d} / 细分 {len(rows) - coarse:2d}）覆盖 0000-{expected - 1:04d}")

    total_rows = sum(len(v) for v in stages.values())
    payload = {
        "version": 2,
        "note": "行号 = dialogue 数组里从 0 开始的十进制消息编号，区间含两端。"
                "coarse=true 的段名是粗分主题，切点未逐条核成事件边界；"
                "order 一律为 null —— 本表只描述文本存放顺序，不是触发顺序。"
                "仅对应 MD 日版；意志之路需另行对照。",
        "scenarios": [
            {"id": "guild", "scenario": 128, "array_index": 0, "messages": "0000-0234", "title": "共通事件"},
            {"id": "joao", "scenario": 0, "array_index": 1, "messages": "0000-1178", "title": "约翰·法雷尔"},
            {"id": "catalina", "scenario": 1, "array_index": 2, "messages": "0000-0947", "title": "卡特琳娜·艾兰茨"},
            {"id": "otto", "scenario": 2, "array_index": 3, "messages": "0000-0538", "title": "奥托·斯宾诺拉"},
            {"id": "ernst", "scenario": 3, "array_index": 4, "messages": "0000-0249", "title": "恩斯特·洛佩斯"},
            {"id": "pietro", "scenario": 4, "array_index": 5, "messages": "0000-0336", "title": "皮耶特罗·康迪"},
            {"id": "ali", "scenario": 5, "array_index": 6, "messages": "0000-0962", "title": "阿里·维赞"},
        ],
        "stages": stages,
    }
    OUT.write_text(json.dumps(payload, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"wrote {OUT}  {OUT.stat().st_size} B, {total_rows} 段, 问题 {problems}")
    return 0 if problems == 0 else 2


if __name__ == "__main__":
    raise SystemExit(main())
