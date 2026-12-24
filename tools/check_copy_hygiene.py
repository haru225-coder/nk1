#!/usr/bin/env python3
"""文案洁净度检查：AI 腔禁用词 / 时代错置词 / 同文件完全重复长整句。

依据：/workspace/oc/major-upgrade-design/HANA_DETAILS.md §1.4 禁用词表与 §4.1 验收口。
扫描范围：data/*.json 的全部字符串值（禁用词）；其中剧情/说明类文本字段做整句重复比对。

用法：
  python3 tools/check_copy_hygiene.py            # 默认模式：打印报告与基线命中数，恒退出 0
  python3 tools/check_copy_hygiene.py --strict   # 严格模式：有任意命中退出 1（供 Wave 2 门禁使用）
  python3 tools/check_copy_hygiene.py --json     # 额外输出机器可读 JSON 结果
"""

from __future__ import annotations

import argparse
import collections
import glob
import json
import os
import re
import sys

# HANA_DETAILS.md §1.4 AI 腔连接与升华套话
AI_WORDS = [
    "不仅仅是", "更是", "仿佛在诉说", "命运的齿轮", "历史的洪流",
    "深吸一口气", "眼中闪过一丝", "嘴角微微上扬", "不由得", "不禁感叹",
    "熠熠生辉", "波澜壮阔", "静静地矗立", "承载着", "见证了", "交织着",
    "弥漫着", "心中五味杂陈", "如释重负", "恨铁不成钢", "有种的",
]

# HANA_DETAILS.md §1.4 时代错置词（香烟单列，走语境白名单）
ANACHRONISM_WORDS = [
    "水泥", "旱烟", "烟草", "香烟", "青花", "辣椒", "玉米", "番薯",
    "土豆", "花生", "番茄", "西红柿", "玻璃马灯", "玻璃罩", "电灯",
    "吧台", "咖啡", "火柴",
]

# 香烟白名单：寺庙/神龛香火语境，或香火烟气惯用搭配
TEMPLE_CONTEXT_RE = re.compile(r"寺|庙|廟|神龛|神祠|祠|古塔|佛塔|舍利塔|香炉|香火|殿|塔铃")
INCENSE_IDIOM_RE = re.compile(r"香烟(?:缭绕|不断|袅袅|很淡|淡淡|飘出|散去|弥散)")

# 做重复整句比对的文本字段（旁白、说明、过场字幕、互动文本等）
PROSE_KEYS = {
    "body", "text", "description", "label", "title", "bio", "bio_short",
    "short", "content", "caption", "result", "quote", "intro", "outro",
    "greeting", "note", "rumor", "rumour", "line", "name",
}

CJK_RE = re.compile(r"[\u4e00-\u9fff]")
SENTENCE_SPLIT_RE = re.compile(r"[。！？；!?;\n]+")
# 条件串/标识串/资源路径不当作剧情整句
NON_PROSE_MARKERS = ("flag:", "&id:", "res://", "|")


def walk_strings(node, path="", key="", out=None):
    """深度遍历 JSON，收集 (json 路径, 键名, 字符串值)。"""
    if out is None:
        out = []
    if isinstance(node, str):
        out.append((path, key, node))
    elif isinstance(node, dict):
        for k, v in node.items():
            walk_strings(v, f"{path}.{k}" if path else f".{k}", str(k), out)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            walk_strings(v, f"{path}[{i}]", key, out)
    return out


def is_incense_whitelisted(text, start):
    """「香烟」在寺庙/神龛香火语境中豁免，其余语境算时代错置。"""
    window = text[max(0, start - 16): start + 2 + 16]
    if TEMPLE_CONTEXT_RE.search(window):
        return True
    return bool(INCENSE_IDIOM_RE.search(text[max(0, start - 2): start + 2 + 8]))


def split_sentences(text):
    """按中文/英文句末标点与换行切整句。"""
    return [part.strip() for part in SENTENCE_SPLIT_RE.split(text) if part.strip()]


def load_json_files(data_dir):
    files = sorted(glob.glob(os.path.join(data_dir, "*.json")))
    loaded = []
    for path in files:
        with open(path, "r", encoding="utf-8") as fh:
            loaded.append((path, json.load(fh)))
    return loaded


def check_forbidden_words(loaded):
    """扫描全部字符串值中的禁用词，香烟按语境白名单处理。"""
    word_hits = []
    whitelisted = []

    for path, data in loaded:
        rel = os.path.basename(path)
        for json_path, key, text in walk_strings(data):
            for word in AI_WORDS:
                start = 0
                while True:
                    idx = text.find(word, start)
                    if idx < 0:
                        break
                    word_hits.append({
                        "type": "AI 腔禁用词",
                        "word": word,
                        "file": rel,
                        "json_path": json_path,
                        "field": key,
                        "snippet": snippet_around(text, idx, len(word)),
                    })
                    start = idx + len(word)
            for word in ANACHRONISM_WORDS:
                start = 0
                while True:
                    idx = text.find(word, start)
                    if idx < 0:
                        break
                    if word == "香烟" and is_incense_whitelisted(text, idx):
                        whitelisted.append({
                            "word": word,
                            "file": rel,
                            "json_path": json_path,
                            "field": key,
                            "snippet": snippet_around(text, idx, len(word)),
                        })
                    else:
                        word_hits.append({
                            "type": "时代错置词",
                            "word": word,
                            "file": rel,
                            "json_path": json_path,
                            "field": key,
                            "snippet": snippet_around(text, idx, len(word)),
                        })
                    start = idx + len(word)
    return word_hits, whitelisted


def check_duplicate_sentences(loaded, min_len=12):
    """同文件内完全重复的长整句（长度 >= min_len 字）。"""
    duplicates = []
    for path, data in loaded:
        rel = os.path.basename(path)
        sentences = collections.defaultdict(list)
        for json_path, key, text in walk_strings(data):
            if key not in PROSE_KEYS:
                continue
            if any(marker in text for marker in NON_PROSE_MARKERS):
                continue
            for sentence in split_sentences(text):
                if len(sentence) < min_len:
                    continue
                if len(CJK_RE.findall(sentence)) < 6:
                    continue
                sentences[sentence].append({
                    "json_path": json_path,
                    "field": key,
                })
        for sentence, occurrences in sentences.items():
            if len(occurrences) > 1:
                duplicates.append({
                    "file": rel,
                    "sentence": sentence,
                    "length": len(sentence),
                    "occurrences": occurrences,
                })
    return duplicates


def snippet_around(text, start, length, radius=14):
    left = max(0, start - radius)
    right = min(len(text), start + length + radius)
    prefix = "…" if left > 0 else ""
    suffix = "…" if right < len(text) else ""
    return f"{prefix}{text[left:right]}{suffix}"


def build_report(data_dir="data"):
    loaded = load_json_files(data_dir)
    string_count = sum(len(walk_strings(data)) for _, data in loaded)
    word_hits, whitelisted = check_forbidden_words(loaded)
    duplicates = check_duplicate_sentences(loaded)
    return {
        "data_dir": data_dir,
        "files": [os.path.basename(p) for p, _ in loaded],
        "file_count": len(loaded),
        "string_count": string_count,
        "word_hits": word_hits,
        "whitelisted": whitelisted,
        "duplicates": duplicates,
        "total_hits": len(word_hits) + len(duplicates),
    }


def print_report(report):
    print("=" * 68)
    print("NK1 文案洁净度检查（HANA_DETAILS.md §1.4 禁用词 + 重复长整句）")
    print("=" * 68)
    print(f"扫描目录：{report['data_dir']}/")
    print(f"扫描文件：{report['file_count']} 个 JSON，{report['string_count']} 条字符串值")
    print()

    ai_hits = [h for h in report["word_hits"] if h["type"] == "AI 腔禁用词"]
    era_hits = [h for h in report["word_hits"] if h["type"] == "时代错置词"]
    print(f"一、禁用词命中：{len(report['word_hits'])} 处"
          f"（AI 腔 {len(ai_hits)}，时代错置 {len(era_hits)}）")
    for hit in report["word_hits"]:
        print(f"  [{hit['type']}] {hit['word']}  {hit['file']} {hit['json_path']}")
        print(f"      …{hit['snippet']}…")
    if not report["word_hits"]:
        print("  无命中。")
    print()
    print(f"二、白名单豁免（寺庙/神龛香烟）：{len(report['whitelisted'])} 处")
    for item in report["whitelisted"]:
        print(f"  {item['word']}  {item['file']} {item['json_path']}")
        print(f"      …{item['snippet']}…")
    print()
    print(f"三、同文件完全重复长整句（>=12 字）：{len(report['duplicates'])} 组")
    for idx, dup in enumerate(report["duplicates"], 1):
        print(f"  {idx}. [{dup['file']}] {dup['length']} 字 × {len(dup['occurrences'])} 处")
        print(f"     「{dup['sentence']}」")
        for occ in dup["occurrences"]:
            print(f"     - {occ['json_path']}  (字段 {occ['field']})")
    if not report["duplicates"]:
        print("  无重复。")
    print()
    print("-" * 68)
    print(f"基线命中合计：{report['total_hits']} 处"
          f"（禁用词 {len(report['word_hits'])} + 重复整句 {len(report['duplicates'])}）")
    print("默认模式恒退出 0；加 --strict 时有命中退出 1。")
    print("=" * 68)


def main():
    parser = argparse.ArgumentParser(description="NK1 文案洁净度检查")
    parser.add_argument("--strict", action="store_true", help="有任意命中时退出 1")
    parser.add_argument("--json", action="store_true", help="输出 JSON 结果")
    parser.add_argument("--data-dir", default="data", help="数据目录（默认 data）")
    args = parser.parse_args()

    report = build_report(args.data_dir)
    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        print_report(report)
    if args.strict and report["total_hits"] > 0:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
