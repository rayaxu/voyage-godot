"""Frozen single-scene gaps vs the visible visit probe and two real UI paths."""
from pathlib import Path
import json,sys
from jp_gap_results import matched,matthew,read
from jp_gap_replays import build

def pending(folder):
    data=json.loads((folder/'strict49-all.json').read_text('utf8'))
    rows={}
    for hero,report in data.items():
        for item in report['sequence_checks']:
            if item['comparable'] and not item['ordered_matches']:
                key=item['save'] if item['save']!='entry' else item['source']
                assert key not in rows
                rows[key]=(hero,item['messages'])
    assert len(rows)==44
    return rows

def pursuit(log):
    lines=read(log)
    start=lines.index('JP_EVENT ["otto","otto",8,"pursuer",0]')
    stop=lines.index('JP_EVENT ["otto","otto",9,"pursuit_contact",3]',start)
    segment=lines[start:stop+1]
    assert any('Departed with' in l for l in segment)
    assert not any('reload' in l.lower() or 'ERROR:' in l or l.startswith('FAIL') for l in segment)
    events=[json.loads(l[9:]) for l in segment if l.startswith('JP_EVENT ')]
    assert events==[['otto','otto',8,'pursuer',i] for i in range(7)]+[['otto','otto',9,'',0]]+[['otto','otto',9,'pursuit_contact',i] for i in range(4)]
    scenes=json.loads((Path(__file__).resolve().parents[2]/'voyage-catalog/data/otto_opening_map.json').read_text('utf-8-sig'))['scenes']
    groups=[]
    for name in ('pursuer','pursuit_contact'):
        pages=[]
        for _,_,_,scene,i in events:
            if scene==name:
                a,b=scenes[scene][i][:2]
                pages.extend(range(a,b+1))
        groups.append([name,pages])
    return groups

def check(folder,visits,duel,campaign,target):
    log=read(visits)
    assert 'VISITS 43 failed 0' in log
    assert not any('ERROR:' in l or l.startswith("TIMEOUT ") for l in log)
    details={}
    samples=pending(folder)
    for line in log:
        if not line.startswith('VISIT '):continue
        key,ok,clicks,room,cash,groups,idle=json.loads(line[6:])
        assert ok and clicks>0 and key not in details
        method='controlled UI'
        if key=='otto-1-3-1':
            original=pursuit(campaign)
            assert groups==original[:1]
            groups=original
            method='campaign departure'
        hero,expected=samples[key]
        assert matched(expected,[n for _,ids in groups for n in ids]),key
        strict=any(matched(expected,ids) for _,ids in groups)
        details[key]=dict(hero=hero,method=method,single_scene=strict,expected=expected,observed=groups)
    hero,expected=samples['otto-matthew']
    got=matthew(duel)
    assert matched(expected,got)
    details['otto-matthew']=dict(hero=hero,method='London duel loss',single_scene=False,expected=expected,observed=got)
    assert samples.keys()==details.keys()
    print('ordered',len(details),'single',sum(r['single_scene'] for r in details.values()))
    print('multiple',[k for k,r in details.items() if not r['single_scene']])
    target.write_text(json.dumps(details,ensure_ascii=False,indent=2),encoding='utf8')

if __name__=='__main__':
    if len(sys.argv)==3:
        folder,target=map(Path,sys.argv[1:])
        rows=[r for r in build(folder) if r['key'] in pending(folder)]
        assert len(rows)==43
        target.write_text(json.dumps(rows),encoding='utf8')
    else:
        check(*map(Path,sys.argv[1:]))
