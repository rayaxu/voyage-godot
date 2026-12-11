#!/usr/bin/env python3
"""Extract all 100 JP MD street masks and optionally verify them in Genesis Plus GX."""

import argparse
from contextlib import closing
import ctypes as c
import json
from pathlib import Path
from struct import pack, unpack_from
import sys
from zlib import crc32

sys.dont_write_bytecode = True

from extract_md_rooms import (CAMERA_AND_PLAYER, CLOCK, DEFAULT_ROM, INSIDE, ROM_CRC32,
                              ROOM_MAP_RAM, RomPlayer, VDPFrame, boot_lisbon, doors,
                              enter_lisbon_room, require)
from extract_md_town_occlusion import (BEFORE_TOWN_LOAD, DATA, PORT_RAM, SIDE, TOWN_LOAD_FRAMES,
                                      TOWNS, read_json, replay_until, town_layouts,
                                      verify_pedestrian_hours)


TOWN_TILESETS = 0x91924
ROOF_TILE_TABLE = 0x933B4
PALETTE_SLOTS = (3, 0, 1, 1, 2, 3)
PALETTE_NAMES = ("dawn", "day", "dusk", "night")
MOVE = {"up": (0, -1), "down": (0, 1), "left": (-1, 0), "right": (1, 0)}


def roof_tiles_by_port(rom: bytes) -> list[set[int]]:
    # $02BC0C selects the tileset by port. $02B9C2 searches its $FFFF-terminated
    # list of tile IDs relative to $50. All three nonzero returns stamp $FE
    # into the collision map at $02BE12, including roofs with no VDP priority.
    port_tilesets = rom[TOWN_TILESETS:TOWN_TILESETS + TOWNS]
    roof_tiles = {}
    for tileset in set(port_tilesets):
        address, = unpack_from(">I", rom, ROOF_TILE_TABLE + 4 * tileset)
        tiles = set()
        while True:
            offset, = unpack_from(">H", rom, address)
            if offset == 0xFFFF:
                break
            tiles.add(0x50 + offset)
            address += 2
        roof_tiles[tileset] = tiles
    return [roof_tiles[tileset] for tileset in port_tilesets]


def collision_layout(layout: bytes, roof_tiles: set[int]) -> bytes:
    return bytes(0xFE if tile in roof_tiles else tile for tile in layout)


def passable_live_tile(tile: int) -> bool:
    # Player collision at $02AB00 ($02AB24..$02AB3C). $02AABA handles
    # $89..$8B separately as doors. The NPC tile check at $02ABD0 excludes doors as well.
    return 0x0F <= tile <= 0x42 or 0x87 <= tile <= 0x88 or tile >= 0x8C


def streets(layout: bytes, roof_tiles: set[int]) -> list[str]:
    require(max(layout) <= 0x8B, "Unexpected tile in the static JP town layouts")
    live = collision_layout(layout, roof_tiles)
    # $02B642 bounds the player's viewport coordinates to x=0..14 and y=1..13.
    # The camera scrolls up to (17, 18), so walking covers x=0..31, y=1..31.
    return ["#" * SIDE] + [
        "".join("." if passable_live_tile(tile) else "#" for tile in live[y * SIDE:(y + 1) * SIDE])
        for y in range(1, SIDE)
    ]


def verify_town_loads(player: RomPlayer, layouts: dict[str, tuple[int, bytes]],
                      roof_tiles: list[set[int]]) -> None:
    inputs = read_json(DATA / "md_choreography.json")["replays"]["joao"]["inputs"]
    replay_until(player, inputs, BEFORE_TOWN_LOAD)
    before_load = player.checkpoint()
    port_byte = c.c_uint8.from_address(player.ram + PORT_RAM)
    for label, (port, layout) in layouts.items():
        player.rewind(before_load)
        for frame in range(TOWN_LOAD_FRAMES):
            port_byte.value = port
            player.run(1, *(("md_c",) if frame % 30 == 0 else ()))
        raw = c.string_at(player.ram + ROOM_MAP_RAM, len(layout))
        live = bytes(raw[i ^ 1] for i in range(len(raw)))
        require(live == collision_layout(layout, roof_tiles[port]), f"Wrong live collision tiles in {label}")
    print(f"Genesis Plus GX: live collision maps match all {len(layouts)} ROM town layouts.")


def verify_movement(player: RomPlayer, exterior: bytes) -> None:
    clock = c.c_uint8.from_address(player.ram + CLOCK)

    def start_at(x: int, y: int) -> None:
        player.rewind(exterior)
        cx, cy = min(17, max(0, x - 7)), min(18, max(0, y - 7))
        c.memmove(player.ram + CAMERA_AND_PLAYER, pack("<4H", cx, cy, x - cx, y - cy), 8)

    def walk(direction: str) -> tuple[int, int]:
        clock.value = 42  # Keep the native NPC collision separate from the tile probe.
        player.run(8, direction)
        player.run(10)
        require(c.c_uint16.from_address(player.ram + INSIDE).value == 0, "Movement probe entered a room")
        cx, cy, px, py = player.camera_and_player()
        return cx + px, cy + py

    def step(x: int, y: int, direction: str, tile: int | None = None) -> tuple[int, int]:
        start_at(x, y)
        if tile is not None:
            dx, dy = MOVE[direction]
            target = (y + dy) * SIDE + x + dx
            c.c_uint8.from_address(player.ram + ROOM_MAP_RAM + (target ^ 1)).value = tile
        return walk(direction)

    for tile in range(256):
        expected = (15, 23) if passable_live_tile(tile) else (14, 23)
        require(step(14, 23, "right", tile) == expected, f"Unexpected movement on ${tile:02X}")

    # Walk across the native roof edges without replacing their live $FE tiles.
    for building, y, first, last in (("Manor", 7, 20, 30), ("Trading Post", 18, 8, 14), ("Inn", 12, 8, 14)):
        start_at(first, y)
        for x in range(first + 1, last + 1):
            require(walk("right") == (x, y), f"The ROM blocks {(x, y)} behind the Lisbon {building}")
        print(f"Genesis Plus GX: walked behind the Lisbon {building} from {(first, y)} to {(last, y)}.")

    for x, y in ((14, 21), (14, 22), (15, 24)):
        require(step(x - 1, y, "right") == (x, y), f"The ROM blocks the Lisbon cell {(x, y)}")

    # The walls below the occluding roofs, north rampart and water are solid.
    for x, y, direction in ((20, 8, "right"), (10, 18, "down"), (26, 5, "up"), (0, 25, "down")):
        require(step(x, y, direction) == (x, y), f"The ROM allows movement from {(x, y)} {direction}")

    # Use known floor at the edge to isolate movement bounds from the coastline.
    for x, y, direction, tile, expected in (
        (1, 15, "left", 0x16, (0, 15)), (0, 15, "left", None, (0, 15)),
        (30, 15, "right", 0x16, (31, 15)), (31, 15, "right", None, (31, 15)),
        (15, 2, "up", 0x16, (15, 1)), (15, 1, "up", 0x16, (15, 1)),
        (15, 30, "down", 0x16, (15, 31)), (15, 31, "down", None, (15, 31)),
    ):
        require(step(x, y, direction, tile) == expected, f"Unexpected town bound from {(x, y)} {direction}")
    print("Genesis Plus GX: 256 live tile IDs, the Lisbon corridor and blockers, and all four town edges verified.")


def verify_lighting(player: RomPlayer, rom: bytes, exterior: bytes) -> None:
    # Town palette lookup $0260D2 and transition dispatch $026138.
    require(unpack_from(">6H", rom, 0x90EC0) == PALETTE_SLOTS, "Unexpected MD clock palette table")
    palette_group = rom[0x9198E + 100 + rom[0x91994]] * 4  # Lisbon palette family in $02BF32.
    banks = []
    for slot in range(len(PALETTE_NAMES)):
        words = unpack_from(">16H", rom, 0x93E36 + 32 * (palette_group + slot))
        banks.append(tuple((word >> 1 & 7) | (word >> 2 & 56) | (word >> 3 & 448) for word in words))

    # Leave through the Trading Post door and sample the restored town CRAM bank
    # when the exit fade finishes. The ROM advances three ticks on this exit.
    x, y = next((x, y) for slot, x, y, *_ in doors(rom, 0) if slot == 0)
    enter_lisbon_room(player, exterior, x, y)
    player.run(360)
    for _ in range(6):
        player.run(8, "down")
        player.run(22)
    inside = c.c_uint16.from_address(player.ram + INSIDE)
    require(inside.value == 1, "Expected the Trading Post at the start of the clock probe")
    checkpoint = player.checkpoint()
    clock = c.c_uint8.from_address(player.ram + CLOCK)
    for tick in range(48):
        player.rewind(checkpoint)
        for frame in range(237):
            clock.value = tick
            player.run(1, *(("down",) if frame < 8 else ()))
        require(inside.value == 0 and clock.value == tick, f"Unstable town lighting probe at tick {tick}")
        actual = unpack_from("<16H", VDPFrame(player.checkpoint()).cram, 64)
        expected = banks[PALETTE_SLOTS[tick // 8]]
        # The water cycle supplies entries 8 and 9 independently of the bank.
        require(actual[:8] + actual[10:] == expected[:8] + expected[10:], f"Wrong CRAM palette at tick {tick}")
    player.rewind(exterior)
    verify_pedestrian_hours(player)
    print("Genesis Plus GX: CRAM verified for all 48 ticks (dawn 8, day 16, dusk 32, night 40).")
    print("Genesis Plus GX: Lisbon pedestrians visible at ticks 8..39.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--check", action="store_true", help="Check existing masks instead of writing them")
    parser.add_argument("--verify-live", action="store_true", help="Probe the ROM movement and palette via libretro")
    args = parser.parse_args()
    rom = args.rom.read_bytes()
    require(crc32(rom) == ROM_CRC32, f"Expected JP ROM CRC32 {ROM_CRC32:08X}")
    layouts = town_layouts(rom)
    roof_tiles = roof_tiles_by_port(rom)
    outputs = {DATA / f"{label}_streets.json": streets(layout, roof_tiles[port])
               for label, (port, layout) in layouts.items()}
    require(set(outputs) == set(DATA.glob("*_streets.json")), "Street filenames do not match the ROM ports")

    for label, (port, _) in layouts.items():
        rows = outputs[DATA / f"{label}_streets.json"]
        for slot, x, y, *_ in doors(rom, port):
            require(rows[y][x] == "#" and rows[y + 1][x] == ".", f"{label}: bad door or approach for slot {slot}")

    if args.verify_live:
        with closing(RomPlayer(args.rom.resolve(), rom)) as player:
            power_on = player.checkpoint()
            verify_town_loads(player, layouts, roof_tiles)
            player.rewind(power_on)
            boot_lisbon(player)
            exterior = player.checkpoint()
            verify_movement(player, exterior)
            verify_lighting(player, rom, exterior)

    for path, rows in outputs.items():
        content = json.dumps(rows, indent=2) + "\n"
        if args.check:
            require(path.read_text(encoding="utf-8") == content, f"Stale street mask: {path.name}")
        else:
            path.write_text(content, encoding="utf-8", newline="\n")
    print(f"{'Verified' if args.check else 'Wrote'} {len(outputs)} 32x32 ROM street masks.")


if __name__ == "__main__":
    main()
