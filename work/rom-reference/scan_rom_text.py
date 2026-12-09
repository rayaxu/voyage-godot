#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Locate Shift-JIS text regions inside the Japanese MD ROM.

The ROM keeps its strings as cp932 with a 0x00 terminator (that is how the
existing tables in work/uw2-translation-qa decode names), so dialogue is
expected to sit in the same encoding. This pass finds every run of
double-byte characters long enough to be prose and reports where they live.

    python scan_rom_text.py --rom "D:/ai/_rom/Daikoukai Jidai II (Japan).md"
"""
from __future__ import annotations

import argparse
import io
import json
import os
import re
import sys

KANA = re.compile(r"[\u3041-\u309f\u30a1-\u30fa\u30fc]")
HAN = re.compile(r"[\u4e00-\u9fff]")
# Shift-JIS lead bytes for double-byte characters.
LEAD = set(range(0x81, 0xA0)) | set(range(0xE0, 0xF0))


def runs_of_dbcs(data: bytes, min_chars: int = 6) -> list[tuple[int, int]]:
    """Return (start, byte_end) of runs holding >= min_chars double-byte chars."""
    out: list[tuple[int, int]] = []
    i = 0
    n = len(data)
    start = -1
    chars = 0
    last_good = -1
    while i < n - 1:
        lead = data[i]
        trail = data[i + 1]
        if lead in LEAD and 0x40 <= trail <= 0xFC and trail != 0x7F:
            if start < 0:
                start = i
                chars = 0
            chars += 1
            i += 2
            last_good = i
            continue
        if start >= 0:
            # allow single-byte gaps (space, digits, 0x1b control codes)
            if data[i] in (0x20, 0x1B) or 0x30 <= data[i] <= 0x39 or 0x41 <= data[i] <= 0x5A:
                i += 1
                continue
            if chars >= min_chars:
                out.append((start, last_good))
            start = -1
            chars = 0
        i += 1
    if start >= 0 and chars >= min_chars:
        out.append((start, last_good))
    return out


def decode(blob: bytes) -> str:
    text = blob.replace(b"\x1bK", b"").replace(b"\x1bH", b"").replace(b"\x1b", b"")
    return text.decode("cp932", errors="replace")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "rom_text_runs.json"))
    ap.add_argument("--min-chars", type=int, default=6)
    args = ap.parse_args()

    data = io.open(args.rom, "rb").read()
    runs = runs_of_dbcs(data, args.min_chars)
    rows = []
    kana_runs = 0
    for start, end in runs:
        text = decode(data[start:end])
        kana = len(KANA.findall(text))
        han = len(HAN.findall(text))
        if kana == 0:
            continue
        kana_runs += 1
        rows.append({"offset": start, "end": end, "bytes": end - start,
                     "chars": len(text), "kana": kana, "han": han, "text": text})

    json.dump(rows, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    total_bytes = sum(r["bytes"] for r in rows)
    print(f"rom bytes      : {len(data):,}")
    print(f"dbcs runs      : {len(runs):,}")
    print(f"kana-bearing   : {kana_runs:,}  ({total_bytes:,} bytes)")
    print(f"-> {args.out}")
    print()
    for r in rows[:25]:
        print(f"  {r['offset']:06X}  {r['chars']:3d}ch  {r['text'][:56]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
