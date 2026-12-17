"""JP Red Sea sources. Read actual deployed purses separately from controlled restocking."""
from jp_rule_oracle import initial,word,read,put,call,runner,swapped
from contextlib import closing
from pathlib import Path
import sys,json,random

def cases(base):
    rng=random.Random(0x57b7a)
    with closing(runner({0x57c98:"6000 000c"})) as p:
        p.run(2)
        for name in ['siege-sea-start','battle-stage-0','second-edge-progress-0','crown-live']:
            raw=(base/'massawa-defense-evidence'/(name+'.state')).read_bytes()
            assert raw[:16]==b'GENPLUS-GX 1.7.6'
            saved=swapped(raw[16:65552])
            revenues=[read(saved,0x544+32*i) for i in range(7)]
            for slot in range(25,30):
                a=0x17d2+144*slot
                draws=[]
                for i in range(24):
                    m=initial()
                    m[a:a+144]=saved[a:a+144]
                    m[a+39]=1
                    put(m,0x8ac0,0xff0000+a)
                    word(m,0xa48a,2)
                    word(m,0x544+32*2,revenues[2])
                    put(m,0xa950,seed:=rng.getrandbits(32))
                    b=call(p,m,[(0x57b7a,[])])
                    draws.append([seed,read(b,a+36),int.from_bytes(b[0xa950:0xa954],"big"),list(b[a+29:a+33])])
                yield [name,slot,revenues,read(saved,a+36),list(saved[a+29:a+33]),draws]

if __name__=="__main__":
    Path(sys.argv[2]).write_text(json.dumps(list(cases(Path(sys.argv[1])))),encoding='utf8')
