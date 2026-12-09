"""Index the seven original scenario resources and pair them with their Japanese text."""
import argparse
import json
import struct
import unicodedata
from pathlib import Path
from zlib import crc32

HERE = Path(__file__).resolve().parent
RESOURCE_DIRECTORY = 0x116EF4
RESOURCE_COUNT = 7
def read_offsets(rom, address, width, marker):
    word = {2:">H", 4:">I"}[width]
    result = []
    for index in range(256):
        value, = struct.unpack_from(word, rom, address+index*width)
        if value == marker:
            return result
        result.append(value)
    raise ValueError(f"Unterminated directory at {address:x}")

def read_stage(rom, first, end):
    entries = []
    cursor = first
    while cursor + 4 <= end:
        key, position = struct.unpack_from(">HH", rom, cursor)
        cursor += 4
        if key == 65535 and position == 65535:
            break
        entries.append((key, first + position))
    else:
        raise ValueError(f"Missing stage sentinel at {first:x}")
    for key, address in entries:
        if not cursor <= address < end:
            raise ValueError(f"Stage {first:x}, trigger {key:04x} -> {address:x} outside {cursor:x}:{end:x}")
    return [{"trigger":f"{key:04x}","pc":address} for key,address in entries]

def extract(rom):
    if crc32(rom) != 0xE040F0DA: raise ValueError("Expected unmodified Japanese MD ROM")
    pointers = struct.unpack_from(">21I", rom, RESOURCE_DIRECTORY)
    result = []
    for index, base in enumerate(pointers[:7]):
        assert rom[base:base+4] == b"SNDT"
        scenario_id, = struct.unpack_from(">H",rom,base+4)
        chap = read_offsets(rom,base+16,4,0xffffffff)
        end = pointers[index+1]
        chapters = []
        for chapter_i, offset in enumerate(chap):
            start = base+offset
            chapter_end = base+chap[chapter_i+1] if chapter_i+1 < len(chap) else end
            stages = read_offsets(rom,start,2,0xffff)
            chapters.append([read_stage(rom,start+s,start+stages[k+1] if k+1<len(stages) else chapter_end) for k,s in enumerate(stages)])
        table = pointers[7+index]
        text = pointers[14+index]
        table_end = pointers[8+index] if index < 6 else pointers[14]
        lines = []
        for pos in range(table,table_end,2):
            address = text + struct.unpack_from("<H",rom,pos)[0]
            term = rom.index(0,address)
            line = unicodedata.normalize('NFKC',rom[address:term].decode('cp932'))
            lines.append({"rom":address,"ja":line})
        result.append({"scenario":scenario_id,"base":base,"chapters":chapters,"dialogue":lines})
    return result

if __name__ == "__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("--output",type=Path,default=HERE/"scenario-index.json")
    opt=args.parse_args()
    scenarios=extract((HERE/"uw2-e040f0da.md").read_bytes())
    opt.output.write_text(json.dumps(scenarios,ensure_ascii=False, separators=(",",":")),encoding="utf-8")
    for s in scenarios: print(s["scenario"],len(s["chapters"]),sum(map(len,s["chapters"])),len(s["dialogue"]))
