#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Probe candidate pointer tables: decompress their targets and describe them.

Uses the LZ decoder reverse-engineered from the ROM's own routine at $003C5E
(same algorithm the town-layout extractor uses).

    python probe_tables.py --rom "D:/ai/_rom/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import io
import json
import os
import struct
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))


def decode(rom: bytes, ptr: int) -> bytes:
    """LZ pairs sharing a cursor with literal bytes, flags and bit words.

    Mirrors the ROM routine at $003C5E as reverse-engineered in
    work/uw2-translation-qa/extract_lisbon_coast.py:decode.
    """
    bits = pending = available = 0

    def shift(n: int) -> None:
        nonlocal bits, pending, available, ptr
        bits = (bits << n) & 0xFFFF
        if n > available:
            n -= available
            bits |= (pending & ((1 << available) - 1)) << n
            pending = int.from_bytes(rom[ptr:ptr + 2], "little")
            ptr += 2
            available = 16
        available -= n
        bits |= (pending >> available) & ((1 << n) - 1)

    shift(16)
    result = bytearray()
    while True:
        flags = rom[ptr]
        ptr += 1
        for mask in (128, 64, 32, 16, 8, 4, 2, 1):
            if flags & mask:
                if ptr >= len(rom):
                    return bytes(result)
                result.append(rom[ptr])
                ptr += 1
                continue
            if bits & 0x8000:
                length = 1
            elif bits < 0x200:
                length = 128 + ((bits >> 2) & 127)
                if length == 255:
                    return bytes(result)
                shift(13)
            else:
                count = 16 - bits.bit_length()
                length = (bits >> (15 - 2 * count)) & ((1 << (count + 1)) - 1)
                shift(2 * count)
            bits &= 0x7FFF
            if bits < 0x0800:
                dist, consumed = (bits >> 9) & 3, 7
            elif bits < 0x0C00:
                dist, consumed = 4 + ((bits >> 8) & 3), 8
            elif bits < 0x1800:
                dist, consumed = 8 + ((bits - 0x0C00) >> 7), 9
            elif bits < 0x3000:
                dist, consumed = 32 + ((bits - 0x1800) >> 6), 10
            else:
                consumed = (bits >> 12) + 8
                dist = ((bits & 0x1FFF) | 0x1000) >> (16 - consumed)
            shift(consumed)
            if dist + 1 > len(result):
                return bytes(result)
            for _ in range(length + 1):
                result.append(result[-dist - 1])
            if len(result) > 131072:
                raise ValueError("Unexpectedly large data block")


def describe(blob: bytes) -> dict:
    counts = Counter(blob[:4096])
    nibbles = Counter()
    for b in blob[:4096]:
        nibbles[b >> 4] += 1
        nibbles[b & 15] += 1
    top = nibbles.most_common(4)
    return {
        "size": len(blob),
        "mod32": len(blob) % 32 == 0,
        "tiles": len(blob) // 32 if len(blob) % 32 == 0 else 0,
        "distinct": len(counts),
        "nibble_top": [n for n, _ in top],
        "head": blob[:16].hex(),
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--tables", default=os.path.join(HERE, "rom_tables.json"))
    ap.add_argument("--limit", type=int, default=3, help="entries probed per table")
    ap.add_argument("--out", default=os.path.join(HERE, "rom_table_probe.json"))
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    tables = json.load(io.open(args.tables, encoding="utf-8"))
    report = []
    for table in tables:
        entries = []
        base = table["offset"]
        for i in range(min(args.limit, table["count"])):
            addr = struct.unpack_from(">I", rom, base + i * 4)[0]
            try:
                blob = decode(rom, addr)
            except (IndexError, ValueError):
                entries.append({"index": i, "addr": addr, "error": True})
                continue
            info = describe(blob)
            info.update({"index": i, "addr": addr, "error": False})
            entries.append(info)
        good = [e for e in entries if not e["error"]]
        if not good:
            continue
        report.append({
            "table": base,
            "count": table["count"],
            "known": table.get("known", ""),
            "sizes": [e["size"] for e in good],
            "all_mod32": all(e["mod32"] for e in good),
            "entries": entries,
        })

    json.dump(report, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"tables probed: {len(report)}")
    graphics = [r for r in report if r["all_mod32"] and r["sizes"][0] >= 512]
    print(f"looks like tile data (size%32==0, >=512B): {len(graphics)}")
    for r in graphics[:16]:
        print(f"  {r['table']:06X} n={r['count']:4d} sizes={r['sizes']} {r['known']}")
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
