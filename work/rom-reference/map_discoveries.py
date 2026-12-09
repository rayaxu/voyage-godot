#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Map discovery ids 130-227 to their Japanese names in the ROM.

Found by matching pointer tables against the project's own id order:
  table 0x0980D8 (28 entries) starts at id 130  (巨石阵 / ｽﾄｰﾝ･ﾍﾝｼﾞ)
  table 0x098164 (29 entries) starts at id 165  (刺猬   / ﾊﾘﾈｽﾞﾐ)
  table 0x0981F0 (26 entries) starts at id 200  (野牛   / ﾊﾞｲｿﾝ)
Each block is contiguous, so the three cover 130-157, 165-193 and 200-225.
The remaining 15 ids sit in tables too small for the >=3 heuristic; they are
reported as gaps rather than guessed.

    python map_discoveries.py --rom <rom>
"""
from __future__ import annotations

import argparse
import io
import json
import os
import struct
import sys
from unicodedata import normalize

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = r"D:\ai\voyage-godot\voyage-catalog"
KANA = set(range(0xA1, 0xE0))

BLOCKS = [(0x0980D8, 28, 130), (0x098164, 29, 165), (0x0981F0, 26, 200)]


def text_at(rom: bytes, addr: int) -> str:
    j = addr + 2
    while j < len(rom) and rom[j] in KANA:
        j += 1
    raw = rom[addr + 2:j].decode("cp932", errors="replace")
    return normalize("NFKC", raw).strip()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", required=True)
    ap.add_argument("--out", default=os.path.join(PROJ, "data", "discovery_names_ja.json"))
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    project = json.load(io.open(os.path.join(PROJ, "data", "adventure_villages.json"), encoding="utf-8"))
    known = {int(row["id"]): row["finding"] for row in project}

    table = {}
    for base, count, first_id in BLOCKS:
        for index in range(count):
            addr = struct.unpack_from(">I", rom, base + index * 4)[0]
            discovery_id = first_id + index
            ja = text_at(rom, addr)
            if not ja:
                continue
            table[str(discovery_id)] = {
                "id": discovery_id,
                "name": known.get(discovery_id, ""),
                "name_ja": ja,
                "rom_address": "0x%06X" % addr,
                "table": "0x%06X" % base,
            }

    gaps = [i for i in range(130, 228) if str(i) not in table]
    payload = {
        "source": "MD JP ROM E040F0DA, pointer tables 0x0980D8 / 0x098164 / 0x0981F0",
        "note": "name 来自工程 adventure_villages.json，name_ja 从 ROM 表读出；gaps 是 15 个未定位到表的 id，未做猜测。",
        "mapped": len(table),
        "gaps": gaps,
        "discoveries": table,
    }
    json.dump(payload, io.open(args.out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    print(f"mapped {len(table)} / 98")
    print(f"gaps ({len(gaps)}): {gaps}")
    for key in list(table)[:6]:
        row = table[key]
        print(f"  {row['id']} {row['name']:8s} {row['name_ja']:16s} {row['rom_address']}")
    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
