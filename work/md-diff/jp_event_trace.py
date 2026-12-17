"""Sample the MD event interpreter on short unmodified-ROM continuations of private saves."""
from jp_frame_trace import RomPlayer,DEFAULT_ROM,ROM_CRC32,rb,rw
from contextlib import closing
import struct,sys,bisect,json,zlib
from pathlib import Path
GROUPS=['jp','joao-aftermath-evidence','domingo-identity-evidence','catalina-pursuit-evidence',
        'massawa-defense-evidence','massawa-evidence','nagasaki-evidence','joao-finale-evidence',
        'ali-opening-qa','ali-research','otto-research','pietro-research','ernst-evidence','catalina-opening-qa']
def run(base,dest):
    rom=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(rom)==ROM_CRC32==0xe040f0da
    tables=struct.unpack_from(">21I",rom,0x116ef4)
    n=hits=0
    with closing(RomPlayer(DEFAULT_ROM,rom)) as p,dest.open("w",encoding='utf8') as f:
        p.run(2)
        for group in GROUPS:
            for path in sorted((base/group).glob('*.state')):
                data=path.read_bytes()
                if len(data)!=1036288 or data[:16]!=b'GENPLUS-GX 1.7.6':continue
                p.rewind(data)
                n+=1
                previous=None
                for frame in range(241):
                    if frame:p.run(1,*(('md_c',) if 4<=frame%48<8 else ()))
                    pc=rw(p,0x8fb0)*65536+rw(p,0x8fb2)
                    if previous==pc:continue
                    previous=pc
                    if not tables[1]<=pc-3<tables[7] or rom[pc-3]!=0xc8:continue
                    ix=bisect.bisect_right(tables[:7],pc-3)-1
                    msg=int.from_bytes(rom[pc-2:pc],"big")
                    if tables[ix+7]+2*msg>=tables[ix+8]:continue
                    offset=tables[14+ix]+struct.unpack_from("<H",rom,tables[ix+7]+msg*2)[0]
                    row=[group,path.stem,frame,rb(p,62),rb(p,63),ix-1,pc-3,msg,offset]
                    f.write(json.dumps(row)+'\n')
                    hits+=1
            f.flush()
            print(group,n,hits,flush=True)
if __name__=="__main__": run(Path(sys.argv[1]),Path(sys.argv[2]))
