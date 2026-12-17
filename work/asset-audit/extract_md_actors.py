#!/usr/bin/env python3
"""Extract and validate ground sprites from the local Japanese Mega Drive ROM.

Run with Python and Pillow 10.1 or later.

    python work/asset-audit/extract_md_actors.py
    python work/asset-audit/extract_md_actors.py --verify-only
"""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from pathlib import Path
from struct import unpack_from
from zlib import crc32

from PIL import Image, ImageDraw, ImageFont

WORKSPACE = Path(__file__).resolve().parents[2]
CATALOG = WORKSPACE / "voyage-catalog"
ACTOR_DIR = CATALOG / "art" / "actors"
MANIFEST_PATH = CATALOG / "data" / "actor_sprites.json"
PREVIEW_PATH = WORKSPACE.parent / "tools" / "godot-appdata" / "r1a-actors-sheet.png"
ROM_PATH = WORKSPACE / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
ROM_CRC = 0xE040F0DA

# Import the repository's decoder for the ROM routine at $003C5E.
sys.dont_write_bytecode = True
sys.path.insert(0, str(WORKSPACE / "work" / "rom-reference"))
from probe_tables import decode


FRAME_SIZE = 16
FRAME_BYTES = 4 * 32
ACTOR_BYTES = 6 * FRAME_BYTES
DIRS = ("down", "up", "left", "right")
# ROM order is up, right, down, with two consecutive frames per stored direction.
# The live SAT sets bit 11 for left. An even pose is used when the actor stops.
POSES = ((4, False), (0, False), (2, True), (2, False))
PALETTE_ADDRESS = 0x093D76
CAPTAIN_POINTER = 0x1AC43A
CAPTAIN_TILE = 0x500
NTSC_HZ = 59.9227434
VBLANKS_PER_WALK_FRAME = 4
WALK_FPS = round(NTSC_HZ / VBLANKS_PER_WALK_FRAME, 3)

# The selection menu arranges these differently from the ROM's decoded block.
CAPTAIN_ROM_ORDER = ("joao", "catalina", "pietro", "ernst", "ali", "otto")
CAPTAIN_SCENES = {
    "joao": "Joao opening in Lisbon",
    "ali": "Ali opening in Istanbul",
    "otto": "Otto opening in London",
    "catalina": "Catalina opening in Seville",
    "pietro": "Pietro opening in Genoa",
    "ernst": "Ernst opening in Amsterdam",
}


@dataclass(frozen=True)
class SpriteSource:
    pointer: int
    vram_tile: int
    scene: str
    offset: int = 0


# 68K ROM pointer entries. The tile is the start of the 24-pattern bank in the
# named capture. Scene changes can load the same bank at a different tile.
NPC_SOURCES = {
    "cayenne_innkeeper": SpriteSource(0x158ADE, 0x518, "Cayenne inn"),
    "cayenne_host": SpriteSource(0x158AE2, 0x518, "Cayenne tavern"),
    "cayenne_guest": SpriteSource(0x15F6D2, 0x530, "Cayenne inn guest and tavern patron"),
    "sakai_innkeeper": SpriteSource(0x15A5FC, 0x518, "Sakai inn"),
    "sakai_shipwright": SpriteSource(0x15A600, 0x518, "Sakai shipyard"),
    "nagasaki_clerk": SpriteSource(0x15A5F8, 0x518, "Nagasaki market and port office"),
    "barcelona_host": SpriteSource(0x157D26, 0x518, "Barcelona tavern bartender"),
    "barcelona_server": SpriteSource(0x15E260, 0x530, "Barcelona tavern server"),
    "istanbul_officer": SpriteSource(0x15943C, 0x518, "Istanbul harbor officer"),
    "gulf_innkeeper": SpriteSource(0x159440, 0x518, "Innkeeper at Basra and Istanbul"),
    "basra_lodger": SpriteSource(0x15F6D6, 0x530, "Basra inn guest"),
    "istanbul_lodger": SpriteSource(0x15F6C6, 0x530, "Istanbul inn guest"),
    "istanbul_server": SpriteSource(0x1617DE, 0x530, "Istanbul tavern server"),
    "basra_host": SpriteSource(0x159444, 0x518, "Basra tavern bartender"),
    "basra_patron": SpriteSource(0x15F6CA, 0x548, "Basra tavern patron"),
    "safa": SpriteSource(0x162840, 0x7E8, "Safa meets Joao at the Basra tavern"),
    "rocco": SpriteSource(0x161F3E, 0x518, "Joao opening outside the Ferrero estate"),
    "lucia": SpriteSource(0x161F4E, 0x530, "Joao opening at the Lisbon tavern, left of Carlota"),
    "leon": SpriteSource(0x160F78, 0x530, "Duke Leon in the Ferrero estate audience room"),
    "carlota": SpriteSource(0x160F80, 0x518, "Joao opening at the Lisbon tavern counter"),
    "enrico": SpriteSource(0x161F42, 0x578, "Joao recruitment scene at the Lisbon church"),
    "king": SpriteSource(0x160644, 0x530, "Henry VIII during Otto's audience in London"),
    "matthew": SpriteSource(0x162838, 0x560, "Otto meets Matthew in the London port office"),
    "franco": SpriteSource(0x16282C, 0x560, "Catalina meets Franco at the Seville commander's residence"),
    "camillo": SpriteSource(0x1630E0, 0x560, "Pietro meets Camillo at the Genoa tavern"),
    "staten": SpriteSource(0x1630E4, 0x560, "Mercator introduces Staten to Ernst in Amsterdam"),
    "salim": SpriteSource(0x16283C, 0x560, "Ali meets Salim at the Istanbul shipyard"),
    "proprietor": SpriteSource(0x1578B6, 0x518, "London tavern proprietor during Otto's opening"),
    "guard": SpriteSource(0x15ECB0, 0x518, "Lisbon palace guard who greets Joao"),
    "sailor": SpriteSource(0x15F6CE, 0x548, "Sailor speaking in Catalina's Seville tavern scene"),
    "merchant": SpriteSource(0x158188, 0x518, "Seville trading post proprietor"),
    "townsfolk": SpriteSource(0x157D1E, 0x518, "Green-capped pedestrian in Lisbon"),
    "marco": SpriteSource(0x160236, 0x518, "Ferrero estate entrance steward who greets Joao"),
    "mercator": SpriteSource(0x1617CE, 0x530, "Mercator during Ernst's opening audience"),
    "ezequiel": SpriteSource(0x162834, 0x530, "Commander Ezequiel during Catalina's Seville audience"),
    "gilbert": SpriteSource(0x160F8C, 0x560, "Lord Gilbert during Otto's London palace audience"),
}

LEGACY_PREFIXES = {
    **{actor: actor for actor in CAPTAIN_SCENES},
    "guard": "npc_guard",
    "sailor": "npc_sailor",
    "merchant": "npc_merchant",
    "townsfolk": "npc_town",
}


def read_palette(rom: bytes) -> list[tuple[int, int, int, int]]:
    """Expand MD CRAM words from RGB333 to full-range RGB888."""
    colors = []
    levels = tuple(round(level * 255 / 7) for level in range(8))
    for index, word in enumerate(unpack_from(">16H", rom, PALETTE_ADDRESS)):
        red, green, blue = (levels[(word >> shift) & 7] for shift in (1, 5, 9))
        colors.append((red, green, blue, 255 if index else 0))
    return colors


def render_frame(bank: bytes, frame: int, flip: bool, palette: list[tuple[int, int, int, int]]) -> Image.Image:
    image = Image.new("RGBA", (FRAME_SIZE, FRAME_SIZE))
    pixels = image.load()
    for y in range(FRAME_SIZE):
        for x in range(FRAME_SIZE):
            # VDP sprites store their 8x8 patterns column first, high nibble first.
            tile = (x // 8) * 2 + y // 8
            address = frame * FRAME_BYTES + tile * 32 + (y % 8) * 4 + (x % 8) // 2
            pair = bank[address]
            index = (pair & 0x0F) if x % 2 else (pair >> 4)
            pixels[x, y] = palette[index]
    return image.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if flip else image


def sprite_sheet(bank: bytes, palette: list[tuple[int, int, int, int]]) -> Image.Image:
    sheet = Image.new("RGBA", (2 * FRAME_SIZE, len(DIRS) * FRAME_SIZE))
    for row, (first_frame, flip) in enumerate(POSES):
        for column in range(2):
            frame = render_frame(bank, first_frame + column, flip, palette)
            sheet.paste(frame, (column * FRAME_SIZE, row * FRAME_SIZE))
    return sheet


def sheet_frame(sheet: Image.Image, row: int, column: int) -> Image.Image:
    x, y = column * FRAME_SIZE, row * FRAME_SIZE
    return sheet.crop((x, y, x + FRAME_SIZE, y + FRAME_SIZE))


def assemble(rom: bytes) -> tuple[dict[str, Image.Image], dict[str, dict]]:
    palette = read_palette(rom)
    captains = {
        actor: SpriteSource(CAPTAIN_POINTER, CAPTAIN_TILE, scene, CAPTAIN_ROM_ORDER.index(actor) * ACTOR_BYTES)
        for actor, scene in CAPTAIN_SCENES.items()
    }
    sources = captains | NPC_SOURCES
    sheets, entries = {}, {}
    blocks = {}
    for actor, source in sources.items():
        address, = unpack_from(">I", rom, source.pointer)
        if address not in blocks:
            block = decode(rom, address)
            expected = ACTOR_BYTES * len(captains) if source.pointer == CAPTAIN_POINTER else ACTOR_BYTES
            if len(block) != expected:
                raise ValueError(f"Invalid MD sprite block at ROM ${address:06X} for {actor}")
            blocks[address] = block
        bank = blocks[address][source.offset:source.offset + ACTOR_BYTES]
        sheets[actor] = sprite_sheet(bank, palette)
        entry = {
            "sheet": f"res://art/actors/{actor}_sheet.png",
            "frame_w": FRAME_SIZE,
            "frame_h": FRAME_SIZE,
            "dirs": list(DIRS),
            "idle_col": 0,
            "walk_cols": [0, 1],
            "fps": WALK_FPS,
            "source": {
                "rom_pointer": f"0x{source.pointer:06X}",
                "rom_lz_block": f"0x{address:06X}",
                "decoded_offset": f"0x{source.offset:04X}",
                "capture_scene": source.scene,
                "vram_tile": f"0x{source.vram_tile:03X}",
            },
        }
        if actor in LEGACY_PREFIXES:
            entry["legacy_prefix"] = LEGACY_PREFIXES[actor]
        entries[actor] = entry
    return sheets, entries


def validate_frames(sheets: dict[str, Image.Image]) -> None:
    total = 0
    for actor, sheet in sheets.items():
        for row, direction in enumerate(DIRS):
            idle = sheet_frame(sheet, row, 0)
            step = sheet_frame(sheet, row, 1)
            alpha = idle.getchannel("A").tobytes()
            step_alpha = step.getchannel("A").tobytes()
            if any(255 not in mask or 0 not in mask for mask in (alpha, step_alpha)):
                raise ValueError(f"{actor}/{direction} must have opaque art and a transparent background")
            luma = idle.convert("L").tobytes()
            # BT.601 luma on the entire cell, including zero-valued clear pixels.
            bright = sum(value >= 40 and opacity > 0 for value, opacity in zip(luma, alpha))
            average = sum(luma) / len(luma)
            idle_bytes, step_bytes = idle.tobytes(), step.tobytes()
            different = sum(
                idle_bytes[index:index + 4] != step_bytes[index:index + 4]
                for index in range(0, len(idle_bytes), 4)
            )
            if not different:
                raise ValueError(f"{actor}/{direction} contains duplicate walking frames")
            if actor in LEGACY_PREFIXES and (bright < 20 or average < 40):
                raise ValueError(f"{actor}/{direction} is too dark ({bright=}, {average=:.2f})")
            if actor in LEGACY_PREFIXES:
                print(f"{actor:12} {direction:5} bright_pixels={bright:3d} avg_luma={average:5.2f} frame_diff={different:3d}")
            total += 1
    print(f"Validated {total} directional frame pairs across {len(sheets)} actors.")


def draw_preview(sheets: dict[str, Image.Image]) -> Image.Image:
    scale = 4
    enlarged = FRAME_SIZE * scale
    columns = 6
    margin = 18
    card_w, card_h = 185, 302
    sections = (("Captains", list(CAPTAIN_SCENES)), ("Story and town NPCs", list(NPC_SOURCES)))
    heading_h = 34
    rows = sum((len(actors) + columns - 1) // columns for _, actors in sections)
    image = Image.new("RGB", (2 * margin + columns * card_w, 80 + rows * card_h + len(sections) * heading_h), "#efe2be")
    draw = ImageDraw.Draw(image)
    title_font = ImageFont.load_default(size=25)
    name_font = ImageFont.load_default(size=17)
    label_font = ImageFont.load_default(size=13)
    ink = "#30251d"
    rule = "#c4b286"
    draw.text((margin, 10), "R1-A   MD Japanese ROM actor sprites", fill=ink, font=title_font)
    draw.text((margin, 43), "16 x 16 px   |   4x nearest-neighbor   |   Idle and walking pose", fill=ink, font=label_font)
    top = 69
    for heading, actors in sections:
        draw.text((margin, top), heading, fill=ink, font=name_font)
        top += heading_h
        for index, actor in enumerate(actors):
            card_y = top + (index // columns) * card_h
            card_x = margin + (index % columns) * card_w
            draw.line((card_x, card_y, card_x + card_w - 9, card_y), fill=rule)
            draw.text((card_x, card_y + 3), actor, fill=ink, font=name_font)
            for col, label in enumerate(("idle", "step")):
                draw.text((card_x + 46 + col * enlarged, card_y + 25), label, fill=ink, font=label_font)
            for row, direction in enumerate(DIRS):
                y = card_y + 40 + row * enlarged
                draw.text((card_x, y + 25), direction, fill=ink, font=label_font)
                for col in range(2):
                    sprite = sheet_frame(sheets[actor], row, col).resize((enlarged, enlarged), Image.Resampling.NEAREST)
                    image.paste(sprite, (card_x + 38 + col * enlarged, y), sprite)
        top += ((len(actors) + columns - 1) // columns) * card_h
    return image


def verify_png(path: Path, expected: Image.Image) -> None:
    with Image.open(path) as actual:
        if actual.format != "PNG" or actual.mode != expected.mode or actual.size != expected.size:
            raise ValueError(f"Unexpected format or dimensions in {path}")
        if actual.tobytes() != expected.tobytes():
            raise ValueError(f"Decoded pixels differ from expected output in {path}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=ROM_PATH, help="Path to the Japanese ROM with CRC32 E040F0DA")
    parser.add_argument("--verify-only", action="store_true", help="Verify the generated files without writing them")
    args = parser.parse_args()

    rom = args.rom.read_bytes()
    checksum = crc32(rom)
    if checksum != ROM_CRC:
        raise SystemExit(f"Japanese ROM CRC32 must be {ROM_CRC:08X}, got {checksum:08X}")

    sheets, entries = assemble(rom)
    validate_frames(sheets)
    manifest = {
        "version": 1,
        "source": {
            "rom": ROM_PATH.name,
            "crc32": f"{ROM_CRC:08X}",
            "decompressor": "ROM routine 0x003C5E",
            "palette_rom": f"0x{PALETTE_ADDRESS:06X}",
            "palette_line": 0,
            "palette_encoding": "MD CRAM RGB333 expanded to full-range RGB888, index 0 transparent",
            "layout": "Two 2x2-pattern poses per stored direction in up/right/down order. SAT bit 11 flips right to left.",
            "verification": "JP opening and town scenes checked in Genesis Plus GX 1.7.6 using VRAM, CRAM and linked SAT entries.",
            "timing": {"ntsc_hz": NTSC_HZ, "vblanks_per_walk_frame": VBLANKS_PER_WALK_FRAME},
        },
        "actors": entries,
    }
    images = {ACTOR_DIR / f"{actor}_sheet.png": sheet for actor, sheet in sheets.items()}
    for actor, prefix in LEGACY_PREFIXES.items():
        for row, direction in enumerate(DIRS):
            images[ACTOR_DIR / f"{prefix}_{direction}.png"] = sheet_frame(sheets[actor], row, 0)
    images[PREVIEW_PATH] = draw_preview(sheets)

    if not args.verify_only:
        for path, image in images.items():
            image.save(path)
        MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    for path, expected in images.items():
        verify_png(path, expected)
    if json.loads(MANIFEST_PATH.read_text(encoding="utf-8")) != manifest:
        raise ValueError(f"Manifest differs from extracted actors in {MANIFEST_PATH}")
    print(f"Verified {len(images)} PNGs and {MANIFEST_PATH}")
    print(f"Preview {PREVIEW_PATH}")


if __name__ == "__main__":
    main()
