# -*- coding: utf-8 -*-
"""把某个 PATCH 批（modesop_partN.py）转成一个学习包批次，追加进 LearnPack.json。
用法：python gen_learnpack.py 16 LP5
只做搬运，不做改写；句子与技巧都来自该批原文。
"""
import json
import os
import sys
import importlib

BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(BASE))  # reply-assistant/
PACK = os.path.join(ROOT, "LearnPack.json")

part_no = sys.argv[1] if len(sys.argv) > 1 else "16"
new_version = sys.argv[2] if len(sys.argv) > 2 else "LP5"

mod = importlib.import_module("modesop_part%s" % part_no)
patch = getattr(mod, "PATCH%s" % part_no)

sop = json.load(open(os.path.join(BASE, "ModeSOP.json"), encoding="utf-8"))
modes = {m["id"]: m for m in sop["modes"]}

pack = json.load(open(PACK, encoding="utf-8"))
existing = {m["id"] for b in pack["batches"] for m in b["modes"]}

batch_modes = []
for p in patch:
    src = modes[p["id"]]
    techs = []
    for t in p.get("add_技巧", []):
        techs.append("%s｜%s" % (t["原则"], t["公式"]))
    batch_modes.append({
        "id": p["id"],
        "name": src.get("name", p["id"]),
        "group": src.get("group", ""),
        "when": src.get("何时用", ""),
        "lines": list(p.get("add_lines", [])),
        "techs": techs,
        "dialogues": list(p.get("dialogues", [])),
    })

# 批次名按批号，避免重复追加
batch_key = sys.argv[3] if len(sys.argv) > 3 else ("v111" if part_no == "16" else "patch%s" % part_no)
if batch_key.startswith("__"):
    batch_key = "patch%s" % part_no
for b in pack["batches"]:
    if b.get("ver") == batch_key:
        print("该批已在包里，先删掉旧的再重建")
        pack["batches"] = [x for x in pack["batches"] if x.get("ver") != batch_key]

pack["batches"].append({
    "ver": batch_key,
    "date": "2026-12-31",
    "modes": batch_modes,
})
pack["version"] = new_version
pack["date"] = "2026-12-31"

json.dump(pack, open(PACK, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

total_lines = sum(len(m["lines"]) for b in pack["batches"] for m in b["modes"])
total_dia = sum(len(m.get("dialogues", [])) for b in pack["batches"] for m in b["modes"])
total_mode = sum(len(b["modes"]) for b in pack["batches"])
print("学习包", pack["version"], "批数", len(pack["batches"]), "模式", total_mode,
      "句", total_lines, "对话", total_dia, "文件", os.path.getsize(PACK))
print("本批", batch_key, "模式", [m["id"] for m in batch_modes])
