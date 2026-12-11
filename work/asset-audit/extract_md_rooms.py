#!/usr/bin/env python3
"""Extract the MD JP interior stages with the repository's Genesis Plus GX core.

Run with Python and Pillow. The default input is the local E040F0DA ROM, and
--check replays the captures and compares the generated files byte for byte.
Use --sheet to include a diagnostic contact sheet. The replay starts at
power-on and keeps its checkpoints in memory.
"""

from __future__ import annotations

import argparse
from contextlib import closing
import ctypes as c
from dataclasses import dataclass
from functools import cache
from io import BytesIO
import json
import os
from pathlib import Path
from struct import pack, unpack_from
import sys
from zlib import crc32

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps


ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / "work"
CATALOG = ROOT / "voyage-catalog"
DEFAULT_ROM = WORK / "rom-local" / "Daikoukai Jidai II (Japan).md"

# Keep the imported audit tools read-only, including on the first run.
sys.dont_write_bytecode = True
sys.path.insert(0, str(WORK / "uw2-translation-qa"))
from extract_lisbon_coast import decode
from play import CORE, HERE, GameInfo, Player
from seville_door_rules import BUILDING, INSIDE, doors


ROM_CRC32 = 0xE040F0DA
ROOM_MAP_TABLE = 0x1460F2
ROOM_MAP_RAM = 0x9004
CAMERA_AND_PLAYER = 0x1E
CURRENT_PORT = 0x17 ^ 1
CLOCK = 0xA95B ^ 1
ROOM_CRAM_CRC32 = 0x3AB053E8
ISTANBUL_ROOM_CRAM_CRC32 = 0x88E819D3
PORT_NAMES = {0: "lisbon", 1: "seville", 2: "istanbul", 29: "london"}
FRAME_SIZE = (256, 224)
CELL_SIZE = 16
MAP_WIDTH, MAP_HEIGHT = (length // CELL_SIZE for length in FRAME_SIZE)
HUD_BOXES = ((200, 16, 239, 31), (200, 200, 239, 207))

SAT_OFFSET = 0x12025
VRAM_OFFSET = 0x12425
CRAM_OFFSET = 0x22425
VSRAM_OFFSET = 0x224A5
REG_OFFSET = 0x22525
PLAYER_SAT = 53


@dataclass(frozen=True)
class Room:
    name: str
    label: str
    door_slot: int
    stage: int
    map_index: int
    stop_cell: tuple[int, int]
    actors: tuple[tuple[int, str, str | None], ...]
    port_id: int = 0
    entry_tick: int = 18  # 09:00, in half-hours since midnight.


ROOMS = (
    Room("manor", "Ferreiro Manor", 7, 12, 11, (8, 8), ((55, "duke_ferreiro", "leon"),)),
    Room("palace", "Royal Audience Hall", 5, 13, 27, (7, 6), (
        (54, "royal_escort", None), (55, "king_henry_viii", "king"),
        (56, "second_throne_occupant", None),
    ), port_id=29),
    Room("tavern", "Red Whale Tavern", 1, 1, 2, (5, 6), (
        (52, "bartender", None), (54, "carlota", "carlota"),
        (55, "lucia", "lucia"), (56, "patron", "sailor"),
    )),
    Room("market", "Trading Post", 0, 0, 6, (11, 7), ((54, "trader", "townsfolk"),)),
    Room("shipyard", "Shipyard", 2, 2, 9, (7, 9), ((54, "shipwright", None),)),
    Room("pier", "Port Office", 3, 3, 0, (7, 8), ((54, "port_officer", "townsfolk"),)),
    Room("bank", "Bank", 8, 8, 8, (7, 9), ((54, "banker", "townsfolk"),)),
    Room("guild", "Guild", 6, 6, 7, (8, 11), ((54, "guild_clerk", None),)),
    Room("shop", "Item Shop", 9, 9, 4, (7, 7), ((54, "shopkeeper", "townsfolk"),)),
    Room("church", "Church", 10, 10, 5, (7, 5), ((54, "priest", None),)),
    Room("manor_foyer", "Ferreiro Manor Foyer", 7, 7, 10, (8, 3), ((54, "marco", "marco"),)),
    Room("inn", "Inn", 4, 4, 1, (4, 10), ((54, "innkeeper", None), (55, "lodger", "sailor"))),
    Room("fortune_teller", "Fortune Teller", 11, 11, 17, (7, 9), ((54, "fortune_teller", None),),
         port_id=1, entry_tick=32),  # The Seville door opens at 16:00.
    Room("mosque", "Mosque", 10, 10, 57, (7, 12), ((54, "imam", None),), port_id=2),
)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise RuntimeError(message)


class RomPlayer(Player):
    """Use the shared libretro callbacks with a raw ROM and in-memory states."""

    def __init__(self, rom_path: Path, rom: bytes):
        self.lib = c.CDLL(str(CORE))
        self.frames = self.mask = self.pixel_format = 0
        self.capture = False
        self.screen = None
        self.directory = c.create_string_buffer(os.fsencode(HERE))
        self.callbacks = []
        self.override_path = None

        self.set_callback("retro_set_environment", c.c_bool, [c.c_uint, c.c_void_p], self.environment)
        self.set_callback("retro_set_video_refresh", None, [c.c_void_p, c.c_uint, c.c_uint, c.c_size_t], self.video)
        self.set_callback("retro_set_input_poll", None, [], lambda: None)
        self.set_callback("retro_set_input_state", c.c_int16, [c.c_uint] * 4, self.input)
        self.set_callback("retro_set_audio_sample", None, [c.c_int16, c.c_int16], lambda *_: None)
        self.set_callback("retro_set_audio_sample_batch", c.c_size_t, [c.c_void_p, c.c_size_t], lambda _, count: count)

        self.lib.retro_load_game.argtypes = (c.POINTER(GameInfo),)
        self.lib.retro_load_game.restype = c.c_bool
        self.lib.retro_get_memory_data.argtypes = (c.c_uint,)
        self.lib.retro_get_memory_data.restype = c.c_void_p
        self.lib.retro_serialize_size.restype = c.c_size_t
        for name in ("retro_serialize", "retro_unserialize"):
            function = getattr(self.lib, name)
            function.argtypes = (c.c_void_p, c.c_size_t)
            function.restype = c.c_bool

        self.rom = c.create_string_buffer(rom)
        self.game = GameInfo(os.fsencode(rom_path), c.addressof(self.rom), len(rom), None)
        self.lib.retro_init()
        self.lib.retro_set_controller_port_device(0, 1)
        if not self.lib.retro_load_game(c.byref(self.game)):
            self.lib.retro_deinit()
            raise RuntimeError(f"Could not load {rom_path}")
        self.ram = self.lib.retro_get_memory_data(2)
        self.buffer = c.create_string_buffer(self.lib.retro_serialize_size())

    def checkpoint(self) -> bytes:
        require(self.lib.retro_serialize(self.buffer, len(self.buffer)), "Could not serialize the MD state")
        return self.buffer.raw

    def rewind(self, checkpoint: bytes) -> None:
        require(self.lib.retro_unserialize(c.c_char_p(checkpoint), len(checkpoint)), "Could not restore the MD state")

    def camera_and_player(self) -> tuple[int, int, int, int]:
        return unpack_from("<4H", c.string_at(self.ram + CAMERA_AND_PLAYER, 8))

    def is_in_room(self, room: Room) -> bool:
        return (c.c_uint16.from_address(self.ram + INSIDE).value == 1
                and c.c_uint16.from_address(self.ram + BUILDING).value == room.stage
                and self.camera_and_player()[:2] == (0, 0))

    def room_layout(self) -> bytes:
        raw = c.string_at(self.ram + ROOM_MAP_RAM, MAP_WIDTH * MAP_HEIGHT)
        return bytes(raw[index ^ 1] for index in range(len(raw)))


def advance_pages(player: RomPlayer, count: int, idle_frames: int) -> None:
    for _ in range(count):
        player.run(1)
        player.run(1, "md_c")
        player.run(idle_frames)


def captain_menu(player: RomPlayer) -> None:
    player.run(1300)
    for _ in range(18):
        player.run(15)
        player.run(6, "start")
    player.run(15)
    player.run(6, "md_c")
    player.run(15)


def boot_lisbon(player: RomPlayer) -> None:
    captain_menu(player)
    for _ in range(6):
        player.run(6, "md_c")
        player.run(15)
    player.run(90)
    for _ in range(2):
        for _ in range(5):
            player.run(10, "down")
            player.run(30)
        player.run(10, "md_c")
        player.run(90)
    advance_pages(player, 36, 95)
    player.run(1)
    require(c.c_uint8.from_address(player.ram + CURRENT_PORT).value == 0
            and c.c_uint16.from_address(player.ram + INSIDE).value == 0
            and player.camera_and_player() == (17, 12, 10, 7),
            "The Joao opening did not reach the Lisbon street checkpoint")


def enter_town_room(player: RomPlayer, exterior: bytes, x: int, y: int, entry_tick: int) -> None:
    player.rewind(exterior)
    # Place the captain one tile south of the ROM door and let Up invoke its handler.
    cx = max(0, min(17, x - 7))
    cy = max(0, min(18, y + 1 - 6))
    c.memmove(player.ram + CAMERA_AND_PLAYER, pack("<4H", cx, cy, x - cx, y + 1 - cy), 8)
    c.c_uint8.from_address(player.ram + CLOCK).value = entry_tick
    player.run(8, "up")


def start_captain(player: RomPlayer, selection: tuple[str, ...]) -> None:
    captain_menu(player)
    player.run(45)
    for button in selection:
        player.run(8, button)
        player.run(24)
    player.run(1)
    player.run(8, "md_c")
    player.run(136)
    player.run(8, "md_c")
    player.run(116)
    player.run(8, "right")  # Keep the captain's default name.
    player.run(25)
    player.run(8, "md_c")
    player.run(150)


def boot_foreign_town(player: RomPlayer, port_id: int) -> None:
    # Finish Catalina's Seville or Ali's Istanbul opening on the native street.
    selection, street = {
        1: (("right",), (17, 18, 11, 7)),
        2: (("down", "right", "right"), (15, 11, 7, 7)),
    }[port_id]
    start_captain(player, selection)
    player.run(8, "md_c")
    for _ in range(41):
        player.run(20)
        player.run(1, "md_c")
        player.run(79)
    require(c.c_uint8.from_address(player.ram + CURRENT_PORT).value == port_id
            and c.c_uint16.from_address(player.ram + INSIDE).value == 0
            and player.camera_and_player() == street,
            f"The {PORT_NAMES[port_id]} opening did not reach the street checkpoint")


def boot_royal_audience(player: RomPlayer) -> None:
    # Otto's scripted London audience enters the European throne room (stage 13).
    start_captain(player, ("right", "right"))
    advance_pages(player, 38, 110)
    player.run(1)
    player.run(1, "md_c")
    require(c.c_uint8.from_address(player.ram + CURRENT_PORT).value == 29,
            "The Otto opening did not reach London")


@dataclass(frozen=True)
class Sprite:
    index: int
    x: int
    y: int
    width: int
    height: int
    attributes: int

    @property
    def visible(self) -> bool:
        return (-self.width < self.x < FRAME_SIZE[0] and -self.height < self.y < FRAME_SIZE[1])


class VDPFrame:
    def __init__(self, state: bytes):
        require(state.startswith(b"GENPLUS-GX 1.7.6"), "Unexpected Genesis Plus GX savestate layout")
        self.cache = state[SAT_OFFSET:VRAM_OFFSET]
        self.vram = state[VRAM_OFFSET:CRAM_OFFSET]
        self.cram = state[CRAM_OFFSET:VSRAM_OFFSET]
        self.vsram = state[VSRAM_OFFSET:REG_OFFSET]
        self.reg = state[REG_OFFSET:REG_OFFSET + 0x20]

    def sprites(self) -> dict[int, Sprite]:
        # The hardware caches Y and size/link. X and attributes live in VRAM.
        table = (self.reg[5] & 0x7F) << 9
        visible = {}
        index = 0
        for _ in range(64):
            y, size_link = unpack_from("<HH", self.cache, index * 8)
            attributes, x = unpack_from("<HH", self.vram, table + index * 8 + 4)
            width = 8 * (1 + ((size_link >> 10) & 3))
            height = 8 * (1 + ((size_link >> 8) & 3))
            sprite = Sprite(index, (x & 511) - 128, (y & 511) - 128, width, height, attributes)
            if sprite.visible:
                visible[index] = sprite
            index = size_link & 0x7F
            if index == 0:
                return visible
        raise RuntimeError("Unterminated H32 sprite chain")

    def planes(self) -> tuple[Image.Image, Image.Image]:
        # This replay uses unscrolled H32 Mode 5, 224 lines, with Window disabled.
        scroll_base = (self.reg[13] & 0x3F) << 10
        require(self.reg[1] & 0x4 and not (self.reg[1] & 0x8)
                and not (self.reg[11] & 7 or self.reg[12] & 0xF)
                and self.reg[17:19] == b"\0\0"
                and self.vsram[:4] == self.vram[scroll_base:scroll_base + 4] == b"\0" * 4,
                "The room is outside the expected VDP display mode")
        require(self.reg[7] & 63 == 0 and self.cram[:2] == b"\0\0", "Unexpected VDP backdrop")

        # Genesis Plus GX's palette after RGB565 conversion in play.Player.video.
        rb = (0, 32, 65, 98, 139, 172, 205, 238)
        green = (0, 32, 68, 101, 137, 170, 206, 238)
        palette = [(rb[word & 7], green[(word >> 3) & 7], rb[(word >> 6) & 7])
                   for word in unpack_from("<64H", self.cram)]

        @cache
        def tile(attribute: int) -> Image.Image:
            palette_base = (attribute >> 9) & 0x30
            words = unpack_from("<16H", self.vram, 32 * (attribute & 0x7FF))
            pixels = []
            for word in words:
                for shift in (12, 8, 4, 0):
                    ink = (word >> shift) & 15
                    pixels.append((*palette[palette_base + ink], 255) if ink else (0, 0, 0, 0))
            image = Image.new("RGBA", (8, 8))
            image.putdata(pixels)
            if attribute & 0x800:
                image = image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if attribute & 0x1000:
                image = image.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
            return image

        pitch = (32, 64, 0, 128)[self.reg[16] & 3] * 2
        require(pitch >= FRAME_SIZE[0] // 4, "VDP plane pitch is too narrow")

        def plane(address: int) -> Image.Image:
            image = Image.new("RGBA", FRAME_SIZE)
            for y in range(0, FRAME_SIZE[1], 8):
                row = address + y // 8 * pitch
                for x in range(0, FRAME_SIZE[0], 8):
                    attribute, = unpack_from("<H", self.vram, row + x // 4)
                    image.paste(tile(attribute & 0x7FFF), (x, y))
            return image

        return plane((self.reg[2] & 0x38) << 10), plane((self.reg[4] & 7) << 13)


def checked_background(frame: VDPFrame, video: Image.Image) -> tuple[Image.Image, int]:
    plane_a, plane_b = frame.planes()
    hud = plane_a.getchannel("A")
    outside_hud = plane_a.convert("RGB")
    draw = ImageDraw.Draw(outside_hud)
    for box in HUD_BOXES:
        draw.rectangle(box, fill=0)
    require(outside_hud.getbbox() is None, "Plane A has visible artwork outside the date and clock")

    visible_room = plane_b.getchannel("A")
    visible_room.paste(0, mask=hud)
    composite = Image.alpha_composite(plane_b, plane_a).convert("RGB")
    require(video.size == FRAME_SIZE, "The core did not provide a 1x H32 frame")
    difference = ImageChops.difference(composite, video)
    difference_draw = ImageDraw.Draw(difference)
    visible_draw = ImageDraw.Draw(visible_room)
    for sprite in frame.sprites().values():
        box = (sprite.x, sprite.y, sprite.x + sprite.width - 1, sprite.y + sprite.height - 1)
        difference_draw.rectangle(box, fill=0)
        visible_draw.rectangle(box, fill=0)
    checked_pixels = visible_room.histogram()[255]
    require(difference.getbbox() is None and checked_pixels > 20_000,
            "The reconstructed planes disagree with the original unscreened background")

    # Keep interior black details opaque. The connected exterior backdrop is transparent.
    alpha = ImageOps.expand(plane_b.getchannel("A"), border=1, fill=0)
    ImageDraw.floodfill(alpha, (0, 0), 128)
    alpha = alpha.crop((1, 1, FRAME_SIZE[0] + 1, FRAME_SIZE[1] + 1))
    plane_b.putalpha(alpha.point([0 if value == 128 else 255 for value in range(256)]))
    return plane_b, checked_pixels


def player_cell(sprite: Sprite) -> tuple[int, int] | None:
    # The player sprite is drawn eight pixels above its logical 16 px cell.
    y = sprite.y + 8
    if sprite.x % CELL_SIZE == y % CELL_SIZE == 0:
        return sprite.x // CELL_SIZE, y // CELL_SIZE
    return None


def actor_facing(sprite: Sprite) -> str:
    if sprite.index == 52:
        # The tavern's extra bartender uses a fixed front-facing pattern.
        require(sprite.attributes == 0x7E0, "Unexpected bartender pattern")
        return "down"
    bank = 0x500 + (sprite.index - PLAYER_SAT) * 0x18
    frame_offset = (sprite.attributes & 0x7FF) - bank
    require(frame_offset in range(0, 0x18, 4), f"Unexpected pose for SAT {sprite.index}")
    side = "left" if sprite.attributes & 0x800 else "right"
    return ("up", side, "down")[frame_offset // 8]


def trace_room(player: RomPlayer, room: Room, layout: bytes):
    path = []
    background = last_actors = capture_frame = checked_pixels = None
    loaded_frames = 0
    palette_crc = ISTANBUL_ROOM_CRAM_CRC32 if room.port_id == 2 else ROOM_CRAM_CRC32
    player.capture = True
    try:
        for _ in range(460):
            player.run(1)
            if not player.is_in_room(room):
                continue
            raw = player.checkpoint()
            if crc32(raw[CRAM_OFFSET:VSRAM_OFFSET]) != palette_crc:
                continue
            frame = VDPFrame(raw)
            sprites = frame.sprites()
            hero = sprites.get(PLAYER_SAT)
            if hero is None:
                continue
            loaded_frames += 1
            # The palette reaches full intensity one frame before the black fade tiles clear.
            if background is None and loaded_frames >= 2:
                require(player.room_layout() == layout, f"{room.name}: the RAM layout differs from the ROM map")
                background, checked_pixels = checked_background(frame, player.screen)
                capture_frame = player.frames
            cell = player_cell(hero)
            if cell is not None and (not path or path[-1] != cell):
                path.append(cell)
            last_actors = sprites
    finally:
        player.capture = False

    require(background is not None and path and path[-1] == room.stop_cell,
            f"{room.name}: the native walk did not reach {room.stop_cell} (observed {path})")
    require(all(abs(x1 - x2) + abs(y1 - y2) == 1 for (x1, y1), (x2, y2) in zip(path, path[1:])),
            f"{room.name}: discontinuous SAT walk {path}")
    require(actor_facing(last_actors[PLAYER_SAT]) == "up",
            f"{room.name}: the arrival pose is not facing up")
    return background, path, last_actors, capture_frame, checked_pixels


def counter_approach(player: RomPlayer, room: Room, start: tuple[int, int],
                     directions: tuple[str, ...], stop: tuple[int, int]) -> list[tuple[int, int]]:
    # Replay the D-pad walk when the native room gives control back at the door.
    route = [start]
    for direction in directions:
        player.run(8, direction)
        player.run(16)
        x, y = player.camera_and_player()[2:]
        require(player.is_in_room(room) and abs(x - route[-1][0]) + abs(y - route[-1][1]) == 1,
                f"{room.name}: the counter approach was blocked")
        route.append((x, y))
    hero = VDPFrame(player.checkpoint()).sprites()[PLAYER_SAT]
    require(route[-1] == stop and actor_facing(hero) == "up",
            f"{room.name}: the counter approach did not end facing up at {stop}")
    return route


def walkable_floor(layout: bytes, ceremonial: bool) -> set[tuple[int, int]]:
    carpet_and_stairs = {0x66, 0xB4, 0xB5, 0xB6, 0xBB, 0xD8, 0xDB, 0xDC}
    return {(i % MAP_WIDTH, i // MAP_WIDTH) for i, tile in enumerate(layout)
            if (0x80 <= tile < 0xFF) or (ceremonial and tile in carpet_and_stairs)}


def extract_stage(player: RomPlayer, rom: bytes, room: Room) -> tuple[Image.Image, dict]:
    rom_address, = unpack_from(">I", rom, ROOM_MAP_TABLE + room.map_index * 4)
    layout = bytes(decode(rom, rom_address))
    require(len(layout) == MAP_WIDTH * MAP_HEIGHT, f"{room.name}: unexpected room map dimensions")
    if room.name == "manor":
        player.run(385)
        advance_pages(player, 3, 119)  # Push through Marco's vestibule dialogue.
        manor_transition = player.checkpoint()

    image, path, sprites, capture_frame, checked = trace_room(player, room, layout)
    actor_specs = list(room.actors)
    actor_indices = {i for i in sprites if 52 <= i <= 62 and i != PLAYER_SAT}
    require(actor_indices == {i for i, _, _ in actor_specs}, f"{room.name}: unexpected room actors {actor_indices}")
    if room.name == "manor":
        player.rewind(manor_transition)
        advance_pages(player, 33, 119)
        rocco = VDPFrame(player.checkpoint()).sprites().get(57)
        require(player.is_in_room(room) and rocco is not None and (rocco.x, rocco.y) == (128, 64),
                "The manor replay did not reach Rocco's briefing position")
        sprites[57] = rocco
        actor_specs.append((57, "rocco", "rocco"))

    manual_route = None
    if room.name == "guild":
        manual_route = counter_approach(player, room, path[0], ("right",) * 3 + ("up",) * 4, (11, 7))
    elif room.name == "mosque":
        manual_route = counter_approach(player, room, path[0], ("up",) * 6, (7, 6))
    crop = image.getbbox()
    left, top, right, bottom = crop
    # Manor's first SAT pose enters from the transparent row below the carpet.
    bottom = max(bottom, (path[0][1] + 1) * CELL_SIZE)
    image = image.crop((left, top, right, bottom))
    base_x, base_y = left // CELL_SIZE, top // CELL_SIZE
    cols = (right + CELL_SIZE - 1) // CELL_SIZE - base_x
    rows = (bottom + CELL_SIZE - 1) // CELL_SIZE - base_y

    def local_cell(cell: tuple[int, int]) -> tuple[int, int]:
        x, y = cell[0] - base_x, cell[1] - base_y
        require(0 <= x < cols and 0 <= y < rows, f"{room.name}: cell {cell} falls outside the trimmed stage")
        return x, y

    ceremonial = room.name in ("manor", "manor_foyer", "palace")
    floor = walkable_floor(layout, ceremonial)
    if room.name in ("manor", "manor_foyer"):
        floor.add(path[0])
    require(set(path).issubset(floor) and (not manual_route or set(manual_route).issubset(floor)),
            f"{room.name}: an observed walkway is absent from the floor mask")
    floor = {local_cell(cell) for cell in floor}
    xs, ys = zip(*floor)
    spots = []
    for index, role, sprite_id in actor_specs:
        sprite = sprites[index]
        require(sprite.x % CELL_SIZE == sprite.y % CELL_SIZE == 0,
                f"{room.name}: {role} did not settle on a grid cell")
        spot = dict(id=role, cell=local_cell((sprite.x // CELL_SIZE, sprite.y // CELL_SIZE)),
                    face=actor_facing(sprite), sat_index=index, sprite_top_left_px=[sprite.x - left, sprite.y - top])
        if sprite_id is not None:
            spot["sprite_id"] = sprite_id
        if role == "rocco":
            spot["phase"] = "after_duke_briefing"
        spots.append(spot)

    metadata = dict(
        texture=f"res://art/rooms/{room.name}.png",
        width_px=image.width,
        height_px=image.height,
        tile_size=CELL_SIZE,
        grid_origin_px=[base_x * CELL_SIZE - left, base_y * CELL_SIZE - top],
        door_cell=local_cell(path[0]),
        entry_walk_path=[local_cell(cell) for cell in path],
        interact_face="up",
        npc_spots=spots,
        walkable_bounds=dict(
            min_cell=[min(xs), min(ys)],
            max_cell=[max(xs), max(ys)],
            rows=["".join("." if (x, y) in floor else "#" for x in range(cols)) for y in range(rows)],
            source="ceremonial_floor_tiles_and_replay" if ceremonial else "native_walkable_tile_flags",
        ),
        source=dict(
            port_id=room.port_id,
            port=PORT_NAMES[room.port_id],
            door_slot=room.door_slot,
            stage_slot=room.stage,
            rom_map_index=room.map_index,
            rom_map_address=f"0x{rom_address:06X}",
            viewport_crop_px=[left, top, right, bottom],
            capture_frame=capture_frame,
            matched_unobscured_room_pixels=checked,
        ),
    )
    if manual_route:
        metadata["interaction_walk_path"] = [local_cell(cell) for cell in manual_route]
    return image, metadata


def overview(rooms: dict) -> Image.Image:
    scale = 2
    panel_w, panel_h = 546, 553
    gap = 14
    rows = (len(ROOMS) + 4) // 5
    sheet = Image.new("RGB", (5 * (panel_w + gap) + gap, rows * (panel_h + gap) + 107), "#11151e")
    draw = ImageDraw.Draw(sheet)
    title = ImageFont.load_default(size=28)
    label = ImageFont.load_default(size=18)
    small = ImageFont.load_default(size=13)
    green, blue, red = "#65ef95", "#75bcff", "#ff6c70"
    draw.text((gap + 8, 14), "MD Japanese ROM | Interior stages", font=title, fill="#f0f3f9")
    for x, text, color in ((24, "Door / spawn", green), (189, "Native entry walk", blue),
                           (387, "NPC position", red)):
        draw.ellipse((x, 60, x + 9, 69), fill=color)
        draw.text((x + 16, 56), text, font=small, fill="#d1d8e6")
    draw.text((550, 56), "Dashed line = D-pad approach. Grid = 16 native pixels.",
              font=small, fill="#d1d8e6")

    for index, room in enumerate(ROOMS):
        image, meta = rooms[room.name]
        x = gap + index % 5 * (panel_w + gap)
        y = 88 + index // 5 * (panel_h + gap)
        draw.rounded_rectangle((x, y, x + panel_w, y + panel_h), radius=8, fill="#1b2331", outline="#354359")
        draw.text((x + 15, y + 12), room.label, font=label, fill="#f0f3f9")
        width, height = image.size
        draw.text((x + 15, y + 35),
                  f"{room.name}.png  |  {meta['source']['port'].title()}  |  {width} x {height}",
                  font=small, fill="#afbdd4")

        sx = x + 23 + (FRAME_SIZE[0] - width) * scale // 2
        sy = y + 77
        sw, sh = width * scale, height * scale
        enlarged = image.resize((sw, sh), Image.Resampling.NEAREST)
        stage = Image.new("RGBA", enlarged.size, "#10151d")
        stage.alpha_composite(enlarged)
        grid = Image.new("RGBA", stage.size)
        grid_draw = ImageDraw.Draw(grid)
        step = CELL_SIZE * scale
        ox, oy = (axis * scale for axis in meta["grid_origin_px"])
        for col, gx in enumerate(range(ox, sw, step)):
            grid_draw.line((gx, 0, gx, sh), fill=(222, 234, 255, 56))
            draw.text((sx + gx + step // 2, sy - 3), str(col), font=small, fill="#d1d8e6", anchor="mb")
        for row, gy in enumerate(range(oy, sh, step)):
            grid_draw.line((0, gy, sw, gy), fill=(222, 234, 255, 56))
            draw.text((sx - 3, sy + gy + step // 2), str(row), font=small, fill="#d1d8e6", anchor="rm")
        stage.alpha_composite(grid)
        sheet.paste(stage, (sx, sy))

        def center(cell):
            return sx + ox + cell[0] * step + step // 2, sy + oy + cell[1] * step + step // 2

        route = [center(cell) for cell in meta["entry_walk_path"]]
        if len(route) > 1:
            draw.line(route, fill="#172636", width=7, joint="curve")
            draw.line(route, fill=blue, width=4, joint="curve")
        if "interaction_walk_path" in meta:
            route = [center(cell) for cell in meta["interaction_walk_path"]]
            for (x1, y1), (x2, y2) in zip(route, route[1:]):
                for start in (0, 16):
                    draw.line((x1 + (x2 - x1) * start // step, y1 + (y2 - y1) * start // step,
                               x1 + (x2 - x1) * (start + 9) // step, y1 + (y2 - y1) * (start + 9) // step),
                              fill=blue, width=4)

        for cell, color in [(meta["door_cell"], green), *((n["cell"], red) for n in meta["npc_spots"])]:
            gx, gy = center(cell)
            draw.ellipse((gx - 6, gy - 6, gx + 6, gy + 6), fill=color, outline="#10151d", width=2)
    return sheet


def png_bytes(image: Image.Image) -> bytes:
    buffer = BytesIO()
    image.save(buffer, format="PNG")
    return buffer.getvalue()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", default=DEFAULT_ROM, type=Path)
    parser.add_argument("--room", choices=[room.name for room in ROOMS], help="Extract only this room and its catalog entry")
    parser.add_argument("--sheet", type=Path, help="Include a contact sheet of the full room catalog")
    parser.add_argument("--check", action="store_true", help="Compare a replay with the existing PNG and JSON files")
    args = parser.parse_args()
    if args.room and args.sheet:
        parser.error("--sheet requires the full room catalog")
    rom_path = args.rom.resolve()
    rom = rom_path.read_bytes()
    require(crc32(rom) == ROM_CRC32, f"Expected ROM CRC32 {ROM_CRC32:08X}")
    require(CORE.is_file(), f"The local libretro core is missing: {CORE}")

    selected = [room for room in ROOMS if args.room in (None, room.name)]
    rooms = {}
    for port_id in (0, 1, 2):
        port_rooms = [room for room in selected if room.port_id == port_id]
        if not port_rooms:
            continue
        with closing(RomPlayer(rom_path, rom)) as player:
            if port_id == 0:
                boot_lisbon(player)
            else:
                boot_foreign_town(player, port_id)
            exterior = player.checkpoint()
            exterior_frame = player.frames
            entrances = {slot: (x, y) for slot, x, y, _, _ in doors(rom, port_id)}
            for room in port_rooms:
                enter_town_room(player, exterior, *entrances[room.door_slot], room.entry_tick)
                player.frames = exterior_frame + 8
                rooms[room.name] = extract_stage(player, rom, room)

    if palace := next((room for room in selected if room.name == "palace"), None):
        with closing(RomPlayer(rom_path, rom)) as player:
            boot_royal_audience(player)
            rooms[palace.name] = extract_stage(player, rom, palace)

    metadata = dict(
        version=1,
        rom_crc32=f"{ROM_CRC32:08X}",
        rom_room_map_table=f"0x{ROOM_MAP_TABLE:06X}",
        cell_coordinates="Zero-based [x, y] from grid_origin_px, with +x right and +y down",
        entry_path="Includes the door cell and the final position. D-pad approaches are interaction_walk_path.",
        npc_sprite_ids="sprite_id links to a matching pose bank in actor_sprites.json where available.",
        walkable_tiles="In walkable_bounds.rows a dot is floor and # is blocked. Bounds are inclusive.",
        rooms={room.name: rooms[room.name][1] for room in selected},
    )
    directory = CATALOG / "art" / "rooms"
    outputs = {directory / f"{name}.png": png_bytes(image) for name, (image, _) in rooms.items()}
    catalog = CATALOG / "data" / "md_rooms.json"
    if args.room:
        existing = json.loads(catalog.read_text(encoding="utf-8"))
        existing["rooms"].update(metadata["rooms"])
        metadata = existing
    if args.sheet:
        outputs[args.sheet] = png_bytes(overview(rooms))
    outputs[catalog] = (json.dumps(metadata, indent=2) + "\n").encode("utf-8")

    if args.check:
        mismatches = [str(path) for path, data in outputs.items() if not path.is_file() or path.read_bytes() != data]
        require(not mismatches, "Replay differs from: " + ", ".join(mismatches))
    else:
        directory.mkdir(exist_ok=True)
        for path, data in outputs.items():
            path.write_bytes(data)

    for room in selected:
        image, meta = rooms[room.name]
        checked = meta["source"]["matched_unobscured_room_pixels"]
        print(f"{room.name:8} {image.width:3} x {image.height:<3}  {checked:6,} verified background pixels")
    print(f"{'Verified' if args.check else 'Wrote'} {len(outputs)} files")


if __name__ == "__main__":
    main()
