"""Read-only controller traces, using a clean cartridge and an existing private snapshot."""
from pathlib import Path
import sys, json
from contextlib import closing
import ctypes as c, zlib
from opening_compare import RomPlayer,DEFAULT_ROM,ROM_CRC32
def rb(p,offset):return c.c_ubyte.from_address(p.ram+(offset^1)).value
def rw(p,offset):return c.c_uint16.from_address(p.ram+offset).value
def program_counter(p):
    # Little-endian Genesis Plus GX state. This offset is core-specific.
    state=p.checkpoint()
    if state[:16]!=b'GENPLUS-GX 1.7.6' or len(state)!=1036288:
        raise ValueError("Unknown state layout for 68000 PC")
    pc=int.from_bytes(state[0x23454:0x23458],"little")
    if not (pc<0x200000 or 0xff0000<=pc<=0xffffff) or pc&1:
        raise ValueError("Invalid 68000 PC")
    return pc

def get(p):
 k=rw(p,0x8ffe)
 return [rw(p,k),rw(p,k+2),rb(p,k+24),rb(p,k+25),rb(p,k+26),rb(p,0xa48c),rb(p,22),rb(p,23),rb(p,26),rb(p,27),rb(p,0xa95b),program_counter(p)]

def capture(state):
    raw=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw)==ROM_CRC32==0xe040f0da
    runs=[]
    with closing(RomPlayer(DEFAULT_ROM,raw)) as p:
        p.run(2)
        for buttons in ('up','up+right','right','down+right','down','down+left','left','up+left'):
            p.restore(state)
            rows=[get(p)+[rw(p,0xaa10)]]  # only the initial scroll counter
            assert rows[0][:4]==[118,358,0,0]
            for frame in range(360):
                p.run(1,*buttons.split('+'))
                rows.append(get(p))
            runs.append(rows)
    return runs

if __name__=="__main__":
    path=Path(sys.argv[1])
    dest=Path(sys.argv[2])
    dest.write_text(json.dumps(capture(path),separators=(',',':')),encoding='utf8')
