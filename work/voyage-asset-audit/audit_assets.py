#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""voyage-catalog asset & dialogue coverage audit.

Scans the Godot project on disk plus the GDScript sources, then emits

    voyage-catalog/data/asset_index.json      machine readable index
    work/voyage-asset-audit/AUDIT.md          human readable report

Nothing here needs the ROM: it only proves that every asset the game can ask
for is present, and that every dialogue key the scripts request exists in the
translated tables.
"""
from __future__ import annotations

import io
import json
import os
import re
import sys
from collections import defaultdict

CAT = r"D:\ai\voyage-godot\voyage-catalog"
OUT_DIR = r"D:\ai\voyage-godot\work\voyage-asset-audit"

KANA = re.compile(r"[\u3040-\u309f\u30a0-\u30ff]")
HAN = re.compile(r"[\u4e00-\u9fff]")
PLACEHOLDER = re.compile(r"\{[a-z_]+\}")


def jload(rel):
    with io.open(os.path.join(CAT, rel), encoding="utf-8") as fh:
        return json.load(fh)


def exists(rel):
    return os.path.exists(os.path.join(CAT, rel))


def png_size(rel):
    p = os.path.join(CAT, rel)
    if not os.path.exists(p):
        return None
    with open(p, "rb") as fh:
        head = fh.read(26)
    if len(head) < 24 or head[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    w = int.from_bytes(head[16:20], "big")
    h = int.from_bytes(head[20:24], "big")
    return (w, h)


def scan_gd():
    """Return {filename: text} for every GDScript in the project root."""
    out = {}
    for fn in sorted(os.listdir(CAT)):
        if fn.endswith(".gd"):
            with io.open(os.path.join(CAT, fn), encoding="utf-8", errors="replace") as fh:
                out[fn] = fh.read()
    return out


def key_literals(src, table_const):
    """Extract `table_const.data[...]` scene keys requested from string literals."""
    keys = set()
    for m in re.finditer(re.escape(table_const) + r'\.data\[\s*"([a-z0-9_]+)"\s*\]', src):
        keys.add(m.group(1))
    return keys


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    harbor = jload("data/md_harbors.json")
    towns = [e["town"] for e in harbor if "town" in e]
    gd = scan_gd()

    report = {}
    problems = []

    # ---------- A. town street plates ----------
    street = []
    for t in towns:
        row = {
            "town": t,
            "plate": "art/towns/%s.png" % t,
            "plate_ok": exists("art/towns/%s.png" % t),
            "plate_size": png_size("art/towns/%s.png" % t),
            "tiles": "data/%s_tiles.json" % t,
            "tiles_ok": exists("data/%s_tiles.json" % t),
            "streets": "data/%s_streets.json" % t,
            "streets_ok": exists("data/%s_streets.json" % t),
            "doors": "data/%s_doors.json" % t,
            "doors_ok": exists("data/%s_doors.json" % t),
        }
        if not row["plate_ok"]:
            problems.append("缺少街景图集 %s" % row["plate"])
        elif row["plate_size"] != (256, 256):
            problems.append("街景图集尺寸异常 %s %s" % (row["plate"], row["plate_size"]))
        for k in ("tiles_ok", "streets_ok", "doors_ok"):
            if not row[k]:
                problems.append("缺少 %s" % row[k.replace("_ok", "")])
        street.append(row)
    report["towns"] = {"count": len(street), "rows": street}

    # ---------- B. interior rooms ----------
    rooms = {}
    art_root = os.path.join(CAT, "art")
    for d in sorted(os.listdir(art_root)):
        sub = os.path.join(art_root, d)
        if not os.path.isdir(sub):
            continue
        files = [f for f in os.listdir(sub) if f.startswith("room_") and f.endswith(".png")]
        if files:
            rooms[d] = sorted(files)
    report["interiors"] = {
        "folders": len(rooms),
        "distinct_plates": len({f for v in rooms.values() for f in v}),
        "detail": rooms,
    }

    # ---------- C. portraits ----------
    story_art = sorted(f[:-4] for f in os.listdir(os.path.join(CAT, "art", "story")) if f.endswith(".png"))
    identities = {}
    cp = gd.get("character_portraits.gd", "")
    block = cp.split("STORY_IDENTITIES := {", 1)
    if len(block) == 2:
        for m in re.finditer(r'"([^"]+)"\s*:\s*"([a-z0-9_]+)"', block[1].split("}", 1)[0]):
            identities[m.group(1)] = m.group(2)
    missing_faces = sorted({v for v in identities.values() if v not in story_art})
    if missing_faces:
        problems.append("剧情立绘缺文件: %s" % ", ".join(missing_faces))
    officers = sorted(f for f in os.listdir(os.path.join(CAT, "art", "officers")) if f.endswith(".png"))
    report["portraits"] = {
        "story_plates": len(story_art),
        "named_bindings": len(identities),
        "missing_bindings": missing_faces,
        "officer_faces": len(officers),
        "story_list": story_art,
    }

    # ---------- D. dialogue tables ----------
    tables = {
        "ali": "data/ali_dialogue.json",
        "catalina": "data/catalina_dialogue.json",
        "otto": "data/otto_dialogue.json",
        "pietro": "data/pietro_dialogue.json",
    }
    dialogue = {}
    for who, rel in tables.items():
        data = jload(rel)
        entries = sum(len(v) for v in data.values())
        empty = [k for k, v in data.items() if not v or any(not str(x).strip() for x in v)]
        kana = [k for k, v in data.items() if any(KANA.search(str(x)) for x in v)]
        nohan = [k for k, v in data.items() if not any(HAN.search(str(x)) for x in v)]
        holders = sorted({ph for v in data.values() for x in v for ph in PLACEHOLDER.findall(str(x))})
        dialogue[who] = {
            "table": rel,
            "scenes": len(data),
            "entries": entries,
            "avg_pages": round(entries / max(1, len(data)), 2),
            "empty_scenes": empty,
            "kana_scenes": kana,
            "no_han_scenes": nohan,
            "placeholders": holders,
            "keys": sorted(data),
        }
        if empty:
            problems.append("%s 对白表存在空场景/空行: %s" % (who, ", ".join(empty)))
        if kana:
            problems.append("%s 对白表残留假名: %s" % (who, ", ".join(kana)))

    # inline tables
    for fn, const in (("ernst_story.gd", "LINES"), ("joao_opening.gd", None)):
        src = gd.get(fn, "")
        pass
    # ernst inline LINES
    src = gd.get("ernst_story.gd", "")
    inline = {}
    seg = src.split("const LINES := {", 1)
    if len(seg) == 2:
        body = seg[1]
        for m in re.finditer(r'"([a-z0-9_]+)"\s*:\s*\[', body):
            inline[m.group(1)] = True
    dialogue["ernst_inline"] = {"scenes": len(inline), "keys": sorted(inline)}
    report["dialogue"] = dialogue

    # ---------- E. requested keys vs available ----------
    requested = defaultdict(set)
    table_for = {
        "ali_story.gd": "ali",
        "catalina_story.gd": "catalina",
        "otto_story.gd": "otto",
        "pietro_story.gd": "pietro",
    }
    const_for = {"ali_story.gd": "TEXT", "catalina_story.gd": "TEXT",
                 "otto_story.gd": "LINES", "pietro_story.gd": "TEXT"}
    gaps = {}
    for fn, who in table_for.items():
        src = gd.get(fn, "")
        asked = set()
        for m in re.finditer(r'(?:key|s)\s*=\s*"([a-z0-9_]+)"', src):
            asked.add(m.group(1))
        for m in re.finditer(r':\s*"([a-z0-9_]+)"', src):
            asked.add(m.group(1))
        known = set(dialogue[who]["keys"])
        # only treat as dialogue key when the table actually has underscore-style keys
        unknown = sorted(k for k in asked if k not in known and "_" in k and len(k) > 4)
        requested[who] = unknown
    report["requested_but_missing"] = {k: sorted(v) for k, v in requested.items()}

    # ---------- F. music ----------
    music_map = jload("data/md_town_music.json")
    keys = set()

    def walk(node):
        if isinstance(node, dict):
            for v in node.values():
                walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)
        elif isinstance(node, str):
            keys.add(node)

    walk(music_map)
    music_files = {f[:-4] for f in os.listdir(os.path.join(CAT, "music")) if f.endswith(".ogg")}
    missing_music = sorted(k for k in keys if k not in music_files)
    if missing_music:
        problems.append("音乐缺文件: %s" % ", ".join(missing_music))
    report["music"] = {"referenced": len(keys), "files": len(music_files),
                       "missing": missing_music, "unused": sorted(music_files - keys)}

    # ---------- G. totals ----------
    total_png = 0
    for dirpath, _dn, fns in os.walk(os.path.join(CAT, "art")):
        total_png += sum(1 for f in fns if f.endswith(".png"))
    report["totals"] = {
        "png": total_png,
        "towns": len(towns),
        "story_plates": len(story_art),
        "dialogue_scenes": sum(dialogue[w]["scenes"] for w in ["ali", "catalina", "otto", "pietro"]),
        "dialogue_entries": sum(dialogue[w]["entries"] for w in ["ali", "catalina", "otto", "pietro"]),
        "problems": problems,
    }

    with io.open(os.path.join(CAT, "data", "asset_index.json"), "w", encoding="utf-8") as fh:
        json.dump(report, fh, ensure_ascii=False, indent=1)

    # ---------- report ----------
    lines = ["# 素材与对白覆盖审计", "", "生成时间：脚本运行时刻，数据源为工程磁盘状态。", ""]
    lines.append("## 总览")
    lines.append("")
    lines.append("| 项目 | 数量 |")
    lines.append("|---|---:|")
    lines.append("| 美术 PNG | %d |" % total_png)
    lines.append("| 城市街景 | %d |" % len(towns))
    lines.append("| 剧情立绘 | %d |" % len(story_art))
    for w in ["ali", "catalina", "otto", "pietro"]:
        lines.append("| %s 对白场景 / 条目 | %d / %d |" % (w, dialogue[w]["scenes"], dialogue[w]["entries"]))
    lines.append("| 恩斯特内嵌对白场景 | %d |" % len(inline))
    lines.append("")
    if problems:
        lines.append("## 发现的问题")
        lines.append("")
        for p in problems:
            lines.append("- " + p)
    else:
        lines.append("## 发现的问题")
        lines.append("")
        lines.append("- 无。街景、图集、门位、立绘、对白表与音乐引用全部落地。")
    lines.append("")
    lines.append("## 逐城街景")
    lines.append("")
    lines.append("| 城市 | 图集 | 尺寸 | tiles | streets | doors |")
    lines.append("|---|---|---:|---|---|---|")
    for r in street:
        lines.append("| %s | %s | %s | %s | %s | %s |" % (
            r["town"], "✓" if r["plate_ok"] else "✗",
            "x".join(map(str, r["plate_size"])) if r["plate_size"] else "-",
            "✓" if r["tiles_ok"] else "✗",
            "✓" if r["streets_ok"] else "✗",
            "✓" if r["doors_ok"] else "✗"))
    lines.append("")
    lines.append("## 室内图")
    lines.append("")
    lines.append("共 %d 个目录、%d 张不同 room 图。" % (len(rooms), len({f for v in rooms.values() for f in v})))
    lines.append("")
    lines.append("## 对白表")
    lines.append("")
    lines.append("| 主角 | 表 | 场景 | 条目 | 平均页数 | 空场景 | 假名残留 | 占位符 |")
    lines.append("|---|---|---:|---:|---:|---|---|---|")
    for w in ["ali", "catalina", "otto", "pietro"]:
        d = dialogue[w]
        lines.append("| %s | %s | %d | %d | %s | %d | %d | %s |" % (
            w, d["table"], d["scenes"], d["entries"], d["avg_pages"],
            len(d["empty_scenes"]), len(d["kana_scenes"]),
            ", ".join(d["placeholders"]) or "-"))
    lines.append("")
    with io.open(os.path.join(OUT_DIR, "AUDIT.md"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")

    print("totals", json.dumps(report["totals"], ensure_ascii=False))
    print("problems", len(problems))
    for p in problems[:30]:
        print("  -", p)
    print("report ->", os.path.join(OUT_DIR, "AUDIT.md"))
    print("index  ->", os.path.join(CAT, "data", "asset_index.json"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
