#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Which captain does each scenario belong to? Count name hits per scenario.

    python identify_scenarios.py
"""
from __future__ import annotations

import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
NAMES = {
    "ジョアン": "joao",
    "カタリナ": "catalina",
    "オット-": "otto",
    "オットー": "otto",
    "エルンスト": "ernst",
    "ピエトロ": "pietro",
    "アリ": "ali",
    "メルカト-ル": "mercator",
    "ヘンリ-8世": "henry8",
    "マルティネス": "martinez",
    "ラディア": "ladia",
    "サリム": "salim",
    "カミ-ロ": "camilo",
    "ギルバ-ト": "gilbert",
}


def main() -> int:
    data = json.loads((HERE / "scenario_text.json").read_text(encoding="utf-8"))
    rows = []
    header = ["scenario"] + list(dict.fromkeys(NAMES.values()))
    rows.append("\t".join(header))
    for scenario in data:
        text = "\n".join(line["ja"] for line in scenario["dialogue"])
        counts: dict[str, int] = {}
        for needle, key in NAMES.items():
            hits = text.count(needle)
            if hits:
                counts[key] = counts.get(key, 0) + hits
        rows.append("\t".join([str(scenario["scenario"])] +
                              [str(counts.get(key, 0)) for key in header[1:]]))
        rows.append("   first: " + scenario["dialogue"][0]["ja"].replace("\n", " / "))
    (HERE / "scenario_names.tsv").write_text("\n".join(rows), encoding="utf-8")
    print("\n".join(rows))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
