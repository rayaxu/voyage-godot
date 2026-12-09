#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Extract the MD Japanese scenario text into JSON/TSV.

Structure and offsets follow `index_md_scenarios.py` (Codex 2026-11-29 work
directory): the scenario resource directory sits at ROM 0x116EF4, holds 21
big-endian longs — seven `SNDT` blocks, seven per-scenario line tables, seven
text bases — and every line is a NUL-terminated CP932 string addressed by a
little-endian 16-bit offset from its scenario's text base.

The body itself is a mix of Shift-JIS kanji and half-width katakana runs
bracketed by `1B 4B` (kana font) / `1B 48` (kanji font); the original renderer
uses those escapes to pick a font, so they are markup, not text.

    python extract_scenarios.py --rom "path/to/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import json
import re
import struct
import unicodedata
from collections import Counter
from pathlib import Path
from zlib import crc32

RESOURCE_DIRECTORY = 0x116EF4
RESOURCE_COUNT = 7
EXPECTED_CRC = 0xE040F0DA

ESC_KANA = b"\x1bK"
ESC_KANJI = b"\x1bH"

MACRO = re.compile(r"\$([a-z]+)(\d*)")
SECT = "\u00a7"


def read_offsets(rom: bytes, address: int, width: int, marker: int) -> list[int]:
    word = {2: ">H", 4: ">I"}[width]
    result = []
    for index in range(256):
        value, = struct.unpack_from(word, rom, address + index * width)
        if value == marker:
            return result
        result.append(value)
    raise ValueError(f"unterminated table at {address:x}")


def read_stage(rom: bytes, first: int, end: int) -> list[dict]:
    entries: list[tuple[int, int]] = []
    cursor = first
    while cursor + 4 <= end:
        key, position = struct.unpack_from(">HH", rom, cursor)
        cursor += 4
        if key == 0xFFFF and position == 0xFFFF:
            break
        entries.append((key, first + position))
    else:
        raise ValueError(f"missing stage sentinel at {first:x}")
    return [{"trigger": f"{key:04x}", "pc": address} for key, address in entries]


def decode_line(raw: bytes) -> dict:
    """Turn one NUL-terminated string into raw + cleaned Japanese."""
    text = raw.decode("cp932", "replace")
    macros = [f"{name}{digits}" for name, digits in MACRO.findall(text)]
    sections = text.count(SECT)
    clean = text.replace("\x1bK", "").replace("\x1bH", "").replace("\x1b", "")
    clean = unicodedata.normalize("NFKC", clean)
    clean = clean.replace(SECT, "")
    clean = clean.replace("\r", "")
    return {
        "raw": text,
        "ja": clean,
        "macros": macros,
        "sections": sections,
    }


def extract(rom: bytes) -> list[dict]:
    if crc32(rom) != EXPECTED_CRC:
        raise ValueError("expected the unmodified Japanese MD ROM")
    pointers = struct.unpack_from(">21I", rom, RESOURCE_DIRECTORY)
    scenarios = []
    for index in range(RESOURCE_COUNT):
        base = pointers[index]
        if rom[base:base + 4] != b"SNDT":
            raise ValueError(f"scenario {index}: no SNDT at {base:x}")
        scenario_id, = struct.unpack_from(">H", rom, base + 4)
        chapter_offsets = read_offsets(rom, base + 16, 4, 0xFFFFFFFF)
        scenario_end = pointers[index + 1]
        chapters = []
        for chapter_index, offset in enumerate(chapter_offsets):
            start = base + offset
            chapter_end = (base + chapter_offsets[chapter_index + 1]
                           if chapter_index + 1 < len(chapter_offsets) else scenario_end)
            stage_offsets = read_offsets(rom, start, 2, 0xFFFF)
            chapters.append([
                read_stage(rom, start + stage,
                           start + stage_offsets[k + 1] if k + 1 < len(stage_offsets) else chapter_end)
                for k, stage in enumerate(stage_offsets)
            ])

        table = pointers[RESOURCE_COUNT + index]
        text = pointers[2 * RESOURCE_COUNT + index]
        table_end = (pointers[RESOURCE_COUNT + index + 1] if index < RESOURCE_COUNT - 1
                     else pointers[2 * RESOURCE_COUNT])
        lines = []
        for position in range(table, table_end, 2):
            address = text + struct.unpack_from("<H", rom, position)[0]
            terminator = rom.index(0, address)
            entry = decode_line(rom[address:terminator])
            entry["rom"] = address
            entry["length"] = terminator - address
            lines.append(entry)
        scenarios.append({
            "index": index,
            "scenario": scenario_id,
            "base": base,
            "chapters": chapters,
            "dialogue": lines,
        })
    return scenarios


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", type=Path,
                    default=Path(__file__).resolve().parent / "uw2-e040f0da.md")
    ap.add_argument("--json", type=Path,
                    default=Path(__file__).resolve().parent / "scenario_text.json")
    ap.add_argument("--tsv", type=Path,
                    default=Path(__file__).resolve().parent / "scenario_text.tsv")
    args = ap.parse_args()

    rom = args.rom.read_bytes()
    scenarios = extract(rom)
    args.json.write_text(json.dumps(scenarios, ensure_ascii=False, separators=(",", ":")),
                         encoding="utf-8")

    rows = ["scenario\tindex\trom\tmacros\tja"]
    totals = Counter()
    macro_counter: Counter = Counter()
    for scenario in scenarios:
        for line in scenario["dialogue"]:
            totals["lines"] += 1
            totals["chars"] += len(line["ja"])
            for macro in line["macros"]:
                macro_counter[macro] += 1
            rows.append("\t".join([
                str(scenario["scenario"]), str(scenario["index"]), f"{line['rom']:06X}",
                ",".join(line["macros"]), line["ja"].replace("\t", " ").replace("\n", "\\n"),
            ]))
    args.tsv.write_text("\n".join(rows), encoding="utf-8")

    print(f"ROM {len(rom)} bytes CRC32 {crc32(rom):08X}")
    for scenario in scenarios:
        lines = scenario["dialogue"]
        lo = min(line["rom"] for line in lines)
        hi = max(line["rom"] for line in lines)
        print(f"scenario {scenario['scenario']:3d}  base {scenario['base']:06X}  "
              f"lines {len(lines):5d}  ROM {lo:06X}-{hi:06X}  "
              f"chapters {len(scenario['chapters'])}")
    print("totals", dict(totals))
    print("macros", macro_counter.most_common(12))
    print("->", args.json, args.tsv)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
