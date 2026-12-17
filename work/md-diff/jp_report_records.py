"""Compare the six-byte fields used for the report menu with a private first-sea state."""
from jp_frame_trace import DEFAULT_ROM, ROM_CRC32, RomPlayer, rb, rw
import sys, json, zlib
from contextlib import closing
from pathlib import Path


def verify(p):
    sites=json.loads((Path(__file__).resolve().parents[2]/"voyage-catalog/data/adventure_villages.json").read_text("utf-8-sig"))
    assert len(sites)==98
    for i,site in enumerate(sites):
        addr=0x5c1e+i*8
        actual=(rw(p,addr),rw(p,addr+2),rb(p,addr+5),rb(p,addr+6)&7)
        expected=tuple(site[k] for k in ("x","y","importance","kind"))
        if actual!=expected or site["id"]!=i+130:
            raise ValueError((site["id"],actual,expected))
    for i in (98,99):
        assert rb(p,0x5c24+i*8)&128
    collectors=[(rb(p,0x1589+10*i),rb(p,0x1588+10*i)&3) for i in range(5)]
    assert collectors==[(0,0),(34,1),(18,1),(9,2),(27,0)]
    print("JP village records",len(sites),"disabled tail slots 2, collector ports and rates",collectors,flush=True)


if __name__=="__main__":
    raw=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw)==ROM_CRC32==0xe040f0da
    with closing(RomPlayer(DEFAULT_ROM,raw)) as core:
        core.run(2)
        core.restore(Path(sys.argv[1]))
        verify(core)
