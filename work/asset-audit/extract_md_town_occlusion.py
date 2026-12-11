#!/usr/bin/env python3
"""Measure town foreground masks in the JP MD ROM using Genesis Plus GX.

Run with Python and Pillow, using the same ROM and core as extract_md_rooms.py.
The only output is md_town_foreground_tiles.json. Use --check to reproduce it
without writing. ROM patterns supply opacity bits; the game uses its town PNGs
for color.
"""

from __future__ import annotations

import argparse
from contextlib import closing
import ctypes as c
from functools import cache
import json
from pathlib import Path
from struct import unpack_from
import sys
from zlib import crc32

sys.dont_write_bytecode = True

from extract_md_rooms import (
    CATALOG, CLOCK, DEFAULT_ROM, INSIDE, PLAYER_SAT, ROM_CRC32, ROOM_MAP_RAM,
    RomPlayer, VDPFrame, decode, require,
)
from extract_md_towns import DIRECTORY


DATA = CATALOG / "data"
OUTPUT = DATA / "md_town_foreground_tiles.json"
TOWNS = 100
SIDE = 32
TILE = 16
PORT_RAM = 0x17 ^ 1  # Genesis Plus GX stores 68K byte pairs swapped.
BEFORE_TOWN_LOAD = 2220
TOWN_LOAD_FRAMES = 280
ROCCO_FRAME = 2587
WALKABLE_LISBON_FRAME = 6650
PRIORITY = 0x8000


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def replay_until(player: RomPlayer, inputs: list, last: int) -> None:
    for first, end, *buttons in inputs:
        if first > last:
            break
        if end <= player.frames + 1:
            continue
        if first > player.frames + 1:
            player.run(first - player.frames - 1)
        player.run(min(end, last + 1) - player.frames - 1, *buttons)
    if last > player.frames:
        player.run(last - player.frames)


def town_layouts(rom: bytes) -> dict[str, tuple[int, bytes]]:
    native = {}
    for port in range(TOWNS):
        address, = unpack_from(">I", rom, DIRECTORY + 4 * port)
        layout = bytes(decode(rom, address))
        require(len(layout) == SIDE * SIDE and layout not in native,
                f"Unexpected town layout at ROM port {port}")
        native[layout] = port

    layouts = {}
    for atlas in sorted((CATALOG / "art" / "towns").glob("*.png")):
        rows = read_json(DATA / f"{atlas.stem}_tiles.json")
        require(len(rows) == SIDE and all(len(row) == 2 * SIDE for row in rows),
                f"{atlas.stem}: expected 32 rows of 32 tile IDs")
        layout = bytes.fromhex("".join(rows))
        require(layout in native, f"{atlas.stem}: catalog layout differs from the MD ROM")
        layouts[atlas.stem] = (native.pop(layout), layout)
    require(not native and len(layouts) == TOWNS, "The catalog must cover all 100 MD towns")
    return layouts


class TownPlane:
    def __init__(self, frame: VDPFrame):
        self.frame = frame
        require(frame.reg[1] & 4 and frame.reg[16] == 0x11, "Expected Mode 5 and a 64×64 plane")
        base = (frame.reg[4] & 7) << 13
        self.names = unpack_from("<4096H", frame.vram, base)

    def attributes(self, x: int, y: int) -> tuple[int, int, int, int]:
        i = y * 2 * 64 + x * 2
        return self.names[i], self.names[i + 1], self.names[i + 64], self.names[i + 65]

    def scroll(self) -> tuple[int, int]:
        base = (self.frame.reg[13] & 0x3F) << 10
        x, = unpack_from("<h", self.frame.vram, base + 2)
        y, = unpack_from("<H", self.frame.vsram, 2)
        return -x, y


def pattern_rows(frame: VDPFrame, attr: int) -> tuple[int, ...]:
    """One 8-bit word of nonzero CRAM indices per row, MSB at the left edge."""
    words = unpack_from("<16H", frame.vram, (attr & 0x7FF) * 32)
    rows = []
    for y in range(8):
        row = 0
        for x in range(8):
            src_x = 7 - x if attr & 0x0800 else x
            src_y = 7 - y if attr & 0x1000 else y
            word = words[2 * src_y + src_x // 4]
            if (word >> (12 - 4 * (src_x % 4))) & 15:
                row |= 0x80 >> x
        rows.append(row)
    return tuple(rows)


def foreground_masks(plane: TownPlane, layout: bytes, live: bytes, label: str) -> dict[int, str]:
    @cache
    def ink(attr: int) -> tuple[int, ...]:
        return pattern_rows(plane.frame, attr) if attr & PRIORITY else (0,) * 8

    masks = {}
    for i, tile in enumerate(layout):
        attributes = plane.attributes(i % SIDE, i // SIDE)
        require(any(attributes) and live[i ^ 1] in (tile, 0xFE),
                f"{label}: native map did not load at cell {i}")
        tl, tr, bl, br = map(ink, attributes)
        rows = [left << 8 | right for left, right in zip(tl + bl, tr + br, strict=True)]
        mask = "".join(f"{row:04x}" for row in rows)
        require(not any(rows) or live[i ^ 1] == 0xFE,
                f"{label}: priority appears outside the loader's roof cells at {i}")
        require(masks.setdefault(tile, mask) == mask,
                f"{label}: tile {tile:#04x} changes opacity between cells")
    return {tile: mask for tile, mask in sorted(masks.items()) if int(mask, 16)}


def verify_rocco(plane: TownPlane, layout: bytes) -> dict:
    hero = plane.frame.sprites()[PLAYER_SAT]
    rocco = plane.frame.sprites()[PLAYER_SAT + 1]
    require((hero.width, hero.height) == (16, 16) and not hero.attributes & 0x9800,
            "Unexpected João SAT pose in the opening")
    scroll_x, scroll_y = plane.scroll()
    hero_x, hero_y = hero.x + scroll_x, hero.y + scroll_y
    cell = (hero_x // TILE, (hero_y + TILE // 2) // TILE)
    x, y = cell
    tile = layout[y * SIDE + x]
    attrs = plane.attributes(x, y)
    require(cell == (22, 7) and tile == 0x53 and attrs == (0xC346, 0xC347, 0x4356, 0x4357),
            f"Rocco opening: the blue roof no longer matches the sampled VDP words at {cell}")
    require(rocco.y > hero.y and not rocco.attributes & PRIORITY, "Rocco is missing from the street")

    # At this frame the SAT sprite is unflipped and spans the roof's upper
    # two patterns with its lower half. Only nonzero pattern indices can cover it.
    samples = [pattern_rows(plane.frame, hero.attributes + i) for i in range(4)]
    sprite_pixels = sum(row.bit_count() for sample in samples for row in sample)
    covered = sum((sprite & roof).bit_count()
                  for side in range(2)
                  for sprite, roof in zip(samples[2 * side + 1],
                                          pattern_rows(plane.frame, attrs[side]), strict=True))
    require(hero_y + 8 == y * TILE and 0 < covered < sprite_pixels,
            "The roof must hide part of the captain at f2587")
    return {
        "frame": ROCCO_FRAME, "cell": cell, "tile": tile,
        "plane_b_words": [f"{word:04X}" for word in attrs],
        "joao_world_sprite_xy": [hero_x, hero_y],
        "rocco_world_sprite_xy": [rocco.x + scroll_x, rocco.y + scroll_y],
        "covered_joao_pixels": covered, "opaque_joao_pixels": sprite_pixels,
    }


def verify_pedestrian_hours(player: RomPlayer) -> dict:
    checkpoint = player.checkpoint()
    clock = c.c_uint8.from_address(player.ram + CLOCK)
    counts = []
    for tick in range(48):
        player.rewind(checkpoint)
        clock.value = tick
        player.run(21)
        sprites = VDPFrame(player.checkpoint()).sprites()
        require(clock.value == tick and PLAYER_SAT in sprites, f"Unstable clock probe at tick {tick}")
        counts.append(sum(54 <= slot <= 61 and (sprite.width, sprite.height) == (16, 16)
                          for slot, sprite in sprites.items()))
    require([tick for tick, count in enumerate(counts) if count] == list(range(8, 40)),
            "Unexpected street pedestrian hours in the original ROM")
    return {"frame": WALKABLE_LISBON_FRAME, "visible_from_tick": 8, "hidden_from_tick": 40,
            "visible_sat_counts_by_half_hour": counts}


def extract(rom_path: Path) -> dict:
    rom = rom_path.read_bytes()
    require(crc32(rom) == ROM_CRC32, "Expected the JP MD ROM with CRC32 E040F0DA")
    layouts = town_layouts(rom)
    inputs = read_json(DATA / "md_choreography.json")["replays"]["joao"]["inputs"]
    towns = {}
    with closing(RomPlayer(rom_path, rom)) as player:
        replay_until(player, inputs, BEFORE_TOWN_LOAD)
        before_town = player.checkpoint()
        replay_until(player, inputs, ROCCO_FRAME)
        opening = verify_rocco(TownPlane(VDPFrame(player.checkpoint())), layouts["lisbon"][1])
        replay_until(player, inputs, WALKABLE_LISBON_FRAME)
        pedestrians = verify_pedestrian_hours(player)

        port_byte = c.c_uint8.from_address(player.ram + PORT_RAM)
        for label, (port, layout) in layouts.items():
            player.rewind(before_town)
            # Let the original town loader install the graphics, name table and
            # layout. Override just the town number during this boot sequence.
            for frame in range(TOWN_LOAD_FRAMES):
                port_byte.value = port
                player.run(1, *(("md_c",) if frame % 30 == 0 else ()))
            require(c.c_uint16.from_address(player.ram + INSIDE).value == 0,
                    f"{label}: expected the exterior at the end of the load")
            plane = TownPlane(VDPFrame(player.checkpoint()))
            live = c.string_at(player.ram + ROOM_MAP_RAM, SIDE * SIDE)
            masks = foreground_masks(plane, layout, live, label)
            require(bool(masks), f"{label}: no foreground patterns found")
            towns[label] = {"rom_port": port, "tiles": masks}

    return {
        "version": 1,
        "source": {
            "rom_crc32": f"{ROM_CRC32:08X}", "core": "Genesis Plus GX 1.7.6",
            "plane": "B", "priority_bit": 15, "tile_size": TILE,
            "tiles": "Decimal catalog tile ID to 16 hex row masks, one 16-bit word per row, MSB at left. 1 = priority and nonzero palette index.",
            "lisbon_rocco": opening, "lisbon_pedestrians": pedestrians,
        },
        "towns": towns,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--check", action="store_true", help="replay and compare with the catalog JSON")
    args = parser.parse_args()
    try:
        document = extract(args.rom)
        encoded = (json.dumps(document, indent=2) + "\n").encode("utf-8")
        if args.check:
            require(OUTPUT.read_bytes() == encoded, "Catalog differs from the fresh VDP capture")
        else:
            OUTPUT.write_bytes(encoded)
        print(f"Verified {len(document['towns'])} towns, Lisbon f{ROCCO_FRAME} roof priority, "
              "and pedestrian hours [04:00, 20:00).", flush=True)
    except (OSError, ValueError, RuntimeError, KeyError) as exc:
        print(f"MD town foreground: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
