"""Audit a new-game playthrough continued from its own final autosave."""
from hashlib import sha256
from pathlib import Path
import json,sys

def verify(start,resume,terminal):
    def data(p):
        lines=(p/'otto.txt').read_text('utf8').splitlines()
        assert not any('ERROR:' in l for l in lines)
        ledger,=[json.loads(l[7:]) for l in lines if l.startswith('LEDGER ')]
        assert ledger['captain']=='otto' and ledger['land_overlaps']==0
        return lines,ledger
    a,x=data(start)
    b,y=data(resume)
    assert 'STEP Select Otto and confirm his name' in a
    assert [json.loads(l[5:])['failure'] for l in a if l.startswith('FAIL {')]==[
        'The fleet could not reach port 58 after twelve departures.']
    assert x['on_time']==x['guild_jobs_completed']==186
    filename,seq,digest=json.loads((resume/'input.json').read_text("utf8"))
    source=max((start/'otto').rglob('joao-auto-*.json'),key=lambda p:json.loads(p.read_bytes())['sequence'])
    assert filename==source.name and sha256(source.read_bytes()).hexdigest()==digest
    r=json.loads(source.read_bytes())
    g=r['game']
    assert r['sequence']==seq and g['otto']['stage']==22 and g['location']=='port_62'
    stamp=next(json.loads(l[10:]) for l in b if l.startswith('MILESTONE '))
    assert (stamp['location'],stamp['day'],stamp['gold'],stamp['piracy_fame'])==(
        g['location'],g['bank_elapsed_days'],g['balance'],x['piracy_fame'])
    assert x['gold']==g['balance'] and x['days_elapsed']==g['bank_elapsed_days']
    assert x['stages'][-1]==y['stages'][0]=='CHALLENGE'
    assert len(x['stages'])==23 and len(y['stages'])==5
    stages=x['stages']+y['stages'][1:]
    observed=[json.loads(l[9:])[2] for l in a+b if l.startswith("JP_EVENT ")]
    assert list(dict.fromkeys(observed))==list(range(27))
    wins=x['battles_won']+y['battles_won']
    assert [w.split(' / ')[0] for w in wins]==['FIRST_BATTLE','ARMADA_ONE','ARMADA_TWO','LAST_BATTLE']
    assert 'FAILURES: 0' in b and y['epilogue'] and y['ending_at_london_palace']
    end=terminal/'otto'
    slot=max((resume/'otto').rglob('joao-auto-*.json'),key=lambda p:json.loads(p.read_bytes())['sequence'])
    assert any(p.read_bytes()==slot.read_bytes() for p in end.rglob(slot.name))
    result=(end/'result.txt').read_text('utf8')
    assert 'otto ending to title true' in result and all('otto phase '+str(i) in result for i in range(4))
    print(json.dumps(dict(stages=stages,slot=seq,sha256=digest,wins=wins,day=y['days_elapsed'],
        sea_samples=x['water_samples']+y['water_samples'],final_sequence=json.loads(slot.read_bytes())['sequence'],
        phases=4,returned_to_title=True),ensure_ascii=False))
if __name__=='__main__':
    verify(*map(Path,sys.argv[1:]))
