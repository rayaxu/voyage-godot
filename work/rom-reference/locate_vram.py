#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Locate VRAM inside a Genesis Plus GX libretro savestate, from the source.

core/state.c writes the machine state in this order (memcpy, no padding):

    0x00000  16        version string "GENPLUS-GX 1.7.6"
    0x00010  0x10000   work_ram   (68K main RAM)      -> confirmed by the team
    0x10010  0x2000    zram       (Z80 RAM)
    0x12010  1         zstate     (uint8)
    0x12011  4         zbank      (uint32)
    0x12015  0x10      io_reg     (uint8[16])
    0x12025  0x400     sat        (sprite attribute table)  <- vdp_context_save
    0x12425  0x10000   vram       (VRAM)
    0x22425  0x80      cram
    0x224A5  0x80      vsram
    0x22525  0x20      reg        (VDP registers)

This prints the computed offsets and renders tiles straight out of VRAM so the
layout can be eyeballed instead of guessed.

    python locate_vram.py            # boot to title, dump, render tiles
"""
from __future__ import annotations

import argparse
import ctypes
import os
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
QA = os.path.join(os.path.dirname(HERE), "uw2-translation-qa")
sys.path.insert(0, QA)

STATE_SIZE = 0xFD000
OFF_WORK_RAM = 0x10
OFF_ZRAM = OFF_WORK_RAM + 0x10000
OFF_ZSTATE = OFF_ZRAM + 0x2000
OFF_ZBANK = OFF_ZSTATE + 1
OFF_IO_REG = OFF_ZBANK + 4
OFF_SAT = OFF_IO_REG + 0x10
OFF_VRAM = OFF_SAT + 0x400
OFF_CRAM = OFF_VRAM + 0x10000
OFF_VSRAM = OFF_CRAM + 0x80
OFF_REG = OFF_VSRAM + 0x80

VRAM_SIZE = 0x10000


def md_tile(plane_bytes: bytes, palette: list[int]) -> list[list[int]]:
    """32 bytes of MD 4bpp planar tile -> 8x8 palette indices."""
    out = []
    for row in range(8):
        pixels = []
        for col in range(8):
            bit = 7 - col
            value = 0
            for plane in range(4):
                value |= ((plane_bytes[plane * 8 + row] >> bit) & 1) << plane
            pixels.append(palette[value])
        out.append(pixels)
    return out


def render_vram_sheet(vram: bytes, cram: bytes, out_path: str, first: int, count: int,
                      columns: int = 32, scale: int = 3) -> None:
    from PIL import Image

    colors = [(0, 0, 0)]
    for index in range(16):
        word = cram[index * 2] << 8 | cram[index * 2 + 1]
        colors.append((((word >> 1) & 7) * 36, ((word >> 5) & 7) * 36, ((word >> 9) & 7) * 36))

    rows = (count + columns - 1) // columns
    img = Image.new("RGB", (columns * 8, rows * 8), (20, 20, 28))
    pixels = img.load()
    for cell in range(count):
        tile_index = first + cell
        if (tile_index + 1) * 32 > len(vram):
            break
        tile = md_tile(vram[tile_index * 32:(tile_index + 1) * 32], list(range(16)))
        cx = (cell % columns) * 8
        cy = (cell // columns) * 8
        for y in range(8):
            for x in range(8):
                value = tile[y][x]
                pixels[cx + x, cy + y] = colors[value] if value else (20, 20, 28)
    img = img.resize((img.width * scale, img.height * scale), Image.Resampling.NEAREST)
    img.save(out_path)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rom", default=os.path.join(HERE, "..", "rom-local",
                                                  "Daikoukai Jidai II (Japan).md"))
    ap.add_argument("--frames", type=int, default=1400)
    ap.add_argument("--out", default=os.path.join(HERE, "vram_probe"))
    args = ap.parse_args()

    from play import Player

    os.makedirs(args.out, exist_ok=True)
    rom_zip = os.path.join(args.out, "rom.zip")
    if not os.path.exists(rom_zip):
        with zipfile.ZipFile(rom_zip, "w", zipfile.ZIP_DEFLATED) as bundle:
            bundle.write(args.rom, os.path.basename(args.rom))

    player = Player(rom_zip)
    try:
        player.run(args.frames)
        size = player.lib.retro_serialize_size()
        print(f"serialize_size {size:#x} (STATE_SIZE {STATE_SIZE:#x})")
        buf = ctypes.create_string_buffer(size)
        if not player.lib.retro_serialize(buf, size):
            print("serialize failed")
            return 1
        blob = bytes(buf.raw)
        open(os.path.join(args.out, "state.bin"), "wb").write(blob)
        player.snapshot(os.path.join(args.out, "screen.png"))

        for name, offset, length in (
            ("work_ram", OFF_WORK_RAM, 0x10000),
            ("zram", OFF_ZRAM, 0x2000),
            ("sat", OFF_SAT, 0x400),
            ("vram", OFF_VRAM, VRAM_SIZE),
            ("cram", OFF_CRAM, 0x80),
            ("vsram", OFF_VSRAM, 0x80),
            ("reg", OFF_REG, 0x20),
        ):
            chunk = blob[offset:offset + length]
            distinct = len(set(chunk))
            print(f"{name:9s} @{offset:06X} len {length:#07x} distinct {distinct:3d} "
                  f"head {chunk[:16].hex()}")
            open(os.path.join(args.out, name + ".bin"), "wb").write(chunk)

        vram = blob[OFF_VRAM:OFF_VRAM + VRAM_SIZE]
        cram = blob[OFF_CRAM:OFF_CRAM + 0x80]
        render_vram_sheet(vram, cram, os.path.join(args.out, "vram_tiles_0.png"), 0, 512)
        render_vram_sheet(vram, cram, os.path.join(args.out, "vram_tiles_512.png"), 512, 512)
        print("->", args.out)
    finally:
        player.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
