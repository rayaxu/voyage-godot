#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Extract Japanese text from the MD ROM.

The ROM does not store Shift-JIS prose. Japanese runs are half-width katakana
(byte range 0xA1-0xDF) optionally wrapped in 0x1B 'K' ... 0x1B 'H' font
switches, which is what the ship-name table at 0x0D6C04 shows:

    \\x1bK ﾊﾞﾙｼｬ \\x1bH

This pass collects every such run (>= 8 kana bytes) and writes them out with
offsets, so dialogue blocks can be located and mapped to the translated tables.

    python scan_rom_kana.py --rom "D:/ai/_rom/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import io
import json
import os
import re
import sys

KANA = set(range(0xA1, 0xE0))
KANA_RE = re.compile(r"[\uff61-\uff9f]")


def runs(data: bytes, min_bytes: int) -> list[tuple[int, int, bool]]:
    """(start, end, wrapped) for half-width kana runs."""
    out = []
    n = len(data)
    i = 0
    while i < n - 1:
        if data[i] == 0x1B and data[i + 1] == 0x4B:  # ESC K
            start = i + 2
            j = start
            while j < n and data[j] in KANA:
                j += 1
            if data[j:j + 2] == b"\x1bH" and (j - start) >= min_bytes:
                out.append((start, j, True))
                i = j + 2
                continue
            i += 2
            continue
        if data[i] in KANA:
            start = i
            j = i
            while j < n and data[j] in KANA:
                j += 1
            if (j - start) >= min_bytes:
                out.append((start, j, False))
            i = j
            continue
        i += 1
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "rom_kana_runs.json"))
    ap.add_argument("--min-bytes", type=int, default=8)
    args = ap.parse_args()

    data = io.open(args.rom, "rb").read()
    found = runs(data, args.min_bytes)

    rows = []
    for start, end, wrapped in found:
        text = data[start:end].decode("cp932", errors="replace")
        rows.append({"offset": start, "end": end, "bytes": end - start,
                     "wrapped": wrapped, "text": text})

    json.dump(rows, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    wrapped = sum(1 for r in rows if r["wrapped"])
    total = sum(r["bytes"] for r in rows)
    print(f"rom bytes : {len(data):,}")
    print(f"kana runs : {len(rows):,}  (wrapped {wrapped:,})  {total:,} kana bytes")
    print(f"-> {args.out}")
    print()
    rows.sort(key=lambda r: r["bytes"], reverse=True)
    for r in rows[:30]:
        print(f"  {r['offset']:06X} {r['bytes']:4d}B {r['text'][:60]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
