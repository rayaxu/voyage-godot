"""Build controlled replay inputs from the pre-fix report and companion JP phase logs."""
from pathlib import Path
import json,sys

def build(folder):
    rows=[]
    for hero,report in json.loads((folder/'events16.json').read_text('utf8')).items():
        for test in report['sequence_checks']:
            if not test['comparable'] or test['ordered_matches']:continue
            key=test['source'] if test['save']=='entry' else test['save']
            # Matthew needs a live duel. Check it from a real campaign separately.
            if key=='otto-matthew':continue
            a,b=[],[]
            if test['save']=='entry':
                phases=(folder/test['file']).with_suffix('.phases').read_text('utf8').splitlines()
                hits=[json.loads(l) for l in phases if json.loads(l)[0]==key]
                assert len(hits)==1
                _,a,b,_=hits[0]
            rows.append(dict(hero=hero,key=key,start=a,finish=b,expected=test['messages']))
    assert len(rows)==57
    return rows

if __name__=='__main__':
    Path(sys.argv[2]).write_text(json.dumps(build(Path(sys.argv[1]))),encoding='utf8')
