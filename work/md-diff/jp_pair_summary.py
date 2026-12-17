"""Validate the six paired prefixes independently. Never promote a prefix to a clear."""
from pathlib import Path
import csv
import json
import struct
import sys
import zlib

from jp_six_inputs import DEFAULT_ROM, HEROES


def read(path):
    return json.loads(path.read_text("utf-8-sig"))


def format_date(ymd):
    return "%04d-%02d-%02d" % tuple(ymd) if ymd else ""

def audit(folder, raw, overrides=()):
    if zlib.crc32(raw) != 0xe040f0da:
        raise ValueError("unexpected cartridge")
    pointers = struct.unpack_from(">21I", raw, 0x116ef4)
    table = []
    differences = 0
    live_stores = 0
    stock_errors = []
    catalogue = read(Path(__file__).resolve().parents[2]/"voyage-catalog/data/story_zh.json")["captains"]
    for scenario, hero in enumerate(HEROES):
        candidates = [directory for directory in overrides if (directory/hero/"result.json").exists()]
        if len(candidates)>1:
            raise ValueError(("ambiguous run",hero))
        selected = candidates[0] if candidates else folder
        report = read(selected / hero / "result.json")
        summary = report["summary"]
        source = Path(report["trace"])
        if source.name != hero or summary["role"] != hero or summary["scope"] != "prefix":
            raise ValueError(hero)
        native = [json.loads(s) for s in (source / "jp.jsonl").read_text("utf8").splitlines()]
        checks = read(source / "checks.json")
        elapsed = 0
        for start, count, *_ in read(source / "input.json"):
            if start != elapsed or count <= 0:
                raise ValueError((hero, "input", elapsed))
            elapsed += count
        if not native or elapsed != checks[-1]["frame"] or elapsed != summary["frames"] or len(checks) != summary["checks"]:
            raise ValueError((hero, "checkpoint"))
        previous = 0
        for item in checks:
            if item["frame"] <= previous or item["messages"] != sum(r[2] <= item["frame"] for r in native):
                raise ValueError((hero, item))
            previous = item["frame"]
        cursor = last = clock = splits = balance_diff = 0
        before = None
        for row in report["events"]:
            actor, branch, stage, scene, page, *_ = row["event"]
            if actor != hero or not scene or row["frame"] < clock or not row["span"]:
                raise ValueError((hero, row))
            clock = row["frame"]
            lo, hi = map(int, row["span"][:2])
            key = (branch, scene, page)
            if not row["paired"]:
                # Extra pages require explicit, adjacent pieces of the same message.
                if not (before and before[0] == (branch, scene, page-1) and len(row["span"]) == 4
                        and len(before[1]) == 4 and before[1][:2] == row["span"][:2]
                        and before[1][3] < row["span"][2] and lo == hi
                        and not any(s.strip() for s in catalogue[hero]["lines"][lo]["jp"].split("/")
                                    [before[1][3]+1:row["span"][2]])):
                    raise ValueError((hero, "unpaired page", row, before))
                splits += 1
            for event in row["paired"]:
                if "stores" in row and event.get("stores") and event["stores"][0]!=255:
                    # 0xff denotes the cartridge's vacant fleet slot before
                    # the first ship. Never treat that record as live stores.
                    live_stores += 1
                    if row["stores"] != event["stores"]:
                        stock_errors.append((hero,scene,event["msg"],row["stores"],event["stores"]))
                if "stores" in row and (hero, scene) in {
                        ("otto","scout"), ("otto","launch"), ("catalina","briefing"), ("joao","stowaway")}:
                    if (event.get("md_tick"),row["tick"])!=(48,0) or row["stores"]!=event.get("stores"):
                        raise ValueError(("first midnight stocks or half-hour", hero, scene, row))
                recording = native[cursor]
                role, boot, frame, chapter, step, route, pc, msg, offset = recording
                if (role, boot, route) != (hero, "boot", scenario) or not last < frame <= elapsed:
                    raise ValueError(recording)
                if (event["id"], event["frame"], event["pc"], event["msg"]) != (cursor, frame, pc, msg):
                    raise ValueError((recording, event))
                if event["phase"][:2] != [chapter,step] or not lo <= msg <= hi:
                    raise ValueError((recording, row))
                ix = 1+scenario
                if not (pointers[ix] <= pc < pointers[ix+1] and raw[pc:pc+3] == b"\xc8"+msg.to_bytes(2,"big")):
                    raise ValueError(("instruction", recording))
                pos = pointers[ix+7]+msg*2
                if pos >= pointers[ix+8] or offset != pointers[ix+14]+struct.unpack_from("<H", raw, pos)[0]:
                    raise ValueError(("pointer", recording))
                balance_diff += int(event["cash"] != row["gold"])
                table.append([selected.name,hero,cursor,frame,hex(pc),msg,chapter,step,event["port"],event["cash"],
                              clock,branch,stage,scene,page,row["location"],row["day"],format_date(row.get("date")),
                              format_date(event.get("md_date")),row["tick"],row["gold"],event.get("md_tick","")])
                cursor += 1
                last = frame
            before = (key,row["span"])
        if (report["unpaired"] or not cursor == len(native) == summary["matched"] == summary["jp"]
                or len(report["events"]) != summary["pages"] or summary["pages"]-splits != summary["paired_pages"]):
            raise ValueError(summary)
        if report.get("room_aliases") or report.get("entry_time_differences"):
            print(hero, "door aliases",len(report.get("room_aliases",[])), "entry clock differences",len(report.get("entry_time_differences",[])))
        if hero in ("pietro","catalina","joao") and checks[-1]["port"]==0 and checks[-1]["inside"]:
            end=report.get("landing") or {}
            fields=["md_frame","port","slot","gold"]
            if [end.get(k) for k in fields]!=[elapsed,0,1,checks[-1]["cash"]] or end["godot_frame"]<clock:
                raise ValueError(("unverified Lisbon landing",hero,end))
            if end.get("date")!=end.get("md_date") or end["md_tick"]!=end["godot_tick"] or end["md_stores"]!=end["stores"]:
                raise ValueError(("arrival clock or stores",hero,end))
            print("Landing", hero, "MD tick", end["md_tick"], "Godot tick", end["godot_tick"])
        if hero=="otto" and (selected/hero/"first_board.json").exists():
            board=read(selected/hero/"first_board.json")
            if board.get("date")!=board.get("md_date") or board.get("differences"):
                raise ValueError(("deployment",board.get("differences"),board.get("date"),board.get("md_date")))
        differences += balance_diff
        print(selected.name,hero, elapsed, len(checks), cursor, summary["pages"], splits, balance_diff, summary["stop"])
    with (folder / "paired.tsv").open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.writer(f,delimiter="\t")
        writer.writerow("run hero index md_frame pc msg chapter step port md_cash godot_frame branch stage scene page location day godot_date md_date tick godot_cash md_tick".split())
        writer.writerows(table)
    print("Paired prefix events",len(table))
    dated=[r for r in table if r[-4] or r[-5]]
    date_errors=[(r[1],r[5],r[-5],r[-4],r[-3],r[-1]) for r in dated if r[-4]!=r[-5]]
    print("Paired calendar dates",len(dated),"raw differences",len(date_errors))
    for hero in HEROES:
        timed=[r for r in table if r[1]==hero and r[-1]!=""]
        if timed:
            failures=[r for r in timed if r[-1]!=r[-3]]
            print(hero, "different half-hour slots",len(failures),"/",len(timed),
                  "first msg" if failures else "",failures[0][5] if failures else "")
    # Keep the raw columns. JP can display tick 48 while the day change is
    # in progress. Only count the verified first-watch scenes separately.
    raw=[r for r in table if r[-1]!="" and r[-1]!=r[-3]]
    rollover=[r for r in raw if r[-1]==48 and r[-3]==0 and
              (r[1],r[13]) in {("otto","scout"),("otto","launch"),("catalina","briefing"),("joao","stowaway")}]
    print("Raw tick differences",len(raw),"including JP 48 vs Godot 0 at verified midnight scenes",len(rollover),
          "other differences",len(raw)-len(rollover))
    print("Crew, water, food and payroll at live ship events",live_stores,"mismatches",len(stock_errors))
    if date_errors or (dated and len(dated)!=len(table)):
        raise ValueError(("calendar differences or incomplete dates",date_errors[:5]))
    if dated and len(raw)!=len(rollover):
        raise ValueError(("half-hour differences outside midnight",len(raw)-len(rollover)))
    if stock_errors:raise ValueError(("live stores",stock_errors[:10]))
    if differences:
        raise ValueError(("cash differences",differences))


if __name__ == "__main__":
    # Explicit per-hero reruns replace whole records, never individual events.
    audit(Path(sys.argv[1]), DEFAULT_ROM.read_bytes(), list(map(Path,sys.argv[2:])))
