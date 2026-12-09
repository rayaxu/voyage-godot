#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Import the port UI built in H:/AI/port_ui_godot into this project.

The source project treats its own root as the resource root (`res://scripts/…`,
`res://assets/…`, `res://shaders/…`). This project already uses those roots for
its own things, so the whole tree is copied to `voyage-catalog/port_ui/` and the
paths are rewritten to `res://port_ui/…`.

Re-run after the source project changes; the copy is idempotent.

    python import_port_ui.py --source H:/AI/port_ui_godot
"""
from __future__ import annotations

import argparse
import shutil
from pathlib import Path

HERE = Path(__file__).resolve().parent
CATALOG = HERE.parent.parent / "voyage-catalog"
TARGET = CATALOG / "port_ui"

COPY_DIRS = ["scripts", "assets", "shaders", "scenes"]
REWRITES = [
    ("res://assets/", "res://port_ui/assets/"),
    ("res://shaders/", "res://port_ui/shaders/"),
    ("res://scripts/", "res://port_ui/scripts/"),
]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", type=Path, default=Path("H:/AI/port_ui_godot"))
    args = ap.parse_args()
    if not args.source.is_dir():
        print("source project missing:", args.source)
        return 2

    for name in COPY_DIRS:
        src = args.source / name
        if not src.is_dir():
            print("skip missing", name)
            continue
        dst = TARGET / name
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)
        print("copied", name)

    changed = 0
    for path in TARGET.rglob("*"):
        if path.suffix not in {".gd", ".tscn", ".json", ".gdshader"}:
            continue
        text = path.read_text(encoding="utf-8")
        updated = text
        for old, new in REWRITES:
            updated = updated.replace(old, new)
        if updated != text:
            path.write_text(updated, encoding="utf-8")
            changed += 1
    print("rewrote paths in", changed, "files")
    print("->", TARGET)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
