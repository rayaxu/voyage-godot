"""Replay JP MD and the live Godot view with a barrier after each action or sea frame."""
import argparse
from contextlib import closing
import json
import os
from pathlib import Path
import subprocess
import time

import capture_md_golden as md

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def state(p):
    return dict(cash=(p.word(0x678) << 16) + p.word(0x67A), crew=p.word(0x17FE),
                water=p.word(0x3F32), food=p.word(0x3F34), tick=p.byte(0xA95B),
                dairy=p.byte(0x3F3F) if p.byte(0x3F48) == 11 else 0,
                at_sea=p.byte(0x17) == 255, xy=[p.word(0x17D2), p.word(0x17D4)])


class Pair:
    def __init__(self, out, exe):
        self.out, self.seq = out, 0
        self.log = (out / "pairs.jsonl").open("w", encoding="utf-8")
        with (out / "godot.log").open("w", encoding="utf-8") as log:
            self.proc = subprocess.Popen([
                exe, "--path", ROOT / "voyage-catalog", "--fixed-fps", "60",
                "--rendering-method", "gl_compatibility", "--audio-driver", "Dummy",
                "--minimized", "--script", HERE / "paired_replay.gd", "--", out
            ], stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ, APPDATA=str(out)))

    def send(self, action, capture):
        self.seq += 1
        request = self.out / "request.json"
        response = self.out / "response.json"
        temp = self.out / "next.json"
        temp.write_text(json.dumps(dict(seq=self.seq, action=action, capture=capture)), encoding="utf-8")
        until = time.monotonic() + 90
        while True:
            try:
                temp.replace(request)
                break
            except PermissionError:
                if time.monotonic() >= until:
                    raise
                time.sleep(0.002)
        if action == "quit":
            return
        while time.monotonic() < until:
            if self.proc.poll() is not None:
                raise RuntimeError(f"Godot stopped during {action}. See {self.out / 'godot.log'}")
            try:
                reply = json.loads(response.read_text(encoding="utf-8"))
                if reply["seq"] == self.seq:
                    if reply["errors"]:
                        raise RuntimeError(reply["errors"])
                    return reply["state"]
            except (OSError, json.JSONDecodeError):
                pass
            time.sleep(0.002)
        raise TimeoutError((self.seq, action))

    def close(self):
        self.log.close()
        if self.proc.poll() is None:
            self.send("quit", False)
            self.proc.wait(timeout=20)

    def sync(self, p, group, op, shot=None, frame=None):
        original = state(p) if group != "title" else {}
        if shot is not None:
            shot.save(self.out / f"md-{self.seq+1:04d}.png")
        if op == "dock":
            original.update(port=p.byte(0x17), town_cell=p.town_cell())
        live = self.send(op, shot is not None)
        fields = set(original) & set(live)
        if not original.get("at_sea"):
            fields.discard("xy")
        differences = sorted(k for k in fields if original[k] != live[k])
        record = dict(seq=self.seq, group=group, op=op, frame=frame, capture=shot is not None,
                      md=original, godot=live, compared=sorted(fields), differences=differences)
        self.log.write(json.dumps(record, ensure_ascii=False) + "\n")
        self.log.flush()
        if shot is not None:
            print(self.seq, group, op, frame, differences, flush=True)


def run(pair):
    class Title(md.Capture):
        def screenshot(self, name, **kwargs):
            frame = self.player.frame()
            if name not in ("push_start", "name_entry"):
                pair.sync(self.player, "title", name, frame)

    with closing(md.Emulator()) as p:
        md.title(p, Title(1, p))
    with closing(md.Emulator()) as p:
        cap = {i: md.Capture(i, p) for i in range(2, 13)}
        _, late = md.capture_opening(p, cap, md.original_opening())
        ship = md.prepare_ship(p, cap[6], late)
        md.approach_counter(p, ship, "market")
        pair.sync(p, "market", "market", p.frame())
        md.sequence(p, "cc", 90)
        p.run(1)
        md.sequence(p, "ccc", 90)
        p.run(1)
        md.sequence(p, "c", 90)
        pair.sync(p, "market", "buy_offer", p.frame())
        md.sequence(p, "ruc")
        pair.sync(p, "market", "buy", p.frame())
        md.sequence(p, "bdc", 90)
        p.run(1)
        md.sequence(p, "cc", 90)
        pair.sync(p, "market", "sell_offer", p.frame())
        md.sequence(p, "uc", 90)
        pair.sync(p, "market", "sell", p.frame())
        pier = md.prepare_pier(p, ship)
        for item, keys in (("water", "dcdcc"), ("food", "dcdcrc")):
            p.rewind(pier)
            pair.sync(p, item, "pier", p.frame())
            md.sequence(p, keys)
            p.run(1)
            md.sequence(p, "ruc")
            pair.sync(p, item, item, p.frame())
        sea = md.sail(p, cap[10], pier)
        route = "".join(k * 8 + "n" * 8 for k in md.ROUTE)
        suffix = "n" + "".join(k * 8 + "n" * 8 for k in "rrrruu") + "u"*20 + "n"*31
        for name, frames in (("idle", "n"*64), ("tap", "d"*8 + "n"*56),
                             ("hold", "d"*64), ("route", route + suffix)):
            p.rewind(sea)
            pair.sync(p, name, "sea", p.frame(), 0)
            for i, key in enumerate(frames, 1):
                # Capturing is part of this retro_run call and adds no extra frame.
                take = i in (8, 16, 64, len(route), len(frames))
                p.capture = take
                p.run(1, *([] if key == "n" else [md.DIRECTIONS[key]]))
                p.capture = False
                pair.sync(p, name, "frame_" + key, p.screen.copy() if take else None, i)

        p.press("md_c", 2040)
        if p.byte(0x17) != 1:
            raise RuntimeError("JP original did not reach Seville after confirmation")
        pair.sync(p, "arrival", "dock", p.frame())


def make_viewer(out):
    records = (out / "pairs.jsonl").read_text(encoding="utf-8").splitlines()
    shots = [row for row in map(json.loads, records) if row["capture"]]
    template = (HERE / "paired_viewer.html.in").read_text(encoding="utf-8")
    data = json.dumps(shots, ensure_ascii=False).replace("<", r"\u003c")
    (out / "index.html").write_text(template.replace("__SHOTS__", data), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path, help="A new directory for this run")
    parser.add_argument("--godot", default="F:/dsh/tools/Godot_v4.5.2-stable_win64_console.exe")
    args = parser.parse_args()
    path = args.output.resolve()
    path.mkdir(parents=True, exist_ok=False)
    md.OUT = path / "setup"
    with closing(Pair(path, args.godot)) as session:
        run(session)
    make_viewer(path)
