#!/usr/bin/env python3
"""Audit two scene cues in the JP MD ROM, or render the game's original cues.

Run without flags to replay the JP ROM in Genesis Plus GX and report SAT timing,
sound driver events and PCM levels. Audio samples stay inside the libretro
callback. --render-original synthesizes the assets from the score in this file.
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
from math import exp, pi, sin, sqrt
from pathlib import Path
import subprocess
import sys
import wave

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
CATALOG = ROOT / "voyage-catalog"
DEFAULT_ROM = ROOT / "work" / "rom-local" / "Daikoukai Jidai II (Japan).md"
REF_SLEEP = Path("F:/dsh/tools/ref-koukai2/web/bgm/gaiden/gd_inn_sleep.wav")
RATE = 24000
LUCIA_SECONDS = 5.97
SLEEP_SECONDS = 5.66
ZRAM = 0x10010
MUSIC_TABLE = 0x1F0000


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


def render_score(seconds: float, notes: list[tuple[float, int, float, float]], soft: bool) -> bytes:
    mix = [0.0] * round(seconds * RATE)
    for start, pitch, length, strength in notes:
        offset = round(start * RATE)
        fundamental = 440.0 * 2.0 ** ((pitch - 69) / 12.0)
        for sample in range(min(round(length * RATE), len(mix) - offset)):
            t = sample / RATE
            phase = 2.0 * pi * fundamental * t
            attack = min(1.0, t / (0.020 if soft else 0.009))
            release = min(1.0, (length - t) / 0.11)
            envelope = attack * release * exp(-t * (2.3 if soft else 3.6))
            index = (0.44 if soft else 1.35) * exp(-t * 5.0)
            tone = sin(phase + index * sin(phase * (2.01 if soft else 2.0)))
            mix[offset + sample] += strength * envelope * tone

    peak = max(map(abs, mix))
    pcm = array("h", (round(value * 18400 / peak) for value in mix))
    if sys.byteorder != "little":
        pcm.byteswap()
    wav = BytesIO()
    with wave.open(wav, "wb") as output:
        output.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(pcm.tobytes())
    return wav.getvalue()


def render_original() -> None:
    performance = [
        (0.00, 55, 0.90, .32), (0.00, 71, 0.47, .70), (0.35, 74, 0.42, .61),
        (0.71, 76, 0.72, .75), (1.06, 62, 0.83, .31), (1.41, 72, 0.51, .62),
        (1.76, 71, 0.46, .59), (2.12, 69, 0.67, .68), (2.12, 52, 0.92, .35),
        (2.65, 67, 0.46, .64), (2.99, 71, 0.68, .74), (3.18, 57, 0.94, .30),
        (3.53, 74, 0.56, .64), (3.88, 76, 0.39, .62), (4.14, 78, 0.61, .67),
        (4.59, 74, 0.54, .72), (4.59, 55, 1.37, .35), (4.94, 69, 0.50, .56),
        (5.28, 67, 0.69, .75), (5.28, 62, 0.69, .28),
    ]
    overnight = [
        (0.00, 57, 1.60, .33), (0.16, 69, 1.00, .60), (0.56, 76, 1.19, .66),
        (1.02, 73, 1.27, .56), (1.48, 64, 1.56, .32), (1.64, 71, 1.17, .60),
        (2.20, 69, 1.35, .68), (2.76, 66, 1.46, .44), (3.05, 54, 1.60, .26),
        (3.30, 68, 1.58, .60), (3.87, 64, 1.42, .45), (4.31, 69, 1.35, .59),
        (4.42, 57, 1.24, .33), (4.68, 73, 0.98, .40),
    ]
    music = CATALOG / "music"
    subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "wav",
         "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "5", str(music / "lucia_song.ogg")],
        input=render_score(LUCIA_SECONDS, performance, soft=False), check=True,
    )
    (music / "sfx/inn_sleep.wav").write_bytes(render_score(SLEEP_SECONDS, overnight, soft=True))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rom", type=Path, default=DEFAULT_ROM)
    parser.add_argument("--reference", type=Path, default=REF_SLEEP)
    parser.add_argument("--render-original", action="store_true")
    args = parser.parse_args()
    if args.render_original:
        render_original()
    else:
        audit(args.rom, args.reference)


if __name__ == "__main__":
    main()
