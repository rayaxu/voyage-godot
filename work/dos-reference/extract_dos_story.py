#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Pull every dialogue line out of the DOS remake's disassembled scenarios.

Reference source: https://github.com/coldshineb/koukai2 (DOS 繁体中文版逆向,
scenario/storyN.json). Each `say` op carries speaker + text, which is exactly
the per-page dialogue the MD remake is missing.

    python extract_dos_story.py --repo D:/ai/_koukai2 --out <dir>
"""
from __future__ import annotations

import argparse
import io
import json
import os
import sys
from collections import Counter


def walk(node, out, ctx):
    if isinstance(node, dict):
        if node.get("op") == "say":
            out.append({
                "chapter": ctx.get("chapter"),
                "section": ctx.get("section"),
                "handler": ctx.get("handler"),
                "face": node.get("face"),
                "win": node.get("win"),
                "speaker": node.get("speaker", ""),
                "text": node.get("text", ""),
            })
        for key, value in node.items():
            if key == "chapter" and isinstance(value, int):
                ctx = dict(ctx, chapter=value)
            elif key == "section" and isinstance(value, int):
                ctx = dict(ctx, section=value)
            elif isinstance(value, dict) and key.startswith("h"):
                ctx = dict(ctx, handler=key)
            walk(value, out, ctx)
    elif isinstance(node, list):
        for item in node:
            walk(item, out, ctx)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default=r"D:\ai\_koukai2")
    ap.add_argument("--out", default=os.path.join(os.path.dirname(__file__), "dos_story"))
    args = ap.parse_args()

    src = os.path.join(args.repo, "web", "assets", "scenario")
    os.makedirs(args.out, exist_ok=True)
    summary = []
    for name in sorted(os.listdir(src)):
        if not (name.startswith("story") and name.endswith(".json")):
            continue
        doc = json.load(io.open(os.path.join(src, name), encoding="utf-8"))
        lines: list[dict] = []
        walk(doc, lines, {})
        speakers = Counter(l["speaker"] for l in lines if l["speaker"])
        payload = {
            "source": "coldshineb/koukai2 scenario/" + name,
            "id": doc.get("id"),
            "title": doc.get("title"),
            "lines": len(lines),
            "speakers": len(speakers),
            "dialogue": lines,
        }
        dest = os.path.join(args.out, name)
        json.dump(payload, io.open(dest, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        summary.append({"file": name, "id": doc.get("id"), "title": doc.get("title"),
                        "lines": len(lines), "speakers": len(speakers)})
        print(f"{name:12s} {str(doc.get('title'))[:20]:22s} lines={len(lines):5d} speakers={len(speakers):3d}")

    json.dump(summary, io.open(os.path.join(args.out, "_summary.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

    # plain-text reading copy for each storyline
    for name in sorted(os.listdir(args.out)):
        if not name.startswith("story"):
            continue
        doc = json.load(io.open(os.path.join(args.out, name), encoding="utf-8"))
        txt = [f"# {doc['title']}  ({doc['lines']} lines)"]
        for line in doc["dialogue"]:
            tag = f"[c{line['chapter']}/s{line['section']}/{line['handler']}]"
            txt.append(f"{tag} {line['speaker']}: {line['text']}".replace("\\n", " / "))
        io.open(os.path.join(args.out, name.replace(".json", ".txt")), "w", encoding="utf-8").write("\n".join(txt) + "\n")

    print("->", args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
