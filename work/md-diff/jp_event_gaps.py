"""Index the sequences that could not be matched inside one observed scene visit."""
from pathlib import Path
import collections
import json
import sys

NAMES = dict(joao="约翰", catalina="卡特琳娜", otto="奥托", ernst="恩斯特", pietro="皮耶特罗", ali="阿里")
SOURCE = Path(__file__).resolve().parents[2] / 'voyage-catalog' / 'data'

def series(values):
    # Combine adjacent ascending values only. Do not sort the recorded sequence.
    runs = []
    for item in values:
        if runs and runs[-1][1]+1 == item:
            runs[-1][1] = item
        else:
            runs.append([item,item])
    return "、".join(f"{lo:04d}" if lo == hi else f"{lo:04d}–{hi:04d}" for lo,hi in runs)

def pages(hero):
    name = hero + ('_opening_map' if hero=='otto' else '_story_map')
    table = json.loads((SOURCE/(name+'.json')).read_text('utf-8-sig'))
    ids = set()
    for module in table.get('modules', {'main':table}).values():
        for spans in module['scenes'].values():
            for span in spans:
                if span:
                    ids.update(range(span[0], span[1]+1))
    return ids

def run(events, output):
    data = json.loads(events.read_text("utf8"))
    rows = []
    counts = collections.Counter()
    for hero,value in data.items():
        mapped = pages(hero)
        jp_only = set(value['jp_only'])
        for record in value['sequence_checks']:
            if not record['comparable'] or record['ordered_matches']:
                continue
            msgs = record['messages']
            absent = [i for i in msgs if i in jp_only]
            if not absent:
                reason = '编号均出现，单场内未复现顺序'
            elif hero=='ernst' and all(108<=i<=117 or 123<=i<=138 or 151<=i<=166 for i in absent):
                reason = '码头随机分支，另有定向用例'
            elif all(i in mapped for i in absent):
                reason = '映射已登记，本次未采到对应页'
            else:
                reason = '静态映射未覆盖，需定位入口'
            counts[reason]+=1
            sample = record['source'] if record['save']=='entry' else record['save']
            rows.append(f"|{NAMES[hero]}|{record['file'].split('.')[0]} / {sample}|{series(msgs)}|{series(absent) or '—'}|{reason}|")
    header = ['# 六条主线的待核对序列','',
              '每行是一段包含至少两个不同对白编号的日版采样。只在同一次 Godot 场景中按顺序查找，不跨存档拼接。相同分支的不同时间或存档可能重复计数。未匹配不等于剧情缺失。','',
              '日版消息按触发顺序保留，仅折叠连续递增的编号。未采到指本次 Godot 日志中没有对应页。静态映射只查主线表，开场、设施对白和动态页面还需单独定位。','',
              f'合计 {len(rows)} 组。' + '。'.join(f'{key} {n} 组' for key,n in counts.items())+'。','',
              '|主角|日版样本|消息顺序|未采到|初筛结果|','|---|---|---|---|---|']
    output.write_text('\n'.join(header+rows)+'\n',encoding='utf8')
    print(len(rows),dict(counts))

if __name__=='__main__':
    run(Path(sys.argv[1]),Path(sys.argv[2]))
