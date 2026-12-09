#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Dump and decode the dialogue block found at table 0DA43F entry 2.

The block decompresses to ~120 KB and holds ESC-K runs, which is how the ROM
marks Japanese text: half-width katakana in the 0xA1-0xDF byte range, plus
control codes and non-cp932 kanji indexes.

    python dump_dialogue.py --rom <rom> --out <dir>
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

TABLE = 0x0DA43F
INDEX = 2


def render(blob: bytes) -> str:
    """Half-width kana as-is, ASCII as-is, everything else as a marker."""
    out = []
    for b in blob:
        if 0xA1 <= b <= 0xDF:
            out.append(chr(b))
        elif b == 0x1B:
            out.append("\x1b")
        elif 0x20 <= b < 0x7F:
            out.append(chr(b))
        elif b == 0x00:
            out.append("|")
        elif b == 0xFF:
            out.append("~")
        else:
            out.append("?")
    return "".join(out)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--out", default=os.path.join(HERE, "dialogue"))
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    addr = struct.unpack_from(">I", rom, TABLE + INDEX * 4)[0]
    blob = decode(rom, addr)
    os.makedirs(args.out, exist_ok=True)
    io.open(os.path.join(args.out, "block.bin"), "wb").write(blob)

    text = render(blob)
    io.open(os.path.join(args.out, "block.txt"), "w", encoding="utf-8").write(text)

    # split on ESC K so each run can be looked at separately
    runs = []
    start = 0
    while True:
        pos = text.find("\x1bK", start)
        if pos < 0:
            break
        end = text.find("\x1bH", pos)
        if end < 0:
            end = min(len(text), pos + 200)
        runs.append({"offset": pos, "text": text[pos + 2:end]})
        start = end + 2

    io.open(os.path.join(args.out, "runs.json"), "w", encoding="utf-8").write(
        json.dumps(runs, ensure_ascii=False, indent=1))

    print(f"block {len(blob):,} bytes from {addr:06X}")
    print(f"kana runs: {len(runs)}")
    for run in runs[:12]:
        print(f"  {run['offset']:6d}  {run['text'][:70]}")
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
