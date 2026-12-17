"""MD $57B7A fleet departure after the docking timer expires. Only item/treasury fields."""
from jp_rule_oracle import initial,word,read,put,call,runner
from contextlib import closing
from pathlib import Path
import sys,json,random
def cases():
    rng=random.Random(0x57b7a)
    with closing(runner({0x57c98:"6000 000c"})) as p:
        p.run(2)
        for i in range(720):
            m=initial()
            a=0x1862
            put(m,0x8ac0,0xff0000+a)
            n=i%7
            word(m,0xa48a,n)
            amount=rng.randrange(10001)
            word(m,0x544+32*n,amount)
            put(m,0xa950,seed:=rng.getrandbits(32))
            slots=[rng.choice([255,255,255,50,64]) for _ in range(4)]
            m[a+29:a+33]=bytes(slots)
            m[a+33]=255
            m[a+39]=1
            m[a+44+8]=16
            m[a+44+3]=50
            b=call(p,m,[(0x57b7a,[])])
            yield [[amount,seed,slots],[read(b,a+36),int.from_bytes(b[0xa950:0xa954],"big"),list(b[a+29:a+33])]]
if __name__=="__main__":
    Path(sys.argv[1]).write_text(json.dumps(list(cases())),encoding="utf8")
