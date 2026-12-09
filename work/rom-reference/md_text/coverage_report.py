#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""How much of the Japanese corpus does the project's Chinese already cover?

Japanese side: one scenario per captain (plus 128 = the shared guild text), from
scenario_text.json. Chinese side: the line arrays in data/*_dialogue.json, and
for João/Ernst the inline strings in the *_story.gd / joao_* scripts.

The Chinese counts are line counts, not translation equivalents: the project
merged and summarised some passages, so a number close to the Japanese one does
not prove a line-by-line rendering, and a small number does not prove a gap.

    python coverage_report.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
CATALOG = HERE.parent.parent.parent / "voyage-catalog"

SCENARIO_CAPTAIN = {
    128: "guild (shared)",
    0: "joao",
    1: "otto",
    2: "catalina",
    3: "ernst",
    4: "pietro",
    5: "ali",
}

CJK = re.compile(r"[\u3040-\u30ff\u4e00-\u9fff]")


def json_lines(name: str) -> int:
    path = CATALOG / "data" / f"{name}_dialogue.json"
    if not path.exists():
        return 0
    data = json.loads(path.read_text(encoding="utf-8"))
    total = 0
    for value in data.values():
        if isinstance(value, list):
            total += len(value)
        elif isinstance(value, str):
            total += 1
    return total


def inline_lines(*names: str) -> int:
    total = 0
    for name in names:
        path = CATALOG / name
        if not path.exists():
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            stripped = line.strip()
            if stripped.startswith("#"):
                continue
            if '"' in stripped and CJK.search(stripped):
                total += 1
    return total


def main() -> int:
    scenarios = json.loads((HERE / "scenario_text.json").read_text(encoding="utf-8"))
    chinese = {
        "joao": inline_lines("joao_opening.gd", "joao_massawa.gd", "joao_nagasaki.gd",
                             "joao_crown_story.gd", "joao_finale.gd", "joao_daily.gd"),
        "otto": json_lines("otto") + inline_lines("otto_story.gd"),
        "catalina": json_lines("catalina") + inline_lines("catalina_story.gd"),
        "ernst": json_lines("ernst") + inline_lines("ernst_story.gd"),
        "pietro": json_lines("pietro") + inline_lines("pietro_story.gd"),
        "ali": json_lines("ali") + inline_lines("ali_story.gd"),
        "guild (shared)": inline_lines("guild_jobs.gd"),
    }
    rows = ["scenario\tcaptain\tja_lines\tja_chars\tcn_lines(rough)\tratio"]
    for scenario in scenarios:
        captain = SCENARIO_CAPTAIN.get(scenario["scenario"], "?")
        lines = scenario["dialogue"]
        chars = sum(len(line["ja"]) for line in lines)
        cn = chinese.get(captain, 0)
        ratio = f"{cn / len(lines):.2f}" if lines else "-"
        rows.append(f"{scenario['scenario']}\t{captain}\t{len(lines)}\t{chars}\t{cn}\t{ratio}")
    total_ja = sum(len(s["dialogue"]) for s in scenarios)
    total_cn = sum(chinese.values())
    rows.append(f"total\t-\t{total_ja}\t-\t{total_cn}\t{total_cn / total_ja:.2f}")
    report = "\n".join(rows)
    (HERE / "coverage_report.tsv").write_text(report, encoding="utf-8")
    print(report)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
