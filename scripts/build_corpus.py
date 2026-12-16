# -*- coding: utf-8 -*-
"""合并三批话术，写入 CorpusDB.json 与 PersonaDB.json（保持结构兼容）。
规则：
- CorpusDB: {id: [话术...]}，新话术与原有去重后合并；新创作的话术放在前面优先展示。
- PersonaDB.demos: 每个 id 取前 3 条作为内置兜底（键盘无 CorpusDB 时也能用）。
"""
import json
import os
import sys

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, BASE)
from scripts.corpus_part1 import PART1
from scripts.corpus_part2 import PART2
from scripts.corpus_part3 import PART3

ALL = {}
for part in (PART1, PART2, PART3):
    for k, v in part.items():
        ALL.setdefault(k, []).extend(v)

corpus_path = os.path.join(BASE, 'Shared', 'CorpusDB.json')
persona_path = os.path.join(BASE, 'Shared', 'PersonaDB.json')

corpus = json.load(open(corpus_path, encoding='utf-8'))
persona = json.load(open(persona_path, encoding='utf-8'))

# 合并：新话术 + 原有（去重，保持顺序）
added = 0
for k, new_lines in ALL.items():
    seen = set()
    merged = []
    for line in new_lines:
        if line not in seen:
            seen.add(line)
            merged.append(line)
    for line in corpus.get(k, []):
        if line not in seen:
            seen.add(line)
            merged.append(line)
    added += len(merged) - len(corpus.get(k, []))
    corpus[k] = merged

# 更新 demos：每个 id 取前 20 条真实话术。
# 键盘端不加载 CorpusDB（闪退修复），靠 PersonaDB.demos 提供丰富话术，
# 这样键盘里点生成同样有 20 条贴合场景的真实中文回复。
demos = persona.get('demos', {})
for k, lines in ALL.items():
    demos[k] = lines[:20]
persona['demos'] = demos

# 双保险：Swift PersonaDB struct 含 corpus 字段，JSON 里补一个空对象，
# 避免自动合成解码器因缺字段抛 keyNotFound（自定义 init(from:) 已是主修复）。
persona.setdefault('corpus', {})

# 检查模式库里所有唯一 id 都有话术
modes = []
for g in persona['groups']:
    for m in g['modes']:
        modes.append(m['id'])
uniq = set(modes)
missing = [i for i in uniq if i not in corpus or not corpus[i]]
print(f'话术模式数: {len(corpus)} | 总条数: {sum(len(v) for v in corpus.values())}')
print(f'新增条数: {added}')
print(f'模式库唯一 id: {len(uniq)} | 缺话术: {missing}')
print(f'demos 覆盖: {len(demos)} 个模式')

with open(corpus_path, 'w', encoding='utf-8') as f:
    json.dump(corpus, f, ensure_ascii=False, separators=(',', ':'))
with open(persona_path, 'w', encoding='utf-8') as f:
    json.dump(persona, f, ensure_ascii=False, separators=(',', ':'))

print('已写入 CorpusDB.json 与 PersonaDB.json')
