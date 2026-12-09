#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Hunt for dialogue inside the ROM's compressed blocks.

The static text we already found (0x1BK ... 0x1BH runs) tops out at 16 bytes,
so real dialogue has to be either compressed or stored somewhere else. This
pass decompresses every entry of every pointer table and reports the blocks
that contain font-switch markers plus a lot of kana.

    python scan_text_blocks.py --rom "D:/ai/_rom/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import io
import json
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from probe_tables import decode  # noqa: E402

KANA = set(range(0xA1, 0xE0))


def kana_bytes(blob: bytes) -> int:
    return sum(1 for b in blob if b in KANA)


def text_runs(blob: bytes, min_len: int = 8) -> int:
    """Count runs wrapped in ESC K ... ESC H."""
    runs = 0
    i = 0
    while True:
        i = blob.find(b"\x1bK", i)
        if i < 0:
            return runs
        j = i + 2
        while j < len(blob) and blob[j] in KANA:
            j += 1
        if j - i - 2 >= min_len:
            runs += 1
        i = j


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--tables", default=os.path.join(HERE, "rom_tables.json"))
    ap.add_argument("--max-per-table", type=int, default=400)
    ap.add_argument("--out", default=os.path.join(HERE, "rom_text_blocks.json"))
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    tables = json.load(io.open(args.tables, encoding="utf-8"))

    hits = []
    probed = 0
    for table in tables:
        base = table["offset"]
        count = min(table["count"], args.max_per_table)
        for index in range(count):
            addr = struct.unpack_from(">I", rom, base + index * 4)[0]
            probed += 1
            try:
                blob = decode(rom, addr)
            except Exception:
                continue
            if len(blob) < 64:
                continue
            runs = text_runs(blob)
            kana = kana_bytes(blob)
            if runs >= 2 and kana >= 24:
                hits.append({
                    "table": base, "index": index, "addr": addr,
                    "size": len(blob), "runs": runs, "kana": kana,
                    "sample": blob[:64].hex(),
                })

    hits.sort(key=lambda h: (-h["runs"], -h["kana"]))
    json.dump(hits, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"blocks probed: {probed}")
    print(f"blocks carrying kana text: {len(hits)}")
    for hit in hits[:20]:
        print(f"  table {hit['table']:06X}[{hit['index']:3d}] -> {hit['addr']:06X} "
              f"{hit['size']:6d}B runs={hit['runs']:4d} kana={hit['kana']:5d}")
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
