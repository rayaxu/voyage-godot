#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把反汇编结果导出成 Genesis Recomp（mstan/segagenesisrecomp）能吃的配置。

产物全部在 work/rom-disasm/recomp/：
  symbols.csv                  —— 地址->名字 对照表：函数 / 表 / 数据块，带大小与调用者
  annotations_from_disasm.csv  —— Genesis Recomp 的 annotations 格式（address,name）
  game.toml                    —— [game] / [functions] / [ram_layout]
  dkj2.disasm_seeds.toml       —— [functions].extra（全部函数入口）
  dkj2.disasm_jumptables.toml  —— [[jump_table]]（86 张 pcrel16 + 57 张 abs + 21 张指针表）
  dkj2.disasm_protected.toml   —— [[protected_range]]（头部、代码区空档、0x70000 以上）
  code_addrs.txt               —— 全部已解码指令的起始地址（code_addrs_file）
  export_manifest.json         —— 本次导出的统计（自检用）

用法： python work/rom-disasm/export_recomp.py
"""
from __future__ import annotations

import csv
import json
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
sys.path.insert(0, str(HERE))

import disasm  # noqa: E402
from resolve_indirect import resolve as resolve_indirect_calls  # noqa: E402
from verify_gaps import gaps_from_code  # noqa: E402

ROM_PATH = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
OUT = HERE / "recomp"
DIRECTORY = 0x116EF4
TEXT_END = 0x116EF4
PREFIX = "dkj2"


def read_directory(rom: bytes) -> tuple[list[int], int]:
    """21 个长指针 + 0xFFFFFFFF 哨兵；返回 (指针列表, 哨兵地址)。"""
    pointers: list[int] = []
    position = DIRECTORY
    while position + 4 <= len(rom):
        value = int.from_bytes(rom[position:position + 4], "big")
        if value < 0x200 or value >= len(rom) or value == 0xFFFFFFFF:
            break
        pointers.append(value)
        position += 4
    return pointers, position


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    rom = ROM_PATH.read_bytes()
    entries, code, functions, jump_tables, pointer_tables = disasm.build(rom)
    _stats, _resolved, _ram, dispatch_tables = resolve_indirect_calls(code, set(functions), rom)

    xrefs: dict[int, list[int]] = defaultdict(list)
    for entry in code.values():
        for target in entry.targets:
            xrefs[target].append(entry.address)

    # 只导出代码区（0x200–0x70000）。prologue 扫描在数据区误命中的 12 个入口
    # （0x70000 以上）是假阳性，与 protected_range 冲突，全部剔除。
    stray_functions = sorted(a for a in functions if a >= 0x70000)
    stray_instructions = sorted(a for a in code if a >= 0x70000)
    functions_in_region = set(a for a in functions if 0x200 <= a < 0x70000)
    code_in_region = {a: e for a, e in code.items() if 0x200 <= a < 0x70000}

    rows: list[tuple[str, str, str, int, int, str, str]] = []
    # (address, name, kind, size_bytes, callers, callers_sample, note)

    # ---- 函数 ----
    funcs = sorted(functions_in_region)
    for index, address in enumerate(funcs):
        next_address = funcs[index + 1] if index + 1 < len(funcs) else None
        span = next_address - address if next_address else 0
        known_name, known_note = disasm.KNOWN.get(address, (None, ""))
        name = known_name or f"sub_{address:06X}"
        callers = sorted(set(xrefs.get(address, [])))
        sample = "; ".join(f"{a:06X}" for a in callers[:3])
        rows.append((f"{address:06X}", name, "function", span, len(callers), sample, known_note))

    # ---- 表（跳转表 / 32 位分派表 / 函数指针表）----
    seen_tables: set[int] = set()
    for table in jump_tables:
        base = table.base
        if base in seen_tables:
            continue
        seen_tables.add(base)
        note = f"jump table (16-bit pcrel offsets), {table.count} entries, bound: {table.reason}, site {table.site:06X}"
        rows.append((f"{base:06X}", f"tbl_{base:06X}", "jump_table", table.count * 2, 0, "", note))
    for base, targets in sorted(dispatch_tables.items()):
        if base in seen_tables:
            continue
        seen_tables.add(base)
        note = f"dispatch table (32-bit pointers), {len(targets)} entries"
        rows.append((f"{base:06X}", f"tbl_{base:06X}", "dispatch_table", len(targets) * 4, 0, "", note))
    for base, targets in pointer_tables:
        if base in seen_tables:
            continue
        seen_tables.add(base)
        note = f"function pointer table (32-bit pointers), {len(targets)} entries"
        rows.append((f"{base:06X}", f"tbl_{base:06X}", "pointer_table", len(targets) * 4, 0, "", note))

    # ---- 结构数据块 ----
    pointers, sentinel = read_directory(rom)
    rows.append(("000000", "header", "header", 0x200, 0, "", "Mega Drive header + exception vectors"))
    for index in range(min(7, len(pointers))):
        end = pointers[index + 1] if index + 1 < len(pointers) else sentinel
        rows.append((f"{pointers[index]:06X}", f"sndt_script_{index}", "sndt_script", end - pointers[index],
                     0, "", "SNDT scenario script block"))
    for index in range(7, 14):
        if index + 1 < len(pointers):
            rows.append((f"{pointers[index]:06X}", f"sndt_extra_{index - 7}", "sndt_extra",
                         pointers[index + 1] - pointers[index], 0, "", "SNDT-adjacent data block"))
    for index in range(14, len(pointers)):
        end = pointers[index + 1] if index + 1 < len(pointers) else TEXT_END
        rows.append((f"{pointers[index]:06X}", f"dialogue_text_{index - 14}", "dialogue_text",
                     end - pointers[index], 0, "", "Shift-JIS dialogue text sub-block"))
    rows.append((f"{DIRECTORY:06X}", "directory", "directory", sentinel + 4 - DIRECTORY, 0, "",
                 f"{len(pointers)} pointers + 0xFFFFFFFF sentinel"))

    rows.sort(key=lambda r: (int(r[0], 16), r[2]))
    with (OUT / "symbols.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(["address", "name", "kind", "size_bytes", "callers", "callers_sample", "note"])
        writer.writerows(rows)

    # ---- Genesis Recomp annotations（地址,名字；只放代码标签）----
    lines = ["# Daikoukai Jidai II (Japan) - code labels exported from work/rom-disasm",
             "# format: address,name  (Genesis Recomp annotations_from_disasm.csv)"]
    for address in funcs:
        name = disasm.KNOWN.get(address, (None, ""))[0] or f"sub_{address:06X}"
        lines.append(f"{address:06X},{name}")
    (OUT / "annotations_from_disasm.csv").write_text("\n".join(lines) + "\n", encoding="utf-8")

    # ---- code_addrs.txt ----
    (OUT / "code_addrs.txt").write_text(
        "\n".join(f"{address:06X}" for address in sorted(code_in_region)) + "\n", encoding="utf-8")

    # ---- seeds ----
    seed_lines = [
        f"# {PREFIX}.disasm_seeds.toml - generated by work/rom-disasm/export_recomp.py",
        "# Every function entry found by the disassembly (vectors, link-prologue seeds,",
        "# jump-table targets, indirect-call targets, pointer-table targets, gap-sweep seeds).",
        "",
        "[functions]",
        "extra = [",
    ]
    for address in funcs:
        name = disasm.KNOWN.get(address, (None, ""))[0] or f"sub_{address:06X}"
        seed_lines.append(f"    0x{address:06X},   # {name}")
    seed_lines.append("]")
    (OUT / f"{PREFIX}.disasm_seeds.toml").write_text("\n".join(seed_lines) + "\n", encoding="utf-8")

    # ---- jump tables ----
    jt_lines = [
        f"# {PREFIX}.disasm_jumptables.toml - generated by work/rom-disasm/export_recomp.py",
        f"# {len(jump_tables)} pcrel16 (16-bit offsets relative to table base, indexed by dX.w)",
        f"# {len(dispatch_tables)} abs dispatch tables (32-bit absolute pointers)",
        f"# {len(pointer_tables)} function-pointer tables (32-bit absolute pointers)",
        "# All targets are already listed in dkj2.disasm_seeds.toml [functions].extra.",
        "",
    ]
    seen: set[int] = set()
    for table in jump_tables:
        if table.base in seen:
            continue
        seen.add(table.base)
        jt_lines += [
            "[[jump_table]]",
            f"start  = 0x{table.base:06X}",
            f"end    = 0x{table.base + table.count * 2:06X}",
            "stride = 2",
            "format = \"pcrel16\"",
            f"# {table.count} entries, bound: {table.reason}, site {table.site:06X}",
            "",
        ]
    for base, targets in sorted(dispatch_tables.items()):
        if base in seen:
            continue
        seen.add(base)
        jt_lines += [
            "[[jump_table]]",
            f"start  = 0x{base:06X}",
            f"end    = 0x{base + len(targets) * 4:06X}",
            "stride = 4",
            "format = \"abs\"",
            f"# dispatch table, {len(targets)} entries",
            "",
        ]
    for base, targets in pointer_tables:
        if base in seen:
            continue
        seen.add(base)
        jt_lines += [
            "[[jump_table]]",
            f"start  = 0x{base:06X}",
            f"end    = 0x{base + len(targets) * 4:06X}",
            "stride = 4",
            "format = \"abs\"",
            f"# function pointer table, {len(targets)} entries",
            "",
        ]
    (OUT / f"{PREFIX}.disasm_jumptables.toml").write_text("\n".join(jt_lines) + "\n", encoding="utf-8")

    # ---- protected ranges ----
    gaps = gaps_from_code({address: entry.size for address, entry in code.items()})
    prot_lines = [
        f"# {PREFIX}.disasm_protected.toml - generated by work/rom-disasm/export_recomp.py",
        "# Ranges that must not be promoted to code: header, verified data gaps inside",
        "# the code region, and everything above 0x70000 (text / SNDT blocks / graphics).",
        "",
    ]
    prot_lines += ["[[protected_range]]", "lo = 0x000000", "hi = 0x0001FF", ""]
    for lo, hi in gaps:
        prot_lines += ["[[protected_range]]", f"lo = 0x{lo:06X}", f"hi = 0x{hi - 1:06X}", ""]
    prot_lines += ["[[protected_range]]", "lo = 0x070000", "hi = 0x1FFFFF", ""]
    (OUT / f"{PREFIX}.disasm_protected.toml").write_text("\n".join(prot_lines) + "\n", encoding="utf-8")

    # ---- game.toml ----
    game_toml = f'''# game.toml - Daikoukai Jidai II (Japan), Sega Mega Drive / Genesis
# 68000, 2,097,152-byte ROM, CRC32 0xE040F0DA, "SEGA MEGA DRIVE" header, no SRAM.
# Generated by work/rom-disasm/export_recomp.py against mstan/segagenesisrecomp's
# game_config.c schema (master, 2026-12). Numbers are lowercase hex offsets.
# Scope: this config describes the disassembly evidence; it is not yet a runnable port.

[game]
output_prefix = "{PREFIX}"
# Function labels (one address per line: address,name). Names are sub_XXXXXX except
# the six hand-verified script-engine routines listed in symbols.csv.
annotations = "annotations_from_disasm.csv"
# All decoded instruction starts; gates boundary-split promotion during discovery.
code_addrs_file = "code_addrs.txt"
discovery_files = [
    "{PREFIX}.disasm_seeds.toml",
    "{PREFIX}.disasm_jumptables.toml",
    "{PREFIX}.disasm_protected.toml",
]

# Per-game RAM layout for the shared runner (see runner/game_layout.h).
# Only initial_ssp is confirmed (reset vector at 0x000000). The other fields
# are still unknown for this game and left 0 (= feature disabled).
[ram_layout]
initial_ssp = 0xFFF000

[functions]
extra = []
blacklist = []
'''
    (OUT / "game.toml").write_text(game_toml, encoding="utf-8")

    from collections import Counter
    kinds = Counter(row[2] for row in rows)
    manifest = {
        "rom": ROM_PATH.name,
        "rom_bytes": len(rom),
        "prefix": PREFIX,
        "functions": len(functions_in_region),
        "instructions": len(code_in_region),
        "stray_functions_excluded": len(stray_functions),
        "stray_instructions_excluded": len(stray_instructions),
        "jump_tables_pcrel16": kinds["jump_table"],
        "dispatch_tables_abs": kinds["dispatch_table"],
        "pointer_tables_abs": kinds["pointer_table"],
        "pointer_tables_detected_raw": len(pointer_tables),
        "protected_ranges": len(gaps) + 2,
        "symbols_rows": len(rows),
        "symbols_by_kind": dict(kinds),
        "named_functions": [name for name, _note in disasm.KNOWN.values()],
    }
    (OUT / "export_manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=1),
                                              encoding="utf-8")
    print(json.dumps(manifest, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
