#!/usr/bin/env python3
"""城镇鸟瞰坊市地图与日程交叉校验门禁（纯 stdlib）。"""

from __future__ import annotations

import argparse
from collections import deque
import copy
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
TOWN_MAPS_DIR = ROOT / "data" / "town_maps"
TOWN_SCHEDS_DIR = ROOT / "data" / "town_schedules"
VALID_TIME_SLOTS = {"any", "morning", "noon", "dusk"}
SPECIAL_COND_KEYS = {"days", "day_mod", "months", "monsoon_in", "any_of"}
GENERIC_FAC_IDS = {
    "city_shipyard",
    "city_guild",
    "city_tavern",
    "city_market",
    "city_inn",
    "city_exam",
    "city_residence",
    "city_temple",
    "city_yamen",
}


def _is_num(val: object) -> bool:
    return isinstance(val, (int, float)) and not isinstance(val, bool)


def _check_point(pt: object, lo: float, hi: float, label: str, errs: list[str]) -> None:
    if not isinstance(pt, list) or len(pt) != 2 or not _is_num(pt[0]) or not _is_num(pt[1]):
        errs.append(f"{label}: 坐标格式非法 {pt!r}")
        return
    x, y = float(pt[0]), float(pt[1])
    if not (lo <= x <= hi and lo <= y <= hi):
        errs.append(f"{label}: 坐标 [{x}, {y}] 超出安全区 [{lo}, {hi}]")


def load_reference_data(port_id: str) -> tuple[set[str], set[str], set[str]]:
    scenes_root = json.loads((ROOT / "data" / "scenes.json").read_text(encoding="utf-8"))
    port_fac_ids: set[str] = set()
    for sc in scenes_root.get("scenes", []):
        if isinstance(sc, dict) and sc.get("id") == port_id:
            for fac in sc.get("facilities", []):
                if isinstance(fac, dict) and fac.get("id"):
                    port_fac_ids.add(str(fac["id"]))
            break
    if not port_fac_ids:
        port_fac_ids = set(GENERIC_FAC_IDS)

    districts_root = json.loads((ROOT / "data" / "districts.json").read_text(encoding="utf-8"))
    port_dist_ids = {
        str(d["id"])
        for d in districts_root.get("districts", [])
        if isinstance(d, dict) and d.get("port") == port_id and d.get("id")
    }

    chars_root = json.loads((ROOT / "data" / "characters.json").read_text(encoding="utf-8"))
    npcs_root = json.loads((ROOT / "data" / "npcs.json").read_text(encoding="utf-8"))
    comps_root = json.loads((ROOT / "data" / "companions.json").read_text(encoding="utf-8"))

    known_npc_ids: set[str] = set()
    for rec in chars_root.get("characters", []):
        if isinstance(rec, dict) and rec.get("id"):
            known_npc_ids.add(str(rec["id"]))
    for rec in npcs_root.get("npcs", []):
        if isinstance(rec, dict) and rec.get("id"):
            known_npc_ids.add(str(rec["id"]))
    comps_map = comps_root.get("companions", {})
    if isinstance(comps_map, dict):
        known_npc_ids.update(str(k) for k in comps_map.keys() if k)

    return port_fac_ids, port_dist_ids, known_npc_ids


def validate_town(
    port_id: str,
    map_data: dict,
    sched_data: dict,
    scenes_fac_ids: set[str],
    port_dist_ids: set[str],
    known_npc_ids: set[str],
) -> list[str]:
    errs: list[str] = []

    if map_data.get("port_id") != port_id:
        errs.append(f"map.port_id={map_data.get('port_id')!r} 与目标 '{port_id}' 不一致")

    canvas = map_data.get("canvas_size")
    if (
        not isinstance(canvas, list)
        or len(canvas) != 2
        or any(not isinstance(v, int) or isinstance(v, bool) or v <= 0 for v in canvas)
    ):
        errs.append(f"map.canvas_size 非法: {canvas!r}")
    elif canvas[0] * 9 != canvas[1] * 16:
        errs.append(f"map.canvas_size={canvas!r} 不符合 16:9 比例")

    if map_data.get("coord_space") != "normalized_texture_local":
        errs.append(
            f"map.coord_space={map_data.get('coord_space')!r}，应为 'normalized_texture_local'"
        )

    landmarks = map_data.get("landmarks")
    lm_ids: list[str] = []
    lm_set: set[str] = set()
    used_facs: dict[str, str] = {}
    used_dists: dict[str, str] = {}

    if not isinstance(landmarks, list) or not landmarks:
        errs.append("map.landmarks 为空或不是数组")
        landmarks = []

    for idx, lm in enumerate(landmarks):
        if not isinstance(lm, dict):
            errs.append(f"landmarks[{idx}] 不是对象")
            continue
        lid = str(lm.get("id", "")).strip()
        if not lid:
            errs.append(f"landmarks[{idx}].id 为空")
            continue
        if lid in lm_set:
            errs.append(f"重复地标 id: '{lid}'")
            continue
        lm_set.add(lid)
        lm_ids.append(lid)
        _check_point(lm.get("pos"), 0.04, 0.96, f"landmark '{lid}'.pos", errs)

        for fid in lm.get("facility_ids", []):
            sfid = str(fid)
            if sfid not in scenes_fac_ids:
                errs.append(f"landmark '{lid}' 引用悬空 facility_id '{sfid}'")
            elif sfid in used_facs:
                errs.append(f"facility_id '{sfid}' 重复分配于 '{used_facs[sfid]}' 与 '{lid}'")
            else:
                used_facs[sfid] = lid

        for did in lm.get("district_ids", []):
            sdid = str(did)
            if sdid not in port_dist_ids:
                errs.append(f"landmark '{lid}' 引用悬空 district_id '{sdid}'")
            elif sdid in used_dists:
                errs.append(f"district_id '{sdid}' 重复分配于 '{used_dists[sdid]}' 与 '{lid}'")
            else:
                used_dists[sdid] = lid

        sp = lm.get("special_open")
        if sp is not None:
            if not isinstance(sp, dict):
                errs.append(f"landmark '{lid}'.special_open 须为对象或 null")
            else:
                if not str(sp.get("label", "")).strip():
                    errs.append(f"landmark '{lid}'.special_open.label 为空")
                if not str(sp.get("closed_stamp", "")).strip():
                    errs.append(f"landmark '{lid}'.special_open.closed_stamp 为空")
                if not (SPECIAL_COND_KEYS & set(sp.keys())):
                    errs.append(f"landmark '{lid}'.special_open 缺少条件键")

    missing_facs = sorted(scenes_fac_ids - set(used_facs.keys()))
    if missing_facs:
        errs.append(f"存在未覆盖的设施 facility_ids: {missing_facs}")

    missing_dists = sorted(port_dist_ids - set(used_dists.keys()))
    if missing_dists:
        errs.append(f"存在未覆盖的城区 district_ids: {missing_dists}")

    entry_lm = str(map_data.get("entry_landmark", "")).strip()
    if entry_lm not in lm_set:
        errs.append(f"map.entry_landmark '{entry_lm}' 不存在于 landmarks")

    roads = map_data.get("roads")
    adj: dict[str, set[str]] = {lid: set() for lid in lm_ids}
    seen_edges: set[tuple[str, str]] = set()
    if not isinstance(roads, list):
        errs.append("map.roads 不是数组")
        roads = []
    for idx, edge in enumerate(roads):
        if not isinstance(edge, dict):
            errs.append(f"roads[{idx}] 不是对象")
            continue
        u = str(edge.get("from", "")).strip()
        v = str(edge.get("to", "")).strip()
        if not u or not v:
            errs.append(f"roads[{idx}] 存在空端点")
            continue
        if u == v:
            errs.append(f"roads[{idx}] 存在自环边 '{u}'")
            continue
        if u not in lm_set or v not in lm_set:
            errs.append(f"roads[{idx}] 存在悬空端点 '{u}' <-> '{v}'")
            continue
        ekey = (u, v) if u < v else (v, u)
        if ekey in seen_edges:
            errs.append(f"roads[{idx}] 存在重复无向边 '{u}' <-> '{v}'")
            continue
        seen_edges.add(ekey)
        adj[u].add(v)
        adj[v].add(u)
        wps = edge.get("waypoints", [])
        if not isinstance(wps, list):
            errs.append(f"roads[{idx}].waypoints 不是数组")
        else:
            for widx, wp in enumerate(wps):
                _check_point(wp, 0.02, 0.98, f"roads[{idx}].waypoints[{widx}]", errs)

    if lm_ids:
        start = lm_ids[0]
        visited = {start}
        q: deque[str] = deque([start])
        while q:
            cur = q.popleft()
            for nb in sorted(adj[cur]):
                if nb not in visited:
                    visited.add(nb)
                    q.append(nb)
        unreachable = sorted(lm_set - visited)
        if unreachable:
            errs.append(f"路网非单连通分量，不可达节点: {unreachable}")

    if sched_data.get("port_id") != port_id:
        errs.append(f"schedule.port_id={sched_data.get('port_id')!r} 与目标 '{port_id}' 不一致")

    residents = sched_data.get("residents")
    if not isinstance(residents, list):
        errs.append("schedule.residents 不是数组")
        residents = []
    seen_npcs: set[str] = set()
    seen_rule_ids: set[str] = set()
    for idx, res in enumerate(residents):
        if not isinstance(res, dict):
            errs.append(f"residents[{idx}] 不是对象")
            continue
        nid = str(res.get("npc_id", "")).strip()
        if not nid:
            errs.append(f"residents[{idx}].npc_id 为空")
            continue
        if nid in seen_npcs:
            errs.append(f"residents 存在重复 npc_id '{nid}'")
            continue
        seen_npcs.add(nid)
        if nid not in known_npc_ids:
            errs.append(f"residents[{idx}].npc_id '{nid}' 不存在于 characters/npcs/companions")
        rules = res.get("rules")
        if not isinstance(rules, list) or not rules:
            errs.append(f"resident '{nid}'.rules 为空")
            continue
        for ridx, rule in enumerate(rules):
            if not isinstance(rule, dict):
                errs.append(f"resident '{nid}'.rules[{ridx}] 不是对象")
                continue
            rid = str(rule.get("id", "")).strip()
            if not rid:
                errs.append(f"resident '{nid}'.rules[{ridx}].id 为空")
            elif rid in seen_rule_ids:
                errs.append(f"重复规则 id '{rid}'")
            else:
                seen_rule_ids.add(rid)
            target_lm = str(rule.get("landmark", "")).strip()
            if target_lm not in lm_set:
                errs.append(f"rule '{rid}' 引用悬空 landmark '{target_lm}'")
            if not str(rule.get("status", "")).strip():
                errs.append(f"rule '{rid}'.status 为空")
            when = rule.get("when", {})
            if not isinstance(when, dict):
                errs.append(f"rule '{rid}'.when 不是对象")
            elif "time_slot" in when and str(when["time_slot"]) not in VALID_TIME_SLOTS:
                errs.append(f"rule '{rid}'.when.time_slot 非法: {when['time_slot']!r}")

    vpool = sched_data.get("visitor_pool")
    if not isinstance(vpool, dict):
        errs.append("schedule.visitor_pool 不是对象")
    else:
        dc = vpool.get("daily_count")
        if not isinstance(dc, int) or isinstance(dc, bool) or dc < 0:
            errs.append(f"visitor_pool.daily_count 非法: {dc!r}")
        prefs = vpool.get("preferred_landmarks")
        if not isinstance(prefs, list) or not prefs:
            errs.append("visitor_pool.preferred_landmarks 为空")
        else:
            for plm in prefs:
                if str(plm) not in lm_set:
                    errs.append(f"visitor_pool.preferred_landmarks 引用悬空 landmark '{plm}'")
        cands = vpool.get("candidates")
        if isinstance(cands, list):
            for cid in cands:
                if str(cid) not in known_npc_ids:
                    errs.append(f"visitor_pool.candidates 引用悬空 npc_id '{cid}'")

    return errs


def run_self_tests(
    port_id: str,
    map_data: dict,
    sched_data: dict,
    scenes_fac_ids: set[str],
    port_dist_ids: set[str],
    known_npc_ids: set[str],
) -> list[str]:
    failures: list[str] = []

    def expect_caught(name: str, mut_map: dict, mut_sched: dict) -> None:
        errs = validate_town(port_id, mut_map, mut_sched, scenes_fac_ids, port_dist_ids, known_npc_ids)
        if not errs:
            failures.append(f"自检漏判: {name}")

    cut_lm = str(map_data["landmarks"][-1]["id"])
    m = copy.deepcopy(map_data)
    m["roads"] = [e for e in m["roads"] if cut_lm not in (e["from"], e["to"])]
    expect_caught("断图", m, copy.deepcopy(sched_data))

    loop_lm = str(map_data.get("entry_landmark", map_data["landmarks"][0]["id"]))
    m = copy.deepcopy(map_data)
    m["roads"].append({"from": loop_lm, "to": loop_lm, "waypoints": []})
    expect_caught("自环边", m, copy.deepcopy(sched_data))

    m = copy.deepcopy(map_data)
    cleared_fac = False
    for lm in m["landmarks"]:
        if lm.get("facility_ids"):
            lm["facility_ids"] = []
            cleared_fac = True
            break
    if not cleared_fac:
        m["landmarks"][0]["facility_ids"] = []
    expect_caught("设施缺覆盖", m, copy.deepcopy(sched_data))

    m = copy.deepcopy(map_data)
    m["landmarks"][0]["district_ids"].append(f"{port_id}_ghost_dist")
    expect_caught("城区悬空ID", m, copy.deepcopy(sched_data))

    s = copy.deepcopy(sched_data)
    s["residents"][0]["npc_id"] = "ghost_npc_id"
    expect_caught("日程悬空npc_id", copy.deepcopy(map_data), s)

    s = copy.deepcopy(sched_data)
    s["residents"][0]["rules"][0]["landmark"] = "ghost_landmark"
    expect_caught("日程悬空landmark", copy.deepcopy(map_data), s)

    s = copy.deepcopy(sched_data)
    s["residents"][0]["rules"][0]["when"]["time_slot"] = "midnight"
    expect_caught("非法time_slot", copy.deepcopy(map_data), s)

    m = copy.deepcopy(map_data)
    m["canvas_size"] = [1600, 1000]
    expect_caught("非16:9画布", m, copy.deepcopy(sched_data))

    return failures


def main() -> int:
    parser = argparse.ArgumentParser(description="校验城镇鸟瞰坊市地图与 NPC 日程表")
    parser.add_argument("--no-self-test", action="store_true", help="跳过内存反向变异自检")
    args = parser.parse_args()

    map_files = sorted(TOWN_MAPS_DIR.glob("*.json"))
    if not map_files:
        print("FAIL: data/town_maps/ 下无地图 JSON")
        return 1

    all_errs: list[str] = []
    for map_path in map_files:
        port_id = map_path.stem
        sched_path = TOWN_SCHEDS_DIR / f"{port_id}.json"
        if not sched_path.exists():
            all_errs.append(f"[{port_id}] 缺少日程文件: data/town_schedules/{port_id}.json")
            continue

        map_data = json.loads(map_path.read_text(encoding="utf-8"))
        sched_data = json.loads(sched_path.read_text(encoding="utf-8"))
        fac_ids, dist_ids, npc_ids = load_reference_data(port_id)

        errs = validate_town(port_id, map_data, sched_data, fac_ids, dist_ids, npc_ids)
        if errs:
            all_errs.extend(f"[{port_id}] {e}" for e in errs)
            continue

        print(
            f"OK [{port_id}]: landmarks={len(map_data['landmarks'])} single-connected, "
            f"roads={len(map_data['roads'])}, "
            f"facilities={len(fac_ids)}/{len(fac_ids)}, "
            f"districts={len(dist_ids)}/{len(dist_ids)}, "
            f"residents={len(sched_data['residents'])} verified, "
            f"canvas={map_data['canvas_size']}"
        )

        if not args.no_self_test:
            st_fails = run_self_tests(port_id, map_data, sched_data, fac_ids, dist_ids, npc_ids)
            if st_fails:
                all_errs.extend(f"[{port_id}] {e}" for e in st_fails)
            else:
                print(f"OK [{port_id}]: 8/8 内存反向变异自检全部拦截")

    if all_errs:
        for e in all_errs:
            print(f"FAIL: {e}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
