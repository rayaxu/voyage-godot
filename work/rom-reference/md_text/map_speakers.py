#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Recover the speaker of every line from the SNDT bytecode.

The message command group in the stage scripts looks like

    C0 <speaker id>  [0..6 bytes of window/timing operands]  C8 <index:u16>  C7

so scanning each scenario block for that group gives the speaker id for every
line index. A line whose text opens with a name plate («執事マルコ», «提督»,
«地理学者メルカト-ル») also names its own speaker, which resolves id -> name per
scenario for free. Ids that never get a plate stay `idNN` instead of a guess.

    python map_speakers.py            # writes speakers_<scenario>.tsv + summary
"""
from __future__ import annotations

import json
import re
import struct
from collections import Counter, defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
RESOURCE_DIRECTORY = 0x116EF4
RESOURCE_COUNT = 7
MESSAGE = re.compile(b"\xC0(.{0,6}?)\xC8(..)\xC7", re.S)
PLATE_WORDS = ("王", "卿", "執事", "公爵", "夫人", "提督", "艦長", "士官", "将軍", "商人",
               "老人", "神父", "船長", "医者", "学者", "店主", "主人", "番頭", "給仕",
               "衛兵", "騎士", "僧", "司令", "長官", "大使", "代官", "領主", "娘")


def blocks(rom: bytes) -> list[tuple[int, int]]:
    pointers = struct.unpack_from(f">{RESOURCE_COUNT * 3}I", rom, RESOURCE_DIRECTORY)
    bases = pointers[:RESOURCE_COUNT]
    texts = pointers[2 * RESOURCE_COUNT:]
    return list(zip(bases, texts))


def scan_speakers(rom: bytes, base: int, end: int, line_count: int) -> list[str]:
    blob = rom[base:end]
    speakers: list[str] = ["?"] * line_count
    filled = [False] * line_count
    for match in MESSAGE.finditer(blob):
        index = (match.group(2)[0] << 8) | match.group(2)[1]
        if index >= line_count or filled[index]:
            continue
        speakers[index] = f"{match.group(1)[0]:02X}"
        filled[index] = True
    return speakers


def plate_of(text: str) -> str:
    head, sep, rest = text.partition("\n")
    head = head.strip()
    if not sep or not rest or not head or len(head) > 14:
        return ""
    if any(ch in head for ch in "。、！？…?"):
        return ""
    # Dialogue mentions roles too ("国王ガオ呼ビデス"), so a plate is also
    # required to read like a label: no particles, no sentence fragments.
    if any(chunk in head for chunk in ("ハ", "ガ", "ヲ", "デス", "マス", "シテ",
                                       "スル", "ナイ", "ダ", "ヨ", "ネ")):
        return ""
    if head[-1] in "ノカニデトヘモ":
        return ""
    if not any(word in head for word in PLATE_WORDS):
        return ""
    return head


def main() -> int:
    rom = (HERE / "uw2-e040f0da.md").read_bytes()
    data = json.loads((HERE / "scenario_text.json").read_text(encoding="utf-8"))
    summary = ["scenario\tlines\tresolved\tids"]
    names_by_scenario: dict[int, dict[str, str]] = {}

    for scenario, (base, end) in zip(data, blocks(rom)):
        lines = scenario["dialogue"]
        speakers = scan_speakers(rom, base, end, len(lines))
        plates: dict[str, Counter] = defaultdict(Counter)
        first_plate: dict[str, str] = {}
        for line, speaker in zip(lines, speakers):
            plate = plate_of(line["ja"])
            if plate and speaker != "?":
                plates[speaker][plate] += 1
                first_plate.setdefault(speaker, plate)
        # The first time a character speaks the engine prints the full plate
        # ("地理学者メルカト-ル"); later appearances may be shortened ("提督").
        names = {sid: first_plate[sid] for sid in plates}
        names_by_scenario[scenario["scenario"]] = names

        rows = ["index\tspeaker_id\tspeaker_name\tja"]
        for index, (line, speaker) in enumerate(zip(lines, speakers)):
            rows.append(f"{index}\t{speaker}\t{names.get(speaker, '')}\t"
                        f"{line['ja'].replace(chr(9), ' ').replace(chr(10), ' / ')}")
        (HERE / f"speakers_{scenario['scenario']}.tsv").write_text("\n".join(rows),
                                                                  encoding="utf-8")
        resolved = sum(1 for speaker in speakers if speaker != "?")
        ids = ", ".join(f"{sid}={name}" for sid, name in sorted(names.items()))
        summary.append(f"{scenario['scenario']}\t{len(lines)}\t{resolved}\t{ids}")

    (HERE / "speaker_summary.tsv").write_text("\n".join(summary), encoding="utf-8")
    (HERE / "speaker_names.json").write_text(
        json.dumps(names_by_scenario, ensure_ascii=False, indent=1), encoding="utf-8")
    print("\n".join(summary))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
