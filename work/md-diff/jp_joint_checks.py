"""Compare the 20 multi-scene samples to longer unmodified-ROM observations.
Use the outcome from jp_visit_results.py and the *same* visible visit log.
The only suffix starts are the original Ali mid-dialogue snapshots.
"""
import sys,json
from pathlib import Path
from collections import defaultdict

def capture(source):
    messages=defaultdict(list)
    for line in source.read_text('utf8').splitlines():
        r=json.loads(line)
        messages[r[0]].append(r)
    phases={}
    for line in source.with_suffix('.phases').read_text('utf8').splitlines():
        key,initial,final,count,cash=json.loads(line)
        assert key not in phases and count==len(messages[key]) and count>0
        phases[key]=(initial,final,cash)
    return messages,phases

def debt_cases(source,target):
    messages,phases=capture(source)
    cases=[]
    for key,(before,after,history) in phases.items():
        if not key.startswith('debt-'):continue
        assert before==[1,0,0] and after[:2]==[1,0]
        # The automatic C button can order a drink or ship service once the
        # dialogue closes. Stop the purse comparison at the last message.
        rows=messages[key]
        cash=[amount for frame,amount in history if frame<=rows[-1][2]]
        cases.append(dict(key=key,hero="ali",expected=[z[7] for z in rows],debts=after[2],cash=cash))
    assert len(cases)==20
    target.write_text(json.dumps(cases),encoding='utf8')

def house_cases(source,target):
    messages,phases=capture(source)
    rows=[]
    for amount in [5019999,5020000]:
        key=f'ali-{amount}'
        start,finish,history=phases[key]
        assert start==[5,2,3] and finish==[5,2+int(amount==5020000),3]
        assert history==[[0,amount]]
        rows.append(dict(key=key,hero="ali",expected=[z[7] for z in messages[key]],exact=True))
    target.write_text(json.dumps(rows),encoding="utf8")

def compare(source,visits,results,target):
    messages,phases=capture(source)
    values=dict(json.loads(line[11:]) for line in visits.read_text("utf8").splitlines() if line.startswith("VISIT_CASH "))
    # Full entry or independently known first C8 in an in-progress save.
    starts={'inn-optional-5':120,'inn-optional-6':121,'inn-optional-7':122,
            'pietro-offer-0':206,'pietro-offer-17':222,'pietro-offer-18':223,
            'pietro-offer-19':223,'pietro-offer-20':224}
    checks={}
    for key,row in json.loads(results.read_text("utf8")).items():
        if row["single_scene"]:continue
        groups=row['observed']
        ids=groups if key=='otto-matthew' else [n for _,g in groups for n in g]
        raw=[z[7] for z in messages[key]]
        initial,final,cash=phases[key]
        offset=0
        if key in starts:
            offset=ids.index(starts[key])
            assert offset>0 and ids.count(starts[key])==1
            reference="inn-optional-0" if key.startswith("inn-") else "debt-3-20000"
            assert [z[7] for z in messages[reference]]==ids,key
        assert raw==ids[offset:],(key,raw,ids[offset:])
        if key!='otto-matthew':
            amounts=values[key]
            if key.startswith('pietro-offer-') and key!='pietro-offer-0':
                assert amounts[:2]==[20000,10000]
                amounts=amounts[1:]
            assert [z[1] for z in cash]==amounts,(key,amounts,cash)
        checks[key]=dict(offset=offset,exact_messages=len(raw),phase_before=initial,
                         phase_after=final,cash_checked=key!='otto-matthew',source=row['method'])
    assert len(checks)==20 and sum(int(v['offset']>0) for v in checks.values())==8
    target.write_text(json.dumps(checks,indent=2),encoding="utf8")
    print("12 entire sequences, 8 fixed suffixes, messages",sum(v["exact_messages"] for v in checks.values()))

if __name__=="__main__":
    if not __debug__:raise RuntimeError("Assertions must be enabled")
    paths=list(map(Path,sys.argv[1:]))
    if len(paths)==3:
        debt_cases(*paths[:2])
        house_cases(paths[0],paths[2])
    else:
        (debt_cases if len(paths)==2 else compare)(*paths)
