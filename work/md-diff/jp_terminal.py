"""Check the final automatic slots on the same build. All writes go to new profiles."""
from pathlib import Path
import sys, os, subprocess, json, shutil
from concurrent.futures import ThreadPoolExecutor

HERE = Path(__file__).resolve().parent

def check(pair):
    hero, path = pair
    app = output / hero
    slot = Path(path)
    assert slot.name in ("joao-auto-0.json", "joao-auto-1.json")
    dest = app / "Godot" / "app_userdata" / "大航海时代 II"
    dest.mkdir(parents=True, exist_ok=False)
    shutil.copyfile(slot, dest / slot.name)
    cmd = [engine, "--headless", "--fixed-fps", "60", "--path", HERE.parents[1] / "voyage-catalog",
           "--log-file", app / "ending.log", "--script", HERE / "jp_terminal.gd",
           "--quit-after", "900", "--", hero, str(app)]
    with (app / "result.txt").open("wb") as log:
        result = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT,
                                env=dict(os.environ, APPDATA=str(app)),
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    lines = (app / "result.txt").read_text("utf8", errors="replace").splitlines()
    ok = (result.returncode == 0 and f"{hero} ending to title true" in lines
          and not any("ERROR:" in line for line in lines))
    print(hero,ok,lines[-1][:80] if lines else "no output",flush=True)
    return ok

if __name__ == "__main__":
    engine = Path(sys.argv[1]).resolve()
    files = json.loads(Path(sys.argv[2]).read_text("utf-8-sig"))
    assert set(files) == {"joao","ali","otto","catalina","ernst","pietro"}
    output = Path(sys.argv[3]).resolve()
    output.mkdir(parents=True, exist_ok=False)
    with ThreadPoolExecutor(2) as pool:
        done = list(pool.map(check, files.items()))
    raise SystemExit(int(not all(done)))
