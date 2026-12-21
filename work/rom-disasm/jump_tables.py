#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""在递归下降之后，展开 `jmp $BASE(pc, dN.w)` 这类 68K 跳转表。

典型形态（来自 0x005722 附近）：

    moveq  #$3, d1
    cmp.l  d1, d0
    bhi.w  default
    add.l  d0, d0
    move.w $5738(pc, d0.l), d0
    jmp    $5738(pc, d0.w)

表在 BASE=0x5738，每项是 16 位有符号偏移（相对 BASE）。索引上限从近处的
`cmp.l/cmpi` 判断，取不到时退化为「扫到偏移不再指向合理代码为止」。
"""
from __future__ import annotations

import re
import struct
from dataclasses import dataclass

JMP_TABLE = re.compile(r"jmp\s+\$([0-9A-Fa-f]+)\(pc,\s*d(\d)\.[wl]\)")
MOVE_TABLE = re.compile(r"move\.w\s+\$([0-9A-Fa-f]+)\(pc,\s*d(\d)\.[wl]\),\s*d\d")
CMP_REG = re.compile(r"cmp\.l\s+d(\d),\s*d(\d)")
CMP_IMM = re.compile(r"cmpi\.l\s+#\$([0-9A-Fa-f]+),\s*d(\d)")
MOVEQ = re.compile(r"moveq\s+#\$([0-9A-Fa-f]+),\s*d(\d)")
CMPW_IMM = re.compile(r"cmpi\.w\s+#\$([0-9A-Fa-f]+),\s*d(\d)")


@dataclass
class JumpTable:
    site: int
    base: int
    index_register: int
    count: int
    targets: list[int]
    reason: str


def _look_back(ordered: list, address: int, limit: int = 24):
    """按地址往前找已解码指令（ordered 是按地址排序的 Entry 列表）。"""
    import bisect
    position = bisect.bisect_left([e.address for e in ordered], address)
    start = max(0, position - limit)
    return ordered[start:position]


def find_jump_tables(code: dict, rom: bytes) -> list[JumpTable]:
    import bisect
    ordered = [code[a] for a in sorted(code)]
    addresses = [e.address for e in ordered]
    tables: list[JumpTable] = []
    for entry in ordered:
        if entry.mnemonic != "jmp":
            continue
        match = JMP_TABLE.search(f"jmp {entry.operands}")
        if not match:
            continue
        base = int(match.group(1), 16)
        register = int(match.group(2))
        before = _look_back(ordered, entry.address)
        # 必须有同一张表的 move.w 取表
        table_move = [e for e in before if
                      (m := MOVE_TABLE.search(f"{e.mnemonic} {e.operands}"))
                      and int(m.group(1), 16) == base and int(m.group(2)) == register]
        if not table_move:
            continue

        count = 0
        reason = ""
        # 往前找边界：cmp.l dN, dX 且 dN 来自 moveq，或 cmpi
        for e in reversed(before):
            text = f"{e.mnemonic} {e.operands}"
            immediate = CMP_IMM.search(text) or CMPW_IMM.search(text)
            if immediate and int(immediate.group(2)) == register:
                count = int(immediate.group(1), 16) + 1
                reason = "cmpi"
                break
            compare = CMP_REG.search(text)
            if compare and int(compare.group(2)) == register:
                bound_register = int(compare.group(1))
                # 再往前找 moveq #k, dN
                for earlier in reversed(before[:before.index(e)]):
                    move = MOVEQ.search(f"{earlier.mnemonic} {earlier.operands}")
                    if move and int(move.group(2)) == bound_register:
                        count = int(move.group(1), 16) + 1
                        reason = f"moveq #{move.group(1)}"
                        break
                if count:
                    break
        if count == 0:
            # 退路：最多读 64 项，遇到明显不合理的偏移就停
            reason = "scan"
            for index in range(64):
                position = base + index * 2
                if position + 2 > len(rom):
                    break
                offset = struct.unpack_from(">h", rom, position)[0]
                target = base + offset
                if not (0x200 <= target < len(rom)) or target % 2:
                    break
                count = index + 1

        if count <= 0 or count > 256:
            continue
        targets: list[int] = []
        for index in range(count):
            position = base + index * 2
            if position + 2 > len(rom):
                break
            offset = struct.unpack_from(">h", rom, position)[0]
            target = base + offset
            if 0x200 <= target < len(rom):
                targets.append(target)
        if not targets:
            continue
        tables.append(JumpTable(entry.address, base, register, count, targets, reason))
    return tables
