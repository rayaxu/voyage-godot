#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""列出代码区（0x200–0x70000）里尚未被反汇编覆盖的字节区间，并粗分类。

    python gaps.py [--min 16]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
CODE = ROOT / "work" / "rom-disasm" / "out" / "code.json"
CODE_LOW, CODE_HIGH = 0x200, 0x70000


def classify(rom: bytes, start: int, end: int) -> str:
    data = rom[start:end]
    if not data:
        return "empty"
    kana = sum(1 for b in data if 0xA1 <= b <= 0xDF)
    sjis_half = sum(1 for b in data if 0x81 <= b <= 0x9F or 0xE0 <= b <= 0xEF)
    zero = data.count(0)
    ff = data.count(0xFF)
    even_ptr = 0
    for offset in range(0, len(data) - 3, 2):
        value = int.from_bytes(data[offset:offset + 4], "big")
        if CODE_LOW <= value < CODE_HIGH and value % 2 == 0:
            even_ptr += 1
    if kana > len(data) * 0.25:
        return "text?"
    if even_ptr >= 3 and even_ptr * 2 >= (len(data) // 4):
        return "pointer-table?"
    if zero > len(data) * 0.5:
        return "zeros?"
    if ff > len(data) * 0.5:
        return "0xFF?"
    if sjis_half > len(data) * 0.2:
        return "sjis?"
    return "data?"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--min", type=int, default=16)
    ap.add_argument("--top", type=int, default=30)
    args = ap.parse_args()

    rom = ROM.read_bytes()
    code = json.loads(CODE.read_text(encoding="utf-8"))
    covered = bytearray(CODE_HIGH - CODE_LOW)
    for address, size, _mnemonic, _ops in code:
        if CODE_LOW <= address < CODE_HIGH:
            for position in range(address, min(CODE_HIGH, address + size)):
                covered[position - CODE_LOW] = 1

    gaps = []
    position = 0
    while position < len(covered):
        if covered[position]:
            position += 1
            continue
        start = position
        while position < len(covered) and not covered[position]:
            position += 1
        if position - start >= args.min:
            gaps.append((CODE_LOW + start, CODE_LOW + position))

    total_gap = sum(end - start for start, end in gaps)
    print(f"code region {CODE_HIGH - CODE_LOW} bytes, decoded {covered.count(1)}, "
          f"gaps {total_gap} bytes in {len(gaps)} intervals")
    gaps.sort(key=lambda g: g[1] - g[0], reverse=True)
    for start, end in gaps[:args.top]:
        print(f"  {start:06X}-{end:06X}  {end - start:6d} B  {classify(rom, start, end):14s}  "
              f"{rom[start:start + 12].hex()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
