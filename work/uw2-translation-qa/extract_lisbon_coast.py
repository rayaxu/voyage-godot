"""Extract the world chart and terrain from the user's JP MD ROM."""

from functools import lru_cache
from pathlib import Path
from struct import unpack_from

from PIL import Image

from count_ports_and_crew import ORIGINAL_ZIP, WORKSPACE, read_archive


WORLD_WIDTH = 90 * 24
WORLD_HEIGHT = 45 * 24


def extract_graphics(rom, tile):
    # Genesis Plus GX stores the VDP's VRAM, CRAM, VSRAM and registers consecutively.
    state = (Path(__file__).parent / "jp" / "rom_first_sea_verified.state").read_bytes()
    regs = state.index(bytes.fromhex("04643038075e"))
    start = regs - 128 - 128 - 65536
    vram = state[start:start + 65536]
    cram = unpack_from("<64H", state, start + 65536)
    red_blue = [0, 32, 65, 98, 139, 172, 205, 238]
    green = [0, 32, 68, 101, 137, 170, 206, 238]
    colors = [(red_blue[w & 7], green[(w >> 3) & 7], red_blue[(w >> 6) & 7]) for w in cram]

    @lru_cache(maxsize=None)
    def pattern(index, palette, transparent=False):
        im = Image.new("RGBA", (8, 8))
        pixels = []
        for y in range(8):
            for x in range(8):
                b = vram[(index * 32 + y * 4 + x // 2) ^ 1]
                ink = b & 15 if x % 2 else b >> 4
                pixels.append((*colors[palette * 16 + ink], 0 if transparent and ink == 0 else 255))
        im.putdata(pixels)
        return im

    def terrain_pattern(x, y, region, default_palette):
        tile_id = tile(x, y)
        # MD world renderer $01223C chooses the shore tile from four adjacent cells.
        if tile_id == 0:
            adjacent = ((0, -1), (1, 0), (0, 1), (-1, 0))
            neighbors = sum((tile(x + dx, y + dy) >= 128) << i for i, (dx, dy) in enumerate(adjacent))
            tile_id = 16 * region + neighbors if neighbors else 15
        elif tile_id == 0x80:
            tile_id += region
        palette = 0 if 0xBC <= tile_id <= 0xC7 else default_palette
        return tile_id, palette

    # Red stores the collision tile. Green and blue select the graphic and palette.
    indices = bytearray()
    for y in range(WORLD_HEIGHT):
        climate = unpack_from(">H", rom, 0x8FA00 + 2 * (y // 24))[0]
        region = climate + 1 if climate <= 4 else 9 - climate
        palette_row = min(y + 1, WORLD_HEIGHT - 1) // 24
        default_palette = 1 + (unpack_from(">H", rom, 0x8FA00 + 2 * palette_row)[0] % 2)
        for x in range(WORLD_WIDTH):
            tile_id, palette = terrain_pattern(x, y, region, default_palette)
            indices.extend((tile(x, y), tile_id, palette))

    dest = WORKSPACE / "voyage-catalog" / "data"
    atlas = Image.new("RGB", (128, 384))
    for palette in range(3):
        for tile_id in range(256):
            atlas.paste(pattern(0x200 + tile_id, palette),
                        ((tile_id % 16) * 8, (palette * 16 + tile_id // 16) * 8))
    directions = Image.new("RGBA", (8 * 16, 2 * 16))
    # Ship family 0, $01300C pattern base $300 and direction/flip table $08FBFA.
    for d in range(8):
        attr = unpack_from(">H", rom, 0x8FBFA + 2 * d)[0]
        for phase in range(2):
            frame = Image.new("RGBA", (16, 16))
            for col in range(2):
                for row in range(2):
                    idx = 0x300 + (attr & 0x7FF) + phase * 4 + col * 2 + row
                    frame.paste(pattern(idx, 0, True), (col * 8, row * 8))
            if attr & 0x800:
                frame = frame.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            directions.paste(frame, (16 * d, 16 * phase))
    reference = Image.open(Path(__file__).parent / "jp" / "rom_first_sea_verified.png")
    reference = reference.resize((256, 224), Image.Resampling.NEAREST).convert("RGB")
    checked = 0
    # First-departure capture covers a fixed window within the regional chart.
    for y in range(22 * 8):
        for x in range(32 * 8):
            sx, sy = x - 16, y + 16
            if not 8 <= sx < 248 or (sy < 36 and sx > 195):
                continue
            if ((120 <= sx < 136 and 101 <= sy < 117)
                    or (96 <= sx < 112 and 117 <= sy < 133)):
                continue
            offset = 3 * ((347 + y // 8) * WORLD_WIDTH + 101 + x // 8)
            tile_id, palette = indices[offset + 1:offset + 3]
            pixel = ((tile_id % 16) * 8 + x % 8, (palette * 16 + tile_id // 16) * 8 + y % 8)
            assert atlas.getpixel(pixel) == reference.getpixel((sx, sy))
            checked += 1
    for y in range(16):
        for x in range(16):
            rgba = directions.getpixel((x, y + 16))
            if rgba[3]:
                assert rgba[:3] == reference.getpixel((120 + x, 101 + y))
    atlas.save(dest / "world_sea_atlas.png")
    Image.frombytes("RGB", (WORLD_WIDTH, WORLD_HEIGHT), bytes(indices)).save(dest / "world_sea_tiles.png")
    directions.save(dest / "lisbon_ship.png")
    print(f"MD first-departure frame: {checked:,} background pixels and foreground ship verified.")


def decode(rom, ptr):
    # MD $003C5E: LZ pairs share a cursor with literal bytes, flags and bit words.
    bits = pending = available = 0

    def shift(n):
        nonlocal bits, pending, available, ptr
        bits = (bits << n) & 0xFFFF
        if n > available:
            n -= available
            bits |= (pending & ((1 << available) - 1)) << n
            pending = int.from_bytes(rom[ptr:ptr + 2], "little")
            ptr += 2
            available = 16
        available -= n
        bits |= (pending >> available) & ((1 << n) - 1)

    shift(16)
    result = bytearray()
    while True:
        flags = rom[ptr]
        ptr += 1
        for mask in (128, 64, 32, 16, 8, 4, 2, 1):
            if flags & mask:
                result.append(rom[ptr])
                ptr += 1
                continue
            if bits & 0x8000:
                length = 1
            elif bits < 0x200:
                length = 128 + ((bits >> 2) & 127)
                if length == 255:
                    return result
                shift(13)
            else:
                count = 16 - bits.bit_length()
                length = (bits >> (15 - 2 * count)) & ((1 << (count + 1)) - 1)
                shift(2 * count)
            bits &= 0x7FFF
            if bits < 0x0800:
                dist, consumed = (bits >> 9) & 3, 7
            elif bits < 0x0C00:
                dist, consumed = 4 + ((bits >> 8) & 3), 8
            elif bits < 0x1800:
                dist, consumed = 8 + ((bits - 0x0C00) >> 7), 9
            elif bits < 0x3000:
                dist, consumed = 32 + ((bits - 0x1800) >> 6), 10
            else:
                consumed = (bits >> 12) + 8
                dist = ((bits & 0x1FFF) | 0x1000) >> (16 - consumed)
            shift(consumed)
            for _ in range(length + 1):
                result.append(result[-dist - 1])
            if len(result) > 131072:
                raise ValueError("Unexpectedly large data block")


def main():
    rom = read_archive(ORIGINAL_ZIP, 0xE040F0DA)
    assert unpack_from(">HHH", rom, 0x961D8) == (120, 358, 0)

    @lru_cache(maxsize=None)
    def block(bx, by):
        row = unpack_from(">I", rom, 0x93B98 + 4 * by)[0]
        ptr = unpack_from(">I", rom, row + 4 * bx)[0]
        encoded = decode(rom, ptr)
        assert len(encoded) == 144
        out = bytearray(576)
        for i, v in enumerate(encoded):
            if v < 16:
                group = bytes(128 if v & k else 0 for k in (8, 4, 2, 1))
            else:
                start = 0xC1DEE + 4 * v
                group = rom[start:start + 4]
            pos = (i // 12) * 48 + (i % 12) * 2
            out[pos:pos + 2] = group[:2]
            out[pos + 24:pos + 26] = group[2:]
        return out

    def tile(x, y):
        x %= WORLD_WIDTH
        y = min(max(y, 0), WORLD_HEIGHT - 1)
        return block(x // 24, y // 24)[(y % 24) * 24 + x % 24]

    assert tile(120, 358) in (0xBC, 0xC0)
    assert tile(142, 372) in (0xBC, 0xC0)
    assert tile(170, 314) in (0xBC, 0xC0)
    extract_graphics(rom, tile)


if __name__ == "__main__":
    main()
