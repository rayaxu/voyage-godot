"""Read-only adapters for the repository's Japanese ROM audit helpers."""

import ctypes as c
import hashlib
import json
import sys
from pathlib import Path
from struct import pack, unpack, unpack_from
from zlib import crc32

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
WORK = HERE.parent
sys.path[:0] = [str(WORK / "asset-audit"), str(WORK / "uw2-translation-qa")]

import extract_md_rooms as rooms
from extract_md_rooms import (BUILDING, CAMERA_AND_PLAYER, CLOCK, CORE, DEFAULT_ROM,
                              INSIDE, ROM_CRC32, RomPlayer, VDPFrame, doors)
from extract_md_choreography import Replay, Sources
from probe_seville_walk import JP, ROUTE
from ration_rom_probe import CREW, FOOD, GOLD, WATER

DIRECTIONS = {"u": "up", "d": "down", "l": "left", "r": "right"}
ROOM_DOORS = {"market": 0, "tavern": 1, "shipyard": 2, "pier": 3, "inn": 4,
              "manor": 7, "bank": 8, "guild": 6, "shop": 9, "church": 10}


class Emulator(RomPlayer):
    def __init__(self):
        self.raw_rom = DEFAULT_ROM.read_bytes()
        if crc32(self.raw_rom) != ROM_CRC32 or not CORE.is_file():
            raise RuntimeError("Expected the local unmodified E040F0DA ROM and Genesis Plus GX DLL")
        super().__init__(DEFAULT_ROM, self.raw_rom)
        self.route = []
        self.door_cells = {slot: (x, y) for slot, x, y, *_ in doors(self.raw_rom, 0)}

    def run(self, count, *buttons):
        if count:
            self.route.append([self.frames + 1, count, *buttons])
            super().run(count, *buttons)

    def press(self, button, wait=75, hold=4):
        self.run(hold, DIRECTIONS.get(button, button))
        self.run(wait)

    def walk(self, route, wait=22):
        for direction in route:
            self.press(direction, wait, 8)

    def word(self, offset):
        return c.c_uint16.from_address(self.ram + offset).value

    def byte(self, offset):
        return c.c_uint8.from_address(self.ram + (offset ^ 1)).value

    def set_byte(self, offset, value):
        c.c_uint8.from_address(self.ram + (offset ^ 1)).value = value

    def set_word(self, offset, value):
        c.c_uint16.from_address(self.ram + offset).value = value

    def set_position(self, camera_x, camera_y, player_x, player_y):
        c.memmove(self.ram + CAMERA_AND_PLAYER, pack("<4H", camera_x, camera_y, player_x, player_y), 8)

    def town_cell(self):
        cx, cy, x, y = self.camera_and_player()
        return [cx + x, cy + y]

    def go_room(self, exterior, name, tick=18, wait=345):
        x, y = self.door_cells[ROOM_DOORS[name]]
        if hasattr(rooms, "enter_town_room"):
            rooms.enter_town_room(self, exterior, x, y, tick)
        elif tick == 18:
            rooms.enter_lisbon_room(self, exterior, x, y)
        else:
            self.rewind(exterior)
            cx, cy = max(0, min(17, x - 7)), max(0, min(18, y + 1 - 6))
            self.set_position(cx, cy, x - cx, y + 1 - cy)
            self.set_byte(0xA95B, tick)
            self.run(8, "up")
        self.run(wait)

    def frame(self):
        self.screen = None
        self.capture = True
        try:
            self.run(1)
        finally:
            self.capture = False
        if self.screen is None or self.screen.size not in ((256, 224), (320, 224)):
            raise RuntimeError(f"Unexpected MD framebuffer: {getattr(self.screen, 'size', None)}")
        return self.screen.copy()

    def memory(self):
        return c.string_at(self.ram, 65536)

    def state(self):
        cx, cy, x, y = self.camera_and_player()
        tick = self.byte(0xA95B)
        raw = self.memory()
        save_state = self.checkpoint()
        vdp = VDPFrame(save_state)
        sprites = vdp.sprites()
        song_pointer = int.from_bytes(save_state[0x1001A:0x1001D], "big")
        song_table = unpack_from(">26I", self.raw_rom, 0x1F0000)
        return {
            "vblank": self.frames,
            "port": self.byte(0x17),
            "indoors": self.word(INSIDE),
            "building_slot": self.word(BUILDING),
            "town_camera_tiles": [cx, cy],
            "player_local_tiles": [x, y],
            "town_cell": [cx + x, cy + y],
            "clock_half_hours": tick,
            "clock": f"{tick // 2:02d}:{(tick % 2) * 30:02d}" if tick < 48 else None,
            "gold": self.word(GOLD),
            "ship_cell": list(unpack_from("<HH", raw, 0x17D2)),
            "flagship_crew": self.word(CREW),
            "flagship_water_tenths": self.word(WATER),
            "flagship_food_tenths": self.word(FOOD),
            "script_cursor": f"0x{self.word(0x8FB0):04X}{self.word(0x8FB2):04X}",
            "layout_prefix_crc32": f"{crc32(self.room_layout()):08X}",
            "cram_crc32": f"{crc32(vdp.cram):08X}",
            "town_actor_sat_xy": {str(slot): [sprite.x, sprite.y]
                                  for slot, sprite in sprites.items() if 52 <= slot <= 62},
            "sea_sat_47_48": {str(slot): [sprite.x, sprite.y, sprite.width, sprite.height]
                             for slot, sprite in sprites.items() if slot in (47, 48)},
            "z80_audio": {"score_pointer": f"0x{song_pointer:06X}",
                          "score_index": song_table.index(song_pointer) if song_pointer in song_table else None,
                          "command": save_state[0x10018], "flags": save_state[0x1001E]},
            "ram_sha256": hashlib.sha256(raw).hexdigest(),
        }


def original_opening():
    path = WORK.parent / "voyage-catalog/data/md_choreography.json"
    return json.loads(path.read_text(encoding="utf-8"))


def play_input_log(player, inputs, targets):
    """Replay the calibrated opening and record selected VBlanks without branching."""
    index = 0
    for frame, callback in sorted(targets.items()):
        # frame() runs one VBlank, so leave exactly one neutral frame for readback.
        while player.frames < frame - 1:
            if index == len(inputs):
                player.run(frame - 1 - player.frames)
                break
            first, end, *buttons = inputs[index]
            if end <= player.frames + 1:
                index += 1
                continue
            if player.frames + 1 < first:
                player.run(min(first - 1, frame - 1) - player.frames)
            else:
                player.run(min(end - 1, frame - 1) - player.frames, *buttons)
        if index < len(inputs):
            first, end, *_ = inputs[index]
            if first <= frame < end:
                raise RuntimeError(f"Cannot read back on pressed VBlank {frame}")
        callback()
