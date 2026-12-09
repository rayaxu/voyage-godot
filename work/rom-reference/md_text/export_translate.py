#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Export the Japanese scenario text for translation.

Design rule: never invent a speaker. The string body sometimes starts with a
speaker plate ("執事マルコ", "地理学者メルカト-ル") and sometimes with the
character's first line of dialogue ("ヤッパリ", "頼ミ?"); the two are not
separable by punctuation alone, so the raw text is exported intact and only the
high-confidence plates are listed separately in `speaker_notes.tsv`.

Outputs, under translate/:

    <captain>.txt      one line per entry: index<TAB>ROM<TAB>text (newlines as " / ")
    all_lines.tsv      the same for every captain, plus the macro list
    speaker_notes.tsv  segment, count and first ROM address of likely name plates

    python export_translate.py
"""
from __future__ import annotations

import json
import re
from collections import Counter, defaultdict
from pathlib import Path

from map_speakers import plate_of

HERE = Path(__file__).resolve().parent
OUT = HERE / "translate"

CAPTAIN = {
    0: ("joao", "约翰"),
    1: ("otto", "奥托"),
    2: ("catalina", "卡特琳娜"),
    3: ("ernst", "恩斯特"),
    4: ("pietro", "皮耶特罗"),
    5: ("ali", "阿里"),
    128: ("guild", "公会通用"),
}

MACRO = re.compile(r"\$([a-z]+)(\d*)")


def macro_placeholder(name: str, digits: str) -> str:
    if name == "n":
        return "{玩家名}"
    if name == "s":
        return "{称呼}"
    if name == "d":
        return "{数值%s}" % int(digits) if digits else "{数值}"
    if name == "r":
        return "{名称%s}" % int(digits) if digits else "{名称}"
    return "{%s%s}" % (name, digits)


def first_segment(text: str) -> str:
    head = text.partition("\n")[0].strip()
    return head if head and len(head) <= 14 else ""


def looks_like_plate(segment: str) -> bool:
    return bool(segment) and plate_of(segment + "\nX") != ""


def load_speakers(scenario_id: int) -> dict[int, tuple[str, str]]:
    path = HERE / f"speakers_{scenario_id}.tsv"
    if not path.exists():
        return {}
    out: dict[int, tuple[str, str]] = {}
    for row in path.read_text(encoding="utf-8").splitlines()[1:]:
        parts = row.split("\t")
        if len(parts) < 3:
            continue
        out[int(parts[0])] = (parts[1], parts[2])
    return out


def main() -> int:
    OUT.mkdir(exist_ok=True)
    data = json.loads((HERE / "scenario_text.json").read_text(encoding="utf-8"))

    plates: dict[str, dict] = defaultdict(lambda: {"count": 0, "first": 0, "scenarios": set()})
    combined = ["captain\tscenario\tindex\trom\tspeaker\tja\tmacros"]
    stats = []
    for scenario in data:
        key, chinese = CAPTAIN.get(scenario["scenario"], (f"s{scenario['scenario']}", "?"))
        speakers = load_speakers(scenario["scenario"])
        # The player character never gets a name plate, so the most frequent
        # unresolved selector in a scenario is almost certainly the player.
        unresolved: Counter = Counter()
        for speaker_id, speaker_name in speakers.values():
            if not speaker_name and speaker_id != "?":
                unresolved[speaker_id] += 1
        player_id = unresolved.most_common(1)[0][0] if unresolved else ""
        rows = []
        for index, line in enumerate(scenario["dialogue"]):
            text = line["ja"]
            flat = MACRO.sub(lambda m: macro_placeholder(m.group(1), m.group(2)),
                             text).replace("\n", " / ")
            speaker_id, speaker_name = speakers.get(index, ("?", ""))
            plate = looks_like_plate(segment) if (segment := first_segment(text)) else False
            if plate:
                label = segment
            elif speaker_name:
                label = speaker_name
            elif speaker_id == player_id:
                label = f"{speaker_id}(主角?)"
            else:
                label = f"id{speaker_id}" if speaker_id != "?" else "?"
            rows.append((index, line["rom"], label, flat, line["macros"]))
            combined.append("\t".join([key, str(scenario["scenario"]), str(index),
                                       f"{line['rom']:06X}", label, flat,
                                       ",".join(line["macros"])]))
            segment = first_segment(text)
            if looks_like_plate(segment):
                record = plates[segment]
                if not record["count"]:
                    record["first"] = line["rom"]
                record["count"] += 1
                record["scenarios"].add(scenario["scenario"])

        path = OUT / f"{key}.txt"
        with path.open("w", encoding="utf-8") as handle:
            handle.write(f"# {chinese}（scenario {scenario['scenario']}）　{len(rows)} 行　"
                         f"ROM {scenario['dialogue'][0]['rom']:06X}-"
                         f"{scenario['dialogue'][-1]['rom']:06X}\n")
            handle.write("# 占位符：{玩家名}=$n　{称呼}=$s　{数值N}=$dN　{名称N}=$rN\n")
            handle.write("# 说话人来自 SNDT 字节码的 C0 选择子；有名牌的已解析，"
                         "未解析的写成 idNN（原作对主角不显示名牌）\n")
            handle.write("# 换行用 / 表示；原字符串开头的短句可能是名牌，不是台词\n\n")
            for index, _rom, label, flat, _macros in rows:
                handle.write(f"{index:04d}\t{label}\t{flat}\n")
        stats.append((chinese, len(rows)))

    (OUT / "all_lines.tsv").write_text("\n".join(combined), encoding="utf-8")

    notes = ["plate\tcount\tfirst_rom\tscenarios"]
    for plate, record in sorted(plates.items(), key=lambda item: -item[1]["count"]):
        notes.append(f"{plate}\t{record['count']}\t{record['first']:06X}\t"
                     f"{','.join(map(str, sorted(record['scenarios'])))}")
    (HERE / "speaker_notes.tsv").write_text("\n".join(notes), encoding="utf-8")

    for chinese, total in stats:
        print(f"{chinese:4s} {total:5d} 行")
    print("high-confidence plates:", len(plates))
    print("->", OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
