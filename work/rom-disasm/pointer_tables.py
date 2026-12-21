#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""探查 ROM 里由长指针（4 字节大端）组成的函数指针表，作为下一批反汇编入口的候选。

判据：
- 连续的 ≥4 个长字，全部指向 0x200–0x70000（代码区）且目标为偶数地址；
- 目标处第一个指令的助记符属于「函数开头常见」集合；
- 目标不落在已知数据区（对白文本区 0x0F0AB4–0x116EBD、SNDT 脚本块）。

    python pointer_tables.py
"""
from __future__ import annotations

import struct
import sys
from pathlib import Path

from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
CODE_LOW, CODE_HIGH = 0x200, 0x70000
DATA_RANGES = [(0x0F0AB4, 0x116EF4), (0xDA42E, 0xEB2FA + 0x1000)]

STARTERS = {"link.w", "movem.l", "move.l", "move.w", "move.b", "movea.l", "lea.l",
            "moveq", "addq.l", "subq.l", "bra.b", "bra.w", "bra.s", "jmp", "jsr",
            "tst.l", "tst.w", "clr.l", "clr.w", "cmpi.w", "cmp.l", "or.l", "andi.l"}


def in_data(address: int) -> bool:
    return any(lo <= address < hi for lo, hi in DATA_RANGES)


def find_pointer_tables(rom: bytes) -> list[tuple[int, list[int]]]:
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)

    def is_code_ptr(value: int) -> bool:
        return CODE_LOW <= value < CODE_HIGH and value % 2 == 0

    tables = []
    index = 0x200
    while index + 16 <= len(rom):
        words = struct.unpack_from(">4I", rom, index)
        if all(is_code_ptr(v) for v in words):
            run = list(words)
            cursor = index + 16
            while cursor + 4 <= len(rom):
                value = struct.unpack_from(">I", rom, cursor)[0]
                if not is_code_ptr(value):
                    break
                run.append(value)
                cursor += 4
            if len(run) >= 4:
                tables.append((index, run))
            index = cursor
        else:
            index += 2

    kept = []
    for start, run in tables:
        good = []
        for value in run:
            if in_data(value):
                good = []
                break
            insn = next(md.disasm(rom[value:value + 8], value, 1), None)
            if insn is None or insn.mnemonic not in STARTERS:
                good = []
                break
            good.append(value)
        if len(good) >= 4:
            kept.append((start, good))
    return kept


def main() -> int:
    rom = ROM.read_bytes()
    kept = find_pointer_tables(rom)
    total = sum(len(run) for _s, run in kept)
    print(f"candidate pointer tables {len(kept)}, pointers {total}")
    for start, run in kept[:12]:
        print(f"  {start:06X}: {len(run)} x {', '.join('%06X' % v for v in run[:5])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
