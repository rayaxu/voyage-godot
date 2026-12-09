"""Reproduce the original Japanese MD exterior door dispatch for Lisbon and Seville."""

import argparse
import ctypes
from pathlib import Path
from struct import pack, unpack_from

from count_ports_and_crew import ORIGINAL_ZIP, read_archive
from extract_lisbon_coast import decode
from extract_md_towns import DIRECTORY
from play import HERE, Player

DOOR_TABLE = 0x90F4C
DOORS_PER_PORT = 12
BUILDING = 0x8D7C
INSIDE = 0x8D7A
FACILITIES = (
    "trading post", "tavern", "shipyard", "port office", "lodging", "royal palace",
    "guild", "mansion", "bank", "item shop", "church", "fortune-teller",
)


def doors(rom, port):
    address, = unpack_from(">I", rom, DIRECTORY + 4 * port)
    layout = decode(rom, address)
    for slot in range(DOORS_PER_PORT):
        x, y = unpack_from("BB", rom, DOOR_TABLE + 2 * (DOORS_PER_PORT * port + slot))
        if (x, y) == (255, 255):
            continue
        index = y * 32 + x
        tile = layout[index]
        assert 0x89 <= tile <= 0x8B, (port, slot, x, y, tile)
        yield slot, x, y, tile, layout[index - 64]


def verify_live(rom, output):
    """Position one tile south, then issue Up to run the vanilla door handler."""
    player = Player(ORIGINAL_ZIP)
    port = 1
    state = HERE / "jp/seville_walk_reference.state"
    address, = unpack_from(">I", rom, DIRECTORY + 4 * port)
    layout = decode(rom, address)
    directory = rom[DOOR_TABLE + port * 24:DOOR_TABLE + (port + 1) * 24]
    output.mkdir(exist_ok=True, parents=True)
    try:
        ram = player.lib.retro_get_memory_data(2)
        for slot, x, y, _, _ in doors(rom, port):
            player.restore(state)
            # This walking fixture can retain Lisbon collision tiles and portal coordinates.
            # Copy the original Seville data the town loader would normally install.
            ctypes.memmove(ram + 0x9004, bytes(layout[i ^ 1] for i in range(len(layout))), len(layout))
            ctypes.memmove(ram + 0xA8F8, bytes(directory[i ^ 1] for i in range(len(directory))), len(directory))
            camera_x = max(0, min(17, x - 7))
            camera_y = max(0, min(18, y + 1 - 6))
            ctypes.memmove(ram + 0x1E, pack("<4H", camera_x, camera_y, x - camera_x, y + 1 - camera_y), 8)
            ctypes.c_uint8.from_address(ram + (0xA95B ^ 1)).value = 34
            player.run(8, "up")
            player.run(220)
            inside = ctypes.c_uint16.from_address(ram + INSIDE).value
            building = ctypes.c_uint16.from_address(ram + BUILDING).value
            print(f"Port {port}, slot {slot}: inside={inside}, building={building}", flush=True)
            assert (inside, building) == (int(slot != 7), slot)
            player.snapshot(output / f"port-{port}-slot-{slot:02d}.png")
            if inside:
                # The tavern uses a wide indoor map, with a special bartender.
                if slot == 1:
                    player.run(260)
                    npc_x, npc_y = 8, 5
                else:
                    npc_y, npc_x = ctypes.string_at(ram + 0x26, 2)
                if slot != 5:
                    stand_y = npc_y + (1 if slot in (10, 11) else 2)
                    ctypes.memmove(ram + 0x1E, pack("<4H", 0, 0, npc_x, stand_y), 8)
                player.run(2, "up")
                player.run(20)
                player.run(4, "md_c")
                player.run(80)
                player.snapshot(output / f"port-{port}-talk-{slot:02d}.png")
    finally:
        player.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture-dir", type=Path)
    args = parser.parse_args()
    rom = read_archive(ORIGINAL_ZIP, 0xE040F0DA)
    assert rom[0x2B980:0x2B986] == bytes.fromhex("207c00090f4c")
    for port in (0, 1):
        print(f"Port {port}")
        for slot, x, y, tile, sign in doors(rom, port):
            print(f"  slot {slot:2d} door ({x:2d},{y:2d}) stand ({x:2d},{y + 1:2d}) tile {tile:02X} sign {sign:02X} {FACILITIES[slot]}")
    if args.capture_dir:
        verify_live(rom, args.capture_dir)


if __name__ == "__main__":
    main()
