#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Build an actionable gap list for João's storyline.

For every DOS trigger handler (118 of them) it pulls the proper nouns the scene
talks about, then checks whether the project's own João scripts mention the same
names. Handlers whose names never appear are the candidates for missing scenes;
the rest need a human read, because a shared name does not prove the scene is
there.

Outputs work/dos-reference/joao_story_gap.json and a markdown table.
"""
from __future__ import annotations

import io
import json
import os
import re
import sys
from collections import OrderedDict

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = r"D:\ai\voyage-godot\voyage-catalog"

# (traditional form seen in the DOS text, simplified form seen in this project)
ENTITIES = [
    ("薩莎", "露琪亚"), ("馬丁內斯", "马丁内斯"), ("卡特琳娜", "卡特琳娜"), ("路琪亞", "露琪亚"),
    ("恩里克", "恩里科"), ("洛克", "洛克"), ("麥克", "管家"),
    ("萊昂", "莱昂"), ("公爵夫人", "夫人"), ("阿爾貝托", "阿尔贝托"),
    ("普萊斯特", "普莱斯特"), ("馬沙華", "马萨瓦"), ("長崎", "长崎"),
    ("里斯本", "里斯本"), ("波爾多", "波尔多"), ("威尼斯", "威尼斯"),
    ("亞馬遜", "亚马孙"), ("阿蘭·維斯特", "阿里"), ("皮耶德", "皮耶特罗"),
    ("康迪", "康迪"), ("奧托", "奥托"), ("恩斯特", "恩斯特"),
    ("墨卡托", "墨卡托"), ("保拉", "保拉"), ("堺", "堺"),
    ("呂宋", "吕宋"), ("泉州", "泉州"), ("王冠", "宝冠"),
    ("聖者之杖", "圣者之杖"), ("祭司王", "祭司王"), ("海盜", "海盗"),
]

HAN = re.compile(r"[\u4e00-\u9fff]")


def project_text() -> str:
    blob = []
    for name in sorted(os.listdir(PROJ)):
        if name.startswith("joao") and name.endswith(".gd"):
            blob.append(io.open(os.path.join(PROJ, name), encoding="utf-8", errors="replace").read())
    daily = os.path.join(PROJ, "data", "joao_daily.json")
    if os.path.exists(daily):
        blob.append(io.open(daily, encoding="utf-8").read())
    return "\n".join(blob)


def main() -> int:
    story = json.load(io.open(os.path.join(HERE, "dos_story", "story1.json"), encoding="utf-8"))
    project = project_text()

    groups: "OrderedDict[tuple, list]" = OrderedDict()
    for line in story["dialogue"]:
        groups.setdefault((line["chapter"], line["section"], line["handler"]), []).append(line)

    rows = []
    for (chapter, section, handler), lines in groups.items():
        text = "".join(l["text"] for l in lines)
        found, missing = [], []
        for trad, simp in ENTITIES:
            if trad in text:
                (found if simp in project else missing).append(simp)
        covered = len(found)
        total = covered + len(missing)
        ratio = covered / total if total else 0.0
        if total == 0:
            verdict = "generic"
        elif ratio >= 0.8:
            verdict = "covered"
        elif ratio >= 0.4:
            verdict = "partial"
        else:
            verdict = "missing"
        rows.append({
            "chapter": chapter, "section": section, "handler": handler,
            "lines": len(lines), "entities": total,
            "matched": found, "unmatched": missing,
            "ratio": round(ratio, 2), "verdict": verdict,
            "first": lines[0]["text"].replace("\n", " / ")[:60],
        })

    summary = {"missing": 0, "partial": 0, "covered": 0, "generic": 0}
    for row in rows:
        summary[row["verdict"]] += 1

    out = {"source": "coldshineb/koukai2 story1 vs voyage-catalog joao_*.gd",
           "groups": len(rows), "summary": summary, "rows": rows}
    json.dump(out, io.open(os.path.join(HERE, "joao_story_gap.json"), "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)

    lines = ["# 约翰线补页清单", "",
             f"DOS 触发入口 {len(rows)} 个。按专有名词命中率粗分："
             f"covered {summary['covered']}、partial {summary['partial']}、"
             f"missing {summary['missing']}、generic {summary['generic']}（不含专名，多为通用问候与提示）。", "",
             "命中率只说明「工程文本里出现过同一批人名地名」，不证明场景已完成；miss 的那批是优先复查对象。", "",
             "| 章 | 段 | 入口 | 句数 | 命中率 | 判定 | 未命中实体 | 首句 |",
             "|---:|---:|---|---:|---:|---|---|---|"]
    for row in sorted(rows, key=lambda r: (r["verdict"] == "generic", r["ratio"], -r["lines"])):
        lines.append("| {c} | {s} | {h} | {n} | {r:.0%} | {v} | {u} | {f} |".format(
            c=row["chapter"], s=row["section"], h=row["handler"], n=row["lines"],
            r=row["ratio"], v=row["verdict"],
            u="、".join(row["unmatched"]) or "—", f=row["first"]))
    io.open(os.path.join(HERE, "约翰线补页清单.md"), "w", encoding="utf-8").write("\n".join(lines) + "\n")

    print(json.dumps(summary, ensure_ascii=False))
    print("->", os.path.join(HERE, "约翰线补页清单.md"))
    for row in sorted(rows, key=lambda r: (r["verdict"] == "generic", r["ratio"], -r["lines"]))[:14]:
        print(f"  ch{row['chapter']} {row['handler']:>6s} n={row['lines']:3d} {row['ratio']:.0%}  {row['first'][:46]}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
