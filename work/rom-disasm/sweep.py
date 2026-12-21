#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""线性扫描补齐：代码区里被跳过的空档，从空档起点尝试解码，
链够长且以 rts / 无条件跳转 / 新分支收尾的，就把起点当作新入口种子。

这是启发式，可能把「碰巧能解出一串指令」的数据也当代码；用 `--min-insns` 控制严格度。

    python sweep.py
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
OUT = ROOT / "work" / "rom-disasm" / "out"
CODE_LOW, CODE_HIGH = 0x200, 0x70000

TERMINATORS = {"rts", "rte", "jmp", "bra.b", "bra.w", "bra.s"}


def gap_starts(code: dict[int, int], low: int = CODE_LOW, high: int = CODE_HIGH) -> list[int]:
    """code: 地址->长度。返回未覆盖区间（≥8 字节）的起点。"""
    starts: list[int] = []
    position = low
    for address in sorted(code):
        if address < position:
            position = max(position, address + code[address])
            continue
        if address - position >= 8:
            starts.append(position)
        position = address + code[address]
    if high - position >= 8:
        starts.append(position)
    return starts


def sweep_candidates(rom: bytes, code: dict[int, int], min_insns: int = 3) -> list[tuple[int, int, int]]:
    """返回 [(seed, instructions, bytes)]。

    对每个空档做「重同步」扫描：从空档起点解码，遇到 `rts` 收尾后把下一地址
    继续当作新链的起点；遇到无法解码的字节则前进 2 字节跳过（数据区）。
    一条链要 ≥min_insns 条指令、且以收尾指令结束或接上已解码代码才收。
    """
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    candidates: list[tuple[int, int, int]] = []
    for gap_start in gap_starts(code):
        address = gap_start
        chain_start = None
        count = 0
        total = 0
        control = False
        while address < CODE_HIGH:
            if address in code:
                if chain_start is not None and count >= min_insns:
                    candidates.append((chain_start, count, total))
                break
            instruction = next(md.disasm(rom[address:address + 16], address, 1), None)
            if instruction is None:
                # 数据区：放弃当前链，前移 2 字节重新对齐
                chain_start = None
                count = 0
                total = 0
                control = False
                address += 2
                continue
            if chain_start is None:
                chain_start = address
                count = 0
                total = 0
                control = False
            count += 1
            total += instruction.size
            if instruction.mnemonic in TERMINATORS:
                if count >= min_insns:
                    candidates.append((chain_start, count, total))
                chain_start = None
                address += instruction.size
                continue
            if instruction.mnemonic.startswith("b") or instruction.mnemonic in ("jsr", "dbra"):
                control = True
            address += instruction.size
            if count > 4000:
                break
    return candidates


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--min-insns", type=int, default=6)
    args = ap.parse_args()

    rom = ROM.read_bytes()
    data = json.loads((OUT / "code.json").read_text(encoding="utf-8"))
    code = {int(address): int(size) for address, size, _mnemonic, _ops in data}
    candidates = sweep_candidates(rom, code, args.min_insns)
    print(f"code bytes {sum(code.values())}, gaps start candidates {len(candidates)}")
    for start, count, total in candidates[:10]:
        print(f"  {start:06X}  {count} insns / {total} B")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
