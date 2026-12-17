"""MD JP headless oracle. Run the formation and flagship routines on synthetic RAM."""
from jp_rule_oracle import initial, word, read, put, call, runner
from contextlib import closing
import json,random,sys
from pathlib import Path

def cases():
    rng=random.Random(0x20542)
    with closing(runner()) as p:
        p.run(2)
        for i in range(720):
            m=initial()
            seed=rng.getrandbits(32)
            put(m,0xa950,seed)
            dx=i%7-3
            dy=i//7%7-3
            teams=[]
            slots=[]
            calls=[]
            for side in range(2):
                x,y=(100+dx,300+dy) if not side else (100,300)
                direction=(i//(1 if side else 9))%9
                fleet=0x2002+side*0x90
                record=0x7458+14*side
                word(m,fleet,x)
                word(m,fleet+2,y)
                m[fleet+26]=direction
                put(m,record+8,0xff0000+fleet)
                size=rng.randint(1,10)
                health=[rng.choice([20,30,30,60,70,90]) for _ in range(size)]
                teams.append([x,y,direction,health])
                for j,hp in enumerate(health):
                    addr=0xd430+(side*10+j)*32
                    ship=fleet+44+10*j
                    put(m,addr+4,0xff0000+ship)
                    m[addr+21]=side*16
                    word(m,ship,rng.randint(1,320))
                    m[ship+3]=hp
                    m[ship+8]=16
                calls.append((0x1fda8,[0xff0000+record,side]))
            occupied=[[12,12],[4,4],[20,20],[8,12],[16,12]] if i%3==1 else []
            for x,y in occupied:m[0xd930+32*y+x]=128
            b=call(p,m,calls+[(0x20542,[])])
            for side in range(2):
                a=read(b,0x745a+side*14)
                group=[]
                for _ in range(len(teams[side][-1])):
                    square=read(b,a+8)
                    group.append([(a-0xd430)//32-side*10,square%32,square//32,b[a+18]])
                    a=read(b,a+16)
                slots.append(group)
            yield [[seed,teams,occupied],[slots,int.from_bytes(b[0xa950:0xa954],'big')]]

if __name__=='__main__':
    Path(sys.argv[1]).write_text(json.dumps(list(cases())),encoding="utf8")
