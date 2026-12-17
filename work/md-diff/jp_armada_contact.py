"""JP guild armada: relocate the five slots to the pursuit contact and enable
the pursuit's contact flags on all active rows. Do not write the opponent ID.
The remaining rows use the native defeated-fleet fixture outside contact range.
This probes co-located selection, not open-sea travel, activation or manual targeting."""
import sys,ctypes as c,struct,zlib,json
from pathlib import Path
base=Path(sys.argv[1])
sys.path.insert(0,str(base.resolve()))
from joao_massawa_probe import story,write_story
from play import Player,rom_for
from ration_rom_probe import ProvisionProbe
p=Player(rom_for('jp'))
assert zlib.crc32(p.rom.raw[:2097152])==0xe040f0da
q=ProvisionProbe(p)
root=base/'otto-research'
def addr(i):return 0x17d2+144*i
def blob(name):
 data=(root/(name+'.state')).read_bytes()
 assert data[:16]==b'GENPLUS-GX 1.7.6'
 return data[16:16+65536]
def word(a):return q.word(a).value
def go(stage,skip,delay):
 raw=blob("gate-4-1-1-p29-s6-f30000-r3")
 p.restore(root/'pursuit-real-setup-script.state')
 write_story(q,(4,stage,1))
 x,y=word(addr(18)),word(addr(18)+2)
 flags={k:c.c_uint8.from_address(q.ram+((addr(18)+k)^1)).value for k in [0x1b,0x1c,0x29]}
 for i in range(15,20):
  a=addr(i)
  original=raw[a:a+144]
  if i in skip:original=blob('armada-confirmed-aftermath-2')[addr(18):addr(18)+144]
  c.memmove(q.ram+a,original,144)
  if i not in skip:
   for k,val in flags.items():c.c_uint8.from_address(q.ram+((a+k)^1)).value=val
  for j in (0,4):
   q.word(a+j).value=x if i not in skip else 1900
   q.word(a+j+2).value=y if i not in skip else 540
 p.run(delay)
 for i in range(20):
  if c.c_uint8.from_address(q.ram+0x16).value==255:break
  q.press('md_c');p.run(120)
 for i in range(32):
  if story(q)[:2]==(4,stage):
   p.run(85,'left');p.run(45)
  else:
   q.press('md_c');p.run(70)
  pc=word(0x8fb0)*65536+word(0x8fb2)
  if 0xe7951<=pc<0xe7d48:q.press('md_c');p.run(120)
  sides=[(word(a+6)-44-0x17d2)//144 for a in [0xd430,0xd570]]
  if 30 in sides and any(15<=k<=19 for k in sides):break
 return [stage,skip,delay,story(q),sides,[word(addr(30)),word(addr(30)+2)],[x,y]]
if __name__=="__main__":
    try:
     rows=[]
     cases=[(2,[]),(4,[15]),(4,[18]),(4,[19]),(4,[15,16]),(4,[15,16,17]),(4,[15,16,17,18])]
     if "--all" in sys.argv[3:]:
      cases=[(2,[])]+[(4,[15+i for i in range(5) if mask & (1<<i)]) for mask in range(31)]
     for stage,skip in cases:
      for delay in [0,21]:
       row=go(stage,skip,delay)
       print(row,flush=True);rows.append(row)
       assert row[3][:2]==(4,stage+1) and row[4]==[next(i for i in range(15,20) if i not in skip),30]
     Path(sys.argv[2]).write_text(json.dumps(rows),encoding='utf8')
    finally:p.close()
