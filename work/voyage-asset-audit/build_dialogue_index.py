#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the per-scene dialogue index the roadmap says is still missing.

For every translated scene it records: page count, speaker list, first and
last line, and the placeholder tokens the scene substitutes at runtime.
Output -> voyage-catalog/data/dialogue_index.json
"""
from __future__ import annotations

import io
import json
import os
import re
import sys

CAT = r"D:\ai\voyage-godot\voyage-catalog"
TABLES = {
    "ali": "data/ali_dialogue.json",
    "catalina": "data/catalina_dialogue.json",
    "otto": "data/otto_dialogue.json",
    "pietro": "data/pietro_dialogue.json",
}
SPEAKER = re.compile(r"^([^\u3000\s]{1,12})\u3000")
PLACEHOLDER = re.compile(r"\{([a-z_]+)\}")


def main() -> int:
    index = {}
    for who, rel in TABLES.items():
        raw = json.load(io.open(os.path.join(CAT, rel), encoding="utf-8"))
        scenes = {}
        for key, pages in raw.items():
            speakers, holders = [], set()
            for line in pages:
                text = str(line)
                m = SPEAKER.match(text)
                if m:
                    name = m.group(1)
                    if name not in speakers:
                        speakers.append(name)
                holders.update(PLACEHOLDER.findall(text))
            scenes[key] = {
                "pages": len(pages),
                "speakers": speakers,
                "placeholders": sorted(holders),
                "first": pages[0] if pages else "",
                "last": pages[-1] if pages else "",
            }
        index[who] = {
            "table": rel,
            "scenes": len(scenes),
            "pages": sum(v["pages"] for v in scenes.values()),
            "detail": scenes,
        }

    out = os.path.join(CAT, "data", "dialogue_index.json")
    json.dump(index, io.open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    for who, d in index.items():
        names = sorted({n for v in d["detail"].values() for n in v["speakers"]})
        print(f"{who:10s} scenes={d['scenes']:3d} pages={d['pages']:5d} speakers={len(names)}")
    print("->", out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
