#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""对代码区未解码空档做穷举探测：在每个偶地址尝试解码，
看能不能解出「够长且以 rts/bra/jmp 收尾（或接上已解码代码）」的指令链。

    命中说明空档里还藏着没被任何种子触达的函数；没命中就归为数据。
    python verify_gaps.py [--min-insns 5]
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from capstone import Cs, CS_ARCH_M68K, CS_MODE_BIG_ENDIAN, CS_MODE_M68K_000

ROOT = Path(__file__).resolve().parent.parent.parent
ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
OUT = ROOT / "work" / "rom-disasm" / "out"
CODE_LOW, CODE_HIGH = 0x200, 0x70000


def gaps_from_code(code: dict[int, int]) -> list[tuple[int, int]]:
    gaps = []
    position = CODE_LOW
    for address in sorted(code):
        if address >= CODE_HIGH:
            break
        if address < position:
            position = max(position, address + code[address])
            continue
        if address - position >= 4:
            gaps.append((position, address))
        position = address + code[address]
    if CODE_HIGH - position >= 4:
        gaps.append((position, CODE_HIGH))
    return gaps


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--min-insns", type=int, default=5)
    args = ap.parse_args()

    rom = ROM.read_bytes()
    md = Cs(CS_ARCH_M68K, CS_MODE_BIG_ENDIAN | CS_MODE_M68K_000)
    data = json.loads((OUT / "code.json").read_text(encoding="utf-8"))
    code = {int(a): int(s) for a, s, _m, _o in data}
    gaps = gaps_from_code(code)
    print(f"gaps {len(gaps)}, bytes {sum(e - s for s, e in gaps)}")

    hits = []
    for start, end in gaps:
        address = start
        while address < end:
            # 从 address 起解链
            cursor = address
            count = 0
            terminated = False
            ok = True
            while cursor < end:
                ins = next(md.disasm(rom[cursor:cursor + 16], cursor, 1), None)
                if ins is None:
                    ok = False
                    break
                count += 1
                cursor += ins.size
                if ins.mnemonic in ("rts", "rte", "jmp") or ins.mnemonic.startswith("bra"):
                    terminated = True
                    break
                if count > 200:
                    break
            if ok and count >= args.min_insns and (terminated or cursor in code):
                hits.append((address, count, cursor - address, terminated))
                address = cursor
                continue
            address += 2
    print(f"hit chains {len(hits)}")
    for address, count, size, terminated in hits[:24]:
        print(f"  {address:06X}  {count:3d} insns / {size:4d} B  {'term' if terminated else 'join'}")
    (OUT / "gap_scan.json").write_text(json.dumps(
        [[a, c, s, t] for a, c, s, t in hits], indent=0), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
