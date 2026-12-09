#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Find pointer tables inside the MD ROM.

The town-layout table at 0x142FF4 is a run of big-endian 32-bit addresses that
point at LZ-compressed blocks. Resource tables in this game follow the same
shape, so scanning for long ascending runs of in-range addresses locates the
other asset tables (graphics, and possibly sound).

    python find_tables.py --rom "D:/ai/_rom/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import io
import json
import os
import struct
import sys

KNOWN = {0x142FF4: "town-layout"}


def scan(rom: bytes, min_run: int = 8) -> list[dict]:
    picks = []
    n = len(rom) - 4
    i = 0
    while i < n - min_run * 4:
        start = i
        prev = struct.unpack_from(">I", rom, i)[0]
        count = 1
        if not (0x200 <= prev < len(rom)):
            i += 1
            continue
        j = i + 4
        while j < n:
            value = struct.unpack_from(">I", rom, j)[0]
            if not (0x200 <= value < len(rom)) or value <= prev:
                break
            prev = value
            count += 1
            j += 4
        if count >= min_run:
            picks.append({"offset": start, "count": count, "first": struct.unpack_from(">I", rom, start)[0],
                          "last": struct.unpack_from(">I", rom, start + (count - 1) * 4)[0]})
            i = j
        else:
            i += 1
    return picks


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--min-run", type=int, default=8)
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "rom_tables.json"))
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    picks = scan(rom, args.min_run)
    for pick in picks:
        pick["known"] = KNOWN.get(pick["offset"], "")

    json.dump(picks, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    hits = [p for p in picks if p["known"]]
    print(f"rom {len(rom):,} bytes | runs >= {args.min_run}: {len(picks)}")
    print(f"known table found: {len(hits)}")
    for pick in hits:
        print(f"  {pick['offset']:06X} n={pick['count']:4d} {pick['known']}")
    print()
    for pick in sorted(picks, key=lambda p: -p["count"])[:20]:
        print(f"  {pick['offset']:06X} n={pick['count']:4d} {pick['first']:06X}..{pick['last']:06X} {pick['known']}")
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
