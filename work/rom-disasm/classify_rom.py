#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""给整份 ROM 逐字节归类，生成覆盖率报告 coverage.md / coverage.json。

分类优先级：
1. 0x000–0x1FF 头部；
2. 代码区（0x200–0x70000）里已解码指令的字节 = code；
3. 代码区里尚未解码的 = gap（再用简单启发式标 sjis/table/zeros/data）；
4. 0x116EF4 起的指针表（21 项 + 0xFFFFFFFF 哨兵）= directory；
5. 目录指向的 7 个 SNDT 脚本块、7 个数据块、7 个对白文本子块；
6. 其余按内容粗分：Shift-JIS 文本、零填充、ASCII 字符串、指针表、数据/图形。

    python classify_rom.py
"""
from __future__ import annotations

import json
import re
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
OUT = ROOT / "work" / "rom-disasm" / "out"
META = ROOT / "work" / "rom-disasm"
DIRECTORY = 0x116EF4
CODE_LOW, CODE_HIGH = 0x200, 0x70000

SJIS_HALF = set(range(0xA1, 0xE0))
SJIS_LEAD = set(range(0x81, 0xA0)) | set(range(0xE0, 0xF0))
TEXT_END = 0x116EF4


def pointer_table_end(rom: bytes, start: int, limit: int = 0x118000) -> int:
    position = start
    while position + 4 <= limit:
        value = int.from_bytes(rom[position:position + 4], "big")
        if value < 0x200 or value >= len(rom):
            break
        position += 4
    return position


def is_sjis_text(chunk: bytes) -> bool:
    text = sum(1 for b in chunk if b in SJIS_HALF or b in SJIS_LEAD or b in (0x0A,))
    return text >= len(chunk) * 0.75


def classify_gap(rom: bytes, start: int, end: int) -> str:
    chunk = rom[start:end]
    if not chunk:
        return "empty"
    if chunk.count(0) >= len(chunk) * 0.9:
        return "zeros"
    if chunk.count(0xFF) >= len(chunk) * 0.9:
        return "0xFF"
    if is_sjis_text(chunk):
        return "sjis-text"
    printable = sum(1 for b in chunk if 0x20 <= b < 0x7F or b in (0, 0x0A, 0x0D))
    if printable >= len(chunk) * 0.85:
        return "ascii-text"
    # 16 位指针表（指向 ROM 内）
    hits = 0
    for offset in range(0, len(chunk) - 3, 2):
        value = int.from_bytes(chunk[offset:offset + 4], "big")
        if CODE_LOW <= value < len(rom) and value % 2 == 0:
            hits += 1
    if hits >= max(3, len(chunk) // 8):
        return "pointer-table"
    return "data"


def main() -> int:
    rom = ROM.read_bytes()
    size = len(rom)
    labels = bytearray(size)  # 0 = 未分类，其它 = 类别编号

    names = ["unknown", "header", "code", "gap", "directory", "sndt-script",
             "sndt-extra", "dialogue-text", "data", "sjis-text", "ascii-text",
             "zeros", "pointer-table", "0xFF"]
    index = {name: i for i, name in enumerate(names)}

    def mark(start: int, end: int, name: str) -> None:
        end = min(end, size)
        for position in range(max(0, start), end):
            labels[position] = index[name]

    mark(0, 0x200, "header")

    code = json.loads((OUT / "code.json").read_text(encoding="utf-8"))
    for address, length, _mnemonic, _ops in code:
        mark(address, address + length, "code")

    directory_end = pointer_table_end(rom, DIRECTORY)
    entries = [(DIRECTORY + i * 4) for i in range((directory_end - DIRECTORY) // 4)]
    check_count = len(entries)
    pointers = [int.from_bytes(rom[e:e + 4], "big") for e in entries]
    for position in range(DIRECTORY, directory_end):
        labels[position] = index["directory"]
    for position in range(directory_end, min(directory_end + 4, size)):
        labels[position] = index["directory"]  # 0xFFFFFFFF 哨兵

    for i in range(min(7, len(pointers))):
        mark(pointers[i], pointers[i + 1] if i + 1 < len(pointers) else directory_end, "sndt-script")
    for i in range(7, 14):
        if i + 1 < len(pointers):
            mark(pointers[i], pointers[i + 1], "sndt-extra")
    for i in range(14, len(pointers)):
        end = pointers[i + 1] if i + 1 < len(pointers) else TEXT_END
        mark(pointers[i], end, "dialogue-text")
    mark(pointers[13], pointers[14], "dialogue-text")

    gaps = []
    position = CODE_LOW
    while position < CODE_HIGH:
        if labels[position] != 0:
            position += 1
            continue
        start = position
        while position < CODE_HIGH and labels[position] == 0:
            position += 1
        kind = classify_gap(rom, start, position)
        gaps.append((start, position, kind))
        mark(start, position, "gap")

    # 代码区之外的未分类部分也粗分，并写进标签
    other_gaps = []
    kind_map = {"sjis-text": "sjis-text", "ascii-text": "ascii-text", "zeros": "zeros",
                "0xFF": "0xFF", "pointer-table": "pointer-table"}
    position = CODE_HIGH
    while position < size:
        if labels[position] != 0:
            position += 1
            continue
        start = position
        while position < size and labels[position] == 0:
            position += 1
        kind = classify_gap(rom, start, position)
        other_gaps.append((start, position, kind))
        mark(start, position, kind_map.get(kind, "data"))

    # 把 data 区按 1KB 窗口再细成 sjis-text / ascii-text / pointer-table / zeros / 0xFF
    window = 1024
    position = CODE_HIGH
    while position < size:
        if labels[position] != index["data"]:
            position += 1
            continue
        start = position
        while position < size and labels[position] == index["data"]:
            position += 1
        end = position
        cursor = start
        while cursor < end:
            window_end = min(end, cursor + window)
            chunk = rom[cursor:window_end]
            kind = classify_gap(rom, cursor, window_end)
            label = kind if kind in index else "data"
            mark(cursor, window_end, label)
            cursor = window_end

    counter: Counter[str] = Counter()
    for position in range(size):
        name = names[labels[position]] if labels[position] else "unknown"
        counter[name] += 1

    lines = ["# ROM 覆盖率报告", "",
             f"ROM：`Daikoukai Jidai II (Japan).md`，{size} 字节（2 MB）", "",
             "## 按类别", "",
             "| 类别 | 字节 | 占比 |", "|---|---:|---:|"]
    for name, count in counter.most_common():
        lines.append(f"| {name} | {count:,} | {count / size * 100:.2f}% |")
    lines += ["", "## 代码区（0x200–0x70000）", ""]
    code_bytes = sum(1 for p in range(CODE_LOW, CODE_HIGH) if names[labels[p]] == "code")
    gap_bytes = sum(e - s for s, e, _k in gaps)
    lines.append(f"- 已解码代码：{code_bytes:,} 字节（{code_bytes / (CODE_HIGH - CODE_LOW) * 100:.1f}%）")
    lines.append(f"- 未解码空档：{gap_bytes:,} 字节，{len(gaps)} 段")
    lines += ["", "| 空档 | 长度 | 粗分 |", "|---|---:|---|"]
    for start, end, kind in sorted(gaps, key=lambda g: g[0] - g[1]):
        lines.append(f"| {start:06X}–{end:06X} | {end - start} | {kind} |")

    lines += ["", "## 代码区之外未归类的部分（粗分）", "",
              "| 区间 | 长度 | 粗分 |", "|---|---:|---|"]
    for start, end, kind in sorted(other_gaps, key=lambda g: g[0] - g[1])[:60]:
        lines.append(f"| {start:06X}–{end:06X} | {end - start} | {kind} |")
    if len(other_gaps) > 60:
        lines.append(f"| … 共 {len(other_gaps)} 段 | | |")

    lines += ["", "## 说明", "",
              "- `code`：递归下降解出的指令字节（含扫描补全，可能有少量假阳性）。",
              "- `gap`：代码区里没能解码的字节；粗分为 sjis-text / ascii-text / pointer-table / zeros / data。",
              "- `directory`：0x116EF4 起的 21 项指针表（+0xFFFFFFFF 哨兵）。",
              "- `sndt-script`：目录项 0–6（7 个 SNDT 脚本块）；`sndt-extra`：项 7–13；",
              "- `dialogue-text`：项 14–20（0x0F0AB4 起的对白区）。",
              "- 其余字节归 `data`（图形 / 声音 / 不确定的表）。"]

    (META / "coverage.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    (OUT / "coverage.json").write_text(json.dumps({
        "size": size,
        "categories": dict(counter),
        "directory_entries": check_count,
        "code_gaps": [[s, e, k] for s, e, k in gaps],
        "other_gaps": [[s, e, k] for s, e, k in other_gaps],
    }, ensure_ascii=False, indent=1), encoding="utf-8")
    print("categories:", dict(counter))
    print("directory entries:", check_count, "code gaps:", len(gaps), "other gaps:", len(other_gaps))
    print("wrote", META / "coverage.md")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
