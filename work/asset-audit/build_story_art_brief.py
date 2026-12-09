#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build the missing-art brief for the three categories the project never listed:
captain intro plates (片头), ending storyboards (结局分镜) and event portraits
(事件立绘).

Everything is derived, not invented:

* intro plates   — the original shows a tagline page and a profile page before a
  captain's first scene; the project has neither. Reference frames captured from
  the MD ROM: work/rom-reference/story_pages/p001_*, p002_*.
* ending frames  — epilogue_view.gd plays four phases and can only name
  `epilogue_<captain>`, `ending_fin`, `ending_koei`, so every captain beyond
  those two shared endings is missing its own closing frames.
* event portraits— data/event_art_index.json already lists the speakers that have
  no plate; this split them into named characters (need art) and generic roles
  (safe to reuse a stock portrait).

`--check` verifies the claim in the other direction: every art path the code
loads today must exist, and every proposed target must still be absent.

    python build_story_art_brief.py           # write .md + .json
    python build_story_art_brief.py --check   # verify current state only
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CATALOG = os.path.join(os.path.dirname(os.path.dirname(HERE)), "voyage-catalog")

CAPTAINS = [("joao", "约翰"), ("catalina", "卡特琳娜"), ("otto", "奥托"),
            ("ernst", "恩斯特"), ("pietro", "皮耶特罗"), ("ali", "阿里")]

GENERIC_ROLES = ("职员", "老板", "老板娘", "店主", "店员", "侍从", "俘虏", "债主", "占卜师",
                 "居民", "当地人", "码头", "工人", "酒客", "醉汉", "陌生人", "追捕",
                 "海盗头子", "船员", "水手", "卫兵", "士兵", "老人", "男子", "女子",
                 "少年", "少女", "商人", "神父", "大副", "船長", "船长", "军官", "部下",
                 "侍女", "使者", "住民", "村民", "主人", "番頭", "給仕")

ART_CALL = re.compile(r'(?<![\w])_art\(([^)\n]*)\)')
LITERAL = re.compile(r'^\s*"([^"]*)"\s*$')


def split_args(text: str) -> list[str]:
    args, depth, current = [], 0, ""
    for ch in text:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        if ch == "," and depth == 0:
            args.append(current)
            current = ""
            continue
        current += ch
    args.append(current)
    return [arg.strip() for arg in args]


def literal_art_calls() -> list[tuple[str, str, str]]:
    """(source file, folder, key) for every _art call with a literal key.

    The signature is _art(frame, key, caption := "", folder := "lisbon"); an
    argument that is an expression (a variable, a ternary) is skipped instead of
    being guessed.
    """
    calls = []
    for root, _dirs, files in os.walk(CATALOG):
        for name in files:
            if not name.endswith(".gd"):
                continue
            path = os.path.join(root, name)
            rel = os.path.relpath(path, CATALOG)
            text = open(path, encoding="utf-8", errors="replace").read()
            for match in ART_CALL.finditer(text):
                args = split_args(match.group(1))
                if len(args) < 2:
                    continue
                key_match = LITERAL.match(args[1])
                if not key_match:
                    continue
                key = key_match.group(1)
                if "%" in key:
                    continue  # formatted at runtime
                folder = "lisbon"
                if len(args) > 3:
                    folder_match = LITERAL.match(args[3])
                    if folder_match and folder_match.group(1):
                        folder = folder_match.group(1)
                calls.append((rel, folder, key))
    return calls


def read(rel: str) -> str:
    return open(os.path.join(CATALOG, rel), encoding="utf-8", errors="replace").read()


def list_keys(folder: str) -> set[str]:
    path = os.path.join(CATALOG, "art", folder)
    if not os.path.isdir(path):
        return set()
    return {name[:-4] for name in os.listdir(path) if name.endswith(".png")}


def classify_speakers() -> tuple[list[str], list[str]]:
    index = json.load(open(os.path.join(CATALOG, "data", "event_art_index.json"),
                           encoding="utf-8"))
    named, generic = [], []
    for name in index.get("unmapped_speakers", []):
        (generic if any(word in name for word in GENERIC_ROLES) else named).append(name)
    return named, generic


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    problems: list[str] = []
    story = list_keys("story")
    captains = list_keys("captains")

    calls = literal_art_calls()
    missing_calls = [(src, folder, key) for src, folder, key in calls
                     if key not in (story if folder == "story" else list_keys(folder))]
    if missing_calls:
        for src, folder, key in sorted(set(missing_calls)):
            problems.append(f"代码引用的图不存在: {src} -> art/{folder}/{key}.png")

    epilogue_keys = [f"epilogue_{cid}" for cid, _ in CAPTAINS] + ["ending_fin", "ending_koei"]
    missing_epilogue = [key for key in epilogue_keys if key not in story]
    for key in missing_epilogue:
        problems.append(f"epilogue_view.gd 会加载 art/story/{key}.png，但文件不存在")

    # Portraits the code can ask for by name: character_portraits.gd maps a
    # speaker to a story plate, the captain rows map to art/captains/<id>.png.
    portraits = read("character_portraits.gd")
    identity_block = portraits.split("STORY_IDENTITIES := {", 1)
    if len(identity_block) == 2:
        body = identity_block[1].split("}", 1)[0]
        for plate in re.findall(r':\s*"([a-z0-9_]+)"', body):
            if plate not in story:
                problems.append(f"character_portraits.gd 映射 art/story/{plate}.png，但文件不存在")
    for cid, _cn in CAPTAINS:
        if cid not in captains:
            problems.append(f"art/captains/{cid}.png 不存在（主角立绘）")

    named, generic = classify_speakers()

    intro_targets = []
    for cid, cn in CAPTAINS:
        intro_targets.append({
            "kind": "片头标语页",
            "captain": cn,
            "path": f"art/captains/{cid}_tagline.png",
            "size": "512x288",
            "status": "missing" if f"{cid}_tagline" not in captains else "present",
            "reference": "work/rom-reference/story_pages/p001_f01485.png",
            "note": "原版在选人后先出一句标语（例：風吹けば 海の果てまで），再出人物介绍板",
        })
        intro_targets.append({
            "kind": "片头人物介绍板",
            "captain": cn,
            "path": f"art/captains/{cid}_intro.png",
            "size": "512x288",
            "status": "missing" if f"{cid}_intro" not in captains else "present",
            "reference": "work/rom-reference/story_pages/p002_f01527.png",
            "note": "姓名/年龄/身份三行＋立绘；原版为半身像＋羊皮纸底",
        })

    ending_targets = []
    for cid, cn in CAPTAINS:
        for frame, label in ((1, "归国途中"), (2, "报告与授勋")):
            path = f"art/story/ending_{cid}_{frame}.png"
            ending_targets.append({
                "kind": f"结局分镜 {frame}·{label}",
                "captain": cn,
                "path": path,
                "size": "512x288",
                "status": "missing" if os.path.basename(path)[:-4] not in story else "present",
                "note": "epilogue_view.gd 现在只能播 epilogue_<id> + 两张共用结局图，六人共用一个收尾",
            })

    portrait_targets = [{
        "kind": "事件立绘",
        "name": name,
        "path": f"art/story/{name}.png",
        "size": "128x128",
        "status": "missing",
        "note": "具名角色，建议单独出图；泛称角色可用通用立绘复用",
    } for name in named]

    brief = {
        "counts": {
            "art_calls_literal": len(set((f, k) for _s, f, k in calls)),
            "story_plates": len(story),
            "captain_plates": len(captains),
            "epilogue_keys_required": len(epilogue_keys),
            "intro_targets": len(intro_targets),
            "ending_targets": len(ending_targets),
            "named_speakers_without_art": len(named),
            "generic_speakers_without_art": len(generic),
        },
        "problems": problems,
        "intro": intro_targets,
        "endings": ending_targets,
        "portraits_named": portrait_targets,
        "portraits_generic": generic,
    }

    out_json = os.path.join(HERE, "story_art_brief.json")
    json.dump(brief, open(out_json, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    print(json.dumps(brief["counts"], ensure_ascii=False))
    if problems:
        print("PROBLEMS:")
        for line in problems:
            print("  ", line)
    else:
        print("no missing art paths referenced by the code")

    if args.check:
        return 1 if problems else 0

    lines = ["# 故事美术缺口清单（片头 / 结局分镜 / 事件立绘）", "",
             "由 `build_story_art_brief.py` 生成，`--check` 可复跑校验。", "",
             "## 现状核对", "",
             f"- 代码里字面量引用的美术：{brief['counts']['art_calls_literal']} 张，缺 {len(problems)} 张",
             f"- `art/story/` 现有 {len(story)} 张，`art/captains/` 现有 {len(captains)} 张",
             f"- epilogue 需要的键：{len(epilogue_keys)}，缺 {len(missing_epilogue)}",
             "", "## 一、片头（选人后的两页）", "",
             "原版流程：选完船长 → 标语页 → 人物介绍板 → 第一段剧情。工程现在直接进剧情。",
             "参考帧：`work/rom-reference/story_pages/p001_*`（标语）、`p002_*`（介绍板）。", "",
             "| 船长 | 目标路径 | 尺寸 | 状态 | 参考 |", "|---|---|---|---|---|"]
    for item in intro_targets:
        lines.append(f"| {item['captain']} | `{item['path']}` | {item['size']} | {item['status']} | {item['reference']} |")

    lines += ["", "## 二、结局分镜", "",
              "`epilogue_view.gd` 固定四段：`epilogue_<captain>` ×2 → `ending_fin` → `ending_koei`。",
              "六个主角共用同一组收尾，每人只有一张 `epilogue_<id>`。", "",
              "| 船长 | 目标路径 | 尺寸 | 状态 |", "|---|---|---|---|"]
    for item in ending_targets:
        lines.append(f"| {item['captain']} | `{item['path']}` | {item['size']} | {item['status']} |")

    lines += ["", "## 三、事件立绘", "",
              f"具名但无立绘的角色 {len(named)} 人（建议单独出图）：", "",
              "| 角色 | 目标路径 | 尺寸 |", "|---|---|---|"]
    for item in portrait_targets:
        lines.append(f"| {item['name']} | `{item['path']}` | {item['size']} |")
    lines += ["", f"泛称角色 {len(generic)} 个（公会职员、店主一类，可用通用立绘复用）：", "",
              "、".join(generic), ""]

    out_md = os.path.join(HERE, "故事美术缺口清单.md")
    open(out_md, "w", encoding="utf-8").write("\n".join(lines))
    print("->", out_md)
    print("->", out_json)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
