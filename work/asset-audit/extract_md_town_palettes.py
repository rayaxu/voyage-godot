#!/usr/bin/env python3
"""Read the JP MD town palettes and Plane B indices with Genesis Plus GX."""

import argparse
from base64 import b64encode
from contextlib import closing
import ctypes as c
from functools import cache
import json
from pathlib import Path
from struct import unpack_from
import sys
from zlib import compress, crc32

sys.dont_write_bytecode = True

from extract_md_rooms import (
    CLOCK, DEFAULT_ROM, INSIDE, ROM_CRC32, RomPlayer, VDPFrame,
    boot_lisbon, doors, enter_town_room, require,
)
from extract_md_town_occlusion import (
    BEFORE_TOWN_LOAD, DATA, PORT_RAM, SIDE, TILE, TOWN_LOAD_FRAMES, TownPlane,
    read_json, replay_until, town_layouts,
)


OUTPUT = DATA / "md_town_palettes.json"
CLOCK_PALETTE_TABLE = 0x090EC0
TOWN_TILESET_TABLE = 0x091924
TOWN_PALETTE_TABLE = 0x09198E
REGIONAL_BANKS = 0x093E36
WATER_INDICES = (22, 23)
WATER_VBLANKS = 16
PERIODS = {
    "dawn": (10, 0x094556),
    "day": (18, 0x094516),
    "dusk": (34, 0x094596),
    "night": (42, 0x0945D6),
}
ATLAS_SIDE = TILE * TILE


def bgr_words(rom: bytes, address: int) -> tuple[int, ...]:
    return unpack_from(">16H", rom, address)


def read_cram(frame: VDPFrame) -> tuple[int, ...]:
    # The core stores each hardware 0BBB0GGG0RRR0 word with its gaps removed.
    return tuple((index & 7) << 1 | (index & 56) << 2 | (index & 448) << 3
                 for index in unpack_from("<64H", frame.cram))


def rgb_bytes(words: tuple[int, ...]) -> str:
    # Match the core's RGB565 framebuffer and Pillow's BGR;16 decoding.
    rb = (0, 32, 65, 98, 139, 172, 205, 238)
    green = (0, 32, 68, 101, 137, 170, 206, 238)
    return bytes(channel for word in words for channel in
                 (rb[word >> 1 & 7], green[word >> 5 & 7], rb[word >> 9 & 7])).hex()


def tile_reader(plane: TownPlane):
    @cache
    def pattern(attribute: int) -> bytes:
        words = unpack_from("<16H", plane.frame.vram, 32 * (attribute & 0x7FF))
        bank = (attribute >> 9) & 0x30
        flip_x = 7 if attribute & 0x0800 else 0
        flip_y = 7 if attribute & 0x1000 else 0
        pixels = bytearray()
        for row in range(8):
            y = row ^ flip_y
            for column in range(8):
                x = column ^ flip_x
                ink = words[y * 2 + x // 4] >> (12 - 4 * (x % 4)) & 15
                pixels.append(bank | ink if ink else 0)
        return bytes(pixels)

    @cache
    def tile(attributes: tuple[int, ...]) -> bytes:
        tl, tr, bl, br = map(pattern, attributes)
        return b"".join(left[i:i + 8] + right[i:i + 8]
                        for left, right in ((tl, tr), (bl, br)) for i in range(0, 64, 8))

    return tile


def index_atlas(tiles: dict[int, bytes]) -> str:
    atlas = bytearray(ATLAS_SIDE * ATLAS_SIDE)
    for tile, pixels in tiles.items():
        origin = tile % TILE * TILE + tile // TILE * TILE * ATLAS_SIDE
        for y in range(TILE):
            start = origin + y * ATLAS_SIDE
            atlas[start:start + TILE] = pixels[y * TILE:(y + 1) * TILE]
    return b64encode(compress(atlas, 9)).decode("ascii")


def capture_tiles(player: RomPlayer, rom: bytes, layouts: dict) -> tuple[dict, dict]:
    inputs = read_json(DATA / "md_choreography.json")["replays"]["joao"]["inputs"]
    replay_until(player, inputs, BEFORE_TOWN_LOAD)
    before_load = player.checkpoint()
    port_byte = c.c_uint8.from_address(player.ram + PORT_RAM)
    inside = c.c_uint16.from_address(player.ram + INSIDE)
    towns, regions = {}, {}
    for name, (port, layout) in layouts.items():
        player.rewind(before_load)
        for frame in range(TOWN_LOAD_FRAMES):
            port_byte.value = port
            player.run(1, *(("md_c",) if frame % 30 == 0 else ()))
        require(inside.value == 0, f"{name}: expected the town exterior")
        plane = TownPlane(VDPFrame(player.checkpoint()))
        decode = tile_reader(plane)
        tileset = rom[TOWN_TILESET_TABLE + port]
        tiles = regions.setdefault(tileset, {})
        for i, tile in enumerate(layout):
            attributes = plane.attributes(i % SIDE, i // SIDE)
            require(any(attributes), f"{name}: Plane B did not load at cell {i}")
            pixels = decode(attributes)
            require(tiles.setdefault(tile, pixels) == pixels,
                    f"{name}: tile ${tile:02X} disagrees with tileset {tileset}")
        towns[name] = {
            "rom_port": port, "tileset": tileset, "palette_family": rom[TOWN_PALETTE_TABLE + port],
            "backdrop_index": plane.frame.reg[7] & 63,
        }
    atlases = {str(tileset): index_atlas(tiles) for tileset, tiles in sorted(regions.items())}
    return towns, atlases


def market_exit(player: RomPlayer, rom: bytes) -> bytes:
    boot_lisbon(player)
    exterior = player.checkpoint()
    x, y = next((x, y) for slot, x, y, *_ in doors(rom, 0) if slot == 0)
    enter_town_room(player, exterior, x, y, 18)
    player.run(360)
    for _ in range(6):
        player.run(8, "down")
        player.run(22)
    require(c.c_uint16.from_address(player.ram + INSIDE).value == 1,
            "Expected the Trading Post exit checkpoint")
    return player.checkpoint()


def capture_period(player: RomPlayer, checkpoint: bytes, rom: bytes, port: int,
                   period: str, slot: int) -> dict:
    tick, water_table = PERIODS[period]
    family = rom[TOWN_PALETTE_TABLE + port]
    bank2 = bgr_words(rom, REGIONAL_BANKS + (4 * family + slot) * 32)
    bank0, bank3 = bgr_words(rom, 0x0944B6), bgr_words(rom, 0x093DD6)
    expected = [bank0 + bgr_words(rom, water_table + i * 32) + bank2 + bank3 for i in range(2)]
    changed = tuple(i for i, (a, b) in enumerate(zip(*expected, strict=True)) if a != b)
    require(changed == WATER_INDICES, f"Unexpected water entries at {period}")

    player.rewind(checkpoint)
    port_byte = c.c_uint8.from_address(player.ram + PORT_RAM)
    clock = c.c_uint8.from_address(player.ram + CLOCK)
    inside = c.c_uint16.from_address(player.ram + INSIDE)
    samples = {}
    transitions = []
    last_phase = None
    for frame in range(400):
        # The native exit runs the loader, fade and clock-dependent CRAM upload.
        port_byte.value = port
        clock.value = tick
        player.run(1, *(("down",) if frame < 8 else ()))
        if inside.value != 0 or clock.value != tick:
            continue
        cram = read_cram(VDPFrame(player.checkpoint()))
        if cram not in expected:
            continue
        phase = expected.index(cram)
        samples.setdefault(phase, (frame + 1, cram))
        if phase != last_phase:
            transitions.append(frame + 1)
            last_phase = phase

    require(0 in samples, f"Port {port}: missing verified {period} CRAM at tick {tick}")
    # This room exit moves 05:00 to 08:00 before water starts cycling. Its
    # alternate is the adjacent ROM frame used by the same VBlank animation.
    if period != "dawn":
        require(len(transitions) >= 4 and all(b - a == WATER_VBLANKS for a, b in
                zip(transitions[1:-1], transitions[2:], strict=True)),
                f"Port {port}: unexpected {period} water cadence {transitions}")
    vblank, cram = samples[0]
    frames = [samples[i][1] if i in samples else expected[i] for i in range(2)]
    return {
        "tick": tick, "sample_vblank": vblank,
        "cram": "".join(f"{word:04x}" for word in cram),
        "rgb": rgb_bytes(cram),
        "water_rgb": [rgb_bytes(tuple(row[i] for i in WATER_INDICES)) for row in frames],
        "water_vblanks_observed": [samples[i][0] if i in samples else None for i in range(2)],
    }


def extract(rom_path: Path) -> dict:
    rom = rom_path.read_bytes()
    require(crc32(rom) == ROM_CRC32, f"Expected JP MD ROM CRC32 {ROM_CRC32:08X}")
    slots = unpack_from(">6H", rom, CLOCK_PALETTE_TABLE)
    require(slots == (3, 0, 1, 1, 2, 3), "Unexpected half-hour palette dispatch at $090EC0")
    layouts = town_layouts(rom)
    families = {}
    with closing(RomPlayer(rom_path, rom)) as player:
        power_on = player.checkpoint()
        towns, atlases = capture_tiles(player, rom, layouts)
        player.rewind(power_on)
        checkpoint = market_exit(player, rom)
        representatives = {}
        for name, town in sorted(towns.items(), key=lambda item: item[1]["rom_port"]):
            representatives.setdefault(town["palette_family"], name)
        for family, name in sorted(representatives.items()):
            port = towns[name]["rom_port"]
            periods = {period: capture_period(player, checkpoint, rom, port, period, slots[tick // 8])
                       for period, (tick, _) in PERIODS.items()}
            families[str(family)] = {"sample_town": name, "periods": periods}
            print(f"{name}: verified 4 x 64 CRAM entries for palette family {family}.", flush=True)

    return {
        "version": 1,
        "source": {
            "rom_crc32": f"{ROM_CRC32:08X}", "core": "Genesis Plus GX 1.7.6",
            "clock_palette_table": "$090EC0", "slots_by_four_hours": slots,
            "port_palette_family_table": "$09198E", "regional_bank_2_table": "$093E36",
            "bank_1_frames": {period: f"${address:06X}" for period, (_, address) in PERIODS.items()},
            "cram": "64 big-endian hardware $0BGR words in entry order, packed as hex",
            "rgb": "64 RGB888 triples from the core RGB565 output, packed as hex",
            "index_atlases": "Base64 zlib, 256x256 row-major Plane B CRAM indices. Index 0 uses the town backdrop.",
        },
        "water_cycle": {"indices": WATER_INDICES, "vblanks_per_frame": WATER_VBLANKS, "ntsc_hz": 59.922743},
        "towns": towns, "index_atlases": atlases, "families": families,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--check", action="store_true", help="Replay the probes and check the committed data")
    args = parser.parse_args()
    document = extract(args.rom.resolve())
    content = json.dumps(document, indent=2) + "\n"
    if args.check:
        require(OUTPUT.read_text(encoding="utf-8") == content, f"Stale palette table: {OUTPUT}")
    else:
        OUTPUT.write_text(content, encoding="utf-8", newline="\n")
    print(f"{'Verified' if args.check else 'Wrote'} {len(document['towns'])} towns, "
          f"{len(document['index_atlases'])} indexed tilesets and {len(document['families'])} palette families.")


if __name__ == "__main__":
    main()
