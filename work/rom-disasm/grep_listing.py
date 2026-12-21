#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""在反汇编清单里按模式检索，帮助定位剧本引擎、文本渲染与 VDP 代码。"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
LISTING = ROOT / "work" / "rom-disasm" / "out" / "main.asm"


def main() -> int:
    lines = LISTING.read_text(encoding="utf-8").splitlines()
    patterns = [
        "#$c0", "#$c7", "#$c8", "#$cc", "#$24", "$ff8e78", "$ff8cb8",
        "movea.l  #$116ef4", "$ffa464", "jsr      $62cc", "$d60.l",
    ]
    for pattern in patterns:
        hits = [line for line in lines if pattern in line]
        print(f"== {pattern} : {len(hits)}")
        for line in hits[:6]:
            print("   ", line.strip())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
