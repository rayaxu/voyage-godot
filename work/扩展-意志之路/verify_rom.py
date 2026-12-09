#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Check the Will Road enhanced ROM before any extension work touches it.

The expanded content (named officers, extra ports, 39 ship classes) only exists
in this build, so every future import must start from a byte-identical copy.

    python verify_rom.py                       # checks rom/*.BIN
    python verify_rom.py --rom path/to/rom.BIN
"""
from __future__ import annotations

import argparse
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
EXPECTED_CRC = 0xC24D063B
EXPECTED_SIZE = 4_194_304


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", type=Path, default=None)
    args = ap.parse_args()

    candidates = [args.rom] if args.rom else sorted((HERE / "rom").glob("*.BIN"))
    if not candidates:
        print("no ROM found under", HERE / "rom")
        return 2

    bad = 0
    for path in candidates:
        data = path.read_bytes()
        crc = zlib.crc32(data) & 0xFFFFFFFF
        ok_crc = crc == EXPECTED_CRC
        ok_size = len(data) == EXPECTED_SIZE
        print(f"{path.name}\n  size {len(data)} {'ok' if ok_size else 'MISMATCH'}"
              f"\n  crc32 {crc:08X} {'ok' if ok_crc else 'MISMATCH (expected C24D063B)'}")
        if not (ok_crc and ok_size):
            bad += 1
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
