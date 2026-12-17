"""Independently replay transition lists into all 360 samples, counting duplicate starts once."""
from pathlib import Path
import csv
import json
import sys

BATCHES = ["hold13w","blind13w","extra40w","fresh68w","stagger97","external126","reload151","seam190"]


def expand(events, start):
    samples = []
    for event in events:
        frame = int(event[0])
        if not len(samples)<frame<=360:
            raise ValueError(event)
        samples.extend([start]*(frame-1-len(samples)))
        start = event[1:5]
        samples.append(start)
    return samples+[start]*(360-len(samples))


def audit(root, tag, batches=None, output=None):
    unique = {}
    differences = []
    summary = []
    for batch in (BATCHES if batches is None else batches):
        inputs = json.loads((root/(batch+".json")).read_bytes())
        observations = json.loads((root/(tag+"-"+batch+".json")).read_bytes())
        log = (root/(tag+"-"+batch+".txt")).read_text("utf-8-sig")
        if "starts 144 first movement errors 0 reload errors 0" not in log or "ERROR:" in log:
            raise ValueError(batch)
        keys = set()
        for row, sampled in zip(inputs,observations,strict=True):
            key = (row["idle"],row["heading"])
            if key in keys or key!=(sampled["idle"],sampled["heading"]):
                raise ValueError(key)
            keys.add(key)
            rom = expand(sampled["rom"],row["position"])
            game = expand(sampled["godot"],row["position"])
            if rom != row["expected"]:
                raise ValueError(("ROM transition reconstruction",key))
            diff = [(i,a,b) for i,(a,b) in enumerate(zip(rom,game),1) if a!=b]
            if len(diff)!=sampled["errors"] or (not key[0] and diff):
                raise ValueError(("count or baseline drift",key))
            if key in unique:
                if unique[key]!=sampled:
                    raise ValueError(("repeat drift",key))
                continue
            unique[key]=sampled
            for frame, a, b in diff:
                differences.append([batch,*key,frame,*a,*b])
            summary.append([batch,*key,len(diff),diff[0][0] if diff else "",len(sampled["rom"]),len(sampled["godot"])])
        if len(keys)!=144 or len({i for i,h in keys})!=18 or any(h not in range(8) for i,h in keys):
            raise ValueError(batch)
    for name,head,rows in [
        ("cases","batch idle heading differences first md_transitions godot_transitions",summary),
        ("frames","batch idle heading frame md_x md_y md_fx md_fy godot_x godot_y godot_fx godot_fy",differences)]:
        with (root/((output or tag)+"-"+name+".tsv")).open("w",encoding="utf-8-sig",newline="") as f:
            writer=csv.writer(f,delimiter="\t")
            writer.writerow(head.split())
            writer.writerows(rows)
    print("unique cases",len(unique),"clean",sum(not r["errors"] for r in unique.values()),
          "frames",360*len(unique),"different",len(differences))
    return len(differences)


if __name__=="__main__":
    root,tag=Path(sys.argv[1]),sys.argv[2]
    extra=sys.argv[3:]
    raise SystemExit(int(audit(root,tag,extra or None,tag+"-extra" if extra else tag)!=0))
