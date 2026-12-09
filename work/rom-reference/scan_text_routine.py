#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Dump the code around every VDP data-port write and flag string-reading ones.

A text routine must read characters from memory before it pushes tiles to the
VDP, so the interesting sites are the ones whose neighbourhood contains a
`move.b (aN)+, dN` style post-increment load.

    python scan_text_routine.py
"""
from __future__ import annotations

import io
import os
import sys

from capstone import CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000, Cs

HERE = os.path.dirname(os.path.abspath(__file__))
ROM = r"D:\ai\_rom\Daikoukai Jidai II (Japan).md"
SITES = [0x2A0, 0x103E, 0x10E4, 0x1236, 0x133C, 0x1344, 0x138E, 0x1406]


def main() -> int:
    rom = io.open(ROM, "rb").read()
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)

    out = io.open(os.path.join(HERE, "vdp_sites.txt"), "w", encoding="utf-8")
    flagged = []
    for site in SITES:
        start = max(0, (site - 0x180) & ~1)
        code = rom[start:site + 0x80]
        lines = []
        post = 0
        for insn in md.disasm(code, start):
            lines.append(f"{insn.address:06X}  {insn.bytes.hex():<12} {insn.mnemonic} {insn.op_str}")
            if "+" in insn.op_str and insn.mnemonic.startswith("move.b"):
                post += 1
        out.write(f"\n===== site {site:06X} | move.b (aN)+ count = {post} =====\n")
        out.write("\n".join(lines) + "\n")
        if post:
            flagged.append((site, post))
    out.close()

    print("sites with post-increment byte loads:")
    for site, count in flagged:
        print(f"  {site:06X}  {count}")
    print("->", os.path.join(HERE, "vdp_sites.txt"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
