#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Join dialogue scenes, speakers and portrait plates into one event index.

Answers, for every named character: which portrait plate renders them, and in
which translated scenes do they speak. Also maps each captain storyline to its
scene keys, page counts and the port/facility keys it is gated on.

Output -> voyage-catalog/data/event_art_index.json
"""
from __future__ import annotations

import io
import json
import os
import re
import sys
from collections import defaultdict

CAT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__)))), "voyage-catalog")


def jload(rel):
    return json.load(io.open(os.path.join(CAT, rel), encoding="utf-8"))


def gd(rel):
    return io.open(os.path.join(CAT, rel), encoding="utf-8", errors="replace").read()


def main() -> int:
    dialogue = jload("data/dialogue_index.json")
    cp = gd("character_portraits.gd")
    identities = {}
    seg = cp.split("STORY_IDENTITIES := {", 1)
    if len(seg) == 2:
        for m in re.finditer(r'"([^"]+)"\s*:\s*"([a-z0-9_]+)"', seg[1].split("}", 1)[0]):
            identities[m.group(1)] = m.group(2)

    story_dir = os.path.join(CAT, "art", "story")
    plates = sorted(f[:-4] for f in os.listdir(story_dir) if f.endswith(".png"))
    cap_dir = os.path.join(CAT, "art", "captains")
    captain_plates = sorted(f[:-4] for f in os.listdir(cap_dir) if f.endswith(".png"))

    # captain short name / full name -> art/captains/<id>.png
    profiles = {}
    pseg = gd("captain_profiles.gd").split("ROWS := {", 1)
    if len(pseg) == 2:
        for m in re.finditer(r'"(\w+)":\s*\["([^"]+)",\s*"([^"]+)"', pseg[1]):
            profiles[m.group(2)] = ("captains", m.group(1))
            profiles[m.group(3)] = ("captains", m.group(1))

    # speaker -> plate, and speaker -> scenes
    speaker_plate = {}
    for name, plate in identities.items():
        speaker_plate[name] = ("story", plate)
    for name, entry in profiles.items():
        speaker_plate.setdefault(name, entry)
    scenes_by_speaker = defaultdict(list)
    for who, table in dialogue.items():
        for key, row in table["detail"].items():
            for name in row["speakers"]:
                scenes_by_speaker[name].append(f"{who}:{key}")

    characters = []
    for name in sorted(scenes_by_speaker):
        entry = speaker_plate.get(name)
        folder, plate = entry if entry else (None, None)
        ok = bool(plate) and (plate in (plates if folder == "story" else captain_plates))
        characters.append({
            "name": name,
            "folder": folder,
            "plate": plate,
            "plate_ok": ok,
            "scenes": sorted(set(scenes_by_speaker[name])),
        })

    unmapped = [c["name"] for c in characters if not c["plate"]]
    broken = [c["name"] for c in characters if c["plate"] and not c["plate_ok"]]
    used = {v[1] for v in speaker_plate.values()}
    never_speaks = [p for p in plates if p not in used]

    index = {
        "characters": characters,
        "unmapped_speakers": unmapped,
        "missing_plates": broken,
        "plates_without_speaker": sorted(never_speaks),
        "counts": {
            "speakers": len(characters),
            "story_plates": len(plates),
            "captain_plates": len(captain_plates),
            "mapped": sum(1 for c in characters if c["plate"]),
        },
        "storylines": {
            who: {
                "scenes": table["scenes"],
                "pages": table["pages"],
                "keys": sorted(table["detail"]),
            }
            for who, table in dialogue.items()
        },
    }
    out = os.path.join(CAT, "data", "event_art_index.json")
    json.dump(index, io.open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    print(json.dumps(index["counts"], ensure_ascii=False))
    print("unmapped speakers :", len(unmapped), unmapped[:12])
    print("missing plates    :", len(broken), broken[:12])
    print("plates w/o speaker:", len(never_speaks), sorted(never_speaks)[:12])
    print("->", out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
