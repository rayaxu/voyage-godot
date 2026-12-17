import sys,json
from pathlib import Path
def build(d):
    import json,collections
    rows=[]
    for file in ['ern14','gates14']:
        msgs=collections.defaultdict(list)
        for line in (d/(file+'.jsonl')).read_text('utf8').splitlines():
            row=json.loads(line)
            msgs[row[0]].append(row[7])
        for line in (d/(file+'.phases')).read_text('utf8').splitlines():
            name,a,b,n=json.loads(line)
            if file=='gates14' and not name.startswith('ernst-53-3-'):continue
            fields=name.split('-')
            rows.append(dict(tick=24 if file=='gates14' else int(fields[2]),chapter=a[0],fame=int(fields[-1]),progressed=a!=b,messages=msgs[name]))
    return rows
if __name__=="__main__":
    d=Path(sys.argv[1])
    (d/"ernst14.json").write_text(json.dumps(build(d)),encoding="utf8")
