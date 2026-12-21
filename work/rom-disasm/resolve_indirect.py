#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""尝试解析 `jsr/jmp (aN)` 间接调用：在函数内做一趟很轻的寄存器数据流。

- 能静态定到代码地址的（lea xxx(pc),aN / movea.l #xxx,aN）→ 直接记目标；
- 经 `movea.l #TBL, aM; movea.l (aM, dK.w), aN; jsr (aN)` 这种跳转表的 → 记表并枚举表项；
- 从 RAM 变量（movea.l $xxxx.l, aN）取指针的 → 记 "via_ram"。

    python resolve_indirect.py
"""
from __future__ import annotations

import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
ROM_PATH = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
OUT = ROOT / "work" / "rom-disasm" / "out"

sys.path.insert(0, str(Path(__file__).resolve().parent))

CALL = re.compile(r"^\(a(\d)\)$")
LEA = re.compile(r"^\$([0-9A-Fa-f]+)\(pc\),\s*a(\d)$")
LEA_ABS = re.compile(r"^\$([0-9A-Fa-f]+)\.l,\s*a(\d)$")
MOVE_IMM = re.compile(r"^#\$([0-9A-Fa-f]+),\s*a(\d)$")
MOVE_PC = re.compile(r"^\$([0-9A-Fa-f]+)\(pc\),\s*a(\d)$")
MOVE_ABS = re.compile(r"^\$([0-9A-Fa-f]+)\.l,\s*a(\d)$")
TABLE_LOOKUP = re.compile(r"^\((a\d)(?:\s*,\s*d\d\.[wl])?\),\s*a(\d)$")
WRITE_REG = re.compile(r",\s*(a\d)$")


def resolve(code: dict, functions: set[int], rom: bytes):
    state: dict[int, tuple] = {}
    stats = Counter()
    resolved: list[tuple[int, int]] = []
    ram_sites: dict[int, int] = {}
    tables: dict[int, list[int]] = {}
    # 受保护的控制流目标：直接分支/调用目标、跳转表目标、函数指针表目标。
    # 这些地址若是「函数入口」也不重置寄存器状态（它们多是同一函数内部的标签）。
    from jump_tables import find_jump_tables
    from pointer_tables import find_pointer_tables

    targets = {t for e in code.values() for t in e.targets}
    targets |= {t for tb in find_jump_tables(code, rom) for t in tb.targets}
    targets |= {v for _s, run in find_pointer_tables(rom) for v in run}
    for address in sorted(code):
        entry = code[address]
        # 只在「不是分支目标的函数入口」重置寄存器状态；分支目标（包括扫描补出来的
        # 标签）沿用同一函数内的寄存器推断。
        if address in functions and address not in targets:
            state = {}
        mnemonic, operands = entry.mnemonic, entry.operands

        if mnemonic in ("jsr", "jmp"):
            match = CALL.match(operands)
            if match:
                register = int(match.group(1))
                value = state.get(register)
                if value is None:
                    stats["unresolved"] += 1
                elif value[0] == "code":
                    stats["code"] += 1
                    resolved.append((address, value[1]))
                elif value[0] == "table":
                    base = value[1]
                    entries = tables.setdefault(base, [])
                    if not entries:
                        cursor = base
                        while cursor + 4 <= len(rom):
                            target = int.from_bytes(rom[cursor:cursor + 4], "big")
                            if not (0x200 <= target < 0x70000 and target % 2 == 0):
                                break
                            entries.append(target)
                            cursor += 4
                    if entries:
                        stats["table"] += 1
                        for target in entries:
                            resolved.append((address, target))
                    else:
                        stats["table_empty"] += 1
                elif value[0] == "ram":
                    stats["via_ram"] += 1
                    ram_sites[address] = value[1]
            else:
                continue

        # 寄存器赋值跟踪（只认 a 寄存器）
        if mnemonic == "lea.l":
            match = LEA.match(operands)
            if match:
                state[int(match.group(2))] = ("code", int(match.group(1), 16))
            else:
                match = LEA_ABS.match(operands)
                if match:
                    state[int(match.group(2))] = ("code", int(match.group(1), 16))
                else:
                    match = WRITE_REG.search(operands)
                    if match:
                        state.pop(int(match.group(1)[1:]), None)
        elif mnemonic.startswith("move") and WRITE_REG.search(operands):
            match = MOVE_IMM.match(operands)
            if match:
                state[int(match.group(2))] = ("code", int(match.group(1), 16))
            else:
                match = MOVE_PC.match(operands)
                if match:
                    state[int(match.group(2))] = ("code", int(match.group(1), 16))
                else:
                    match = MOVE_ABS.match(operands)
                    if match:
                        state[int(match.group(2))] = ("ram", int(match.group(1), 16))
                    else:
                        match = TABLE_LOOKUP.match(operands)
                        if match:
                            source = match.group(1)
                            target_register = int(match.group(2))
                            source_value = state.get(int(source[1:]))
                            if source_value and source_value[0] == "code":
                                state[target_register] = ("table", source_value[1])
                            else:
                                state.pop(target_register, None)
                        else:
                            match = WRITE_REG.search(operands)
                            if match:
                                state.pop(int(match.group(1)[1:]), None)
        elif mnemonic in ("clr.w", "clr.l", "sub.w", "sub.l", "add.w", "add.l", "moveq"):
            match = WRITE_REG.search(operands)
            if match:
                state.pop(int(match.group(1)[1:]), None)
    return stats, resolved, ram_sites, tables


def main() -> int:
    import disasm

    rom = ROM_PATH.read_bytes()
    entries, code, functions, jump_tables, pointer_tables = disasm.build(rom)
    stats, resolved, ram_sites, tables = resolve(code, set(functions), rom)
    print("call sites:", dict(stats))
    print("resolved targets:", len({t for _s, t in resolved}))
    print("indirect dispatch tables:", len(tables), "total entries",
          sum(len(v) for v in tables.values()))
    targets = sorted({t for _s, t in resolved})
    print("top tables:")
    for base, values in sorted(tables.items(), key=lambda kv: -len(kv[1]))[:8]:
        print(f"  {base:06X}: {len(values)} entries, first {', '.join('%06X' % v for v in values[:4])}")
    payload = {
        "stats": dict(stats),
        "targets": [f"{t:06X}" for t in targets],
        "tables": {f"{b:06X}": [f"{v:06X}" for v in vals] for b, vals in tables.items()},
        "via_ram": {f"{k:06X}": f"{v:06X}" for k, v in sorted(ram_sites.items())},
    }
    (OUT / "indirect_calls.json").write_text(json.dumps(payload, ensure_ascii=False, indent=1),
                                             encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
