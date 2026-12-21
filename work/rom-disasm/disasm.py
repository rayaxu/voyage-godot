#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《大航海时代 II》MD 日版 ROM（2 MB，Mega Drive / 68000）反汇编工具。

做法：
1. 从复位向量、异常向量表里的 ROM 地址出发，做递归下降（recursive descent）反汇编；
2. 跟随 bcc/bra/bsr/jsr/jmp/dbcc 的控制流，识别函数入口（sub_XXXX）与基本块；
3. 把所有指令按地址输出成带标签与交叉引用的清单，同时导出函数表；
4. 扫描指令里落在已知文本区（0x0F0AB4–0x116EBD）与文本目录（0x116EF4）附近的立即数，
   用来定位「剧本引擎」读写对白的代码。

    python disasm.py [--rom PATH] [--out DIR]
"""
from __future__ import annotations

import argparse
import json
import re
from collections import defaultdict, deque
from pathlib import Path

from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000

from jump_tables import find_jump_tables
from pointer_tables import find_pointer_tables
from resolve_indirect import resolve as resolve_indirect_calls
from sweep import sweep_candidates

ROOT = Path(__file__).resolve().parent.parent.parent
DEFAULT_ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
DEFAULT_OUT = ROOT / "work" / "rom-disasm" / "out"

TEXT_START = 0x0F0AB4
TEXT_END = 0x116EBD
TEXT_DIR = 0x116EF4

CONDITIONAL = {
    "bcc", "bcs", "beq", "bge", "bgt", "bhi", "ble", "bls", "blt", "bmi", "bne",
    "bvc", "bvs", "bpl",
}
TERMINATORS = {"rts", "rte", "stop", "illegal", "trapv"}

# 已人工确认的关键例程（地址: (名字, 说明)）
KNOWN = {
    0x0561FA: ("text_fetch", "按文本段号 $FF8E78 查 0x116EF4 指针表取段基址，再加 $FFA464 偏移表里的消息偏移"),
    0x05649A: ("expand_macros", "展开 $n/$s/$rNN/$dNN 文本宏"),
    0x0563A0: ("script_read_byte", "读 1 字节脚本操作数并推进指针 $ff8FB0"),
    0x0563B8: ("script_read_word", "读 16 位大端脚本操作数"),
    0x0563EC: ("script_seek", "把脚本指针复位到块首 $ff8EF4 + 偏移 $FFA51C"),
    0x05733C: ("script_run", "SNDT 脚本解释器主循环（C0/CC/C8/C7 分组）"),
}


class Entry:
    __slots__ = ("address", "size", "mnemonic", "operands", "targets", "kind")

    def __init__(self, address: int, size: int, mnemonic: str, operands: str):
        self.address = address
        self.size = size
        self.mnemonic = mnemonic
        self.operands = operands
        self.targets: list[int] = []
        self.kind = "insn"


def parse_targets(mnemonic: str, operands: str) -> list[int]:
    """从操作数里取绝对地址目标（capstone 的 pc 相对已经解析成绝对地址）。"""
    targets: list[int] = []
    if mnemonic.startswith("b") or mnemonic in ("jmp", "jsr", "bsr"):
        for match in re.finditer(r"\$([0-9A-Fa-f]+)", operands):
            targets.append(int(match.group(1), 16))
    return targets


def disassemble(rom: bytes, entries: list[int]) -> tuple[dict[int, Entry], list[int]]:
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    code: dict[int, Entry] = {}
    functions: set[int] = set(entries)
    queue: deque[int] = deque(entries)
    seen_entries: set[int] = set()

    while queue:
        address = queue.popleft()
        if address in seen_entries:
            continue
        seen_entries.add(address)
        while 0x200 <= address < len(rom):
            if address in code:
                break
            chunk = rom[address:address + 16]
            insn = next(md.disasm(chunk, address, 1), None)
            if insn is None:
                break
            entry = Entry(insn.address, insn.size, insn.mnemonic, insn.op_str)
            entry.targets = parse_targets(insn.mnemonic, insn.op_str)
            code[address] = entry
            mnemonic = insn.mnemonic
            next_address = address + insn.size

            if mnemonic == "jsr" or mnemonic == "bsr":
                for target in entry.targets:
                    if 0x200 <= target < len(rom):
                        functions.add(target)
                        queue.append(target)
                address = next_address
                continue
            if mnemonic == "jmp":
                for target in entry.targets:
                    if 0x200 <= target < len(rom):
                        queue.append(target)
                break  # 间接 jmp 或跳转表，直线代码到此为止
            if mnemonic == "bra":
                for target in entry.targets:
                    if 0x200 <= target < len(rom):
                        queue.append(target)
                break
            if mnemonic in CONDITIONAL:
                for target in entry.targets:
                    if 0x200 <= target < len(rom):
                        queue.append(target)
                address = next_address
                continue
            if mnemonic in ("dbra", "dbf", "dbcc") or mnemonic.startswith("db"):
                for target in entry.targets:
                    if 0x200 <= target < len(rom):
                        queue.append(target)
                address = next_address
                continue
            if mnemonic in TERMINATORS:
                break
            address = next_address
    return code, sorted(functions)


def collect_entry_points(rom: bytes) -> list[int]:
    points: list[int] = []
    # 异常向量表：0x000–0x0FF，每个 4 字节长指针
    for offset in range(0, 0x100, 4):
        value = int.from_bytes(rom[offset:offset + 4], "big")
        if 0x200 <= value < len(rom):
            points.append(value)
    # 函数序言：link a6,#-N / link a5,#-N —— 间接调用（函数指针表）的入口只能这样捞
    for pattern in (b"\x4e\x56", b"\x4e\x55"):
        index = rom.find(pattern, 0x200)
        while index != -1:
            points.append(index)
            index = rom.find(pattern, index + 1)
    return sorted(set(points))


def build(rom: bytes):
    """返回 (entries, code, functions, tables, pointer_tables)。"""
    entries = collect_entry_points(rom)
    entries = sorted(set(entries))
    pointer_tables = find_pointer_tables(rom)
    pointer_targets = sorted({v for _start, run in pointer_tables for v in run} - set(entries))
    entries = sorted(set(entries) | set(pointer_targets))
    tables = []
    code, functions = disassemble(rom, entries)
    for _round in range(40):
        tables = find_jump_tables(code, rom)
        new_targets = sorted({t for table in tables for t in table.targets} - set(entries))
        # 间接调用（寄存器里的函数指针 / 32 位指针表）
        _stats, resolved_pairs, _ram, _dispatch_tables = resolve_indirect_calls(
            code, set(functions), rom)
        indirect_targets = sorted({t for _site, t in resolved_pairs} - set(entries))
        # 线性扫描补齐：空档起点能解出一串指令并收尾的，当作入口
        swept = sweep_candidates(rom, {a: e.size for a, e in code.items()})
        sweep_targets = sorted({s for s, _count, _total in swept} - set(entries))
        if not new_targets and not indirect_targets and not sweep_targets:
            break
        entries = sorted(set(entries) | set(new_targets) | set(indirect_targets) | set(sweep_targets))
        code, functions = disassemble(rom, entries)
    code, functions = disassemble(rom, entries)
    return entries, code, functions, tables, pointer_tables


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=str(DEFAULT_ROM))
    ap.add_argument("--out", default=str(DEFAULT_OUT))
    args = ap.parse_args()

    rom = Path(args.rom).read_bytes()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    entries, code, functions, tables, pointer_tables = build(rom)
    print(f"entry points {len(entries)}, decoded instructions {len(code)}, functions {len(functions)}")
    (out / "code.json").write_text(
        json.dumps([[e.address, e.size, e.mnemonic, e.operands] for e in
                    (code[a] for a in sorted(code))], ensure_ascii=False),
        encoding="utf-8")

    # 交叉引用：谁跳到了这里
    xrefs: dict[int, list[int]] = defaultdict(list)
    for entry in code.values():
        for target in entry.targets:
            xrefs[target].append(entry.address)

    # 标签：函数入口 sub_、分支目标 loc_、其余目标 unk_
    labels: dict[int, str] = {}
    for address in sorted(code):
        if address in KNOWN:
            labels[address] = KNOWN[address][0]
        elif address in functions:
            labels[address] = f"sub_{address:06X}"
    for entry in code.values():
        for target in entry.targets:
            if target in code and target not in labels:
                labels[target] = f"loc_{target:06X}"

    lines: list[str] = []
    lines.append("; Daikoukai Jidai II (Japan) - Mega Drive / 68000 disassembly")
    lines.append(f"; ROM {len(rom)} bytes, entry points {len(entries)}, "
                 f"instructions {len(code)}, functions {len(functions)}")
    lines.append("; Generated by work/rom-disasm/disasm.py (recursive descent, capstone)")
    lines.append("")

    # 数据表注释：跳转表（16 位偏移）与 32 位分派表（长指针）在清单里标出来
    _stats, _resolved, _ram, dispatch_tables = resolve_indirect_calls(code, set(functions), rom)
    table_notes: dict[int, list[str]] = {}
    for table in tables:
        text = ("; === data: jump table (16-bit offsets, %d entries, bound: %s) ===\n"
                ";     %s" % (table.count, table.reason,
                               ", ".join("%06X" % t for t in table.targets)))
        table_notes.setdefault(table.base, []).append(text)
    for base, entries_list in dispatch_tables.items():
        text = ("; === data: dispatch table (%d long pointers) ===\n;     %s"
                % (len(entries_list), ", ".join("%06X" % t for t in entries_list[:64])
                   + (" …" if len(entries_list) > 64 else "")))
        table_notes.setdefault(base, []).append(text)
    for start, run in pointer_tables:
        text = ("; === data: pointer table (%d long pointers) ===\n;     %s"
                % (len(run), ", ".join("%06X" % v for v in run[:64])
                   + (" …" if len(run) > 64 else "")))
        table_notes.setdefault(start, []).append(text)
    pending = sorted(table_notes)
    pending_index = 0

    previous_data = None
    for address in sorted(code):
        while pending_index < len(pending) and pending[pending_index] < address:
            base = pending[pending_index]
            pending_index += 1
            lines.append("")
            lines.append(f"tbl_{base:06X}:")
            for note in table_notes[base]:
                lines.extend(note.split("\n"))
        entry = code[address]
        if previous_data is not None and address != previous_data:
            gap = address - previous_data
            if gap > 0:
                lines.append(f"; --- unanalyzed / data: {previous_data:06X}-{address:06X} ({gap} bytes) ---")
        if address in labels:
            lines.append("")
            lines.append(f"{labels[address]}:")
        target_names = [labels.get(t, f"${t:06X}") for t in entry.targets]
        comment = ""
        if target_names:
            comment = "  ; -> " + ", ".join(target_names)
        lines.append(f"  {address:06X}: {entry.mnemonic:<8} {entry.operands}{comment}")
        previous_data = address + entry.size
    while pending_index < len(pending):
        base = pending[pending_index]
        pending_index += 1
        lines.append("")
        lines.append(f"tbl_{base:06X}:")
        for note in table_notes[base]:
            lines.extend(note.split("\n"))

    listing = out / "main.asm"
    listing.write_text("\n".join(lines) + "\n", encoding="utf-8")

    symbols = {
        "entry_points": [f"{a:06X}" for a in entries],
        "functions": [{"address": f"{a:06X}", "name": KNOWN.get(a, ("", ""))[0],
                       "note": KNOWN.get(a, ("", ""))[1],
                       "xrefs": len(xrefs.get(a, []))} for a in functions],
        "known": {f"{a:06X}": {"name": name, "note": note} for a, (name, note) in KNOWN.items()},
        "jump_tables": [{"site": f"{t.site:06X}", "base": f"{t.base:06X}", "count": t.count,
                         "targets": [f"{x:06X}" for x in t.targets], "bound": t.reason}
                        for t in tables],
    }
    covered_bytes = sum(e.size for e in code.values())
    stats = {
        "rom_bytes": len(rom),
        "instructions": len(code),
        "functions": len(functions),
        "entry_points": len(entries),
        "jump_tables": len(tables),
        "covered_bytes": covered_bytes,
        "coverage": round(covered_bytes / len(rom), 4),
    }
    (out / "stats.json").write_text(json.dumps(stats, ensure_ascii=False, indent=1), encoding="utf-8")
    print("stats", stats)
    (out / "symbols.json").write_text(json.dumps(symbols, ensure_ascii=False, indent=1), encoding="utf-8")

    # 文本区引用：只认「取地址」的指令（lea / movea / pea），排除 #$F4240 这种恰巧落在
    # 文本区间的数值常量（1,000,000 的十六进制正好在 0x0F0AB4–0x116EBD 之内）。
    text_refs = []
    for entry in code.values():
        if not entry.mnemonic.startswith(("lea", "movea", "pea")):
            continue
        for match in re.finditer(r"\$([0-9A-Fa-f]+)", entry.operands):
            value = int(match.group(1), 16)
            if TEXT_START <= value < TEXT_END or value == TEXT_DIR or 0x116EE0 <= value <= 0x117200:
                text_refs.append({"address": f"{entry.address:06X}", "insn": f"{entry.mnemonic} {entry.operands}",
                                  "value": f"{value:06X}"})
    (out / "text_refs.json").write_text(json.dumps(text_refs, ensure_ascii=False, indent=1), encoding="utf-8")
    print("text-area references:", len(text_refs))
    for row in text_refs[:20]:
        print("  ", row["address"], row["insn"])
    print("wrote", listing)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
