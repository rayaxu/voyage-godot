"""Promote controller rehearsals only after a fresh, unbroken replay from reset."""
from contextlib import closing
from pathlib import Path
import json
import zlib
import argparse

from jp_six_inputs import Pad,RomPlayer,DEFAULT_ROM,ROM_CRC32,rb,rw

def read(p):
    return json.loads(p.read_text("utf8"))

def extend(base, source, destination):
    hero=source.name
    if base.name!=hero or destination.name!=hero:
        raise ValueError("hero mismatch")
    original=read(base/"input.json")
    tape=read(source/"input.json")
    if tape[:len(original)]!=original or len(tape)<=len(original):
        raise ValueError("not a continuation")
    raw=DEFAULT_ROM.read_bytes()
    if zlib.crc32(raw)!=ROM_CRC32 or ROM_CRC32!=0xe040f0da:
        raise ValueError("wrong cartridge")
    destination.mkdir(parents=True,exist_ok=False)
    with closing(RomPlayer(DEFAULT_ROM,raw)) as md:
        p=Pad(md,raw,hero,destination)
        def rng():
            return (rw(md,0xa950)<<16)+rw(md,0xa952)
        checks=read(base/"checks.json")
        last=checks[-1]['frame']
        marks={r["frame"]:r for r in read(source/"checks.json")}
        if last not in marks:raise ValueError("missing prefix end")
        entries=read(base/'entries.json') if (base/'entries.json').exists() else []
        previous=None
        for index,(start,n,*buttons) in enumerate(tape):
            if start!=p.frame or n<=0:raise ValueError(("input",start,p.frame))
            if not entries or start<last:
                p.run(n,*buttons)
            else:
                # Read-only sampling for controller legs with a recorded RNG source.
                # Keep the original input runs intact for the next extension.
                length=len(p.inputs)
                for _ in range(n):
                    pre=rng()
                    inside=rw(md,0x8d7a)
                    p.run(1,*buttons)
                    if rng()!=pre:
                        previous=(p.frame,pre,rng())
                    if not inside and rw(md,0x8d7a) and rb(md,23)!=255:
                        frame,seed,word=previous
                        cost=rw(md,0x8fba)
                        if ((seed*0x41c64e6d+12345)&0xffffffff)!=word or 1+((word>>16)&32767)%3!=cost:
                            raise ValueError(("entry draw",previous,cost,p.frame))
                        entries.append(dict(frame=p.frame,draw_frame=frame,tick=rb(md,0xa95b),seed=seed,
                                            after=word,cost=cost,slot=rw(md,0x8d7c)))
                p.inputs[length:]=[tape[index]]
            if p.frame in marks:
                m=marks[p.frame]
                if p.frame<=last:
                    prev=checks[len(p.steps)]
                    if any(prev[k]!=v for k,v in json.loads(json.dumps(p.facts())).items()):
                        raise ValueError(("state drift",prev,p.facts()))
                p.mark(m['label'])
            if p.frame==last:
                if p.events!=[json.loads(l) for l in (base/'jp.jsonl').read_text().splitlines()]:
                    raise ValueError("changed prefix")
        if p.steps[-1]['frame']!=p.frame:raise ValueError("unmarked end")
        if p.inputs!=tape:raise ValueError("controller transcript changed")
        planned=[json.loads(l) for l in (source/"jp.jsonl").read_text().splitlines()]
        if [r[3:] for r in p.events]!=[r[3:] for r in planned]:
            raise ValueError("rehearsal differs from boot")
        if entries:(destination/'entries.json').write_text(json.dumps(entries,indent=1)+'\n',encoding='utf8')
        for name in ('deal.json','wind.json','decline.txt'):
            if (base/name).exists():(destination/name).write_bytes((base/name).read_bytes())

if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('base',type=Path)
    ap.add_argument('source',type=Path)
    ap.add_argument('dest',type=Path)
    a=ap.parse_args()
    extend(a.base,a.source,a.dest)
