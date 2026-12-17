"""Extract lossless native title frames from the supplied clean ROM. No savestates."""
import sys,struct,zlib
from pathlib import Path
from contextlib import closing
from opening_compare import RomPlayer,DEFAULT_ROM,ROM_CRC32
raw=DEFAULT_ROM.read_bytes()
if zlib.crc32(raw)!=ROM_CRC32: raise ValueError('Wrong MD ROM')
frames=[]
images={}
with closing(RomPlayer(DEFAULT_ROM,raw)) as p:
    p.capture=True
    for i in range(2489):
        p.run(1)
        rgb=p.screen.tobytes() if p.screen else bytes(256*224*3)
        packed=zlib.compress(rgb,3)
        frames.append(images.setdefault(packed,len(images)))
with Path(sys.argv[1]).open('wb') as out:
    out.write(struct.pack('<II',len(frames),len(images)))
    out.write(struct.pack('<%dI'%len(frames),*frames))
    for packed in images:
        out.write(struct.pack('<I',len(packed)))
        out.write(packed)
