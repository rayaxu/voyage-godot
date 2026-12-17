"""Compare the JP inn at 24 wake times with a common numeric-prompt checkpoint."""
from jp_six_inputs import Pad,RomPlayer,DEFAULT_ROM,rw,rb,ROOT,ROM_CRC32
from contextlib import closing
from pathlib import Path
import json,sys,zlib
raw=DEFAULT_ROM.read_bytes()
assert zlib.crc32(raw)==ROM_CRC32==0xe040f0da
def rng(p):return rw(p,0x8cc8)*65536+rw(p,0x8cca)
rows=[]
with closing(RomPlayer(DEFAULT_ROM,raw))as p:
 base=Path(sys.argv[1])
 u=Pad(p,raw,'joao',base);u.resume(base)
 snap=p.checkpoint()
 for hour in range(24):
  p.rewind(snap);b=Pad(p,raw,'joao',base)
  for j in range(hour//10):b.run(4,'up');b.run(67)
  b.run(4,'right');b.run(64)
  for j in range(hour%10):b.run(4,'up');b.run(57)
  b.confirm(4,100);b.run(810)
  if b.facts()['inside']:continue
  tick=rb(p,0xa95b)
  b.walk((11,16),json.loads((ROOT/'voyage-catalog/data/lisbon_streets.json').read_text('utf-8-sig')))
  start=len(b.events);seeds=[rng(p)]
  for i in range(350):
   b.run(1,*(['up'] if i<8 else []))
   if rng(p)!=seeds[-1]:seeds.append(rng(p))
   if len(b.events)>start:break
  b.confirm(3,60)
  rows.append(dict(hour=hour,tick=tick,seed=seeds[-2] if len(seeds)>1 else 0,next=seeds[-1],ids=[e[7]for e in b.events[start:]]))
if len(rows)!=24 or any(k['tick']!=2*k['hour'] for k in rows):raise ValueError("incomplete hour set")
Path(sys.argv[2]).write_text(json.dumps(rows),encoding='utf8')
