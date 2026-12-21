#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""跨函数参数传播实验：把「调用点处寄存器里的代码地址」传给被调函数，
用来解释函数入口处 `jsr (aN)` 这种沿参数 = 函数指针的调用。

    python interproc.py
"""
from __future__ import annotations

import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))

import disasm  # noqa: E402
import resolve_indirect as ri  # noqa: E402

DIRECT = re.compile(r"^\$([0-9A-Fa-f]+)\.l$|^\$([0-9A-Fa-f]+)\(pc\)$")


def direct_target(operands: str) -> int | None:
    match = DIRECT.match(operands)
    if match:
        return int(match.group(1) or match.group(2), 16)
    return None


def target_of(entry, state: dict) -> int | None:
    match = ri.CALL.match(entry.operands)
    if match:
        value = state.get(int(match.group(1)))
        if value and value[0] in ("code", "table"):
            return value[1]
        return None
    return direct_target(entry.operands)


def track(state: dict, entry) -> None:
    mnemonic, operands = entry.mnemonic, entry.operands
    if mnemonic == "lea.l":
        match = ri.LEA.match(operands) or ri.LEA_ABS.match(operands)
        if match:
            state[int(match.group(2))] = ("code", int(match.group(1), 16))
        return
    if mnemonic.startswith("move") and ri.WRITE_REG.search(operands):
        match = ri.MOVE_IMM.match(operands) or ri.MOVE_PC.match(operands)
        if match:
            state[int(match.group(2))] = ("code", int(match.group(1), 16))
            return
        match = ri.TABLE_LOOKUP.match(operands)
        if match:
            source = state.get(int(match.group(1)[1:]))
            target = int(match.group(2))
            if source and source[0] == "code":
                state[target] = ("table", source[1])
            else:
                state.pop(target, None)
            return
        match = ri.WRITE_REG.search(operands)
        if match:
            state.pop(int(match.group(1)[1:]), None)


def main() -> int:
    rom_path = Path(disasm.DEFAULT_ROM)
    rom = rom_path.read_bytes()
    entries, code, functions, tables, pointer_tables = disasm.build(rom)
    order = sorted(code)
    targets = {t for e in code.values() for t in e.targets}
    function_set = set(functions)

    incoming: dict[int, dict[int, tuple]] = {}
    for phase in range(5):
        state: dict[int, tuple] = {}
        stats: Counter[str] = Counter()
        collected: dict[int, dict[int, tuple]] = defaultdict(dict)
        for address in order:
            entry = code[address]
            if address in function_set and address not in targets:
                state = dict(incoming.get(address, {}))
            mnemonic = entry.mnemonic
            if mnemonic in ("jsr", "jmp"):
                match = ri.CALL.match(entry.operands)
                if match:
                    value = state.get(int(match.group(1)))
                    stats[value[0] if value else "unresolved"] += 1
                if mnemonic == "jsr":
                    target = target_of(entry, state)
                    if target in function_set:
                        bucket = collected[target]
                        for register, value in state.items():
                            if value[0] in ("code", "table"):
                                bucket.setdefault(register, value)
            elif mnemonic == "bsr":
                target = direct_target(entry.operands)
                if target in function_set:
                    bucket = collected[target]
                    for register, value in state.items():
                        if value[0] in ("code", "table"):
                            bucket.setdefault(register, value)
            track(state, entry)
        print(f"phase {phase}: {dict(stats)} | funcs with incoming {len(incoming)}")
        merged: dict[int, dict[int, tuple]] = {t: dict(d) for t, d in incoming.items()}
        for target, values in collected.items():
            bucket = merged.setdefault(target, {})
            for register, value in values.items():
                bucket.setdefault(register, value)
        if merged == incoming:
            print("converged")
            break
        incoming = merged
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
