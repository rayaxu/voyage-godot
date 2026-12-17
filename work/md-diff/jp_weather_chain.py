"""Chain JP weather calls without reinitializing the PRNG or hazard between pulses."""
from jp_rule_oracle import runner,call,initial,word,put,ship
from contextlib import closing
from pathlib import Path
import json,sys,random

def chain(p,sector,month,seed,luck,figure,strong,camp):
    m=initial()
    x,y=sector%30*72,sector//30*72
    word(m,0x17d2,x)
    word(m,0x17d4,y)
    put(m,0xa460,0xc515e if month==4 else 0xc5320)
    m[0x17]=255
    m[0x1a]=11
    if camp:word(m,0x46e,0x800)
    ship(m,0,dict(crew=20,model=5,navigation_level=24,navigation_skill=70,figure=figure))
    if strong:m[0x4513]|=64
    m[0x1800:0x1802]=bytes([90,90])
    m[0x691]=luck
    put(m,0xa950,seed)
    pulses=[]
    for i in range(1,19):
        # Only exercise $26CE4. Apply the documented midnight bit clear
        # separately, with no incidental calls from UI or unrelated NPCs.
        if i%6==0:m[0x1c]&=127
        before=m[0x1800]
        m=call(p,m,[(0x26ce4,[])])
        pulses.append([m[0x1a]&63,m[0x1b]&63,m[0x1c],int.from_bytes(m[0xa950:0xa954],"big"),before-m[0x1800]])
        if m[0x1800]==0:break
    return [[x,y,month,seed,luck,figure,strong,camp],pulses]

def cases():
    rng=random.Random(32012)
    with closing(runner()) as p:
        p.run(2)
        for sector in [163,229,33,0]:
            for i in range(64):
                yield chain(p,sector,4 if i<32 else 10,rng.getrandbits(32),10 if i%4 else 90,i%5,i%2==1,i%7==0)

if __name__=="__main__":
    Path(sys.argv[1]).write_text(json.dumps(list(cases())),encoding="utf8")
