"""Check the live Godot helm log against unmodified Japanese MD observations."""
from pathlib import Path
import json
import zlib

HERE = Path(__file__).resolve().parent

def load(path):
    return json.loads(path.read_text('utf8'))

def capture(hero):
    """Rebuild the movement observations directly from power-on inputs."""
    from jp_six_inputs import DEFAULT_ROM, RomPlayer, closing, rb, rw
    raw = DEFAULT_ROM.read_bytes()
    assert zlib.crc32(raw) == 0xe040f0da
    hero,_,part = hero.partition('-')
    root = HERE/'jp_prefixes'/hero
    leg = load(HERE/'jp_passage_cases'/(hero+'.json'))['legs'][int(bool(part))]
    start, end = leg['sea']['frame'], leg['arrived']['frame']
    changes = []
    with closing(RomPlayer(DEFAULT_ROM,raw)) as md:
        frame = 0
        for f,n,*keys in load(root/'input.json'):
            assert frame == f
            if f+n <= start:
                md.run(n,*keys)
                frame += n
                continue
            while frame < min(f+n,end):
                before = [rb(md,26)&63,rb(md,27)&63]
                previous_tick = rb(md,0xa95b)
                md.run(1,*keys)
                frame += 1
                if frame <= start: continue
                k = rw(md,0x8ffe)
                pos = [rw(md,k),rw(md,k+2),rb(md,k+24),rb(md,k+25)]
                if not changes or changes[-1][1] != pos:
                    # At a 4h boundary the new forecast can be written
                    # later in the same VBlank as the movement. The helm
                    # has used the previous wind. See JP_CHART_PROGRESS.md.
                    tick = rb(md,0xa95b)
                    conditions = before if tick!=previous_tick and tick%8==0 else [rb(md,26)&63,rb(md,27)&63]
                    changes.append((frame,pos,conditions))
            if frame == end: break
        assert frame == end and rb(md,23)==leg['arrived']['port']
    # A VBlank may split a cell update and its fractional carry.
    rows = [r for i,r in enumerate(changes) if i in (0,len(changes)-1)
            or r[1][2:]!=changes[i-1][1][2:] or changes[i+1][0]!=r[0]+1]
    weather = load(root/'weather_input.json')
    if part: weather = weather['return_trip']
    assert [r[2] for r in rows[1:]] == weather['wind']
    return [r[1] for r in rows]

def verify(hero,app,log):
    def rows(tag):
        return [json.loads(l[len(tag)+1:]) for l in lines if l.startswith(tag+' ')]
    lines = log.read_text('utf8').splitlines()
    legs = load(HERE/'jp_passage_cases'/(hero+'.json'))['legs']
    result = {}
    if (app/'weather_input.json').exists():
        trips = [(hero,"JP_AUTO")]
        if "return_trip" in load(app/'weather_input.json'): trips.append((hero+'-return',"JP_BACK"))
        for index,(name,tag) in enumerate(trips):
            expected = load(HERE/'jp_passage_cases'/(name+'-positions.json'))
            steps = rows(tag+'_STEP')
            if len(steps)!=len(expected)-1: raise ValueError(('pulse count',len(steps),len(expected)-1))
            for i,(step,pos) in enumerate(zip(steps,expected)):
                t,x,y,*_ = step
                if t!=i or [round(x*60),round(y*60)]!=[pos[0]*60+pos[2],pos[1]*60+pos[3]]:
                    raise ValueError(('chart movement',i,step,pos))
            land = legs[index]['docked']
            target = [land['port'],len(expected),sum(l['docked']['days'] for l in legs[:index+1]),land['tick'],land['water'],land['food']]
            if rows(tag+'_END')!=[target]: raise ValueError(('arrival',rows(tag+'_END'),target))
            result[name]=dict(pre_step_positions=len(steps),docked=target)
    if (app/'return_pad.json').exists():
        r = legs[-1]['arrived']
        target = [load(app/'return_pad.json')['confirm'],r['tick'],sum(l['arrived']['days'] for l in legs),r['water'],r['food']]
        if rows('JP_RETURN')!=[target]: raise ValueError(('return',rows('JP_RETURN'),target))
        result.update(return_approach=target)
    return result

if __name__=='__main__':
    import sys
    for hero in sys.argv[1:] or ['pietro','catalina','otto','otto-return']:
        ref = capture(hero)
        if ref!=load(HERE/'jp_passage_cases'/(hero+'-positions.json')):
            raise ValueError(('ROM course mismatch',hero))
        print(hero,len(ref)-1,'movements verified from reset')
