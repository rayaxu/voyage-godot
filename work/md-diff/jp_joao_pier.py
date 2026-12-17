"""Read-only MD JP replay for the two Joao pier departures in P0-22."""
from pathlib import Path
from contextlib import closing
import json
import zlib

from jp_six_inputs import RomPlayer, DEFAULT_ROM, rb, rw

TAPE = Path(__file__).with_name("jp_prefixes") / "joao" / "input.json"


def check():
    raw = DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw) == 0xE040F0DA
    with closing(RomPlayer(DEFAULT_ROM, raw)) as md:
        def sample():
            # Port (255 at sea), half-hour clock, water and food in tenths.
            return rb(md, 23), rb(md, 0xA95B), rw(md, 0x3F32), rw(md, 0x3F34)

        frame = 0
        for start, count, *buttons in json.loads(TAPE.read_text(encoding="utf8")):
            assert start == frame
            if start == 67349:
                break
            for boundary in (55670, 61392, 61393, 61713, start + count):
                if frame < boundary <= start + count:
                    md.run(boundary - frame, *buttons)
                    frame = boundary
                    if frame == 55670:
                        assert sample() == (0, 18, 100, 100)
                    if frame == 61392:
                        assert sample() == (0, 18, 79, 79)
                    if frame in (61393, 61713):
                        assert sample() == (255, 18, 79, 79)
        assert frame == 67349 and sample() == (0, 29, 16, 16)

        # Re-enter the office, approach the clerk, try to sail, then restock.
        for count, *keys in [
            (8,"up"), (280,), (32,"right"), (20,), (48,"up"), (125,),
            (32,"left"), (12,), (5,"up"), (50,), (4,"md_c"), (100,),
            (4,"md_c"), (120,), (4,"md_c"), (90,), (4,"md_c"), (120,),
            (4,"down"), (30,), (4,"md_c"), (120,), (4,"md_c"), (90,),
            (4,"md_c"), (120,), (4,"md_c"), (90,),
        ]:
            md.run(count, *keys)
        assert sample() == (0, 29, 406, 406)
        md.run(4, "md_c")
        md.run(110)
        md.run(4, "md_c")
        md.run(316)
        assert sample() == (255, 29, 385, 385)
        print("JP_PIER_OK first 18 -> 18, 100 -> 79; second 29 -> 29, 406 -> 385")


if __name__ == "__main__":
    check()
