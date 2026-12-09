#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Work out the string convention and macro usage before exporting.

Every dialogue string looks like `[役名]\\n[台詞]` where the first segment is the
speaker label (sometimes carrying macros such as $s). This script measures that
convention and lists every macro with the character that follows it, so the
export can substitute placeholders with confidence instead of guessing.

    python analyze_text.py
"""
from __future__ import annotations

import json
import re
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
MACRO = re.compile(r"\$([a-z]+)(\d*)")


def main() -> int:
    data = json.loads((HERE / "scenario_text.json").read_text(encoding="utf-8"))
    label_lengths: Counter = Counter()
    label_first = 0
    total = 0
    macro_next: dict[str, Counter] = defaultdict(Counter)
    macro_sites: dict[str, Counter] = defaultdict(Counter)
    label_samples: list[str] = []

    for scenario in data:
        for line in scenario["dialogue"]:
            text = line["ja"]
            total += 1
            head, sep, rest = text.partition("\n")
            if sep and len(head) <= 14 and rest:
                label_first += 1
                label_lengths[len(head)] += 1
                if len(label_samples) < 40:
                    label_samples.append(head)
            for match in MACRO.finditer(text):
                key = f"{match.group(1)}{''.join('N' for _ in match.group(2))}"
                following = text[match.end():match.end() + 1]
                macro_next[key][following] += 1
                macro_sites[key][scenario["scenario"]] += 1

    rows = [f"lines {total}   with speaker label first {label_first} "
            f"({label_first / total:.1%})",
            "label lengths " + str(label_lengths.most_common(8)),
            "label samples: " + " / ".join(label_samples[:24])]
    rows.append("")
    rows.append("macro\tcount\tnext chars\tscenarios")
    for key in sorted(macro_next, key=lambda k: -sum(macro_next[k].values())):
        count = sum(macro_next[key].values())
        rows.append(f"{key}\t{count}\t{dict(macro_next[key].most_common(5))}\t"
                    f"{dict(macro_sites[key].most_common(7))}")
    report = "\n".join(rows)
    (HERE / "text_analysis.txt").write_text(report, encoding="utf-8")
    print(report)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
