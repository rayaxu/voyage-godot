"""JP $30D98/9C. Isolate rats and scurvy, skipping alarm rendering only."""
from jp_rule_oracle import runner,call,ship,word,read,put,initial
from contextlib import closing
from pathlib import Path
import sys,random,json
def cases():
    rng=random.Random(1774)
    with closing(runner({a:'4e75' for a in [0xcd76,0xd87e,0xb30c,0xcdb8]})) as p:
        p.run(2)
        for day in (1,29,30,31,32,59,60,61,62,255,256,257):
            for j in range(96):
                m=initial()
                flag=(j//12%4)<<4
                cat=j%2==1
                luck=[0,38,91,100][j//2%4]
                level=[1,4,5,10,25,50][j//8%6]
                seed=rng.getrandbits(32)
                put(m,0xa950,seed)
                m[0x1774]=day&255
                m[0x1c]=flag
                m[0x8e76]=64 if cat else 0
                ships=[]
                for i in range(1+rng.randrange(10)):
                    crew,food,knowledge=rng.randint(1,30),rng.randint(0,22),rng.randint(0,100)
                    ship(m,i,dict(crew=crew,food=food,navigation_level=level))
                    m[0x680+32*i+12]=knowledge
                    ships.append([crew,food,knowledge])
                m[0x691]=luck
                b=call(p,m,[(0x30a62,[]),(0x30b80,[])])
                outputs=[[read(b,0x17fe+10*i),read(b,0x3f34+30*i)] for i in range(len(ships))]
                yield [[day,flag,cat,luck,level,seed,ships],[b[0x1c],int.from_bytes(b[0xa950:0xa954],'big'),outputs]]
if __name__=='__main__':
    Path(sys.argv[1]).write_text(json.dumps(list(cases())),encoding='utf8')
