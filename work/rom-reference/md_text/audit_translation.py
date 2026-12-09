#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""独立复核 translate_zh/：行号是否与日文原稿一一对应、占位符是否逐个对上。

不信交付说明，只信两边文件本身。

    python audit_translation.py
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent
JP = ROOT / "translate"
ZH = ROOT / "translate_zh"
TOKEN = re.compile(r"\{[^}]+\}")

FILES = ["joao.txt", "ali.txt", "otto.txt", "catalina.txt", "pietro.txt",
         "ernst.txt", "guild.txt"]


def parse(path: Path) -> list[tuple[str, str, str]]:
    rows = []
    if not path.exists():
        return rows
    for raw in path.read_text(encoding="utf-8").splitlines():
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        parts = raw.split("\t")
        if len(parts) < 3:
            continue
        rows.append((parts[0].strip(), parts[1].strip(), parts[2]))
    return rows


def main() -> int:
    problems = 0
    total = 0
    for name in FILES:
        jp = parse(JP / name)
        zh = parse(ZH / name)
        total += len(zh)
        print(f"== {name}: jp {len(jp)} zh {len(zh)}")
        if len(jp) != len(zh):
            print(f"   !! 行数不一致 差 {len(zh) - len(jp)}")
            problems += 1
        jp_ids = [row[0] for row in jp]
        zh_ids = [row[0] for row in zh]
        if jp_ids != zh_ids:
            missing = [i for i in jp_ids if i not in set(zh_ids)][:5]
            extra = [i for i in zh_ids if i not in set(jp_ids)][:5]
            print(f"   !! 行号不对齐 缺{missing} 多{extra}")
            problems += 1
        jp_map = {row[0]: row[2] for row in jp}
        bad = 0
        for rid, _speaker, text in zh:
            source = jp_map.get(rid, "")
            if sorted(TOKEN.findall(source)) != sorted(TOKEN.findall(text)):
                bad += 1
                if bad <= 3:
                    print(f"   !! {rid} 占位符不符\n      jp: {source[:70]}\n      zh: {text[:70]}")
        if bad:
            print(f"   !! 占位符不符 {bad} 行")
            problems += bad
        kana = sum(1 for _rid, _s, text in zh if re.search(r"[\u3040-\u30ff]", text))
        if kana:
            print(f"   !! 仍有假名残留 {kana} 行")
            problems += kana
    print("----")
    print("总行数", total, "问题", problems)
    return 0 if problems == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
