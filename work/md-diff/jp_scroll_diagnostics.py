"""Compare independent clocks after the run, never feeding timing data into play."""
import argparse
from pathlib import Path
import json
from collections import Counter


def write_boundaries(row):
    """Diagnostic only. Never changes the strict per-frame error count.
    Detect integer coordinates changing one frame before subcell bytes.
    Retain all candidates and any unmatched movement at the capture edge.
    """
    prev=[0,118,358,0,0]
    track=row['rom']
    committed=[]
    possible=[]
    for i,m in enumerate(track):
        if i+1<len(track):
            after=track[i+1]
            if (after[0]==m[0]+1 and m[3:5]==prev[3:5] and m[1:3]!=prev[1:3]
                and after[3:5]!=prev[3:5] and all(m[k] in (prev[k],after[k]) for k in (1,2))):
                possible.append(m[0])
                continue
        prev=m
        committed.append(m)
    gd=row['godot']
    return dict(possible_split_writes=possible,extra_moves=len(committed)-len(gd),
        differing_steps=sum(a[1:5]!=b[1:5] for a,b in zip(committed,gd)))


def analyse(traces, frames):
    directions = {r['heading'] for r in traces if r['idle']==0}
    if directions != set(range(8)) or len(frames)!=8:
        raise ValueError("Expected all eight original headings")
    result = []
    for row in traces:
        d = row["heading"]
        changes = []
        first_divergence = None
        if not row['idle']:
            track = frames[d]
            observed = [[i]+v[:4] for i,v in enumerate(track) if i and track[i-1][:4]!=v[:4]]
            if [v[:5] for v in row["rom"]]!=observed:
                raise ValueError("Source capture differs from control trajectory")
        for n,(rom,gd) in enumerate(zip(row['rom'],row['godot']),1):
            delta = gd[0]-rom[0]
            if rom[1:5]!=gd[1:5]:
                first_divergence = dict(step=n,rom=rom,godot=gd,weather_changed=rom[5:]!=gd[5:])
                break
            if delta==0:
                continue
            event = dict(step=n,rom_frame=rom[0],godot_frame=gd[0],delta=delta)
            if not row["idle"]:
                lo,hi = sorted((rom[0],gd[0]))
                event["pc"] = [hex(track[i][11]) for i in range(lo,hi)]
                event["path_loop_sample"] = any(0x3d0c8<=track[i][11]<=0x3d106 for i in range(lo,hi))
            changes.append(event)
        result.append(dict(idle=int(row["idle"]),heading=d,position_errors=row["errors"],
                           write_diagnostic=write_boundaries(row),
                           rom_count=len(row["rom"]),godot_count=len(row["godot"]),
                           first_divergence=first_divergence,changed_times_before_divergence=changes))
    return result


if __name__=="__main__":
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("frames",type=Path,help="Control input from jp_frame_trace.py")
    ap.add_argument("traces",type=Path,help="Optional second output argument of jp_scroll_inputs.gd")
    ap.add_argument("output",type=Path)
    args=ap.parse_args()
    results=analyse(json.loads(args.traces.read_text('utf8')),json.loads(args.frames.read_text('utf8')))
    base=[r for r in results if not r['idle']]
    changes=[e for r in base for e in r["changed_times_before_divergence"]]
    later=[r for r in results if r['idle'] and r['first_divergence']]
    print("Base",sum(r["rom_count"] for r in base),"moves",len(changes),"shifted",Counter(e['delta'] for e in changes))
    print("Early by >=3 with path loop",sum(e['delta']<=-3 and e["path_loop_sample"] for e in changes))
    print("Delayed starts with divergent coordinates",len(later),"different weather at first split",
          sum(r['first_divergence']['weather_changed'] for r in later),"mismatch frames on these runs",sum(r['position_errors'] for r in later))
    args.output.write_text(json.dumps(results,indent=1),encoding="utf8")
