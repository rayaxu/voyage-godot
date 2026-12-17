"""Export Joao's MD JP log pages, four actor tracks and the post-battle ocean.
Run beside opening_compare.py with verified .state snapshots of the first
log page, victory dialogue and output folder, in that order.
"""
from contextlib import closing
import hashlib
import json
from pathlib import Path
from struct import unpack_from
import sys
import zlib
from PIL import Image
import opening_compare as oc
from extract_md_rooms import VDPFrame


def verified(path):
    state = path.read_bytes()
    assert hashlib.sha256(state).hexdigest() == path.with_suffix(".sha256").read_text().strip()
    return state


def sprite(v, s):
    assert s.width == s.height == 16
    rb = (0, 32, 65, 98, 139, 172, 205, 238)
    green = (0, 32, 68, 101, 137, 170, 206, 238)
    base = (s.attributes >> 9) & 48
    colors = [(rb[w & 7], green[(w >> 3) & 7], rb[(w >> 6) & 7], 255 if j else 0)
              for j, w in enumerate(unpack_from("<16H", v.cram, base * 2))]
    im = Image.new("RGBA", (16, 16))
    for tile in range(4):
        words = unpack_from("<16H", v.vram, 32 * ((s.attributes & 2047) + tile))
        for j, word in enumerate(words):
            for k in range(4):
                im.putpixel((tile // 2 * 8 + j % 2 * 4 + k, tile % 2 * 8 + j // 2),
                            colors[(word >> (12 - k * 4)) & 15])
    if s.attributes & 0x800:
        im = im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    if s.attributes & 0x1000:
        im = im.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    return im


def extract(log, victory, out):
    raw = oc.DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw) == oc.ROM_CRC32
    out.mkdir(parents=True, exist_ok=True)
    state = verified(log)
    sheet = Image.new("RGBA", (512, 224 * 3))
    v = VDPFrame(state)
    # Keep the paper tile beneath the variable name and day counter.
    start = (v.reg[2] & 56) << 10
    v.vram = bytearray(v.vram)
    for y in range(8, 18):
        for x in range(4, 28):
            offset = start + 128 * y + 2 * x
            v.vram[offset:offset + 2] = b"\x10\x22"
    paper, _ = v.planes()
    sheet.paste(paper)
    water = VDPFrame(verified(victory))
    water.vsram = bytes(len(water.vsram))  # repeating sea tiles, no camera offset
    scroll = (water.reg[13] & 63) << 10
    water.vram = bytearray(water.vram)
    water.vram[scroll:scroll + 4] = bytes(4)
    _, sea = water.planes()
    sheet.paste(sea.crop((0, 64, 256, 224)), (256, 0))
    sheet.paste(sea.crop((0, 64, 256, 128)), (256, 160))
    spans = [(1434, 2976, 2160), (3936, 4926, 4500), (5802, 6378, 6000), (7296, 8028, 7560)]
    tracks, bank, palettes = [], {}, []
    with closing(oc.RomPlayer(oc.DEFAULT_ROM, raw)) as p:
        p.rewind(state)
        cursor = 0
        for n, (first, last, sample) in enumerate(spans):
            p.run(sample - cursor)
            cursor = sample
            v = VDPFrame(p.checkpoint())
            _, room = v.planes()
            sheet.paste(room, (256 * (n % 2), 224 * (1 + n // 2)))
            tracks.append([])
            palettes.append(v.cram)
        p.rewind(state)
        cursor = 0
        for n, (first, last, sample) in enumerate(spans):
            track = tracks[n]
            for tick in range(first, last + 1):
                p.run(tick - cursor)
                cursor = tick
                v = VDPFrame(p.checkpoint())
                v.cram = palettes[n]
                actors = []
                for i, s in reversed(list(v.sprites().items())):
                    if i < 53:
                        continue
                    im = sprite(v, s)
                    key = im.tobytes()
                    if key not in bank:
                        bank[key] = im
                    actors.append([s.x, s.y, list(bank).index(key)])
                if not track or track[-1][1] != actors:
                    track.append([tick - first, actors])
    atlas = Image.new("RGBA", (256, 16 * ((len(bank) + 15) // 16)))
    for i, surface in enumerate(bank.values()):
        atlas.paste(surface, (16 * (i % 16), 16 * (i // 16)))
    sheet.save(out / "joao_log_pages.png")
    atlas.save(out / "joao_log_actors.png")
    (out / "joao_log_tracks.json").write_text(json.dumps(tracks, separators=(",", ":")), encoding="utf8")
    print(len(bank), [len(track) for track in tracks])


if __name__ == "__main__":
    extract(*map(Path, sys.argv[1:]))
