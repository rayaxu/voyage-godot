#!/usr/bin/env python3
"""Measure the JP MD openings from power-on in Genesis Plus GX.

Run with Python and Pillow. The ROM must have CRC32 E040F0DA. The replay uses
controller inputs and read-only RAM and savestates. It writes one JSON file.
--verify-only checks the recorded evidence and paths without running the core.
--check runs the same capture again and compares bytes with the existing file.
"""

from __future__ import annotations

import argparse
from collections import defaultdict
from contextlib import closing
import ctypes as c
from dataclasses import dataclass
from functools import cached_property
from hashlib import sha256
from itertools import groupby, pairwise
import json
from pathlib import Path
import re
from struct import pack, unpack_from
import sys
from zlib import crc32

sys.dont_write_bytecode = True

from extract_md_rooms import (
    BUILDING, CATALOG, CORE, DEFAULT_ROM, INSIDE, PLAYER_SAT, ROM_CRC32,
    ROOM_MAP_RAM, ROOM_MAP_TABLE, RomPlayer, Sprite, VDPFrame, actor_facing, captain_menu, decode, doors, require,
    walkable_floor,
)
from extract_md_actors import ACTOR_BYTES, CAPTAIN_POINTER, CAPTAIN_ROM_ORDER, NPC_SOURCES, NTSC_HZ
from extract_md_towns import DIRECTORY as TOWN_MAP_TABLE


DATA = CATALOG / "data"
OUTPUT = DATA / "md_choreography.json"
SCRIPT_CURSOR = 0x8FB0
RAM_IN_STATE = 0x10
CPU_A7 = 0x23450
TEXT_RENDER_RETURN = b"\x02\0\x86\x93"  # $029386, two host-endian M68K words
TEXT_ACK_RETURN = b"\x02\0\x8c\x93"     # $02938C, same text-call arguments
TEXT_DIRECTORY = 0x116EF4
PORTS = {"joao": 0, "catalina": 1, "otto": 29, "ernst": 33, "pietro": 8, "ali": 2}
SELECT = {
    "joao": (), "catalina": ("right",), "otto": ("right", "right"),
    "ernst": ("down",), "pietro": ("down", "right"), "ali": ("down", "right", "right"),
}
STREET_FILES = {0: "lisbon", 1: "seville", 2: "istanbul"}
DIRECTIONS = {"d": ("down", 0, 1), "u": ("up", 0, -1),
              "l": ("left", -1, 0), "r": ("right", 1, 0)}
FACINGS = ("up", "right", "down", "left")


@dataclass(frozen=True)
class Role:
    slot: int
    actor: str
    sprite: str


@dataclass(frozen=True)
class Scene:
    scene_id: str
    captain: str
    room_id: str | None
    stage: int
    map_index: int | None
    roles: tuple[Role, ...] = ()
    visit: int = 0

    @property
    def port(self) -> int:
        return PORTS[self.captain]


RED_WHALE = (Role(52, "bartender", "proprietor"), Role(54, "carlota", "carlota"),
             Role(55, "lucia", "lucia"), Role(56, "patron", "sailor"))
LONDON_GATE = (Role(54, "royal_escort", "guard"), Role(57, "gilbert", "gilbert"))
WESTERN_TAVERN = (Role(54, "proprietor", "proprietor"), Role(55, "hostess", "lucia"),
                  Role(56, "patron", "sailor"))
SCENES = (
    Scene("joao_lisbon_estate_exterior", "joao", None, 3, None, (Role(54, "rocco", "rocco"),)),
    Scene("joao_red_whale_first_visit", "joao", "tavern", 1, 2, RED_WHALE),
    Scene("joao_ferreiro_vestibule", "joao", "manor_foyer", 7, 10, (Role(54, "marco", "marco"),)),
    Scene("joao_ferreiro_audience", "joao", "manor", 12, 11,
          (Role(55, "leon", "leon"), Role(57, "rocco", "rocco"))),
    Scene("joao_ferreiro_departure", "joao", "manor", 7, 11, (Role(55, "leon", "leon"),)),
    Scene("joao_red_whale_message", "joao", "tavern", 1, 2,
          RED_WHALE + (Role(57, "rocco", "rocco"),), visit=1),
    Scene("otto_london_tavern", "otto", "tavern", 1, 16, WESTERN_TAVERN),
    Scene("otto_london_palace_approach", "otto", None, 3, None, (LONDON_GATE[0],)),
    Scene("otto_london_palace_entry", "otto", "palace", 5, 26, LONDON_GATE),
    Scene("otto_london_audience", "otto", "palace", 13, 27,
          (Role(54, "royal_escort", "guard"), Role(55, "henry_viii", "king"),
           Role(56, "throne_attendant", "merchant"))),
    Scene("otto_london_palace_return", "otto", "palace", 5, 26, LONDON_GATE, visit=1),
    Scene("catalina_seville_opening_street", "catalina", None, 3, None,
          (Role(54, "franco", "franco"),)),
    Scene("catalina_seville_shipyard", "catalina", "shipyard", 2, 23,
          (Role(54, "shipwright", "proprietor"),)),
    Scene("catalina_seville_residence_entry", "catalina", "manor", 7, 24,
          (Role(57, "franco", "franco"),)),
    Scene("catalina_seville_audience", "catalina", "manor", 12, 25,
          (Role(55, "ezequiel", "ezequiel"), Role(57, "franco", "franco"))),
    Scene("ali_istanbul_opening_street", "ali", None, 3, None, (Role(54, "old_man", "townsfolk"),)),
    Scene("ali_istanbul_tavern", "ali", "tavern", 1, 54, WESTERN_TAVERN),
    Scene("ali_istanbul_pier", "ali", "pier", 3, 52, (Role(54, "port_officer", "merchant"),)),
    Scene("ali_istanbul_shipyard", "ali", "shipyard", 2, 61,
          (Role(54, "shipwright", "proprietor"), Role(57, "salim", "salim"))),
    Scene("pietro_genoa_opening_street", "pietro", None, 3, None, (Role(54, "creditor", "merchant"),)),
    Scene("pietro_genoa_pier", "pietro", "pier", 3, 14, (Role(54, "port_officer", "merchant"),)),
    Scene("pietro_genoa_tavern", "pietro", "tavern", 1, 16,
          WESTERN_TAVERN + (Role(57, "camillo", "camillo"),)),
    Scene("ernst_amsterdam_opening_street", "ernst", None, 3, None),
    Scene("ernst_amsterdam_mercator", "ernst", "manor", 12, 25,
          (Role(55, "mercator", "mercator"), Role(57, "staten", "staten"))),
    Scene("ernst_amsterdam_manor_departure", "ernst", "manor", 7, 25,
          (Role(55, "mercator", "mercator"),)),
)

# These are coverage assertions, separate from the RAM-based identification of each beat.
REQUIRED_LINES = {
    "joao_red_whale_first_visit": (61, 67), "joao_ferreiro_vestibule": (22, 24),
    "joao_ferreiro_audience": (25, 59), "joao_red_whale_message": (69, 93),
    "otto_london_tavern": (36, 41), "otto_london_palace_entry": (0, 4),
    "otto_london_audience": (5, 22), "otto_london_palace_return": (23, 34),
    "catalina_seville_shipyard": (73, 77), "catalina_seville_residence_entry": (47, 49),
    "catalina_seville_audience": (50, 67), "ali_istanbul_tavern": (0, 6),
    "ali_istanbul_pier": (7, 9), "ali_istanbul_shipyard": (16, 53),
    "pietro_genoa_pier": (25, 33), "pietro_genoa_tavern": (2, 20),
    "ernst_amsterdam_mercator": (0, 37),
}
INLINE_CALLS = {"joao": 3, "otto": 1, "catalina": 2, "ali": 4, "pietro": 4, "ernst": 2}
NAMED_ACTORS = {
    "rocco", "marco", "leon", "carlota", "lucia", "henry_viii", "gilbert",
    "ezequiel", "franco", "salim", "camillo", "mercator", "staten",
}

# These sampled movements use the scene script's coordinates even where the
# ordinary movement mask marks scenery, a threshold or the bar counter as blocked.
MASK_CROSSINGS = {
    "joao_lisbon_estate_exterior": {("joao", (22, 7), (20, 7), ((22, 7), (21, 7)))},
    "joao_red_whale_message": {
        ("rocco", (5, 13), (5, 12), ((5, 13),)),
        ("lucia", (3, 4), (3, 7), ((2, 5), (1, 5))),
        ("lucia", (3, 7), (3, 4), ((2, 5), (1, 5))),
    },
    "catalina_seville_residence_entry": {("catalina", (8, 12), (8, 11), ((8, 12),))},
    "catalina_seville_audience": {
        ("catalina", (7, 13), (7, 12), ((7, 13),)),
        ("franco", (6, 13), (6, 12), ((6, 13),)),
    },
    "ernst_amsterdam_mercator": {
        ("ernst", (7, 13), (7, 12), ((7, 13),)),
        ("mercator", (7, 3), (7, 4), ((7, 3),)),
        ("staten", (7, 13), (7, 12), ((7, 13),)),
    },
}


def read_json(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def hex32(value: int) -> str:
    return f"{value:08X}"


def address(value: int) -> str:
    return f"0x{value:06X}"


def ram_words(value: bytes) -> bytes:
    swapped = bytearray(value)
    swapped[::2], swapped[1::2] = value[1::2], value[::2]
    return bytes(swapped)


def cell_at(pixel: list[int]) -> list[int] | None:
    if all(axis % 16 == 0 for axis in pixel):
        return [axis // 16 for axis in pixel]
    return None


def on_floor(rows: list[str], cell: list[int]) -> bool:
    x, y = cell
    return 0 <= y < len(rows) and 0 <= x < len(rows[y]) and rows[y][x] == "."


class Sources:
    def __init__(self, rom_path: Path):
        self.rom = rom_path.read_bytes()
        require(crc32(self.rom) == ROM_CRC32, "Expected the unmodified JP ROM (CRC32 E040F0DA)")
        self.rooms = read_json(DATA / "md_rooms.json")["rooms"]
        self.sprites = read_json(DATA / "actor_sprites.json")["actors"]

    @cached_property
    def sprite_banks(self) -> dict[int, str]:
        def bank(pointer):
            start, = unpack_from(">I", self.rom, pointer)
            return bytes(decode(self.rom, start))

        captains = bank(CAPTAIN_POINTER)
        fingerprints = {crc32(ram_words(bank(spec.pointer))): actor for actor, spec in NPC_SOURCES.items()}
        for index, actor in enumerate(CAPTAIN_ROM_ORDER):
            start = index * ACTOR_BYTES
            fingerprints[crc32(ram_words(captains[start:start + ACTOR_BYTES]))] = actor
        return fingerprints

    @cached_property
    def dialogue_bases(self) -> tuple[int, ...]:
        bases = unpack_from(">8I", self.rom, TEXT_DIRECTORY)
        require(all(self.rom[base:base + 4] == b"SNDT" for base in bases[:-1]), "Invalid SNDT directory")
        return bases

    def street_mask(self, port: int) -> tuple[str, list[str]]:
        name = STREET_FILES.get(port, f"port_{port:02d}") + "_streets.json"
        return f"{name}", read_json(DATA / name)

    def geometry(self, scene: Scene) -> tuple[dict, list[str]]:
        if scene.room_id is None:
            name, rows = self.street_mask(scene.port)
            offset, = unpack_from(">I", self.rom, TOWN_MAP_TABLE + 4 * scene.port)
            return dict(rom_map_address=address(offset), grid_offset=[0, 0], walk_mask=name), rows

        room = self.rooms[scene.room_id]
        offset, = unpack_from(">I", self.rom, ROOM_MAP_TABLE + 4 * scene.map_index)
        layout = bytes(decode(self.rom, offset))
        require(len(layout) == 224, f"{scene.scene_id}: unexpected native room dimensions")
        grid = [0, 0]
        if scene.map_index == room["source"]["rom_map_index"]:
            grid = [axis // 16 for axis in room["source"]["viewport_crop_px"][:2]]
            rows = room["walkable_bounds"]["rows"]
            mask = f"md_rooms.json:{scene.room_id}.walkable_bounds"
        else:
            floor = walkable_floor(layout, scene.stage in (5, 7, 12, 13))
            rows = ["".join("." if (x, y) in floor else "#" for x in range(16)) for y in range(14)]
            mask = "native room map decoded from ROM and matched in RAM"
        return dict(rom_map_address=address(offset), rom_map_index=scene.map_index,
                    ram_layout_crc32=hex32(crc32(layout)), grid_offset=grid, walk_mask=mask), rows


@dataclass
class Frame:
    number: int
    stage: tuple[int, int, int]  # inside flag, slot, CRC32 of the 224-byte map prefix
    camera: tuple[int, ...]     # camera XY, hero XY, VDP plane B scroll XY
    cursor: int
    sprites: dict[int, tuple[int, int, int, int]]  # screen XY, SAT attributes, VRAM bank CRC32
    text: tuple[int | None, int] | None           # dialogue ID (if SNDT), ROM address


class Replay:
    def __init__(self, player: RomPlayer, sources: Sources, captain: str):
        self.player = player
        self.sources = sources
        self.captain = captain
        self.port = PORTS[captain]
        self.inputs = []
        self.frames = []
        self.layouts = {}
        self.sampling = False

    def word(self, offset: int) -> int:
        return c.c_uint16.from_address(self.player.ram + offset).value

    def record(self) -> Frame:
        port = c.c_uint8.from_address(self.player.ram + (0x17 ^ 1)).value
        inside, slot = self.word(INSIDE), self.word(BUILDING)
        ram_camera = self.player.camera_and_player()
        if port != self.port:
            return Frame(self.player.frames, (-1, -1, 0), (*ram_camera, 0, 0), 0, {}, None)

        state = self.player.checkpoint()
        vdp = VDPFrame(state)
        layout = self.player.room_layout()
        layout_crc = crc32(layout)
        self.layouts.setdefault(layout_crc, layout)
        cursor = self.word(SCRIPT_CURSOR) << 16 | self.word(SCRIPT_CURSOR + 2)
        hscroll = ((vdp.reg[13] & 0x3F) << 10) + 2
        dx, = unpack_from("<h", vdp.vram, hscroll)
        dy, = unpack_from("<H", vdp.vsram, 2)
        sprites = {}
        if vdp.reg[12] & 0x81 == 0 and vdp.reg[1] & 4:
            for i, sprite in vdp.sprites().items():
                if i not in range(52, 63) or (sprite.width, sprite.height) != (16, 16):
                    continue
                tile = sprite.attributes & 0x7FF
                bank = 0x500 + (i - PLAYER_SAT) * 0x18
                if i == 52 and sprite.attributes == 0x7E0:
                    bank, size = 0x7E0, 128
                elif tile - bank in range(0, 0x18, 4):
                    size = ACTOR_BYTES
                else:
                    continue
                crc = crc32(vdp.vram[bank * 32:bank * 32 + size])
                sprites[i] = (sprite.x, sprite.y, sprite.attributes, crc)
        text = self.read_dialogue(cursor, state)
        return Frame(self.player.frames, (inside, slot, layout_crc), (*ram_camera, dx, dy), cursor, sprites, text)

    def read_dialogue(self, cursor: int, state: bytes) -> tuple[int | None, int] | None:
        rom = self.sources.rom
        bases = self.sources.dialogue_bases
        if bases[0] + 3 <= cursor < bases[-1]:
            # C8 consumes a big-endian message ID. C7 can run within the same VBlank.
            for command in (cursor - 3, cursor - 4):
                if rom[command] == 0xC8 and (command == cursor - 3 or rom[cursor - 1] == 0xC7):
                    line, = unpack_from(">H", rom, command + 1)
                    return line, command

        a7, = unpack_from("<I", state, CPU_A7)
        if 0xFF0000 <= a7 < 0x1000000:
            begin = RAM_IN_STATE + (a7 & 0xFFFF)
            # Glyph upload and button acknowledgement put different numbers of
            # stack frames between A7 and the original text call.
            end = min(begin + 1024, RAM_IN_STATE + 0x10000)
            for signature in (TEXT_RENDER_RETURN, TEXT_ACK_RETURN):
                hit = state.find(signature, begin, end)
                if hit >= 0 and (hit - begin) % 2 == 0 and hit + 12 <= end:
                    kind_hi, kind, text_hi, text_lo = unpack_from("<4H", state, hit + 4)
                    pointer = (text_hi << 16) | text_lo
                    if kind_hi == 0 and kind in (1, 2) and 0x200 <= pointer < len(rom):
                        return None, pointer
        return None

    def run(self, count: int, *buttons: str) -> None:
        if buttons:
            start = self.player.frames + 1
            self.inputs.append([start, start + count, *buttons])
        if not self.sampling:
            self.player.run(count, *buttons)
            return
        for _ in range(count):
            self.player.run(1, *buttons)
            self.frames.append(self.record())

    def press(self, button: str, duration: int, settle: int) -> None:
        self.run(duration, button)
        self.run(settle)

    def boot(self) -> None:
        captain_menu(self)
        self.run(45)
        for button in SELECT[self.captain]:
            self.press(button, 8, 24)
        self.press("md_c", 8, 136)
        self.press("md_c", 8, 116)
        self.press("right", 8, 25)  # Default name
        self.press("md_c", 8, 150)
        self.sampling = True
        self.run(8, "md_c")

    def advance(self, frames: int) -> None:
        for offset in range(frames):
            self.run(1, *(["md_c"] if offset % 100 == 20 else []))

    def town_cell(self) -> tuple[int, int]:
        cx, cy, x, y = self.player.camera_and_player()
        return cx + x, cy + y

    def enter(self, slot: int, route: str, blocked: frozenset[int] = frozenset()) -> None:
        town_doors = {key: (x, y) for key, x, y, *_ in doors(self.sources.rom, self.port)}
        x, y = town_doors[slot]
        _, rows = self.sources.street_mask(self.port)
        for index, step in enumerate(route):
            button, dx, dy = DIRECTIONS[step]
            old = self.town_cell()
            target = old[0] + dx, old[1] + dy
            if index not in blocked and not on_floor(rows, list(target)):
                tx, ty = target
                require(0 <= tx < 32 and 1 <= ty < 32, f"{self.captain}: route leaves the town at {target}")
                # The captured D-pad route can cross a live $FE stamp. The
                # static street mask still describes the original map tile.
                tile = c.c_uint8.from_address(self.player.ram + ROOM_MAP_RAM + ((ty * 32 + tx) ^ 1)).value
                require(tile == 0xFE, f"{self.captain}: route leaves the street at {target}")
            self.press(button, 8, 22)
            require(self.word(INSIDE) == 0 and self.town_cell() == (old if index in blocked else target),
                    f"{self.captain}: D-pad replay diverged at f{self.player.frames} going to {target}")
        require(self.town_cell() == (x, y + 1), f"{self.captain}: did not reach door {slot}")
        self.press("up", 8, 22)

    def play(self) -> None:
        self.boot()
        if self.captain == "joao":
            self.advance(4600)
            self.enter(7, "lluuuuuu")
            # Match the release time used during the vestibule capture.
            self.press("up", 8, 22)
            self.press("up", 8, 22)
            self.advance(6200)
            self.enter(1, "ddddddrr")
            self.advance(6200)
        elif self.captain == "otto":
            self.advance(9400)
        elif self.captain == "catalina":
            self.advance(4100)
            self.enter(7, "llluuuuuuuuuuuuuuuuuuuurr")
            self.advance(6200)
        elif self.captain == "ali":
            self.advance(4100)
            self.enter(3, "drruuuuuuuul")
            self.advance(5100)
            self.enter(2, "dddrdddddddddddddluuuuulllllllllllllldddddddrrrrrrurururr",
                       frozenset({17, 50}))
            self.advance(7500)
        elif self.captain == "pietro":
            self.advance(4100)
            self.enter(1, "rruuuuurrrrrrrrrrrrr")
            self.advance(4400)
        else:
            self.advance(8000)


def changes(frames, value) -> list:
    """Run-length encode sampled states. A row holds until the next row's frame."""
    rows = []
    for state, group in groupby(frames, key=value):
        rows.append([next(group).number, *(state or ())])
    return rows


def transition(frame: Frame) -> dict:
    inside, slot, layout = frame.stage
    return {"frame": frame.number, "inside": inside, "stage_slot": slot,
            "ram_layout_crc32": hex32(layout), "ram_camera_xy": list(frame.camera[:2]),
            "ram_actor_xy": list(frame.camera[2:4])}


def capture_scene(scene: Scene, replay: Replay, sources: Sources) -> dict:
    geometry, _ = sources.geometry(scene)
    expected = geometry.get("ram_layout_crc32")
    outside_layout = None
    if expected is None:
        outside_layout = bytes(decode(sources.rom, int(geometry["rom_map_address"], 16)))[:224]

    episodes = []
    for (inside, slot, layout_crc), group in groupby(replay.frames, key=lambda frame: frame.stage):
        if (inside, slot) != (int(scene.room_id is not None), scene.stage):
            continue
        if outside_layout is not None:
            live_layout = replay.layouts[layout_crc]
            if any(a != b and b != 0xFE for a, b in zip(outside_layout, live_layout, strict=True)):
                continue
        elif hex32(layout_crc) != expected:
            continue
        group = list(group)
        for index, frame in enumerate(group):
            hero = frame.sprites.get(PLAYER_SAT)
            if hero and sources.sprite_banks.get(hero[3]) == scene.captain:
                episodes.append(group[index:])
                break
    require(scene.visit < len(episodes), f"{scene.scene_id}: no matching RAM map with the captain's SAT sprite")
    frames = episodes[scene.visit]
    first, last = frames[0].number, frames[-1].number + 1
    roles = (Role(PLAYER_SAT, scene.captain, scene.captain), *scene.roles)
    sat_runs = {role.actor: changes(frames, lambda frame: frame.sprites.get(role.slot)) for role in roles}
    ram_runs = changes(frames, lambda frame: (*frame.camera, frame.cursor))
    dialogue = []
    for text, samples in groupby(frames, key=lambda frame: frame.text):
        if text is None:
            continue
        line_id, pointer = text
        samples = list(samples)
        start, end = samples[0].number, samples[-1].number + 1
        if dialogue and dialogue[-1]["rom_address"] == address(pointer) and start - dialogue[-1]["rom_frames"][1] <= 3:
            dialogue[-1]["rom_frames"][1] = end
            continue
        dialogue.append(dict(dialogue_id=line_id, rom_address=address(pointer), rom_frames=[start, end],
                             source="SNDT_C8" if line_id is not None else "native_text_call"))

    origin = replay.frames[0].number
    entry = first - origin
    while entry > 0 and replay.frames[entry - 1].stage[:2] == frames[0].stage[:2]:
        entry -= 1
    next_stage = replay.frames[last - origin] if last - origin < len(replay.frames) else None
    evidence = dict(sat_runs=sat_runs, ram_runs=ram_runs, dialogue=dialogue,
                    entry=transition(replay.frames[entry]),
                    previous_stage=transition(replay.frames[entry - 1]) if entry else None,
                    next_stage=transition(next_stage) if next_stage else None)
    return dict(scene_id=scene.scene_id, captain=scene.captain,
                stage_kind="town" if outside_layout is not None else "room", room_id=scene.room_id,
                port_id=scene.port, stage_slot=scene.stage, map=geometry, rom_frames=[first, last],
                ram_layout_crc32=hex32(frames[0].stage[2]), evidence=evidence)


@dataclass(frozen=True)
class Pose:
    x: int
    y: int
    face: str

    @property
    def pixel(self) -> list[int]:
        return [self.x, self.y]

    def state(self) -> dict:
        return dict(cell=cell_at(self.pixel), pixel=self.pixel, face=self.face)


def projected_poses(scene: dict, rows: list, slot: int) -> list[Pose | None]:
    start, end = scene["rom_frames"]
    camera = iter(scene["evidence"]["ram_runs"])
    sat = iter(rows)
    next_camera, next_sat = next(camera), next(sat)
    crop_x, crop_y = scene["map"]["grid_offset"]
    result = []
    face = None
    for frame in range(start, end):
        if next_camera and next_camera[0] == frame:
            h, v = next_camera[5:7]
            next_camera = next(camera, None)
        if next_sat and next_sat[0] == frame:
            visible = len(next_sat) == 5
            if visible:
                _, x, y, attributes, _ = next_sat
                face = actor_facing(Sprite(slot, x, y, 16, 16, attributes))
            next_sat = next(sat, None)
        if not visible:
            result.append(None)
        elif scene["stage_kind"] == "town":
            # The B-plane fine scroll moves before the camera RAM tile commits.
            result.append(Pose(x - h, y + v + 8, face))
        else:
            result.append(Pose(x - 16 * crop_x, y - 16 * crop_y + (8 if slot == PLAYER_SAT else 0), face))
    return result


def step(op: str, first: int, end: int, **fields) -> dict:
    return {"op": op, "rom_frames": [first, end], **fields}


def pixel_steps(actor: str, poses: list[Pose], start: int, rows: list[str]) -> list[dict]:
    """Use adjacent SAT landings for grid walks, preserving other motion as pixels."""
    points = []
    for (x, y), group in groupby(enumerate(poses), key=lambda row: (row[1].x, row[1].y)):
        index, _ = next(group)
        points.append((index, x, y))
    landings = [i for i, (_, x, y) in enumerate(points) if i in (0, len(points) - 1) or x % 16 == y % 16 == 0]
    motions = []
    for lo, hi in pairwise(landings):
        path = points[lo:hi + 1]
        _, x0, y0 = path[0]
        arrival, x1, y1 = path[-1]
        depart = path[1][0]
        origin, destination = cell_at([x0, y0]), cell_at([x1, y1])
        horizontal = y0 == y1 and all(y == y0 for _, _, y in path)
        vertical = x0 == x1 and all(x == x0 for _, x, _ in path)
        if (len(path) > 2 and origin is not None and destination is not None and abs(x0 - x1) + abs(y0 - y1) == 16
                and (horizontal or vertical) and on_floor(rows, origin) and on_floor(rows, destination)):
            motions.append(step("walk", start + depart, start + arrival + 1, actor=actor,
                                path=[origin, destination], arrival_frames=[start + depart - 1, start + arrival]))
        else:
            crossed = list(dict.fromkeys((x // 16, y // 16) for _, x, y in path))
            blocked = [list(cell) for cell in crossed if not on_floor(rows, cell)]
            method = "sat_reposition" if len(path) == 2 and abs(x0 - x1) + abs(y0 - y1) > 4 else "sat_pixels"
            motions.append(step("place" if method == "sat_reposition" else "walk", start + depart,
                                start + arrival + 1, actor=actor, method=method,
                                from_pixel=[x0, y0], to_pixel=[x1, y1], from_cell=origin, to_cell=destination,
                                off_mask_cells=blocked))

    joined = []
    for motion in motions:
        if (joined and "path" in joined[-1] and "path" in motion
                and motion["rom_frames"][0] - joined[-1]["rom_frames"][1] <= 2):
            joined[-1]["path"].append(motion["path"][-1])
            joined[-1]["arrival_frames"].append(motion["arrival_frames"][-1])
            joined[-1]["rom_frames"][1] = motion["rom_frames"][1]
        elif (joined and joined[-1].get("method") == motion.get("method") == "sat_pixels"
              and motion["rom_frames"][0] - joined[-1]["rom_frames"][1] <= 2):
            joined[-1]["to_pixel"] = motion["to_pixel"]
            joined[-1]["to_cell"] = motion["to_cell"]
            joined[-1]["rom_frames"][1] = motion["rom_frames"][1]
            for point in motion["off_mask_cells"]:
                if point not in joined[-1]["off_mask_cells"]:
                    joined[-1]["off_mask_cells"].append(point)
        else:
            joined.append(motion)
    return joined


def facing_steps(scene: dict, actor: str, poses: list[Pose], start: int) -> list[dict]:
    result = []
    previous = poses[0].face
    for _, frames in groupby(enumerate(poses), key=lambda row: (row[1].x, row[1].y)):
        frames = list(frames)
        first = start + frames[0][0]
        end = start + frames[-1][0] + 1
        facings = [[start + next(group)[0], face] for face, group in groupby(frames, key=lambda row: row[1].face)]
        if scene["stage_kind"] == "town" and actor == "rocco" and len(facings) >= 3:
            holds = []
            for (begin, face), (finish, _) in pairwise([*facings, [end, None]]):
                holds.append(dict(face=face, rom_frames=[begin, finish], frames=finish - begin,
                                  seconds=round((finish - begin) / NTSC_HZ, 6)))
            result.append(step("look_around", first, end, actor=actor,
                               at=frames[0][1].state(), poses=holds))
            previous = facings[-1][1]
        else:
            for frame, face in facings:
                if face != previous:
                    result.append(step("face", frame, frame + 1, actor=actor, face=face))
                    previous = face
    return result


def actor_steps(scene: dict, actor: str, track: list[Pose | None], rows: list[str]) -> list[dict]:
    result = []
    first, end = scene["rom_frames"]
    is_hero = actor == scene["captain"]
    is_messenger = scene["scene_id"] == "joao_red_whale_message" and actor == "lucia"
    gone = None
    for visible, samples in groupby(enumerate(track, first), key=lambda row: row[1] is not None):
        if not visible:
            continue
        samples = list(samples)
        start, poses = samples[0][0], [pose for _, pose in samples]
        if is_hero and scene["stage_kind"] == "room" and not result:
            result.append(step("enter_door", start, start + 1, actor=actor, at=poses[0].state(),
                               transition_frame=scene["evidence"]["entry"]["frame"]))
        elif is_messenger and gone is not None:
            result.append(step("wait", gone, start, actor=actor, reason="offstage", frames=start - gone,
                               seconds=round((start - gone) / NTSC_HZ, 6)))
            result.append(step("enter_door", start, start + 1, actor=actor, at=poses[0].state()))
        else:
            result.append(step("place" if start == first else "spawn", start, start + 1,
                               actor=actor, at=poses[0].state(), visible=True))
        result.extend(pixel_steps(actor, poses, start, rows))
        result.extend(facing_steps(scene, actor, poses, start))
        gone = samples[-1][0] + 1
        if gone < end:
            fields = dict(actor=actor, at=poses[-1].state(), visible=False)
            result.append(step("exit_door" if is_messenger else "place", gone, gone + 1, **fields))
    return result


def camera_steps(scene: dict) -> list[dict]:
    if scene["stage_kind"] != "town":
        return []
    scroll = [(next(group)[0], xy) for xy, group in groupby(scene["evidence"]["ram_runs"], key=lambda row: row[5:7])]
    result = [step("camera", scroll[0][0], scroll[0][0] + 1, to_scroll=scroll[0][1])]
    for (_, before), (change, after) in pairwise(scroll):
        if len(result) > 1 and result[-1]["rom_frames"][1] == change:
            result[-1]["rom_frames"][1] = change + 1
            result[-1]["to_scroll"] = after
        else:
            result.append(step("camera", change, change + 1, from_scroll=before, to_scroll=after))
    return result


def parallel_walks(steps: list[dict]) -> list[dict]:
    walks = sorted((item for item in steps if item["op"] == "walk"), key=lambda item: item["rom_frames"])
    groups = []
    for walk in walks:
        first, end = walk["rom_frames"]
        if groups and first < groups[-1][1]:
            group = groups[-1]
            group[1] = max(group[1], end)
            group[2].append(walk)
        else:
            groups.append([first, end, [walk]])
    parallel = [step("parallel", first, end, steps=members) for first, end, members in groups if len(members) > 1]
    nested = {id(member) for item in parallel for member in item["steps"]}
    return [item for item in steps if id(item) not in nested] + parallel


def all_steps(steps):
    for item in steps:
        yield item
        if item["op"] == "parallel":
            yield from item["steps"]


def compile_scene(spec: Scene, scene: dict, sources: Sources, inputs: list) -> dict:
    """Summarize the evidence into steps. Verification rebuilds the same result."""
    _, rows = sources.geometry(spec)
    ev = scene["evidence"]
    first, end = scene["rom_frames"]
    tracks, cast, steps = {}, [], []
    for role in (Role(PLAYER_SAT, spec.captain, spec.captain), *spec.roles):
        actor = role.actor
        runs = ev["sat_runs"][actor]
        track = projected_poses(scene, runs, role.slot)
        first_pose = next((index for index, pose in enumerate(track) if pose is not None), None)
        require(first_pose is not None, f"{spec.scene_id}: SAT actor {actor} was never visible")
        durations = defaultdict(int)
        for row, after in pairwise([*runs, [end]]):
            if len(row) == 5:
                durations[row[4]] += after[0] - row[0]
        crc = max(durations, key=durations.get)
        match = sources.sprite_banks.get(crc)
        cast.append(dict(actor=actor, sprite_id=match or role.sprite, sat_index=role.slot,
                         rom_frame=first + first_pose, **track[first_pose].state(),
                         vram_bank_crc32=hex32(crc), sprite_match="rom_bank" if match else "catalog_stand_in"))
        tracks[actor] = track
        steps.extend(actor_steps(scene, actor, track, rows))

    steps.extend(camera_steps(scene))
    if ev["next_stage"]:
        following = ev["next_stage"]
        exit_op = "enter_door" if spec.room_id is None and following["inside"] == 1 else "exit_door"
        last_pose = next(pose for pose in reversed(tracks[spec.captain]) if pose is not None)
        steps.append(step(exit_op, end, end, actor=spec.captain, at=last_pose.state(), transition=following))

    beats = []
    for line in ev["dialogue"]:
        start, finish = line["rom_frames"]
        beat = step("beat", start, finish, dialogue_id=line["dialogue_id"],
                    rom_address=line["rom_address"], source=line["source"],
                    at={actor: track[start - first].state() for actor, track in tracks.items()
                        if track[start - first] is not None},
                    confirm_frames=[t0 for t0, _, button in inputs if button == "md_c" and start <= t0 <= finish])
        beats.append(beat)

    steps = parallel_walks(steps) + beats
    gap = first
    waits = []
    for item in sorted(steps, key=lambda item: item["rom_frames"]):
        start, stop = item["rom_frames"]
        if start > gap:
            waits.append(step("wait", gap, start, frames=start - gap, seconds=round((start - gap) / NTSC_HZ, 6)))
        gap = max(gap, stop)
    priority = {"enter_door": 0, "place": 1, "spawn": 1, "face": 2, "beat": 20}
    steps = sorted(steps + waits, key=lambda item: (item["rom_frames"][0], priority.get(item["op"], 5)))
    flat = list(all_steps(steps))
    for index, item in enumerate(flat, 1):
        item["step_id"] = index
    previous_beat = None
    for beat in beats:
        start = beat["rom_frames"][0]
        # Use only completed actor operations. A concurrently visible movement is
        # represented by the pose sampled at the trigger, so it never blocks it.
        ready = {}
        for item in flat[:beat["step_id"] - 1]:
            actor = item.get("actor")
            if actor in beat["at"] and item["op"] != "wait" and item["rom_frames"][1] <= start:
                ready[actor] = item["step_id"]
        prerequisites = list(ready.values())
        if previous_beat and previous_beat["rom_frames"][1] <= start:
            prerequisites.append(previous_beat["step_id"])
        beat["requires"] = sorted(prerequisites)
        previous_beat = beat

    numbered = [beat["dialogue_id"] for beat in beats if beat["dialogue_id"] is not None]
    crossings = [item["step_id"] for item in flat if item.get("off_mask_cells")]
    return dict(cast=cast, steps=steps, dialogue_id_range=[min(numbered), max(numbered)] if numbered else None,
                verification={"method": "live VDP SAT, VRAM, 68000 RAM and controller input",
                              "grid_walks": sum("path" in item for item in flat),
                              "scripted_mask_crossings": crossings,
                              "catalog_stand_ins": [role["actor"] for role in cast
                                                    if role["sprite_match"] == "catalog_stand_in"]})


def verify_ranges(rows: list, first: int, end: int, widths: tuple[int, ...], label: str) -> None:
    require(isinstance(rows, list) and rows and rows[0][0] == first, f"{label}: missing initial sample")
    previous = first - 1
    for row in rows:
        require(len(row) in widths and all(type(n) is int for n in row) and previous < row[0] < end,
                f"{label}: invalid or out-of-order sample {row}")
        previous = row[0]


def verify_scene(spec: Scene, scene: dict, sources: Sources, replay: dict) -> None:
    name = spec.scene_id
    expected_map, floor = sources.geometry(spec)
    kind = "room" if spec.room_id else "town"
    require((scene["captain"], scene["port_id"], scene["stage_kind"], scene["stage_slot"], scene["room_id"])
            == (spec.captain, spec.port, kind, spec.stage, spec.room_id), f"{name}: wrong scene identity")
    require(scene["room_id"] is None or scene["room_id"] in sources.rooms, f"{name}: unknown room ID")
    require(scene["map"] == expected_map, f"{name}: incorrect map or coordinate origin")
    if kind == "room":
        require(scene["ram_layout_crc32"] == expected_map["ram_layout_crc32"], f"{name}: ROM/RAM map mismatch")

    first, end = scene["rom_frames"]
    require(0 < first < end <= replay["last_frame"] + 1, f"{name}: invalid scene frames")
    ev = scene["evidence"]
    require(ev["entry"]["frame"] <= first and ev["entry"]["inside"] == int(kind == "room")
            and ev["entry"]["stage_slot"] == spec.stage, f"{name}: invalid entry state")
    require(ev["next_stage"] is None or ev["next_stage"]["frame"] == end, f"{name}: invalid exit state")
    verify_ranges(ev["ram_runs"], first, end, (8,), f"{name} RAM")
    verify_ranges(ev["sat_runs"][spec.captain], first, end, (5, 1), f"{name} captain SAT")
    require(set(ev["sat_runs"]) == {spec.captain, *(role.actor for role in spec.roles)}, f"{name}: wrong SAT cast")
    for actor in spec.roles:
        verify_ranges(ev["sat_runs"][actor.actor], first, end, (5, 1), f"{name} {actor.actor} SAT")
    present, inline_count = set(), 0
    previous = first
    for beat in ev["dialogue"]:
        start, finish = beat["rom_frames"]
        pointer = int(beat["rom_address"], 16)
        line_id = beat["dialogue_id"]
        require(previous <= start < finish <= end and 0 <= pointer < len(sources.rom),
                f"{name}: invalid dialogue timing/address")
        previous = finish
        if line_id is None:
            require(beat["source"] == "native_text_call", f"{name}: unclassified inline dialogue")
            inline_count += 1
            continue
        require(beat["source"] == "SNDT_C8" and sources.rom[pointer:pointer + 3] == pack(">BH", 0xC8, line_id),
                f"{name}: dialogue ID disagrees with the sampled bytecode")
        cursor_values = {row[-1] for row in ev["ram_runs"] if start <= row[0] < finish}
        if not cursor_values:
            cursor_values = {next(row[-1] for row in reversed(ev["ram_runs"]) if row[0] <= start)}
        require({pointer + 3, pointer + 4} & cursor_values, f"{name}: dialogue {line_id} has no RAM cursor evidence")
        present.add(line_id)
    if name in REQUIRED_LINES:
        lo, hi = REQUIRED_LINES[name]
        missing = set(range(lo, hi + 1)) - present
        require(not missing, f"{name}: missing expected dialogue IDs {sorted(missing)}")
    if kind == "town":
        require(inline_count == INLINE_CALLS[spec.captain], f"{name}: missing native text calls")

    for key, result in compile_scene(spec, scene, sources, replay["inputs"]).items():
        require(scene[key] == result, f"{name}: {key} does not match the recorded SAT/RAM evidence")
    require(all(actor["sprite_id"] in sources.sprites for actor in scene["cast"]), f"{name}: unknown sprite_id")
    require(scene["cast"][0]["sprite_match"] == "rom_bank" and scene["cast"][0]["sprite_id"] == spec.captain,
            f"{name}: captain VRAM bank did not match")
    expected_sprites = {role.actor: role.sprite for role in spec.roles if role.actor in NAMED_ACTORS}
    for actor in scene["cast"]:
        if actor["actor"] in expected_sprites:
            require(actor["sprite_match"] == "rom_bank" and actor["sprite_id"] == expected_sprites[actor["actor"]],
                    f"{name}: {actor['actor']} VRAM bank did not match")

    finished, crossings = {}, set()
    for item in all_steps(scene["steps"]):
        start, finish = item["rom_frames"]
        number = item["step_id"]
        require(first <= start <= finish <= end and number not in finished, f"{name}: invalid step {number}")
        finished[number] = finish
        if "path" in item:
            path, arrivals = item["path"], item["arrival_frames"]
            legal = all(on_floor(floor, cell) for cell in path)
            adjacent = all(abs(x0 - x1) + abs(y0 - y1) == 1 for (x0, y0), (x1, y1) in pairwise(path))
            ordered = all(a < b for a, b in pairwise(arrivals))
            require(legal and adjacent and ordered and len(path) == len(arrivals) >= 2,
                    f"{name}: invalid grid path in step {number}")
        if item.get("off_mask_cells"):
            crossings.add((item["actor"], tuple(item["from_cell"] or ()), tuple(item["to_cell"] or ()),
                           tuple(tuple(cell) for cell in item["off_mask_cells"])))
        if item["op"] == "beat":
            require(all(dep < number and dep in finished and finished[dep] <= start for dep in item["requires"]),
                    f"{name}: unsatisfied beat dependencies in step {number}")
    require(crossings == MASK_CROSSINGS.get(name, set()), f"{name}: unexpected motion outside the floor mask: {crossings}")

    if name == "joao_lisbon_estate_exterior":
        looks = [item for item in scene["steps"] if item["op"] == "look_around"]
        require(len(looks) == 3 and all(item["actor"] == "rocco" for item in looks),
                f"{name}: missing Rocco's three look-around sequences")
    if name == "joao_red_whale_message":
        messenger = [item for item in scene["steps"] if item.get("actor") == "lucia"]
        door = sources.rooms["tavern"]["door_cell"]
        threshold = [item for item in messenger if item["op"] in ("enter_door", "exit_door")]
        require([item["op"] for item in threshold] == ["exit_door", "enter_door"]
                and all(item["at"]["cell"] == door for item in threshold)
                and any(item.get("reason") == "offstage" for item in messenger),
                f"{name}: incomplete Lucia door/absence sequence")


def verify(document: dict, sources: Sources) -> None:
    require(document["version"] == 1 and document["source"]["rom_crc32"] == hex32(ROM_CRC32),
            "Incorrect choreography version or ROM fingerprint")
    require(document["source"]["ntsc_hz"] == NTSC_HZ, "Incorrect frame rate")
    require(list(document["replays"]) == list(PORTS), "Missing or unexpected captain replays")
    for captain, replay in document["replays"].items():
        previous = 1
        require(replay["port_id"] == PORTS[captain], f"{captain}: invalid replay port")
        for first, end, button in replay["inputs"]:
            require(previous <= first < end <= replay["last_frame"] + 1
                    and button in {"start", "md_c", *FACINGS}, f"{captain}: invalid controller input")
            previous = end
    require([scene["scene_id"] for scene in document["scenes"]] == [spec.scene_id for spec in SCENES],
            "Scene coverage or order differs from the replay definitions")
    for spec, scene in zip(SCENES, document["scenes"], strict=True):
        verify_scene(spec, scene, sources, document["replays"][spec.captain])


def extract(sources: Sources, rom_path: Path) -> dict:
    replays, captured = {}, {}
    for captain, port in PORTS.items():
        with closing(RomPlayer(rom_path, sources.rom)) as player:
            replay = Replay(player, sources, captain)
            replay.play()
            replays[captain] = {"port_id": port, "last_frame": player.frames, "inputs": replay.inputs}
            for spec in SCENES:
                if spec.captain != captain:
                    continue
                scene = capture_scene(spec, replay, sources)
                scene.update(compile_scene(spec, scene, sources, replay.inputs))
                captured[spec.scene_id] = scene
            print(f"{captain}: sampled {len(replay.frames)} VBlanks through f{player.frames}", flush=True)
    return dict(
        version=1,
        source={"rom_crc32": hex32(ROM_CRC32), "core": "Genesis Plus GX 1.7.6",
                "core_sha256": sha256(CORE.read_bytes()).hexdigest(), "ntsc_hz": NTSC_HZ,
                "frames": "Power-on retro_run count per captain. Ranges are [first, end) and zero-width ranges mark transitions.",
                "inputs": "[first, end, button]. Unlisted frames have no input. Confirm timing belongs to this replay.",
                "sat_runs": "[frame, screen_x, screen_y, attributes, VRAM_bank_crc32] or [frame] when absent. Each row holds to the next frame marker.",
                "ram_runs": "[frame, camera_x, camera_y, actor_x, actor_y, plane_b_hscroll, plane_b_vscroll, SNDT_cursor]. RAM XY are native tile words.",
                "cells": "Town cells use plane B fine scroll and SAT. Catalog rooms use the recorded crop. Other room variants use the native 16 x 14 map.",
                "pixel_motion": "SAT pixel curves and scripted placements retain the original evidence. off_mask_cells lists sampled cells outside the ordinary floor mask.",
                "dialogue": "SNDT beats use ROM C8 IDs. Compiled opening dialogue uses the original text-call address and a null numeric ID."},
        replays=replays,
        scenes=[captured[scene.scene_id] for scene in SCENES],
    )


def encode(document: dict) -> bytes:
    pretty = json.dumps(document, ensure_ascii=False, indent=2)
    # Keep SAT and RAM sample rows readable in a diff.
    compact = re.sub(r"\[\n(?: +[-0-9]+,?\n)+ +\]", lambda match: "[" + ", ".join(
        re.findall(r"-?[0-9]+", match[0])) + "]", pretty)
    return (compact + "\n").encode("utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--verify-only", action="store_true", help="validate the existing JSON without starting the emulator")
    mode.add_argument("--check", action="store_true", help="replay the ROM and check that the existing JSON is reproducible")
    args = parser.parse_args()
    try:
        sources = Sources(args.rom)
        if args.verify_only:
            document = read_json(OUTPUT)
        else:
            document = extract(sources, args.rom)
        verify(document, sources)
        if args.check:
            require(OUTPUT.read_bytes() == encode(document), "Existing JSON differs from the fresh emulator capture")
        elif not args.verify_only:
            OUTPUT.write_bytes(encode(document))
        statistics = [scene["verification"] for scene in document["scenes"]]
        print(f"Verified {len(statistics)} scenes, {sum(row['grid_walks'] for row in statistics)} grid walks and "
              f"{sum(len(row['scripted_mask_crossings']) for row in statistics)} recorded scripted mask crossings.")
    except (OSError, ValueError, RuntimeError, KeyError, TypeError, IndexError) as error:
        print(f"MD choreography: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
