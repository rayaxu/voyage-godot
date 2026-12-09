#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Find the pointer tables that own the ROM's short Japanese strings.

Every Japanese label in this ROM is stored as `0x1B 'K' <half-width kana> 0x1B 'H'`.
The earlier pass counted 3,803 of them but never asked who points at them. This
scan answers that: for each text start, look for 32-bit big-endian addresses in
the ROM that resolve to exactly that offset, then group consecutive hits into
tables.

    python find_text_tables.py --rom "D:/ai/_rom/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import io
import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
KANA = set(range(0xA1, 0xE0))


def text_starts(rom: bytes) -> dict[int, int]:
    """offset -> byte length of the katakana run right after ESC K."""
    starts: dict[int, int] = {}
    i = 0
    while True:
        i = rom.find(b"\x1bK", i)
        if i < 0:
            return starts
        j = i + 2
        while j < len(rom) and rom[j] in KANA:
            j += 1
        starts[i] = j - i - 2
        i = j


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--out", default=os.path.join(HERE, "rom_text_tables.json"))
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    starts = text_starts(rom)
    print(f"text starts: {len(starts):,}")

    # collect every 32-bit big-endian word that lands on a text start
    refs: dict[int, list[int]] = {}
    for pos in range(0, len(rom) - 4, 2):          # 68000 reads are word aligned
        value = struct.unpack_from(">I", rom, pos)[0]
        if value in starts:
            refs.setdefault(pos, value)

    print(f"pointer words: {len(refs):,}")

    # group consecutive pointers into tables
    tables = []
    for pos in sorted(refs):
        if tables and pos - tables[-1]["end"] <= 8:
            tables[-1]["end"] = pos + 4
            tables[-1]["entries"].append((pos, refs[pos]))
        else:
            tables.append({"start": pos, "end": pos + 4, "entries": [(pos, refs[pos])]})

    report = []
    for table in tables:
        entries = table["entries"]
        if len(entries) < 3:
            continue
        first_addr = entries[0][1]
        lengths = [starts[a] for _, a in entries]
        report.append({
            "table": table["start"],
            "count": len(entries),
            "span": table["end"] - table["start"],
            "first_target": first_addr,
            "avg_chars": round(sum(lengths) / len(lengths), 1),
            "samples": [
                {"ptr_at": p, "target": a, "text": rom[a + 2:a + 2 + starts[a]].decode("cp932", "replace")}
                for p, a in entries[:8]
            ],
        })

    report.sort(key=lambda r: -r["count"])
    json.dump(report, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    print(f"tables (>=3 entries): {len(report)}")
    for row in report[:15]:
        print(f"  table {row['table']:06X} n={row['count']:4d} avg={row['avg_chars']:4.1f}ch "
              f"-> {row['samples'][0]['text'][:24]}")
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
