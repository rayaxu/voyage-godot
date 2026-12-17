"""Audit the two Ali controller runs and the exact input save between them."""
from hashlib import sha256
from pathlib import Path
import json,sys

def verify(start,resume):
    def data(p):
        lines=(p/'ali.txt').read_text('utf8').splitlines()
        assert not any('ERROR:' in l for l in lines)
        ledger,=[json.loads(l[7:]) for l in lines if l.startswith('LEDGER ')]
        assert ledger['land_overlaps']==0 and ledger['water_samples']>0
        return lines,ledger
    old,x=data(start)
    new,y=data(resume)
    assert "STEP Confirm Ali's name" in old
    errors=[json.loads(l[5:])['failure'] for l in old if l.startswith("FAIL {")]
    assert len(errors)==1 and errors[0].startswith('The real helm could not leave the channel')
    assert x['guild_jobs_completed'] and x['bank_interest']>0 and len(x['trades'])>2
    filename,seq,digest=json.loads((resume/'input.json').read_text('utf8'))
    source=max((start/'ali').rglob('joao-auto-*.json'),key=lambda p:json.loads(p.read_bytes())['sequence'])
    assert source.name==filename and sha256(source.read_bytes()).hexdigest()==digest
    saved=json.loads(source.read_bytes())
    assert saved['sequence']==seq and saved['game']['ali']['stage']==3
    assert any(l.startswith('RESUMED ') for l in new)
    assert any('Docked at 但泽' in l for l in new)
    assert 'FAILURES: 0' in new and not any(l.startswith("FAIL {") for l in new)
    assert x['stages']==list(range(4)) and y['stages']==list(range(3,25))
    assert y['epilogue'] and y['ali']['debts']==15 and y['ali']['pietro'] and y['ali']['stage']==24
    assert len(x['saves_verified'])+len(y['saves_verified'])>=2
    print(json.dumps(dict(stages=25,sequence=seq,sha256=digest,elapsed=y['days_elapsed'],
        water_samples=x['water_samples']+y['water_samples'],epilogue_phase=y['epilogue_phase'],
        saves=len(x['saves_verified'])+len(y['saves_verified']))))

if __name__=='__main__':
    if not __debug__:raise RuntimeError("Assertions must be enabled")
    verify(*map(Path,sys.argv[1:]))
