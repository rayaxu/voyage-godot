"""Compare traced JP C8 dialogue instructions with Godot page spans.
No segment pairing across a save boundary and no inference of gameplay success from text.
"""
from pathlib import Path
import json, collections, sys, struct, zlib, argparse
from opening_compare import DEFAULT_ROM
data=Path(__file__).resolve().parents[2]/"voyage-catalog"/"data"
def load(name):
    return json.loads((data/(name+".json")).read_text('utf-8-sig'))

def ordered_samples(native, plays):
    """Only compare one uninterrupted native source against one Godot scene visit.
    An ordered subset does not prove missing pages, triggers or outcomes.
    """
    sources = collections.defaultdict(list)
    for row in native:
        sources[(row['file'], row['source'], row['save'])].append(row['msg'])
    visits = []
    for play in plays:
        previous = None
        for page in play['pages']:
            key = page['branch'], page['scene'], page['visit']
            if key != previous:
                visits.append(dict(run=play['run'], branch=key[0], scene=key[1],
                                   visit=key[2], ids=[]))
            previous = key
            if page['span']:
                lo, hi = page['span'][:2]  # optional offsets select text within the message
                visits[-1]['ids'].extend(range(lo, hi + 1))
    checks = []
    for (file, source, save), sample in sources.items():
        matches = []
        for visit in visits:
            # Never sort IDs. Repeated message instructions must match repeated reads.
            sequence = iter(visit['ids'])
            if all(msg in sequence for msg in sample):
                matches.append({k: v for k,v in visit.items() if k != 'ids'})
        checks.append(dict(file=file, source=source, save=save, messages=sample,
                           comparable=len(set(sample)) >= 2, ordered_matches=matches))
    return checks

def compare(native,logs,output):
    rom=DEFAULT_ROM.read_bytes()
    assert zlib.crc32(rom)==0xe040f0da
    ptrs=struct.unpack_from(">21I",rom,0x116ef4)
    catalogue=load('story_zh')['captains']
    checked={}
    tables={}
    for hero,entry in catalogue.items():
        if hero=='guild':continue
        idx=1+entry['scenario']
        assert len(entry['lines'])*2==ptrs[idx+8]-ptrs[idx+7]
        for i,line in enumerate(entry['lines']):
            address=ptrs[idx+14]+struct.unpack_from('<H',rom,ptrs[7+idx]+2*i)[0]
            assert int(line['id'])==i and line['rom']==address,(hero,i)
        checked[hero]=len(entry['lines'])
        mapping=load(hero+('_opening_map' if hero=='otto' else '_story_map'))
        tables[hero]=mapping['modules'] if hero=='joao' else {'campaign' if hero=='catalina' else hero:mapping}
    by_scenario={v['scenario']:k for k,v in catalogue.items()}
    jp=collections.defaultdict(list)
    for path in native:
        for raw in path.read_text('utf8').splitlines():
            src,save,frame,chapter,stage,scenario,pc,n,ptr=json.loads(raw)
            hero=by_scenario[scenario]
            assert ptrs[1+scenario]<=pc<ptrs[scenario+2] and rom[pc:pc+3]==b'\xc8'+n.to_bytes(2,'big')
            assert catalogue[hero]['lines'][n]['rom']==ptr
            jp[hero].append(dict(file=path.name,source=src,save=save,frame=frame,chapter=chapter,stage=stage,pc=pc,msg=n))
    result={}
    for hero in checked:
        jpids={e["msg"] for e in jp[hero]}
        plays=[]
        godot_ids=set()
        for path in logs:
            if path.stem!=hero:continue
            lines=path.read_text('utf8',errors='replace').splitlines()
            pages=[]
            previous=None
            visit=0
            for l in lines:
                if not l.startswith("JP_EVENT "): continue
                actor,branch,stage,scene,page,*span=json.loads(l[9:])
                if hero!=actor:raise ValueError(f"Wrong protagonist in {path}")
                if not scene:
                    previous=None
                    continue
                if previous is None or (branch, scene) != previous[:2] or page <= previous[2]:
                    visit+=1
                previous=(branch,scene,page)
                mapped=tables[actor][branch]['scenes'].get(scene,[])
                rng=list(map(int,span[0])) if span else (mapped[page] if page<len(mapped) else [])
                ids=list(range(rng[0],rng[1]+1)) if rng else []
                godot_ids.update(ids)
                pages.append(dict(visit=visit,branch=branch,stage=stage,scene=scene,page=page,span=rng,
                                  observed_in_jp=[i for i in ids if i in jpids]))
            ledgers=[json.loads(x[7:]) for x in lines if x.startswith('LEDGER ')]
            state='failed' if any("ERROR:" in x or x.startswith("FAIL {") for x in lines) else (
                'complete' if "FAILURES: 0" in lines and len(ledgers)==1 and ledgers[0].get("epilogue") is True else 'partial')
            plays.append(dict(run=path.parent.name,state=state,pages=pages))
        sequences=ordered_samples(jp[hero],plays)
        multiple=[check for check in sequences if check["comparable"]]
        summary=dict(addresses=checked[hero],jp_samples=len(jp[hero]),jp_unique=len(jpids),godot_unique=len(godot_ids),
                     shared=len(godot_ids & jpids),runs=[p['state'] for p in plays],
                     ordered=sum(bool(c['ordered_matches']) for c in multiple),multi_id_sources=len(multiple))
        result[hero]=dict(summary=summary,sequence_checks=sequences,jp=jp[hero],godot=plays,
                          jp_only=sorted(jpids-godot_ids),godot_only=sorted(godot_ids-jpids))
        print(hero,*summary.values())
    output.write_text(json.dumps(result,ensure_ascii=False,indent=1),encoding='utf8')

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument("output",type=Path)
    ap.add_argument("--native",nargs="+",required=True,type=Path)
    ap.add_argument("--logs",nargs="+",required=True,type=Path)
    args=ap.parse_args()
    compare(args.native,args.logs,args.output)
