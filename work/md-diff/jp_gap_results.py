"""Revalidate the frozen JP gaps. Keep multiscene and targeted checks separate
from single-visit results in jp_event_match.py."""
from pathlib import Path
import json,sys
from jp_gap_replays import build

def read(path):
    return path.read_text("utf8",errors="replace").splitlines()

def matched(expected, seen):
    cursor=iter(seen)
    return all(msg in cursor for msg in expected)

def matthew(log):
    # One visit, no stitching between attempts or saves. The defeat and the
    # join must occur in order; victory replays use a different page range.
    lines=read(log)
    start=next(i for i,s in enumerate(lines) if s=='JP_EVENT ["otto","otto",3,"matthew",0]')
    end=next(i for i,s in enumerate(lines[start:],start) if s=='JP_EVENT ["otto","otto",4,"",0]')
    visit=lines[start:end]
    assert any("Matthew duel loss" in s for s in visit)
    assert not any(s.startswith(('FAIL ','ERROR:','SCRIPT ERROR:')) or 'reload:' in s.lower() for s in visit)
    mapping=json.loads((Path(__file__).resolve().parents[2]/"voyage-catalog/data/otto_opening_map.json").read_text('utf-8-sig'))['scenes']
    seen=[]
    for line in visit:
        if line.startswith('JP_EVENT '):
            hero,branch,stage,scene,page=json.loads(line[9:])
            assert hero==branch=='otto' and stage==3
            if scene:
                assert scene in ['matthew','matthew_loss','matthew_joins']
                span=mapping[scene][page]
                if span:seen.extend(range(span[0],span[1]+1))
    return seen

def compare(folder,log,duel,output):
    baseline=json.loads((folder/'events16.json').read_text("utf8"))
    checks=build(folder)
    rows=read(log)
    assert not any(s.startswith(('FAIL','ERROR:','SCRIPT ERROR:')) for s in rows)
    assert any(s.startswith('Matched 57/57 ') and s.endswith('failures 0') for s in rows)
    tests=[json.loads(l[4:]) for l in rows if l.startswith("GAP ")]
    assert len(tests)==len(checks)
    for row,(hero,key,passed,seen) in zip(checks,tests):
        assert row['key']==key and hero==row['hero'] and passed
        row.update(observed=seen,method="controlled")
    original=next(r for r in baseline['otto']['sequence_checks'] if r['source']=='otto-matthew')
    checks.append(dict(hero='otto',key='otto-matthew',expected=original['messages'],observed=matthew(duel),method="UI duel"))
    assert len(checks)==58
    for row in checks:
        row['ordered']=matched(row['expected'],row['observed'])
    output.write_text(json.dumps(checks,ensure_ascii=False,indent=1),encoding='utf8')
    print('Ordered samples',sum(r['ordered'] for r in checks),'of',len(checks))
    if not all(r['ordered'] for r in checks):raise SystemExit(1)

if __name__=="__main__":
    compare(*map(Path,sys.argv[1:]))
