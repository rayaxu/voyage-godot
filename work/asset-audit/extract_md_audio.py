#!/usr/bin/env python3
"""Audit and capture sound from the Japanese Mega Drive ROM in Genesis Plus GX.

Run without flags to trace Lucia and the inn in the original game. --list prints
the ROM sound tables. --render-original captures the catalogue through libretro
and encodes music tracks with FFmpeg's libvorbis encoder. --check recaptures and
compares the outputs. The local ROM and its saved games are read-only inputs.
"""

from __future__ import annotations

import argparse
from array import array
from contextlib import closing
import ctypes
from dataclasses import dataclass
from io import BytesIO
from itertools import groupby
import json
from math import ceil, sqrt
from pathlib import Path
from struct import unpack_from
import subprocess
import sys
from tempfile import TemporaryDirectory
import wave
from zlib import crc32

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "voyage-catalog"
DEFAULT_ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
REF_SLEEP = Path("F:/dsh/tools/ref-koukai2/web/bgm/gaiden/gd_inn_sleep.wav")
SOURCE = "md-ym2612-rom"
ZRAM = 0x10010                  # Z80 RAM in the Genesis Plus GX savestate
MUSIC_TABLE = 0x1F0000          # 26 big-endian score pointers, then a null
MUSIC_NAMES = 0x1F006C
SFX_TABLE = 0x1FA172            # 11 big-endian effect sequence pointers, then a null
SFX_PATCH_IDS = 0x08F812        # Three patch indices per effect, FF = unused
SFX_PATCH_TABLE = 0x1FA132
MUSIC_CHANNELS = 0x0E84         # Five Z80 channel records, current cursor at +2
MUSIC_CHANNEL_SIZE = 0x2C
REQUEST = 0x8001                # 68000 work RAM, byte lane swapped by the core
POST_DRIVER_INIT = 0x396
ROM_PADDING = 0x1FFF00
CHANNELS = 2
SAMPLE_WIDTH = 2
FRAME_BYTES = CHANNELS * SAMPLE_WIDTH
PEAK = 23197                   # -3 dBFS in signed 16-bit PCM
NTSC_HZ = 59.9227434


@dataclass(frozen=True)
class Cue:
    id: str
    index: int
    use: str
    note: str
    table: int = SFX_TABLE
    loop: bool = False
    excerpt_seconds: float | None = None

    @property
    def entry(self) -> int:
        return self.table + 4 * self.index

    def address(self, rom: bytes) -> int:
        return unpack_from(">I", rom, self.entry)[0]


CUES = (
    Cue("duel_hit", 0x04, "单挑命中", "Duel damage branch at 0x024DFC."),
    Cue("duel_evade", 0x05, "单挑未命中", "Zero-damage branch at 0x024E00."),
    Cue("cannon", 0x02, "海战开炮", "Naval gunfire at 0x01BAD8, 0x01BF52 and 0x01C174."),
    Cue("land", 0x00, "上陆探索", "Shore discovery cue at 0x054B24 and 0x054BA6."),
    Cue("sea_event", 0x06, "海上事件", "Generic lookout report at 0x051822. Domingo's reveal at 0x0DDD09 "
        "continues João's sea score (0x04) without an effect dispatch."),
    Cue("sea_alert", 0x06, "海上警戒", "General sea warning in the crew lookout report at 0x051822."),
    Cue("storm", 0x18, "暴风雨", "Opening phrase of d2ara, the storm warning score at 0x0264C6.",
        MUSIC_TABLE, excerpt_seconds=2.45),
    Cue("battle_loop", 0x10, "海战循环", "One native repeat of d2war, started by naval combat at 0x020CC2.",
        MUSIC_TABLE, loop=True),
    Cue("inn_sleep", 0x16, "旅馆过夜", "One-shot d2stay during the Lisbon inn blackout, using the measured "
        "339-VBlank scene window.", MUSIC_TABLE, excerpt_seconds=339 / NTSC_HZ),
    Cue("ui_confirm", 0x07, "菜单确认", "C-button confirmation and dialogue advance."),
    Cue("ui_cancel", 0x08, "菜单取消", "B-button cancellation."),
    Cue("coin", 0x01, "获得金币", "Award cue after the 1,000-gold award in João's opening, at script PC 0x0DD6B8."),
)
SCENE_TRACKS = (
    Cue("lucia_song", 0x19, "露西亚演唱", "One-shot d2lut4 during the tavern performance, using the measured "
        "358-VBlank scene window.", MUSIC_TABLE, excerpt_seconds=358 / NTSC_HZ),
    Cue("tavern", 0x13, "酒馆背景音乐", "One native repeat of d2bar, the ordinary tavern score.",
        MUSIC_TABLE, loop=True),
)


@dataclass(frozen=True)
class Frame:
    number: int
    song_pointer: int
    command: int
    song_flags: int
    black: bool
    rms: float

    @classmethod
    def read(cls, number: int, state: bytes, rms: float) -> Frame:
        from extract_md_rooms import CRAM_OFFSET, VSRAM_OFFSET

        return cls(
            number,
            int.from_bytes(state[ZRAM + 10:ZRAM + 13], "big"),
            state[ZRAM + 8],
            state[ZRAM + 14],
            not any(state[CRAM_OFFSET:VSRAM_OFFSET]),
            rms,
        )


class PcmMeter:
    enabled = False
    rms = 0.0

    def callback(self, buffer: int, count: int) -> int:
        if self.enabled and count:
            samples = (ctypes.c_int16 * (count * 2)).from_address(buffer)
            self.rms = sqrt(sum(sample * sample for sample in samples) / len(samples))
        return count


def report_cue(frames: list[Frame], rom: bytes, index: int, fps: float, label: str) -> None:
    address = MUSIC_TABLE + index * 4
    pointer = int.from_bytes(rom[address:address + 4], "big")
    command = next(frame for frame in frames if frame.song_pointer == pointer and frame.command == 1)
    active = [frame for frame in frames if frame.song_pointer == pointer and frame.song_flags == 1]
    first, last = active[0], active[-1]
    duration = (last.number - first.number + 1) / fps
    peak = max(frame.rms for frame in active)
    print(
        f"{label}: table index 0x{index:02X}, ROM 0x{pointer:06X}, "
        f"play command on frame {command.number}, one-shot frames {first.number}..{last.number} "
        f"({duration:.3f} s), peak frame RMS {peak:.0f}, black at start={first.black}"
    )


def report_sat(label: str, frames: list) -> None:
    print(f"{label}: {frames[0].number}..{frames[-1].number} ({len(frames)} VBlanks)")
    for slot in sorted(set().union(*(frame.sprites for frame in frames))):
        sprites = [frame.sprites[slot] for frame in frames if slot in frame.sprites]
        tiles = [(f"0x{tile:03X}", len(list(run))) for tile, run in
                 groupby(sprite[2] & 0x7FF for sprite in sprites)]
        bank_revisions = len({sprite[3] for sprite in sprites})
        print(f"  SAT {slot}: {len(set(sprite[:2] for sprite in sprites))} positions, "
              f"{bank_revisions} VRAM bank revision(s), {tiles}")


def audit(rom_path: Path, reference: Path) -> None:
    from extract_md_choreography import Replay, Sources
    from extract_md_rooms import BUILDING, CLOCK, INSIDE, RomPlayer, require

    source = Sources(rom_path)
    catalog = json.loads((CATALOG / "data/md_choreography.json").read_text(encoding="utf-8"))
    fps = catalog["source"]["ntsc_hz"]
    journey = catalog["replays"]["joao"]
    print(f'Genesis Plus GX, JP CRC32 {catalog["source"]["rom_crc32"]}, {fps:.7f} Hz')
    inputs = {frame: keys for start, end, *keys in journey["inputs"] for frame in range(start, end)}
    windows = {
        "Tavern walk": 3964, "Tavern dialogue": 4068, "Tavern after song": 4828,
        "Manor walk": 7860, "Manor dialogue": 8008, "Rocco dialogue": 11058,
    }
    sat = {label: [] for label in windows}
    performance = []
    overnight = []
    with closing(RomPlayer(rom_path, source.rom)) as player:
        replay = Replay(player, source, "joao")
        meter = PcmMeter()
        player.set_callback("retro_set_audio_sample_batch", ctypes.c_size_t,
                            [ctypes.c_void_p, ctypes.c_size_t], meter.callback)
        for frame in range(1, journey["last_frame"] + 1):
            meter.enabled = 4350 <= frame <= 4840
            player.run(1, *inputs.get(frame, ()))
            if meter.enabled:
                performance.append(Frame.read(frame, player.checkpoint(), meter.rms))
            for label, first in windows.items():
                if first <= frame < first + 60:
                    sat[label].append(replay.record())

        replay.enter(4, "lllllllluuullllllll")
        player.run(160)
        for _ in range(6):
            replay.press("up", 8, 25)
        for button, settle in (("md_c", 65), ("down", 31), ("md_c", 31), ("md_c", 60)):
            replay.press(button, 8, settle)
        require(replay.word(BUILDING) == 4 and replay.word(INSIDE) == 1, "Expected the Lisbon inn")
        meter.enabled = True
        for frame in range(1, 701):
            player.run(1, *(("md_c",) if frame <= 8 else ()))
            overnight.append(Frame.read(player.frames, player.checkpoint(), meter.rms))
        hour = ctypes.c_uint8.from_address(player.ram + CLOCK).value
        require(replay.word(INSIDE) == 0 and hour == 16, "Expected to wake outside at 08:00")

    for label, frames in sat.items():
        report_sat(label, frames)
    report_cue(performance, source.rom, 0x19, fps, "Lucia")
    report_cue(overnight, source.rom, 0x16, fps, "Inn")
    black = [frame.number for frame in overnight if frame.black]
    print(f"Inn: black frames {black[0]}..{black[-1]}, wake clock 08:00")
    if reference.is_file():
        with wave.open(str(reference), "rb") as wav:
            print(f"{reference.name}: {wav.getnframes() / wav.getframerate():.3f} s")


def hex_address(value: int) -> str:
    return f"0x{value:06X}"


def list_sounds(rom: bytes) -> None:
    for table, count in ((MUSIC_TABLE, 0x1A), (SFX_TABLE, 0x0B)):
        pointers = unpack_from(f">{count + 1}I", rom, table)
        if not all(0 < pointer < len(rom) for pointer in pointers[:-1]) or pointers[-1] != 0:
            raise ValueError(f"Invalid sound table at {hex_address(table)}")
        label = "Score: Z80 $00 load/start, $03 mode" if table == MUSIC_TABLE else "SFX: Z80 $04 patches, $05 play"
        print(f"{label}, table {hex_address(table)}")
        for index, pointer in enumerate(pointers[:-1]):
            if table == MUSIC_TABLE:
                name_pointer, = unpack_from(">I", rom, MUSIC_NAMES + 4 * index)
                details = rom[name_pointer:rom.index(0, name_pointer)].decode("ascii")
            else:
                patches = rom[SFX_PATCH_IDS + index * 3:SFX_PATCH_IDS + index * 3 + 3]
                voices = []
                for channel, patch in enumerate(patches):
                    if patch != 0xFF:
                        base = SFX_PATCH_TABLE - (4 if channel == 2 else 0)
                        voice, = unpack_from(">I", rom, base + 4 * patch)
                        voices.append(f"{patch:02X}@{hex_address(voice)}")
                details = "patches " + ", ".join(voices)
            print(f"  0x{index:02X}  {hex_address(table + index * 4)} -> {hex_address(pointer)}  {details}")


class AVInfo(ctypes.Structure):
    _fields_ = [
        ("base_width", ctypes.c_uint), ("base_height", ctypes.c_uint),
        ("max_width", ctypes.c_uint), ("max_height", ctypes.c_uint), ("aspect_ratio", ctypes.c_float),
        ("fps", ctypes.c_double), ("sample_rate", ctypes.c_double),
    ]


class PcmCapture:
    def __init__(self) -> None:
        self.data = bytearray()

    def callback(self, buffer: int, count: int) -> int:
        self.data.extend(ctypes.string_at(buffer, count * FRAME_BYTES))
        return count


def driver_rom(rom: bytes) -> bytes:
    # Boot the real YM2612/PSG and Z80 driver. At the jump to the game main,
    # poll a work RAM byte instead, so the title and other game audio never start.
    # Use the original 68000 wrappers with their normal stack arguments.
    stub = bytes.fromhex(
        "46fc2700"                              # move.w #$2700,sr
        "7000 103900ff8001 67f6 423900ff8001"    # wait: read/clear request byte
        "0c000080 640e"                          # scores have bit 7 set
        "5300 2f00 4eb90000862c 588f 60dc"       # FX: subtract 1, call $862c, wait
        "2f00 0200001f 2f00 4eb9000085c6 588f"  # score: keep mode bit, call $85c6
        "201f 08000006 66c4"                     # if bit 6 is set, keep native looping
        "42a7 4eb9000084dc 588f 60b8"            # else $84dc(0) selects one-shot mode
    )
    patched = bytearray(rom)
    if rom[POST_DRIVER_INIT:POST_DRIVER_INIT + 8] != bytes.fromhex("207c0001396a 4ed0"):
        raise ValueError("Unexpected startup code after Z80 driver upload")
    if rom[ROM_PADDING:ROM_PADDING + len(stub)] != b"\xff" * len(stub):
        raise ValueError("Capture bootstrap would overwrite cartridge data")
    patched[POST_DRIVER_INIT:POST_DRIVER_INIT + 8] = bytes.fromhex("4ef9001fff00 4e71")
    patched[ROM_PADDING:ROM_PADDING + len(stub)] = stub
    return bytes(patched)


def verify_dispatch(rom: bytes, cue: Cue, state: bytes) -> None:
    if cue.table == MUSIC_TABLE:
        pointer = int.from_bytes(state[ZRAM + 10:ZRAM + 13], "big")
        if pointer != cue.address(rom) or not state[ZRAM + 14] & 1:
            raise RuntimeError(f"{cue.id}: unexpected score pointer or idle Z80 music channel")
        return
    patch_bytes = rom[SFX_PATCH_IDS + cue.index * 3:SFX_PATCH_IDS + cue.index * 3 + 3]
    mask = sum(4 >> channel for channel, patch in enumerate(patch_bytes) if patch != 0xFF)
    phrase = cue.address(rom)
    if state[ZRAM + 7:ZRAM + 9] != bytes([5, mask]) or state[ZRAM + 0xB0:ZRAM + 0xB3] != rom[phrase:phrase + 3]:
        raise RuntimeError(f"{cue.id}: Z80 did not receive the expected effect")


def capture_loop(player, capture: PcmCapture, cue: Cue, fps: float, sample_rate: int) -> array:
    # The five sequence cursors repeat when the score wraps. Retain one full
    # repeat at the callback's rate.
    positions = {}
    previous = ()
    for frame in range(ceil(50 * fps)):
        offset = len(capture.data)
        player.run(1)
        state = player.checkpoint()
        cursors = tuple(unpack_from("<H", state, ZRAM + MUSIC_CHANNELS + channel * MUSIC_CHANNEL_SIZE + 2)[0]
                        for channel in range(5))
        if not cursors[0] or cursors == previous:
            continue
        previous = cursors
        if cursors in positions:
            first_frame, start = positions[cursors]
            if frame - first_frame > 30 * fps:
                pcm = array("h", capture.data[start:offset])
                # Blend the matching boundary across 3 ms to remove chip phase clicks.
                overlap = round(sample_rate * 0.003)
                after = array("h", capture.data[offset:offset + overlap * FRAME_BYTES])
                for i in range(len(after)):
                    weight = (i // CHANNELS) / overlap
                    pcm[i] = round(after[i] * (1 - weight) + pcm[i] * weight)
                return pcm
        else:
            positions[cursors] = (frame, offset)
    raise RuntimeError(f"{cue.id}: score did not return to its native loop point")


def trim_one_shot(pcm: array, sample_rate: int, excerpt: float | None) -> array:
    # Compare 5 ms RMS windows against -46 dB of the loudest window. Small edge
    # fades keep sample cuts quiet and preserve the body of each chip envelope.
    window = sample_rate // 200 * CHANNELS
    energies = [sum(value * value for value in pcm[i:i + window]) for i in range(0, len(pcm), window)]
    floor = max(energies) * 0.005 ** 2
    active = [i for i, energy in enumerate(energies) if energy > floor]
    if not active or (excerpt is None and active[-1] >= len(energies) - 2):
        raise RuntimeError("Capture is silent or its tail reached the recording limit")
    first = max(0, active[0] - 1) * window
    last = min(len(pcm), (active[-1] + 2) * window)
    if excerpt is not None:
        last = min(last, first + round(excerpt * sample_rate) * CHANNELS)
    cropped = pcm[first:last]
    fade_in = round(0.002 * sample_rate)
    fade_out = round((0.025 if excerpt is not None else 0.005) * sample_rate)
    for i in range(fade_in * CHANNELS):
        cropped[i] = round(cropped[i] * (i // CHANNELS) / fade_in)
    for i in range(fade_out * CHANNELS):
        cropped[-1 - i] = round(cropped[-1 - i] * (i // CHANNELS) / fade_out)
    return cropped


def wav_bytes(pcm: array, sample_rate: int) -> bytes:
    peak = max(map(abs, pcm))
    if not 0 < peak < 32767:
        raise RuntimeError(f"Capture is silent or clipped (peak {peak})")
    normalized = array("h", (round(value * PEAK / peak) for value in pcm))
    if sys.byteorder != "little":
        normalized.byteswap()
    wav = BytesIO()
    with wave.open(wav, "wb") as output:
        output.setparams((CHANNELS, SAMPLE_WIDTH, sample_rate, 0, "NONE", "not compressed"))
        output.writeframes(normalized.tobytes())
    return wav.getvalue()


def describe(rom: bytes, cue: Cue, filename: str, frames: int, sample_rate: int) -> dict:
    score = cue.table == MUSIC_TABLE
    metadata = {
        "file": filename, "source": SOURCE, "use": cue.use,
        "table": "music" if score else "sfx", "table_address": hex_address(cue.table),
        "table_index": f"0x{cue.index:02X}", "table_entry": hex_address(cue.entry),
        "sound_id": f"0x{cue.index:02X}", "z80_command": "0x00" if score else "0x05",
        "rom_address": hex_address(cue.address(rom)),
        "voice": hex_address(cue.address(rom)),
        "pcm_frames": frames, "duration": round(frames / sample_rate, 6), "note": cue.note,
    }
    if cue.loop:
        metadata["loop"] = True
    if score:
        metadata["z80_mode_command"] = "0x03"
        metadata["z80_mode"] = "0x01" if cue.loop else "0x00"
    else:
        metadata["z80_patch_command"] = "0x04"
    return metadata


def render_original(rom: bytes, check: bool) -> None:
    from extract_md_rooms import CORE, RomPlayer

    patched = driver_rom(rom)
    outputs = {}
    catalogue = {
        "source": SOURCE, "rom_crc32": f"{crc32(rom):08X}", "core": CORE.name,
        "base": "res://music/sfx/", "effects": {}, "scene_tracks": {},
    }
    with TemporaryDirectory(prefix="voyage-md-audio-") as folder:
        # This DLL loads the cartridge from info.path. Only the temporary copy
        # gets the bootstrap. The ROM's driver code, voices and scores are intact.
        cart = Path(folder) / "capture.md"
        cart.write_bytes(patched)
        with closing(RomPlayer(cart, patched)) as player:
            av = AVInfo()
            player.lib.retro_get_system_av_info(ctypes.byref(av))
            sample_rate = round(av.sample_rate)
            catalogue["sample_rate_hz"] = sample_rate
            capture = PcmCapture()
            player.set_callback("retro_set_audio_sample_batch", ctypes.c_size_t,
                                [ctypes.c_void_p, ctypes.c_size_t], capture.callback)
            player.run(60)
            idle = player.checkpoint()
            for cue in (*CUES, *SCENE_TRACKS):
                player.rewind(idle)
                player.run(40)  # Flush the core's resampler after unserialize.
                capture.data.clear()
                player.run(2)
                if not capture.data or any(capture.data):
                    raise RuntimeError("Expected zero PCM from the idle driver before capture")
                capture.data.clear()
                request = cue.index + 1 if cue.table == SFX_TABLE else 0x80 | cue.index
                if cue.loop:
                    request |= 0x40
                ctypes.c_uint8.from_address(player.ram + (REQUEST ^ 1)).value = request
                if cue.loop:
                    pcm = capture_loop(player, capture, cue, av.fps, sample_rate)
                    verify_dispatch(rom, cue, player.checkpoint())
                else:
                    player.run(12)
                    verify_dispatch(rom, cue, player.checkpoint())
                    seconds = cue.excerpt_seconds + 0.25 if cue.excerpt_seconds is not None else 10
                    player.run(ceil(seconds * av.fps) - 12)
                    pcm = trim_one_shot(array("h", capture.data), sample_rate, cue.excerpt_seconds)
                wav = wav_bytes(pcm, sample_rate)
                if cue in SCENE_TRACKS:
                    filename = f"{cue.id}.ogg"
                    output = subprocess.run(
                        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "wav", "-i", "pipe:0",
                         "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "5",
                         "-f", "ogg", "pipe:1"], input=wav, check=True, stdout=subprocess.PIPE,
                    ).stdout
                    path = CATALOG / "music" / filename
                    section = "scene_tracks"
                else:
                    filename = f"{cue.id}.wav"
                    output = wav
                    path = CATALOG / "music" / "sfx" / filename
                    section = "effects"
                entry = describe(rom, cue, filename, len(pcm) // CHANNELS, sample_rate)
                catalogue[section][cue.id] = entry
                outputs[path] = output
                print(f"{cue.id:12} {entry['table']:5} {entry['table_index']} {entry['rom_address']} "
                      f"Z80 {entry['z80_command']} {entry['duration']:.3f} s")

    outputs[CATALOG / "data/sfx.json"] = (json.dumps(catalogue, ensure_ascii=False, indent="\t") + "\n").encode("utf-8")
    if check:
        mismatches = [path.relative_to(ROOT) for path, data in outputs.items() if not path.is_file() or path.read_bytes() != data]
        if mismatches:
            raise RuntimeError(f"Capture differs from the catalogue: {', '.join(map(str, mismatches))}")
    else:
        for path, data in outputs.items():
            path.write_bytes(data)


def main() -> None:
    from extract_md_rooms import ROM_CRC32

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--reference", type=Path, default=REF_SLEEP)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--list", action="store_true")
    mode.add_argument("--render-original", action="store_true")
    mode.add_argument("--check", action="store_true")
    args = parser.parse_args()
    rom = args.rom.read_bytes()
    if crc32(rom) != ROM_CRC32:
        parser.error(f"expected the Japanese MD ROM (CRC32 {ROM_CRC32:08X})")
    if args.list:
        list_sounds(rom)
    elif args.render_original or args.check:
        render_original(rom, args.check)
    else:
        audit(args.rom, args.reference)


if __name__ == "__main__":
    main()
