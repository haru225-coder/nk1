#!/usr/bin/env python3
"""街区热区边界与间距检查。

检查 data/districts.json 全部街区：
  1. 每个热区坐标满足 x < 0.6827、x >= 0.06、0.12 <= y <= 0.88（避开右侧短讯层与上下边缘）。
  2. 同街区任意两热区欧氏距离 >= 0.06。
  3. 热区 ID 非空且唯一（街区内唯一，同时检查全库唯一）。

全部通过输出 PASS 并退出 0；存在问题时打印完整明细并退出 1。
"""

from __future__ import annotations

import json
import math
import os
import sys

DISTRICTS_PATH = "data/districts.json"

X_MAX_EXCLUSIVE = 0.6827
X_MIN = 0.06
Y_MIN = 0.12
Y_MAX = 0.88
MIN_DISTANCE = 0.06


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def check_hotspots(path):
    with open(path, "r", encoding="utf-8") as fh:
        payload = json.load(fh)
    districts = payload.get("districts", payload if isinstance(payload, list) else [])

    issues = []
    total_districts = 0
    total_hotspots = 0
    global_ids = {}

    for district in districts:
        dist_id = district.get("id", "<无街区ID>")
        hotspots = district.get("hotspots")
        if not isinstance(hotspots, list):
            issues.append(f"[{dist_id}] hotspots 不是数组")
            continue
        total_districts += 1
        seen_ids = {}

        for idx, hotspot in enumerate(hotspots):
            total_hotspots += 1
            hid = hotspot.get("id")
            label = hid if isinstance(hid, str) and hid else f"<第{idx}个热区>"

            if not isinstance(hid, str) or not hid.strip():
                issues.append(f"[{dist_id}] {label}: 热区 ID 为空或不是字符串")
            else:
                if hid in seen_ids:
                    issues.append(f"[{dist_id}] {hid}: 街区内热区 ID 重复（另见 index {seen_ids[hid]}）")
                else:
                    seen_ids[hid] = idx
                if hid in global_ids:
                    issues.append(
                        f"[{dist_id}] {hid}: 全库热区 ID 重复（另见 {global_ids[hid]}）"
                    )
                else:
                    global_ids[hid] = dist_id

            x = hotspot.get("x")
            y = hotspot.get("y")
            if not is_number(x) or not is_number(y):
                issues.append(f"[{dist_id}] {label}: 坐标缺失或非数值（x={x!r}, y={y!r}）")
                continue

            if x >= X_MAX_EXCLUSIVE:
                issues.append(f"[{dist_id}] {label}: x={x} 越界，须 < {X_MAX_EXCLUSIVE}（落入右侧短讯层）")
            if x < X_MIN:
                issues.append(f"[{dist_id}] {label}: x={x} 越界，须 >= {X_MIN}")
            if y < Y_MIN or y > Y_MAX:
                issues.append(f"[{dist_id}] {label}: y={y} 越界，须在 [{Y_MIN}, {Y_MAX}]")

        numeric = [
            (hotspot.get("id") or f"<第{i}个热区>", hotspot.get("x"), hotspot.get("y"))
            for i, hotspot in enumerate(hotspots)
            if is_number(hotspot.get("x")) and is_number(hotspot.get("y"))
        ]
        for i in range(len(numeric)):
            for j in range(i + 1, len(numeric)):
                id_a, x_a, y_a = numeric[i]
                id_b, x_b, y_b = numeric[j]
                distance = math.hypot(x_a - x_b, y_a - y_b)
                if distance < MIN_DISTANCE:
                    issues.append(
                        f"[{dist_id}] {id_a} 与 {id_b} 距离 {distance:.4f} < {MIN_DISTANCE}"
                    )

    return total_districts, total_hotspots, issues


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else DISTRICTS_PATH
    if not os.path.exists(path):
        print(f"[ERROR] 找不到 {path}")
        return 1

    try:
        total_districts, total_hotspots, issues = check_hotspots(path)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"[ERROR] 读取/解析 {path} 失败：{exc}")
        return 1

    print(f"检查文件：{path}")
    print(f"街区 {total_districts} 个，热区 {total_hotspots} 个")
    print(
        f"规则：x < {X_MAX_EXCLUSIVE} 且 x >= {X_MIN}；y in [{Y_MIN}, {Y_MAX}]；"
        f"同街区两两距离 >= {MIN_DISTANCE}；热区 ID 非空且唯一"
    )
    if issues:
        print(f"FAIL：发现 {len(issues)} 项问题")
        for idx, issue in enumerate(issues, 1):
            print(f"  {idx}. {issue}")
        return 1

    print("PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
