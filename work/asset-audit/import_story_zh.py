#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 translate_zh/ 回灌成 Godot 能直接读的 data/story_zh.json。

- 日文原稿在 translate/，中文译稿在 translate_zh/，两边行号一一对应；
- otto.txt / catalina.txt 的文件名与真实主角互换（MD scenario 2 = 奥托，
  scenario 1 = 卡特琳娜），这里按真实主角归类并保留 source_file 便于追溯；
- 译文里「名牌 / 台词」结构拆成 plate + text 两段；
- 宏占位符原样保留（{玩家名} {称呼} {数值N} {名称N}），运行时再填；
- 如果本机上有 uw2-translation-qa 的 scenario-index.json，顺带把每条消息的
  ROM 地址抄进来（rom 字段），将来按 ROM 地址回查剧情用得上。

    python import_story_zh.py [--index <scenario-index.json>]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
MD = ROOT.parent / "rom-reference" / "md_text"
OUT = ROOT.parent.parent / "voyage-catalog" / "data" / "story_zh.json"
DEFAULT_INDEX = Path(
    r"C:\Users\rayax\Documents\Codex\2026-11-29\m-d\work\uw2-translation-qa\scenario-index.json")

# 文件名 → (真实主角, MD scenario 号)
REAL = {
    "joao.txt": ("joao", 0),
    "otto.txt": ("catalina", 1),     # 文件名是 otto，正文是卡特琳娜线
    "catalina.txt": ("otto", 2),     # 文件名是 catalina，正文是奥托线
    "ernst.txt": ("ernst", 3),
    "pietro.txt": ("pietro", 4),
    "ali.txt": ("ali", 5),
    "guild.txt": ("guild", 128),
}


def parse(path: Path) -> list[tuple[str, str, str]]:
    rows = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        parts = raw.split("\t")
        if len(parts) < 3:
            continue
        rows.append((parts[0].strip(), parts[1].strip(), parts[2]))
    return rows


def split_plate(speaker: str, text: str) -> tuple[str, str]:
    """「名牌 / 台词」→ (名牌, 台词)。

    原版名牌常常带职务或敬称（「地理学者墨卡托」「法雷尔公爵夫人」），
    所以判定放宽成：名牌段里含有说话人的名字，或与说话人互为包含。
    """
    if "/" not in text:
        return "", text
    head, _, tail = text.partition(" / ")
    head = head.strip()
    speaker = speaker.strip()
    if head and speaker and (head == speaker or speaker in head or head in speaker):
        return head, tail
    return "", text


def load_rom_offsets(path: Path) -> dict[int, list[int]]:
    if not path.exists():
        return {}
    data = json.loads(path.read_text(encoding="utf-8"))
    out: dict[int, list[int]] = {}
    for entry in data:
        scenario = int(entry.get("scenario", -1))
        out[scenario] = [int(row.get("rom", 0)) for row in entry.get("dialogue", [])]
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--index", default=str(DEFAULT_INDEX))
    args = ap.parse_args()
    rom = load_rom_offsets(Path(args.index))
    print("ROM 地址来源:", args.index if rom else "（找不到索引，rom 字段留空）")

    captains: dict[str, dict] = {}
    total = 0
    for filename, (captain, scenario) in REAL.items():
        jp = {rid: text for rid, _s, text in parse(MD / "translate" / filename)}
        offsets = rom.get(scenario, [])
        lines = []
        for rid, speaker, text in parse(MD / "translate_zh" / filename):
            plate, body = split_plate(speaker, text)
            position = int(rid)
            lines.append({
                "id": rid,
                "rom": offsets[position] if position < len(offsets) else 0,
                "speaker": speaker,
                "plate": plate,
                "text": body,
                "jp": jp.get(rid, ""),
            })
        captains[captain] = {
            "scenario": scenario,
            "source_file": filename,
            "count": len(lines),
            "lines": lines,
        }
        total += len(lines)
        print(f"{filename:14s} -> {captain:9s} scenario {scenario:3d}  {len(lines)} 行")

    payload = {"version": 2, "total": total, "captains": captains}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(payload, ensure_ascii=False, indent=1), encoding="utf-8")
    print("wrote", OUT, f"{OUT.stat().st_size // 1024} KB, 合计 {total} 行")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
