"""Replay original JP inputs, emit observed ration debits and arrivals. No RAM edits."""
from jp_six_inputs import DEFAULT_ROM, HEROES, Pad, RomPlayer, closing, rb, rw
from pathlib import Path
import json, sys, zlib

def manifest(md):
    return [[rb(md, 0x1777+i), 10*rb(md, 0x1795+i)] for i in range(30)
            if rb(md, 0x1777+i) != 255]

def sample(hero, dest, full=False):
    # Story tapes grow past the original payroll cases. Keep these fixture endpoints stable.
    fixture = Path(__file__).resolve().parent/"jp_passage_cases"/(hero+".json")
    end = sys.maxsize if full or not fixture.exists() else json.loads(fixture.read_text("utf8"))["frames"]
    raw = DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw) == 0xe040f0da
    root = Path(__file__).resolve().parent/'jp_prefixes'/hero
    dest.mkdir(parents=True, exist_ok=True)
    with closing(RomPlayer(DEFAULT_ROM, raw)) as md:
        pad = Pad(md, raw, hero, dest)
        history = []
        prev = None
        for start, n, *keys in json.loads((root/'input.json').read_text('utf8')):
            if pad.frame==end: break
            assert pad.frame == start
            for _ in range(min(n,end-start)):
                pad.run(1, *keys)
                k = rw(md, 0x8ffe)
                state = dict(port=rb(md,23), tick=rb(md,0xa95b), crew=rw(md,k+44) if 0<k<65490 else -1,
                             water=rw(md,0x3f32), food=rw(md,0x3f34), rates=[rb(md,0x1775),rb(md,0x1776)],
                             cash=(rw(md,0x678)<<16)+rw(md,0x67a), days=rb(md,0x1774))
                if state != prev:
                    history.append(dict(frame=pad.frame, **state, roster=manifest(md)))
                    prev = state
        events = map(json.loads,(root/'jp.jsonl').read_text('utf8').splitlines())
        if end!=sys.maxsize and pad.frame!=end:raise ValueError(('truncated prefix',hero,end))
        assert pad.events == [e for e in events if e[2]<=end]
        bouts = []
        for i, r in enumerate(history):
            if i == 0 or r['frame'] < 7000: continue
            if r['port'] == 255 and history[i-1]['port'] != 255:
                assert history[i-1]['frame'] == r['frame']-1
                door = next(x for x in reversed(json.loads((root/'entries.json').read_text('utf8')))
                            if x['frame'] < r['frame'] and x['slot'] == 3)
                bouts.append(dict(before=history[i-2], issued=history[i-1], sea=r, door=door))
            elif bouts and r['port'] != 255 and history[i-1]['port'] == 255:
                bouts[-1].update(arrived=r, docked=history[i+1])
        if bouts and 'arrived' not in bouts[-1]:
            bouts[-1]['underway'] = history[-1]
        case = dict(hero=hero, crc32='e040f0da', frames=pad.frame, messages=len(pad.events),
                    legs=bouts, roster=manifest(md))
        (dest/(hero+'.json')).write_text(json.dumps(case, indent=2)+'\n', encoding='utf8')
        print(hero, pad.frame, len(bouts), flush=True)

def payroll(folder):
    from jp_rule_oracle import runner, initial, put, call
    # Stop just after the cash decision, before morale, dialog and sound.
    with closing(runner({0x3044a:"4cdf 3cfc 4e75"})) as p:
        p.run(2)
        results = []
        for hero in HEROES:
            case = json.loads((folder/(hero+'.json')).read_text('utf8'))
            wages = sum(fee for _,fee in case['roster'])
            for cash in (0, wages-1, wages, wages+1, 70000):
                m = initial()
                for i,(slot,fee) in enumerate(case['roster']):
                    m[0x1777+i] = slot
                    m[0x1795+i] = fee//10
                m[0x1795+29] = 250  # stale fee in an unoccupied slot
                put(m,0x678,cash)
                block = call(p,m,[(0x303c0,[])])
                results.append([hero,cash,int.from_bytes(block[0x678:0x67c],"big")])
        (folder/'pay.json').write_text(json.dumps(results,indent=2)+'\n',encoding='utf8')

if __name__ == '__main__':
    for hero in sys.argv[2:] or HEROES:
        sample(hero, Path(sys.argv[1]))
    if len(sys.argv) == 2:
        payroll(Path(sys.argv[1]))
