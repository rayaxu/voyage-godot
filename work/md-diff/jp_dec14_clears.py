"""Audit the local Dec 14 campaign logs. No claim about MD progression."""
from pathlib import Path
from hashlib import sha256
import json
import sys


def lines(path):
    return path.read_text("utf-8-sig").splitlines()


def check_chain(root):
    links = [("six113","pietro154","pietro",2296),("anchor186","joao187","joao",7007),
             ("joao187","battle196","joao",7605)]
    for src, dst, actor, last in links:
        records = json.loads((root/dst/"input.json").read_bytes())
        if not records or max(r[1] for r in records) != last:
            raise ValueError(dst)
        for filename, seq, digest in records:
            save, = (root/src/actor).rglob(filename)
            blob = save.read_bytes()
            data = json.loads(blob)
            if digest != sha256(blob).hexdigest() or data["sequence"] != seq or data["game"]["captain_id"]!=actor:
                raise ValueError(save)
            if seq != last:
                continue
            game = data["game"]
            if last==7007:
                # Preserved while the original process was still running.
                entries=[json.loads(l[10:]) for l in lines(root/"exp142/joao.txt") if l.startswith("MILESTONE ")]
                if not any((e["day"],e["gold"],e["tick"],e["location"],e["adventure_fame"])==
                           (game["bank_elapsed_days"],game["balance"],game["seville_tick"],game["location"],40150)
                           for e in entries) or game["guild_jobs"]["job"]:
                    raise ValueError("Venice checkpoint")
            if last==7605 and not game["finale"]["battle_active"]:
                raise ValueError("final encounter")
            if last==2296 and game["pietro"]["stage"]!=11:
                raise ValueError("delivery")
            print(actor,src,dst,seq,digest)
    for hero, run, branch, stage in [
        ("ali","six113","ali",24),("catalina","six113","campaign",44),("ernst","six113","ernst",13),
        ("otto","otto113","otto",26),("pietro","pietro154","pietro",16),("joao","battle196","finale",9)]:
        log = lines(root/run/(hero+".txt"))
        if any("ERROR:" in l or l.startswith("FAIL ") for l in log) or log.count("FAILURES: 0")!=1:
            raise ValueError(run)
        ledger, = [json.loads(l[7:]) for l in log if l.startswith("LEDGER ")]
        events = [json.loads(l[9:]) for l in log if l.startswith("JP_EVENT ")]
        if not (events[-1][:4]==[hero,branch,stage,""] and ledger["epilogue"] is True
                and ledger["water_samples"]>0 and ledger["land_overlaps"]==0):
            raise ValueError(hero)
        if run in ("six113","otto113") and not any("New Game from Title" in l or "Select Otto and confirm" in l for l in log):
            raise ValueError(("opening",hero))
        print(hero,run,stage,ledger["days_elapsed"],ledger["water_samples"],"Godot epilogue")


if __name__=="__main__":
    check_chain(Path(sys.argv[1]))
