"""Resolve two documented encounters using existing JP snapshots. Test $2189C in isolation."""
from jp_rule_oracle import initial,word,read,put,call,runner,swapped
from contextlib import closing
from pathlib import Path
import json,sys

def cases(base):
    with closing(runner({0x1c45c:'4e75',0x71c2:'4e75',0x1c470:'4e75',0x21322:'4e75'})) as p:
        p.run(2)
        for path,first,count in [('massawa-defense-evidence/second-edge-progress-0.state',25,5),
                                 ('joao-finale-evidence/martinez-duel-control-end-0.state',60,10)]:
            raw=(base/path).read_bytes()
            assert raw[:16]==b'GENPLUS-GX 1.7.6'
            mem=swapped(raw[16:65552])
            for slot in range(first,first+count):
                a=0x17d2+slot*144
                hp=[mem[i+3] for i in range(a+44,a+144,10) if mem[i+8]&48==16]
                assert hp
                for used,flag in [(0,0),(19,0),(20,0),(0,128)]:
                    m=initial()
                    m[a:a+144]=mem[a:a+144]
                    put(m,0x7460,0xff17d2)
                    put(m,0x7466,0xff7600)
                    put(m,0x746e,0xff0000+a)
                    m[0x7615]=flag
                    m[0x17b3:0x17c7]=bytes([3]*used+[255]*(20-used))
                    put(m,0x678,1000)
                    b=call(p,m,[(0x2189c,[])])
                    yield [slot,used,flag,read(mem,a+36),mem[a+29],hp,
                        int.from_bytes(b[0x678:0x67c],'big')-1000,b[0x17b3+used] if used<20 else 255]
if __name__=='__main__':
    Path(sys.argv[2]).write_text(json.dumps(list(cases(Path(sys.argv[1])))),encoding="utf8")
