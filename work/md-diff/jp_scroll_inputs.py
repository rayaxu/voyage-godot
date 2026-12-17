"""Unmodified MD controller runs, varying time spent idle before steering."""
from jp_frame_trace import RomPlayer,DEFAULT_ROM,ROM_CRC32,rb,rw,get
from pathlib import Path
from contextlib import closing
import sys,json,zlib

def sample(state, duration, offsets):
    raw=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw)==ROM_CRC32==0xe040f0da
    rows=[]
    with closing(RomPlayer(DEFAULT_ROM,raw)) as p:
        p.run(2)
        # Weather input only. At the first sea anchor the counter starts
        # at 6. Sample each weather update after the two VBlanks it needs.
        p.restore(state)
        assert rw(p,0xaa10)==6
        winds=[]
        for _ in range((max(offsets)+7)//8+1):
            p.run(8)
            winds.append(rb(p,26))
        for idle in offsets:
            p.restore(state)
            if idle:p.run(idle)
            start=p.checkpoint()
            for course,keys in enumerate(('up','up+right','right','down+right','down','down+left','left','up+left')):
                p.rewind(start)
                initial=get(p)
                assert initial[4]==8
                phase=rw(p,0xaa10)
                assert 1<=phase<=8
                row=dict(heading=course,idle=idle,phase=phase,tick=initial[10],position=initial[:4],
                         weather=[],expected=[],idle_winds=winds[:(idle+7)//8+1])
                for _ in range(duration):
                    p.run(1,*keys.split('+'))
                    k=rw(p,0x8ffe)
                    row['weather'].append([rb(p,26),rb(p,27)])
                    row['expected'].append([rw(p,k),rw(p,k+2),rb(p,k+24),rb(p,k+25)])
                rows.append(row)
    return rows

if __name__=="__main__":
    if "--offsets" in sys.argv:
        offsets=[0]+[int(x) for x in sys.argv[sys.argv.index("--offsets")+1].split(",")]
        if len(offsets)!=18 or len(set(offsets))!=18 or min(offsets)<0:
            raise ValueError("expected 17 distinct positive idle times")
    elif "--staggered" in sys.argv:
        offsets=[0]+list(range(31,336,19))
    elif "--late-day" in sys.argv:
        offsets=[0]+list(range(218,347,8))
    elif "--midnight" in sys.argv:
        offsets=[0]+list(range(85,214,8))
    else:
        offsets=[0]+list(range(18,83,4)) if "--later" in sys.argv else range(18)
    rows=sample(Path(sys.argv[1]),360,offsets)
    Path(sys.argv[2]).write_text(json.dumps(rows,separators=(',',':')),encoding='utf8')
