"""Extract 32 x 32 base layouts for the 100 ordinary MD ports, in port-ID order."""

import argparse
import ctypes
import json
from pathlib import Path
from struct import unpack_from
from zlib import crc32

from audit_crew_and_ships import japanese_at
from count_ports_and_crew import ORIGINAL_ZIP, WORKSPACE, read_archive
from extract_lisbon_coast import decode

DIRECTORY = 0x142FF4
CELLS = 32 * 32


def verify_loader(layouts):
    from play import HERE, Player
    player = Player(ORIGINAL_ZIP)
    try:
        ram = player.lib.retro_get_memory_data(2)
        # Genesis Plus GX keeps the bytes within each 68000 RAM word swapped.
        port = ctypes.c_uint8.from_address(ram + (0x17 ^ 1))
        differences = {}
        for port_id, block in enumerate(layouts):
            player.restore(HERE / "jp/after_name.state")
            wanted = bytes(block[i ^ 1] for i in range(CELLS))
            for frame in range(360):
                port.value = port_id
                player.run(1, *(["md_c"] if frame % 30 == 0 else []))
                actual = ctypes.string_at(ram + 0x9004, CELLS)
                if actual == wanted:
                    differences[port_id] = 0
                    break
                if 190 <= frame <= 210:
                    changed = [v for v, w in zip(actual, wanted) if v != w]
                    if len(changed) <= 16 and all(v == 0xFE for v in changed):
                        differences[port_id] = min(len(changed), differences.get(port_id, CELLS))
        return differences
    finally:
        player.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify-loader", action="store_true")
    parser.add_argument("--out", type=Path, default=WORKSPACE / "outputs/md-town-layouts")
    args = parser.parse_args()
    rom = read_archive(ORIGINAL_ZIP, 0xE040F0DA)
    assert rom[0x2BCD2:0x2BCD8] == bytes.fromhex("207c00142ff4")
    layouts, entries = [], []
    for port_id in range(100):
        address, = unpack_from(">I", rom, DIRECTORY + port_id * 4)
        block = decode(rom, address)
        assert len(block) == CELLS
        x, y, name = unpack_from(">HHI", rom, 0xD6D30 + port_id * 10)
        entries.append(dict(id=port_id, name=japanese_at(rom, name), world_xy=[x,y],
                            rom_address=address, offset=port_id * CELLS, crc32=f"{crc32(block):08X}"))
        layouts.append(block)
    if args.verify_loader:
        checked = verify_loader(layouts)
        for entry in entries:
            entry["ram_differences_all_FE"] = checked.get(entry["id"])
        print("Exact loader RAM matches:", sum(n == 0 for n in checked.values()))
        print("Matches except for FE markers:", sum(n > 0 for n in checked.values()))
        print("Not matched:", sorted(set(range(100)) - checked.keys()))
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "towns.bin").write_bytes(b"".join(layouts))
    (args.out / "index.json").write_text(json.dumps(
        dict(rom_crc32="E040F0DA", width=32, height=32, layout="row-major uint8", ports=entries),
        ensure_ascii=False, indent=2), encoding="utf8")


if __name__ == "__main__":
    main()
