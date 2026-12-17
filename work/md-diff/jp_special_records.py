"""Live battle records from the same JP snapshots as jp_story_loot."""
from pathlib import Path
from jp_rule_oracle import swapped,read
import json,sys

def fleets(base):
    for path,first,count in [('massawa-defense-evidence/battle-stage-0.state',25,5),
                             ('joao-finale-evidence/martinez-duel-control-end-0.state',60,10)]:
        raw=(base/path).read_bytes()
        assert raw[:16]==b'GENPLUS-GX 1.7.6'
        mem=swapped(raw[16:65552])
        for slot in range(first,first+count):
            a=0x17d2+slot*144
            ships=[[read(mem,i),mem[i+2],mem[i+3],mem[i+6]] for i in range(a+44,a+144,10) if mem[i+8]&48==16]
            lead=max(range(len(ships)),key=lambda i:ships[i][2])
            yield [slot,lead,ships,read(mem,a+36),mem[a+29]]
if __name__=='__main__':
    Path(sys.argv[2]).write_text(json.dumps(list(fleets(Path(sys.argv[1])))),encoding='utf8')
