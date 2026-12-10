#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 ernst_story.gd 里内联的 const LINES := {...} 换成 preload 的 JSON。"""
from __future__ import annotations

from pathlib import Path

PATH = Path(r"F:\dsh\voyage-godot\voyage-catalog\ernst_story.gd")


def main() -> int:
    text = PATH.read_text(encoding="utf-8")
    start = text.find("const LINES := {")
    if start < 0:
        print("already converted")
        return 0
    end = text.find("\n}\n", start)
    if end < 0:
        print("cannot find end of LINES block")
        return 1
    replacement = 'const LINES = preload("res://data/ernst_dialogue.json")\n'
    out = text[:start] + replacement + text[end + 3:]
    out = out.replace("LINES[scene]", "LINES.data[scene]")
    out = out.replace("LINES.has(", "LINES.data.has(")
    out = out.replace("LINES[next_scene]", "LINES.data[next_scene]")
    PATH.write_text(out, encoding="utf-8")
    print("rewritten:", len(text), "->", len(out), "chars")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
