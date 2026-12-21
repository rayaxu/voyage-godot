#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""对反汇编结论做几条硬校验（不依赖 godot，直接读 ROM）。

    python check_rom_facts.py
"""
from __future__ import annotations

import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
DIR = 0x116EF4

failures = 0


def check(condition: bool, label: str) -> None:
    global failures
    print(("PASS  " if condition else "FAIL  ") + label)
    if not condition:
        failures += 1


def be32(data: bytes, offset: int) -> int:
    return int.from_bytes(data[offset:offset + 4], "big")


def main() -> int:
    rom = ROM.read_bytes()
    check(len(rom) == 2097152, "ROM is 2 MB")
    check(struct.unpack_from(">I", rom, 0)[0] == 0xFFF000, "SSP is FFF000")
    check(struct.unpack_from(">I", rom, 4)[0] == 0x200, "reset vector is 0x200")

    for index, offset in enumerate([0xDA42E, 0xDD286, 0xE1DFC, 0xE5F2E, 0xE8606, 0xE9A78, 0xEB2FA]):
        check(be32(rom, DIR + index * 4) == offset, f"directory[{index}] -> SNDT block {offset:06X}")
        check(rom[offset:offset + 4] == b"SNDT", f"block {offset:06X} starts with SNDT")
    check(be32(rom, DIR + 14 * 4) == 0xF0AB4, "directory[14] -> 0x0F0AB4 (dialogue text area)")
    check(be32(rom, 0x116F48) == 0xFFFFFFFF and be32(rom, 0x116F44) == 0x10E8BA,
          "the directory has 21 entries and an 0xFFFFFFFF sentinel at 0x116F48")
    check(all(0xF0AB4 <= be32(rom, DIR + i * 4) < 0x116EF4 for i in range(14, 21)),
          "directory[14..20] all point inside the dialogue text area")

    check(rom[0x562D2:0x562D8] == bytes.fromhex("207c00116ef4"),
          "0x0562D2 is movea.l #$00116EF4, a0")
    check(struct.unpack_from(">H", rom, 0x5734)[0] == 0x4EFB, "0x5734 is jmp (d16,pc,dN.w)")
    words = struct.unpack_from(">4h", rom, 0x5738)
    check(words == (0x0008, 0x0010, 0x009E, 0x0052), f"jump table at 0x5738 has the 4 expected entries ({words})")
    check(0x5738 + words[0] == 0x5740, "table entry 0 lands on 0x5740")
    check(0x5738 + words[2] == 0x57D6, "table entry 2 lands on the default branch target 0x57D6")
    check(struct.unpack_from(">H", rom, 0x563A0)[0] == 0x2079, "script_read_byte starts with movea.l abs.l,a0")
    check(struct.unpack_from(">H", rom, 0x5733C)[0] == 0x48E7, "script_run starts with movem.l push")
    check(rom[0x5734E:0x57356] == bytes.fromhex("33fc000e00ff8e78"),
          "script_run sets $FF8E78 = 0xE (move.w #$E, $00FF8E78.l)")

    print("----")
    print("FAILURES:", failures)
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
