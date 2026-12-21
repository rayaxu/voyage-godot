#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""统计清单里 jmp/jsr 的各种寻址形态，为下一步（跳转表展开）定位目标。"""
from __future__ import annotations

import collections
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
LISTING = ROOT / "work" / "rom-disasm" / "out" / "main.asm"
LINE = re.compile(r"\s*[0-9A-F]{6}:\s+(jmp|jsr)\s+(.*)$")


def main() -> int:
    forms: collections.Counter[str] = collections.Counter()
    samples: dict[str, str] = {}
    for line in LISTING.read_text(encoding="utf-8").splitlines():
        match = LINE.match(line)
        if not match:
            continue
        operand = match.group(2).split(";")[0].strip()
        key = re.sub(r"\$[0-9A-Fa-f]+", "$X", operand)
        forms[key] += 1
        samples.setdefault(key, line.strip())
    for key, count in forms.most_common(16):
        print(f"{count:6d}  {key:34s} | {samples[key]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
