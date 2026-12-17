"""Replay selected Godot campaigns in private working directories, leaving user saves alone."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor

HERE = Path(__file__).resolve().parent
WORK = HERE.parent
ROOT = WORK.parent
HEROES = "joao otto ali catalina ernst pietro".split()


def prepare(folder, local_jobs=False, expedition=False):
    # Changes are confined to the input drivers. Check their original text before applying.
    folder.mkdir(parents=True, exist_ok=False)
    inputs = json.loads((HERE / "jp_campaign_inputs.json").read_text("utf8"))
    for hero in HEROES:
        name = f"{hero}_full_campaign_bot_qa.gd"
        source = (WORK / "asset-audit" / name).read_text("utf-8-sig")
        for before, after in inputs[hero]:
            if source.count(before) != 1:
                raise RuntimeError(f"{hero}: the driver changed; review jp_campaign_inputs.json")
            source = source.replace(before, after, 1)
        if expedition and hero=='joao':
            # Keep earning real guild fees in Venice before committing to Africa.
            # Vary the departure watch on a shipwreck retry.
            for old, new in [
                ("while view.game.adventure_fame < target:",
                 "while view.game.adventure_fame < target or (target==16000 and view.game.balance<380000):"),
                ("if not await _leave() or not await _sleep(8):\n\t\t\treturn false\n\treturn _expect(false, \"The fleet could not",
                 "if not await _leave() or not await _sleep([22,18,0,4,14,8][attempt%6]):\n\t\t\treturn false\n\treturn _expect(false, \"The fleet could not"),
            ]:
                if source.count(old)!=1: raise ValueError(old)
                source=source.replace(old,new)
        if local_jobs:
            # Otto inherits João's debt collector. Avoid spending the whole
            # deposit on long routes while working up to the figurehead.
            if hero == "joao":
                before = "if port == VENICE or (distance > 0 and distance <= (180 if visit < 12 else 260)):"
                assert source.count(before)==source.count("for visit in 24:")==1
                source = source.replace(before,"if port in [VENICE,14] or (visit>=16 and distance>0 and distance<=160) or (visit>=26 and distance>0 and distance<=250):").replace("for visit in 24:", "for visit in 36:")
            if hero == "otto":
                before = "if fame_jobs == 8 and not await _fit_figurehead():"
                assert source.count(before)==1
                source = source.replace(before, "if fame_jobs >= 8 and view.game.balance >= 50000 and not await _fit_figurehead():")
        save = folder / hero
        save.mkdir()
        expected = json.dumps(save.as_posix().lower(), ensure_ascii=False)
        source, n = re.subn(r'(?m)^(const (?:APP_DATA|OTTO_APPDATA) := )".*"$',
                            lambda m: m[1] + expected, source)
        if n != 1:
            raise ValueError(f"{hero}: no unique isolated save guard")
        source = source.replace('get_script().resource_path.get_base_dir().path_join("../godot-4.5.2")',
                                json.dumps((WORK / "godot-4.5.2").as_posix(), ensure_ascii=False))
        if hero != "otto":  # Otto inherits João's process callback.
            source += (HERE / "jp_observe.gd.inc").read_text("utf8")
        if hero=="ali":
            # A waypoint is a water *cell*. Fractional Y inside that cell
            # must not cause the helm driver to steer north into land.
            source=source.replace("var offset := sea._longitude_delta(start, next)",
                                  "var offset := sea._longitude_delta(start.floor(), next)")
            source=source.replace("var direction: Vector2 = choice[1]",
                                  "var direction: Vector2 = choice[1]\n\t\tif direction==Vector2.ZERO:continue")
        # Wait at anchor using the live clock. Do not call story methods or set ticks.
        if hero in ("otto","catalina"):
            token = "super._depart(days, test_steppers)" if hero=="otto" else "_depart()"
            needle = "await "+token+" or not await _resolve_story():"
            if needle not in source: raise RuntimeError("missing first midnight: "+hero)
            source = source.replace(needle, "await "+token+" or not await _await_first_watch() or not await _resolve_story():", 1)
            condition = "view.game.otto.stage not in [Otto.SCOUT,Otto.LAUNCH] or not view.game.otto.scene.is_empty()" if hero=="otto" else "view.game.campaign.stage != C.BRIEFING or not view.game.campaign.scene.is_empty()"
            source += "\nfunc _await_first_watch() -> bool:\n\tfor step in 900:\n\t\tif "+condition+":return true\n\t\tawait process_frame\n\treturn _expect(false, \"First midnight dialogue missing\")\n"
        (folder / name).write_text(source, encoding="utf8")


def play(folder, godot, hero, *, opening=False):
    script = folder / f"{hero}_full_campaign_bot_qa.gd"
    log = folder / f"{hero}.txt"
    cmd = [godot, "--headless", "--fixed-fps", "60", "--path", ROOT / "voyage-catalog",
           "--log-file", folder / f"{hero}.log", "--script", script, "--quit-after", "2000000"]
    with log.open("wb") as f:
        result = subprocess.run(cmd, env=dict(os.environ, APPDATA=str(folder / hero)),
                                stdout=f, stderr=subprocess.STDOUT, cwd=ROOT,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    lines = log.read_text("utf8", errors="replace").splitlines()
    ok = (result.returncode == 0 and "FAILURES: 0" in lines and
          any(x.startswith("LEDGER ") for x in lines) and
          not any("ERROR:" in x or x.startswith("FAIL {") for x in lines))
    if opening:
        ok = (hero == "otto" and result.returncode == 0 and
              "JOINED true failures 0" in lines and
              not any("ERROR:" in x or x.startswith("FAIL {") for x in lines))
    print(hero, "pass" if ok else "inspect", log, flush=True)
    return ok


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="A new, non-existing directory")
    parser.add_argument("--godot", type=Path)
    parser.add_argument("--heroes", nargs="+", choices=HEROES, default=HEROES)
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument('--expedition',action='store_true',help='Earn an Atlantic voyage reserve through guild jobs')
    args = parser.parse_args()
    dest = args.output.resolve()
    prepare(dest, local_jobs=args.heroes==["otto"], expedition=args.expedition)
    if args.godot:
        with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
            results = list(pool.map(lambda h: play(dest, args.godot.resolve(), h), dict.fromkeys(args.heroes)))
        raise SystemExit(int(not all(results)))
