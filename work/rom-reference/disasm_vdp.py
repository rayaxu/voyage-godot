#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Disassemble around the ROM's VDP-writing routines.

The text printer has to end in a VDP data-port write, so those 40 sites are the
entry points for the search. This prints the code around one of them.

    python disasm_vdp.py --at 0x103e --span 240
"""
from __future__ import annotations

import argparse
import io
import sys

from capstone import CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000, Cs

ROM = r"D:\ai\_rom\Daikoukai Jidai II (Japan).md"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=ROM)
    ap.add_argument("--at", default="0x103e")
    ap.add_argument("--span", type=int, default=240)
    args = ap.parse_args()

    rom = io.open(args.rom, "rb").read()
    start = int(args.at, 0) - args.span // 3
    start = max(0, start & ~1)
    code = rom[start:start + args.span]

    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    md.detail = False
    for insn in md.disasm(code, start):
        print(f"{insn.address:06X}  {insn.bytes.hex():<12} {insn.mnemonic} {insn.op_str}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
