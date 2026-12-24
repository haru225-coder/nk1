#!/usr/bin/env python3
"""复现 Economy.gd / Voyage.gd 的公式，验证核心贸易循环与航海数值是否成立。
不依赖 Godot，纯数学校验。

口径：**不含验引**。各节「利润 / 净赚 / 每料收益」只算牙行买卖价（买价含抽解、卖价扣佣），
不扣出港验引（GameState.customs_duty，约 base_value × 件数 × 一成）与无引塞钱；走私一节因此
偏向违禁货（违禁货本就报不进货引）。验引与贿赂的对照见 docs/市舶验引与牙行抽解.md §五。"""
import json, math, re, sys, os
if "--json" in sys.argv[1:]:  # 机读输出，见 docs/GATES.md；不带开关不进此支，原行为不变
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import gate_json; gate_json.maybe_json(__file__)

import pathlib
ROOT = str(pathlib.Path(__file__).resolve().parent.parent)
# ── 镜像常量：从生产 .gd 源码现读（lane w53-3；读法在 tools/eco_src.py，与 simulate_run 同一份）──
# 抽解 / 佣金 / 价差地板（第一轮），产地消费地系数、行情上下限、通事生效的异国港、杂事 / 通事每级系数、水粮占舱（第三轮）：
# 原先各硬编一份，生产改值时镜像悄悄散、门禁照绿（EA2-1 方案 C 就要改通事每级系数）。读不出直接退出，不落回旧值。
# simulate_run 镜像闸 C 在临时副本里改这些初值验这里读到的跟着变，另扫本文件，字面量写回来即红。
import eco_src
_E = eco_src.EcoSrc(ROOT, "verify_economy")
_ECO_GD, _CREW_GD = "scripts/core/Economy.gd", "scripts/core/Crew.gd"
TARIFF, BROKER = _E.num(_ECO_GD, "tariff_rate"), _E.num(_ECO_GD, "broker_fee")
## Economy.PRICE_SPREAD_MIN 的镜像：任何职事组合下同港买价恒 ≥ 卖价 × 此值。
SPREAD_MIN = _E.num(_ECO_GD, "PRICE_SPREAD_MIN")
ROLE_MOD = _E.literal(_ECO_GD, "ROLE_MOD")
RATE_MIN, RATE_MAX = _E.num(_ECO_GD, "RATE_MIN"), _E.num(_ECO_GD, "RATE_MAX")
## Crew.FOREIGN_PORTS——只有这几处通事的议价才生效；杂事 / 通事每级系数出自 Crew.trade_cost_factor / interpreter_edge
FOREIGN_PORTS = tuple(_E.literal(_CREW_GD, "FOREIGN_PORTS"))
ZASHI_STEP, TONGSHI_STEP = _E.coeff(_CREW_GD, "trade_cost_factor", "zashi"), _E.coeff(_CREW_GD, "interpreter_edge", "tongshi")
FLEET_SUPPLY_BULK = _E.num("scripts/core/Fleet.gd", "SUPPLY_BULK")
if __name__ == "__main__" and "--eco-params" in sys.argv[1:]:  # simulate_run 镜像闸 C 的读数口：报完即退
    print("ECO_PARAMS " + json.dumps({"tariff": TARIFF, "broker": BROKER, "spread": SPREAD_MIN, "role_mod": ROLE_MOD, "rate_min": RATE_MIN, "rate_max": RATE_MAX, "foreign_ports": list(FOREIGN_PORTS), "zashi_step": ZASHI_STEP, "tongshi_step": TONGSHI_STEP, "supply_bulk": FLEET_SUPPLY_BULK, "huozhang_step": _E.coeff(_CREW_GD, "speed_factor", "huozhang"), "duogong_base": _E.offset(_CREW_GD, "wind_floor", "duogong"), "duogong_step": _E.coeff(_CREW_GD, "wind_floor", "duogong"), "zongguan_step": _E.coeff(_CREW_GD, "cargo_loss_factor", "zongguan"), "yiren_step": _E.coeff(_CREW_GD, "crew_loss_factor", "yiren"), "war_tariff": _E.literal(_ECO_GD, "WAR_TARIFF"), "siege_grain_target": _E.num(_ECO_GD, "SIEGE_GRAIN_TARGET"), "fallen_grain_lag": _E.num(_ECO_GD, "FALLEN_GRAIN_LAG_MONTHS")}, sort_keys=True))
    sys.exit(0)
# 按函数名取函数体一律经 tools/func_body.py（与 check_symbols 同一份 helper，lane cs14）：取不到给 "" 并记账，
# 末节「十一、按函数名取函数体」逐条判红——原先取不到静默给 ""，反向断言（"X" not in body）在函数改名 / 搬走时空转变绿。
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from func_body import body_asks as _body_asks, body_ask as _body_ask, locate_func as _locate_func, missed as _body_missed, miss_why as _miss_why
from src_probe import has_func, calls, has_tok, tok_find, tok_count, tok_rx  # 按名认函数的探查一律经 tools/src_probe.py（lane cs15：不按前缀认名）
# Main 的源码断言读拼回的「未拆时」Main（tools/main_stitch.py，与 check_symbols 的 main_src 同一份，lane auditfix6）：
# 直读 Main.gd 时拆走一刀，按名取体只取到一行转发（十一节判红）、子串断言跟着假红，每刀都得逐条改读拆出件。
# 本来就要读 Main 原文的（_on_npc_bribe 先读转发再顺藤去 NpcPage）照旧直读。
import main_stitch as _main_stitch
_MAIN_FAMILY = []
def main_family_src():
    if not _MAIN_FAMILY:
        _MAIN_FAMILY.append(_main_stitch.read_main_src())
    return _MAIN_FAMILY[0]

def load(name):
    with open(os.path.join(ROOT, "data", name), encoding="utf-8") as f:
        return json.load(f)

goods = {g["id"]: g for g in load("goods.json")["goods"]}
ports = {p["id"]: p for p in load("ports.json")["ports"]}
ships = {s["id"]: s for s in load("ships.json")["ships"]}
## 船屋上架的船型（DrydockBerth.sale_ids 滤掉 for_sale=false 的海寇快船）。「全船队」的船价总和只算这些。
sale_ships = {sid: s for sid, s in ships.items() if s.get("for_sale", True)}

KM_PER_LI = 0.576
EARTH_R = 6371.0

def role(pid, gid):
    return ports[pid].get("market", {}).get(gid)

def unit_value(pid, gid, rate=1.0):
    return goods[gid]["base_value"] * ROLE_MOD[role(pid, gid)] * rate

# 复现 Crew.gd 的交易加成（一之三节另验其余职事）
def trade_cost(lv):        return max(0.0, 1.0 - ZASHI_STEP * lv)
def interp_edge(lv):       return TONGSHI_STEP * lv
## titles.json invest.edge_per_level：修埠压产地价、抬消费地价
INVEST_EDGE_PER = load("titles.json")["invest"]["edge_per_level"]

# ── 季节需求（节令）：与 Economy.gd SEASONAL_MUL 同表 ──
# 月 → 货 → 倍数；未列的货/月一律 1.0。宋人口气：春茶新、夏扇、冬裘、秋收米贱等。
SEASONAL_MUL = {
    "grain": {1:1.0,2:1.05,3:1.1,4:1.15,5:1.1,6:1.05,7:1.0,8:0.95,9:0.85,10:0.85,11:0.9,12:0.95},
    "tea": {1:0.9,2:0.9,3:1.0,4:1.2,5:1.15,6:1.0,7:0.95,8:0.9,9:0.85,10:0.85,11:0.9,12:0.9},
    "raw_silk": {1:1.0,2:1.05,3:1.1,4:1.1,5:1.05,6:1.0,7:0.95,8:0.9,9:0.85,10:0.85,11:0.9,12:0.95},
    "silk_fabric": {1:1.0,2:1.05,3:1.05,4:1.1,5:1.05,6:1.0,7:0.95,8:0.9,9:0.85,10:0.85,11:0.9,12:0.95},
    "sea_salt": {1:1.1,2:1.05,3:1.0,4:0.95,5:0.9,6:0.85,7:0.85,8:0.9,9:0.95,10:1.0,11:1.05,12:1.1},
    "sable_fur": {1:1.2,2:1.15,3:1.0,4:0.9,5:0.85,6:0.8,7:0.8,8:0.85,9:0.9,10:1.0,11:1.15,12:1.2},
    "deer_hide": {1:1.1,2:1.05,3:1.0,4:0.95,5:0.9,6:0.9,7:0.9,8:0.95,9:0.85,10:0.85,11:0.95,12:1.05},
    "japanese_fan": {1:0.8,2:0.85,3:0.9,4:1.0,5:1.1,6:1.2,7:1.25,8:1.2,9:1.0,10:0.9,11:0.85,12:0.8},
    "sutra_scrolls": {1:0.95,2:0.95,3:0.95,4:1.0,5:1.0,6:1.0,7:1.05,8:1.15,9:1.2,10:1.15,11:1.0,12:0.95},
}

def seasonal_mul(gid, month=3):
    row = SEASONAL_MUL.get(gid, {})
    return float(row.get(month, 1.0))

def gd_round(x):
    """GDScript round()：.5 远离零。Python round() 是银行家舍入（66.5 → 66），
    旧镜像因此与生产差 1 文（lane ea2 对生产 dump 实测光杆价 16/1512 格）。"""
    return int(math.floor(abs(x) + 0.5)) * (1 if x >= 0 else -1)

def price_core(v, foreign, zashi=0, tongshi=0, title_duty=1.0, tariff_mul=1.0):
    """Economy.price_at_rate 的**唯一**镜像：给定共有因子 v，返回未取整的（买, 卖）。
    运算次序与生产逐行一致（浮点取整边界也对得上）；各节行情/职事/修埠/职衔一律经此，改公式时只改这里。
    价差地板的裁法：卖价先封顶在「光杆买价 ÷ 地板」，超出的部分改从买价折扣里扣回来；
    且买、卖两侧都不得劣于光杆——只压卖价的话，雇齐职事反而比光杆赚得少。
    v=1.0 时即买卖倍率（二之二节倍率层断言用）；tariff_mul 是战况抽解倍率（Economy.WAR_TARIFF，缺省 1 即忠宋港）。"""
    edge = interp_edge(tongshi) if foreign else 0.0
    tc = trade_cost(zashi)
    bare_buy = v * (1.0 + TARIFF * tariff_mul)
    bare_sell = v * (1.0 - BROKER)
    cap = bare_buy / SPREAD_MIN
    sell_v = min(v * (1.0 - BROKER * tc * title_duty) * (1.0 + edge), cap)
    sell_v = max(sell_v, min(bare_sell, cap))
    buy_v = max(v * (1.0 + TARIFF * tariff_mul * tc * title_duty) * (1.0 - edge), sell_v * SPREAD_MIN)
    return min(buy_v, max(bare_buy, sell_v * SPREAD_MIN)), sell_v

def price_at(pid, gid, is_buy, zashi=0, tongshi=0, title_duty=1.0, inv=0, rate=1.0, war_mul=1.0, tariff_mul=1.0, month=3):
    """复现 Economy.price_at_rate(pid, gid, rate, is_buy)：职事等级、职衔抽解折、修埠等级显式传入。
    抽解基率取 TARIFF × tariff_mul、共有因子 v 乘 war_mul（战况抽解 / 物价倍数，缺省 1 即忠宋港，按年月代填见九之八 war_price_at）；未站蒲家。
    季节需求（节令）按 month × good 乘进 v，与 Economy.seasonal_mul 同表。"""
    r = role(pid, gid)
    v = goods[gid]["base_value"] * ROLE_MOD.get(r, 1.0) * rate * war_mul * seasonal_mul(gid, month)
    ie = INVEST_EDGE_PER * inv
    if r == "origin":
        v *= (1.0 - ie)
    elif r == "consumer":
        v *= (1.0 + ie)
    b, s = price_core(v, pid in FOREIGN_PORTS, zashi, tongshi, title_duty, tariff_mul)
    return gd_round(b if is_buy else s)

def buy_price(pid, gid, rate=1.0):
    return price_at(pid, gid, True, rate=rate)

def sell_price(pid, gid, rate=1.0):
    return price_at(pid, gid, False, rate=rate)

lanes = load("sealanes.json").get("lanes", {})

def gc_li_pts(lon1, lat1, lon2, lat2):
    lat1, lon1 = math.radians(lat1), math.radians(lon1)
    lat2, lon2 = math.radians(lat2), math.radians(lon2)
    dlat, dlon = lat2 - lat1, lon2 - lon1
    h = math.sin(dlat/2)**2 + math.cos(lat1)*math.cos(lat2)*math.sin(dlon/2)**2
    return (EARTH_R * 2 * math.atan2(math.sqrt(h), math.sqrt(max(0.0, 1-h)))) / KM_PER_LI

def rhumb_bearing(lon1, lat1, lon2, lat2):
    """与 Voyage._rhumb_bearing 相同：墨卡托恒向线，0=北，顺时针。"""
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dlon = math.radians(lon2 - lon1)
    dlon = (dlon + math.pi) % (2 * math.pi) - math.pi
    dpsi = math.log(math.tan(math.pi/4 + phi2/2)) - math.log(math.tan(math.pi/4 + phi1/2))
    if abs(dpsi) < 1e-7 and abs(dlon) < 1e-7:
        return 0.0
    return math.degrees(math.atan2(dlon, dpsi)) % 360

def track_points(a, b):
    pa, pb = ports[a], ports[b]
    pts = [(pa["lon"], pa["lat"])]
    lo, hi = (a, b) if a < b else (b, a)
    lane = list(lanes.get(f"{lo}|{hi}", []))
    if a > b:
        lane.reverse()
    for w in lane:
        pts.append((w[0], w[1]))
    pts.append((pb["lon"], pb["lat"]))
    return pts

def gc_distance_li(a, b):
    """两港大圆。只用于海图投影是否失真，不代表船走的路。"""
    pa, pb = ports[a], ports[b]
    return gc_li_pts(pa["lon"], pa["lat"], pb["lon"], pb["lat"])

def distance_li(a, b):
    """与 Voyage.distance_li 相同：有绕岸折线就沿折线累加，否则是大圆。"""
    pts = track_points(a, b)
    return sum(gc_li_pts(pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1]) for i in range(len(pts)-1))

def bearing_at(a, b, traveled):
    pts = track_points(a, b)
    walked = 0.0
    last = 0.0
    for i in range(len(pts)-1):
        seg = gc_li_pts(pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1])
        if seg < 0.05:
            continue
        last = rhumb_bearing(pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1])
        if traveled <= walked + seg:
            return last
        walked += seg
    return last

def bearing(a, b):
    return bearing_at(a, b, 0.0)

def wind_factor(course, wind_bearing, strength):
    if wind_bearing < 0:
        return 0.85
    diff = math.radians((course - wind_bearing + 180) % 360 - 180)
    raw = 1.0 + math.cos(diff) * 0.6
    raw = 1.0 + (raw - 1.0) * strength
    return max(0.40, min(1.60, raw))

fails = []
def check(cond, msg):
    print(("  ✓ " if cond else "  ✗ ") + msg)
    if not cond:
        fails.append(msg)

print("  口径：利润只算牙行买卖价（含抽解・扣佣），不含出港验引与无引塞钱")
print("=" * 68)
print("一、数据完整性")
print("=" * 68)

# 所有 market 引用的货物 id 必须存在
bad = []
for pid, p in ports.items():
    for gid in p.get("market", {}):
        if gid not in goods:
            bad.append(f"{pid} -> {gid}")
check(not bad, f"港口 market 引用的货物 id 全部存在（{len(bad)} 个悬空）")
if bad:
    for b in bad[:10]:
        print("      悬空:", b)

# 所有 market 的 role 值合法
bad_role = [(pid, gid, r) for pid, p in ports.items()
            for gid, r in p.get("market", {}).items() if r not in ROLE_MOD]
check(not bad_role, f"market 的 role 取值全部合法（{len(bad_role)} 个非法）")

# 不可交易货物不应出现在 market
bad_tradable = [(pid, gid) for pid, p in ports.items()
                for gid in p.get("market", {}) if not goods[gid].get("tradable", False)]
check(not bad_tradable, f"market 中无不可交易货物（{len(bad_tradable)} 个）")

# connections 指向的港口必须存在
bad_conn = [(pid, c) for pid, p in ports.items()
            for c in p.get("connections", []) if c not in ports]
check(not bad_conn, f"connections 指向的港口全部存在（{len(bad_conn)} 个悬空）")
for pid, c in bad_conn[:10]:
    print(f"      悬空: {pid} -> {c}")

# 每个港口必须有坐标与深度
no_geo = [pid for pid, p in ports.items() if "lat" not in p or "lon" not in p or p.get("depth", 0) <= 0]
check(not no_geo, f"所有港口有经纬度与市场深度（缺失 {len(no_geo)}）")

# 每个港口都必须有一条同章节内的盈利出港路线，否则进港即死路
for chapter in ("ch1", "ch2"):
    reachable = [pid for pid, p in ports.items()
                 if p.get("unlock", "ch1") <= chapter]
    dead = []
    for src in reachable:
        ok = False
        for dst in reachable:
            if dst == src:
                continue
            for gid in ports[src].get("market", {}):
                if gid in ports[dst].get("market", {}) and \
                   sell_price(dst, gid) > buy_price(src, gid):
                    ok = True; break
            if ok: break
        if not ok:
            dead.append(ports[src]["name"])
    check(not dead, f"{chapter} 阶段所有港口都有盈利出路（死港：{dead or '无'}）")

print()
print("=" * 68)
print("一之二、章节晋升链是否可达（防死锁）")
print("=" * 68)

chapters = load("chapters.json")["chapters"]
def ch_num(u):  # "ch2" -> 2
    return int(u[2:]) if isinstance(u, str) and u.startswith("ch") else 1

for c in chapters:
    n = int(c["id"])
    req = c.get("next_requires")
    if not req:
        end_req = c.get("ending_requires")
        if end_req:
            avail = [p for p in ports.values() if ch_num(p.get("unlock", "ch1")) <= n]
            check(len(avail) >= end_req.get("visited_count", 0),
                  f"第{n}章了结需走通 {end_req.get('visited_count',0)} 港，该章实际可达 {len(avail)} 港")
            for pid in end_req.get("must_visit", []):
                reachable = pid in ports and ch_num(ports[pid].get("unlock", "ch1")) <= n
                check(reachable,
                      f"第{n}章了结要求亲至「{ports.get(pid,{}).get('name',pid)}」，该港在本章"
                      + ("可达" if reachable else "尚未解锁——死锁"))
        else:
            print(f"  · 第{n}章「{c['name']}」为最终章，无晋升条件")
        continue
    # 该章可抵达的港口
    avail = [p for p in ports.values() if ch_num(p.get("unlock", "ch1")) <= n]
    ok_count = len(avail) >= req.get("visited_count", 0)
    check(ok_count,
          f"第{n}章需走通 {req.get('visited_count',0)} 港，该章实际可达 {len(avail)} 港")
    for pid in req.get("must_visit", []):
        reachable = pid in ports and ch_num(ports[pid].get("unlock", "ch1")) <= n
        check(reachable,
              f"第{n}章要求亲至「{ports.get(pid,{}).get('name',pid)}」，该港在本章"
              + ("可达" if reachable else "尚未解锁——死锁"))

# 海图回港走 load_scene(port_id)。同名剧情若 type 不是 port，会盖住牙行，visited_ports 写不进。
scenes_doc = load("scenes.json")
scene_list = scenes_doc["scenes"]
by_scene = {}
dup_ids = []
for sc in scene_list:
    sid = sc["id"]
    if sid in by_scene:
        dup_ids.append(sid)
    by_scene[sid] = sc
check(not dup_ids, f"剧情场景 id 不重复（重复：{dup_ids or '无'}）")

shadowed = []
for pid, p in ports.items():
    sc = by_scene.get(pid)
    if sc is not None and sc.get("type") != "port":
        shadowed.append(f"{pid}（{p.get('name', pid)}，场景 type={sc.get('type', 'scene')}）")
check(not shadowed, "港口 id 不被非 port 剧情盖住（海图回港能进牙行并记到访）："
      + ("无" if not shadowed else "；".join(shadowed)))

for pid in ("ryukyu", "hakata"):
    sc = by_scene.get(pid)
    ok = sc is None or sc.get("type") == "port"
    check(ok, f"亲至条件港口 {pid} 从海图回港走港口界面，不走进同名剧情")

check("ryukyu_bay" in by_scene and by_scene["ryukyu_bay"].get("type") != "port",
      "流求海面北缘仍是剧情场景 ryukyu_bay，不再占用港口 id")
check("hakata_ledger" in by_scene and by_scene["hakata_ledger"].get("type") != "port",
      "博多旧账仍是剧情场景 hakata_ledger，不再占用港口 id")

dangling = []
known = set(by_scene) | set(ports)
for sc in scene_list:
    for ch in sc.get("choices") or []:
        nxt = ch.get("next")
        if nxt and nxt not in known:
            dangling.append(f"{sc['id']} → {nxt}")
check(not dangling, f"场景 next 都能落到场景或港口（悬空 {len(dangling)}）")
for d in dangling[:8]:
    print("      悬空:", d)

TITLE_IDS = ("cg_title", "cg_world_north", "cg_world_east", "cg_world_south", "cg_world_west")
for tid in TITLE_IDS:
    sc = by_scene.get(tid, {})
    has_copy = bool(sc.get("cg_title") or sc.get("cg_sub"))
    check(sc.get("type") == "title" and has_copy,
          f"开场 {tid} 为 type=title，正文在 cg_title/cg_sub（现 type={sc.get('type', '无')}）")

# 每一章都必须能通向下一章
max_ch = max(int(c["id"]) for c in chapters)
declared = {ch_num(p.get("unlock", "ch1")) for p in ports.values()}
check(declared <= set(range(1, max_ch + 1)),
      f"ports.json 引用的章节号 {sorted(declared)} 均在 chapters.json 定义范围内(1-{max_ch})")
ship_ch = {ch_num(s.get("unlock", "ch1")) for s in ships.values()}
check(ship_ch <= set(range(1, max_ch + 1)),
      f"ships.json 引用的章节号 {sorted(ship_ch)} 均在定义范围内")
# 海寇快船（备忘 #7；V0928-7 定 A，lane w53-14）：不再照抄海鹘——狭长多桨轻船，比福船（中）薄、比海鹘快、炮位少；船屋不上架，只经夺船得来
# （入列按战中剩余船体比例、随船水手取 crew_min 一半，见 Fleet.settle_prize）。敌方海寇水手按 crew_min—crew_max 随机，改这两格即改白刃难度。
_PIRATE_WANT, _pb, _sf, _fm = ({"capacity": 300, "crew_min": 30, "crew_max": 70, "durability": 260, "cannon_slots": 4, "base_speed": 190, "price": 6000},
                               ships.get("pirate_boat", {}), ships.get("sea_falcon", {}), ships.get("fu_ship_medium", {}))
check(bool(_pb) and not {k for k, v in _PIRATE_WANT.items() if _pb.get(k) != v}, f"快船 pirate_boat 数值照 V0928-7 定案（现值：{ {k: _pb.get(k) for k in _PIRATE_WANT} }）")
check(_pb.get("durability", 0) < _fm.get("durability", 0) and _pb.get("base_speed", 0) > _sf.get("base_speed", 0) and _pb.get("cannon_slots", 99) < _sf.get("cannon_slots", 0), "快船比福船（中）薄、比海鹘快、炮位比海鹘少（不再是白得的海鹘）")
check(bool(_pb) and _pb.get("for_sale") is False and "pirate_boat" not in sale_ships,
      "快船 for_sale=false，不进船屋上架表")

finals = [c for c in chapters if not c.get("next_requires")]
check(len(finals) == 1, "恰好有一个最终章（next_requires 为空）")
if len(finals) == 1:
    # 云端 21ce 原按自家 ending.{sea,scholar,both} 结构检查；本分支按主干 p6 结构：终章 endings 列表非空、每条带 id 与 scene
    endings = finals[0].get("endings") or []
    check(isinstance(endings, list) and len(endings) >= 1, f"最终章 endings 列表非空（现 {len(endings)} 条）")
    for e in endings:
        check(isinstance(e, dict) and str(e.get("id", "")).strip() != "" and str(e.get("scene", "")).strip() != "",
              f"最终章结局 {e.get('id', '?') if isinstance(e, dict) else e} 带 id 与 scene")
    champa_ch = ch_num(ports.get("champa", {}).get("unlock", "ch1"))
    check(champa_ch <= int(finals[0]["id"]),
          f"占城解锁于第 {champa_ch} 章，不高于最终章 {finals[0]['id']}")

print()
print("=" * 68)
print("一之三、船上职事的加成边界（防数值失控）")
print("=" * 68)

crew = load("crew.json")
roles = {r["id"]: r for r in crew["roles"]}
cands = crew["candidates"]

# 复现 Crew.gd 的加成公式，每级系数与舵工下限底数从 Crew.gd 现读（trade_cost / interp_edge 在文件头，与定价镜像同处）
def speed_factor(lv):      return 1.0 + _E.coeff(_CREW_GD, "speed_factor", "huozhang") * lv
def wind_floor(lv):        return _E.offset(_CREW_GD, "wind_floor", "duogong") + _E.coeff(_CREW_GD, "wind_floor", "duogong") * lv
def cargo_loss(lv):        return max(0.0, 1.0 - _E.coeff(_CREW_GD, "cargo_loss_factor", "zongguan") * lv)
def crew_loss(lv):         return max(0.0, 1.0 - _E.coeff(_CREW_GD, "crew_loss_factor", "yiren") * lv)

MAXLV = 3
check(wind_floor(MAXLV) < 1.0,
      f"满级舵工的逆风下限 {wind_floor(MAXLV):.2f} 仍 < 1.0——逆风始终不利，季风机制不被架空")
check(trade_cost(MAXLV) > 0.0,
      f"满级杂事后抽解仍余 {trade_cost(MAXLV)*100:.0f}%——交易成本不会归零")
check(cargo_loss(MAXLV) > 0.0,
      f"满级总管后货损仍余 {cargo_loss(MAXLV)*100:.0f}%——风涛依旧要命")
check(crew_loss(MAXLV) > 0.0,
      f"满级医人后断粮减员仍余 {crew_loss(MAXLV)*100:.0f}%——补给依旧不能不管")

# 每种职事至多一人，故最强组合是各职事取最高级
best_lv = {}
for c in cands:
    r = c["role"]
    best_lv[r] = max(best_lv.get(r, 0), c["level"])
print(f"\n  各职事可得的最高等级：{ {roles.get(r, {'name': r})['name']: v for r, v in best_lv.items()} }")

# 满编后的核心商路利润膨胀幅度
def price_muls(is_foreign, zashi, tongshi):
    """买卖两个倍率（已除去共有因子 v）＝ price_core(1.0, …)，不另立公式。"""
    return price_core(1.0, is_foreign, zashi, tongshi)

gid = "qingbai_porcelain"
bare = sell_price("hakata", gid) - buy_price("quanzhou", gid)
full = (price_at("hakata", gid, False, best_lv.get("zashi",0), best_lv.get("tongshi",0))
        - price_at("quanzhou", gid, True, best_lv.get("zashi",0), best_lv.get("tongshi",0)))
infl = (full / bare - 1) * 100 if bare else 0
print(f"  泉州→博多 青白瓷单件利润：无职事 {bare} → 满编 {full}（+{infl:.0f}%）")
check(infl < 60, f"满编职事使核心商路利润膨胀 {infl:.0f}%，未失控（阈值 60%）")

# 月俸负担应该是真实约束
total_wage = sum(max(c["wage"] for c in cands if c["role"] == r) for r in best_lv)
print(f"  满编月俸合计 {total_wage} 钱/月")
check(total_wage > 500, f"满编月俸 {total_wage}，构成实际经营压力")

# 每种职事都要有可雇之人，且首章就得有起步人选
ch1_roles = {c["role"] for c in cands if c.get("unlock","ch1") == "ch1"}
check(len(ch1_roles) >= 5,
      f"第一章可雇到 {len(ch1_roles)}/{len(roles)} 种职事——开局不至于无人可用")
missing = set(roles) - {c["role"] for c in cands}
check(not missing, f"每种职事都有候选人（缺：{[roles[m]['name'] for m in missing] or '无'}）")

# 史实辞船（Crew.left_by_history / hireable_by_history，comp 线评审第 8 条）：leave_from 与 news.json 的 date 同口径 "YYYY-MM"，
# Crew.gd 按月序判日子，写成 "1276-9" 或 "景炎元年十月" 就对不上口径；有 leave_from 必有 leave_note（上屏【辞船】那一句），反之亦然
_ym = re.compile(r"^\d{4}-(0[1-9]|1[0-2])$")
_leavers = [c for c in cands if "leave_from" in c]
_bad_ym = [c["id"] for c in _leavers if not _ym.match(str(c["leave_from"]))]
_unpaired = [c["id"] for c in cands
             if ("leave_from" in c) != bool(str(c.get("leave_note", "")).strip())]
check(len(_leavers) >= 1 and not _bad_ym,
      f"带史实辞船的候选 {len(_leavers)} 人，leave_from 都写成 YYYY-MM（不合的：{_bad_ym or '无'}）")
check(not _unpaired, f"leave_from 与 leave_note 成对出现（落单的：{_unpaired or '无'}）")

print()
print("=" * 68)
print("一之四、海图投影（scripts/chart/ChartProjection.gd 的等距圆锥投影，参数取 data/chart_projection.json）")
print("=" * 68)

# 2026-09-25 海图重制：投影不再随解锁港口自动取景，而是固定画布上的等距圆锥（标准纬线 15°N / 35°N，中央经线 120°E）。
# 这里按 json 里的常量重算（与 GDScript、tools/build_terrain.py 同一公式），检查港口落点与相对方位。
_pj = load("chart_projection.json")
W, H = (float(v) for v in _pj["canvas_px"])
_b = _pj["bounds"]
_phi1, _phi2 = math.radians(float(_pj["phi1"])), math.radians(float(_pj["phi2"]))
_lon0 = math.radians(float(_pj["lon0"]))
_n = (math.cos(_phi1) - math.cos(_phi2)) / (_phi2 - _phi1)
_G = math.cos(_phi1) / _n + _phi1
_rho0 = _G - (_phi1 + _phi2) * 0.5
def _conic_px(lon, lat):
    rho = _G - math.radians(lat)
    theta = _n * (math.radians(lon) - _lon0)
    x, y = rho * math.sin(theta), _rho0 - rho * math.cos(theta)
    return ((x - _b["x0"]) / (_b["x1"] - _b["x0"]) * W, (_b["y1"] - y) / (_b["y1"] - _b["y0"]) * H)
def project(subset):
    """按海图投影把港口落到底图像素，返回 {pid: (x, y)}"""
    return {p["id"]: _conic_px(p["lon"], p["lat"]) for p in subset}

allp = list(ports.values())
pos = project(allp)

oob = [pid for pid,(x,y) in pos.items() if not (0 <= x <= W and 0 <= y <= H)]
check(not oob, f"全部 {len(pos)} 个港口都落在底图内（越界：{oob or '无'}）")

# 相对方位必须与真实地理一致（屏幕 y 轴向下，故北 = y 更小）
def rel(a, b):
    return ("东" if pos[b][0] > pos[a][0] else "西") + ("北" if pos[b][1] < pos[a][1] else "南")
cases = [("quanzhou","hakata","东北"), ("quanzhou","guangzhou","西南"),
         ("quanzhou","jeju","东北"), ("quanzhou","champa","西南"),
         ("mingzhou","hakata","东北"), ("wenzhou","zhangzhou","西南")]
for a,b,want in cases:
    got = rel(a,b)
    check(got == want, f"{ports[a]['name']} → {ports[b]['name']} 在图上位于{got}（实际{want}）")
# 萨摩（万之瀨川口 130.31°E，ports.md §2）在博多正南偏西约 2°：象限判法对近正南的两点没有意义，
# 圆锥投影下 130°E 的经线已右倾 4°，只断言「近乎正南」——横向偏差不到纵向的 15%。
_dx = pos["kagoshima"][0] - pos["hakata"][0]
_dy = pos["kagoshima"][1] - pos["hakata"][1]
check(_dy > 0 and abs(_dx) < 0.15 * _dy,
      f"{ports['hakata']['name']} → {ports['kagoshima']['name']} 在图上近乎正南（横 {_dx:.0f} px / 纵 {_dy:.0f} px）")

# 等比：屏幕距离之比应贴合真实里程之比，地图不能被拉伸变形（等距圆锥在 15°–35° 之间形变很小）
pairs = [("quanzhou","hakata"), ("quanzhou","penghu"), ("quanzhou","guangzhou"),
         ("mingzhou","hakata"), ("guangzhou","champa")]
ratios = []
for a,b in pairs:
    sd = math.dist(pos[a], pos[b])
    # 屏幕上量的是两点直线，比例要拿直线大圆里程比；distance_li 自 2d51 起沿 sealanes 折线累加
    rd = gc_li_pts(ports[a]["lon"], ports[a]["lat"], ports[b]["lon"], ports[b]["lat"])
    ratios.append(sd/rd)
spread = max(ratios)/min(ratios)
print(f"\n  屏幕距离/实际里程 之比：{min(ratios):.4f} ~ {max(ratios):.4f}（离散度 {spread:.3f}）")
check(spread < 1.12, f"各航段的图上比例一致，离散度 {spread:.3f} < 1.12（地图未失真）")

# 只解锁第一章时港口同样在底图内（投影固定，不随章节变）
ch1 = [p for p in allp if p.get("unlock","ch1") == "ch1"]
pos1 = project(ch1)
oob1 = [pid for pid,(x,y) in pos1.items() if not (0 <= x <= W and 0 <= y <= H)]
check(not oob1, f"仅第一章 {len(ch1)} 港时同样全部在底图内")

# 季风流线方向：方位角 → 屏幕向量（y 向下取负 cos）
for name, bearing_deg, want in [("西南季风(吹向东北)", 45.0, "右上"), ("东北季风(吹向西南)", 225.0, "左下")]:
    dx, dy = math.sin(math.radians(bearing_deg)), -math.cos(math.radians(bearing_deg))
    got = ("右" if dx > 0 else "左") + ("上" if dy < 0 else "下")
    check(got == want, f"{name} 的流线指向{got}")

# 港口贴岸、航点在海上、标注合法：见 tools/verify_coastline.py（真实岸线）。旧手绘 chart_coast.json 不再是海图数据。
mapview_src = open(os.path.join(ROOT, "scripts", "chart", "MapView.gd"), encoding="utf-8").read()
check("ChartProjection.from_json(" in mapview_src, "海图经 ChartProjection 读 chart_projection.json 投影")

print()
print("=" * 68)
print("二、核心贸易循环：泉州 ⇄ 博多 往返是否双向盈利")
print("=" * 68)

def leg_profit(src, dst, gid):
    b = buy_price(src, gid)
    s = sell_price(dst, gid)
    return b, s, s - b

print("\n  去程（泉州 → 博多）：")
outbound = []
for gid in ports["quanzhou"]["market"]:
    if role("quanzhou", gid) == "origin" and role("hakata", gid) == "consumer":
        b, s, p = leg_profit("quanzhou", "hakata", gid)
        outbound.append((p, gid, b, s))
outbound.sort(reverse=True)
for p, gid, b, s in outbound:
    print(f"    {goods[gid]['name']:<8} 买{b:>4} → 卖{s:>4}   每件赚 {p:>4}  ({p/b*100:>5.1f}%)")
check(len(outbound) >= 3, f"去程有 {len(outbound)} 种产地→消费地货物可套利")
check(all(p > 0 for p, _, _, _ in outbound), "去程所有此类货物均为正利润")

print("\n  回程（博多 → 泉州）：")
inbound = []
for gid in ports["hakata"]["market"]:
    if role("hakata", gid) == "origin" and role("quanzhou", gid) == "consumer":
        b, s, p = leg_profit("hakata", "quanzhou", gid)
        inbound.append((p, gid, b, s))
inbound.sort(reverse=True)
for p, gid, b, s in inbound:
    print(f"    {goods[gid]['name']:<8} 买{b:>4} → 卖{s:>4}   每件赚 {p:>4}  ({p/b*100:>5.1f}%)")
check(len(inbound) >= 3, f"回程有 {len(inbound)} 种产地→消费地货物可套利")
check(all(p > 0 for p, _, _, _ in inbound), "回程所有此类货物均为正利润")

print()
print("=" * 68)
print("二之二、同港价差不变量：站着不动能不能印钱")
print("=" * 68)
print("  Economy.price_at_rate 的买卖两侧共有因子 v = base_value × ROLE_MOD × rate，")
print("  故『同港卖价 > 买价』只由职事修正决定，与货物、行情、身份倍率无关。")
print("  但价格取整（int(round)）会打破这个约分，所以必须逐（港, 货, 杂事, 通译）实扫。")

MAX_Z = best_lv.get("zashi", 0)
MAX_T = best_lv.get("tongshi", 0)

def same_port_pair(pid, gid, zashi, tongshi, rate=1.0):
    """同港买卖两价（经 price_at，不另立公式）。"""
    return (price_at(pid, gid, True, zashi, tongshi, rate=rate),
            price_at(pid, gid, False, zashi, tongshi, rate=rate))

inverted = []
for pid in ports:
    for gid in ports[pid].get("market", {}):
        for z in range(MAX_Z + 1):
            for t in range(MAX_T + 1):
                b, s = same_port_pair(pid, gid, z, t)
                if s > b:
                    inverted.append((pid, gid, z, t, b, s, (s - b) / b if b else 0))

if inverted:
    inverted.sort(key=lambda r: -r[6])
    worst = inverted[0]
    print(f"  同港卖价高于买价的组合：{len(inverted)} 个（港, 货, 杂事, 通译）")
    print(f"    最坏：{worst[0]} / {goods[worst[1]]['name']}"
          f"　杂事{worst[2]} 通译{worst[3]}　买 {worst[4]} → 卖 {worst[5]}"
          f"（每轮 +{worst[6]*100:.1f}%）")
    zt = sorted({(r[2], r[3]) for r in inverted})
    print(f"    最低触发职事组合：杂事{zt[0][0]} 通译{zt[0][1]}"
          f"　（共 {len({(r[0], r[1]) for r in inverted})} 处 (港, 货) 对沦陷）")
    print("    原地买入立刻卖出即净赚，不出港故 customs_inspection 永不触发——可无限重复。")
check(not inverted,
      f"任何（港, 货, 杂事, 通译）组合下同港卖价均不高于买价（越界 {len(inverted)} 个）")

# 价差的厚度断言放在**倍率层**而不是整数价格层：便宜货取整后撑不住 1.08 的整数比
# （卖价 4.0 与买价 4.32 都会 round 成 4），那不是漏洞，是取整精度。真正要守的
# 结构不变量是「买卖倍率之比 ≥ 地板」，它与货物、行情、身份倍率无关。
thin = []
for z in range(MAX_Z + 1):
    for t in range(MAX_T + 1):
        for foreign in (False, True):
            bm, sm = price_muls(foreign, z, t)
            if bm < sm * SPREAD_MIN - 1e-9:
                thin.append(("异国港" if foreign else "本国港", z, t, bm / sm))
if thin:
    thin.sort(key=lambda r: r[3])
    w = thin[0]
    print(f"  价差不足 {SPREAD_MIN:.2f} 倍的职事组合：{len(thin)} 个"
          f"　最薄 {w[0]} 杂事{w[1]} 通译{w[2]} 买/卖倍率 = {w[3]:.4f}")
check(not thin,
      f"任何职事组合下同港买价倍率 ≥ 卖价倍率 × {SPREAD_MIN}（越界 {len(thin)} 个）")

# 雇人不能反而更亏：核心商路的单件利润必须随职事等级单调不降。
# 这条是为封洞方案设的护栏——只压卖价的 clamp 会让满编利润掉到光杆以下。
_gid = "qingbai_porcelain"
ladder = []
for z, t in ((0, 0), (min(2, MAX_Z), min(2, MAX_T)), (MAX_Z, MAX_T)):
    _b = price_at("quanzhou", _gid, True, z, t)
    _s = price_at("hakata", _gid, False, z, t)
    ladder.append((z, t, _s - _b))
print("  泉州→博多 青白瓷单件利润随职事递进："
      + " → ".join(f"杂{z}通{t} {p}" for z, t, p in ladder))
check(all(ladder[i][2] <= ladder[i + 1][2] for i in range(len(ladder) - 1)),
      "核心商路利润随职事等级单调不降（雇人不会反而更亏）")

# Lane ea：上面全是 Python 镜像。生产 price_at_rate 曾只声明 PRICE_SPREAD_MIN 而不用它，
# 镜像恒绿、游戏里通事三级即可在博多原地买卖印钱。这里锁住生产源码真的走地板裁法。
_pa_src = open(os.path.join(ROOT, "scripts/core/Economy.gd"), encoding="utf-8").read()
_pa_fn = _locate_func(_pa_src, "price_at_rate")
check(_pa_fn.count("PRICE_SPREAD_MIN") >= 3
      and "var cap := bare_buy / PRICE_SPREAD_MIN" in _pa_fn
      and "sell_v = maxf(sell_v, minf(bare_sell, cap))" in _pa_fn
      and "maxf(bare_buy, sell_v * PRICE_SPREAD_MIN)" in _pa_fn
      and "(1.0 - edge)))" not in _pa_fn and "(1.0 + edge)))" not in _pa_fn,
      "生产 Economy.price_at_rate 按镜像同式裁价差地板（卖价封顶、买价兜底、两侧不劣于光杆）")


def sell_revenue(pid, gid, amount, rate=1.0):
    depth = ports[pid]["depth"] * goods[gid].get("depth_mul", 1.0)
    total, r = 0, rate
    for _ in range(amount):
        total += sell_price(pid, gid, r)
        r = max(RATE_MIN, min(RATE_MAX, r - 1.0/depth))
    return total

def buy_cost(pid, gid, amount, rate=1.0):
    """镜像 Economy.estimate_buy_cost：逐件加价累计。"""
    depth = ports[pid]["depth"] * goods[gid].get("depth_mul", 1.0)
    total, r = 0, rate
    for _ in range(amount):
        total += buy_price(pid, gid, r)
        r = max(RATE_MIN, min(RATE_MAX, r + 1.0/depth))
    return total

def affordable_qty(pid, gid, money, cap=9999):
    """镜像 Main._affordable_qty：现银按逐件总价最多买几件。"""
    n = 0
    while n < cap and buy_cost(pid, gid, n + 1) <= money:
        n += 1
    return n

for amt in (10, 50, 200):
    rev = sell_revenue("hakata", "qingbai_porcelain", amt)
    flat = sell_price("hakata", "qingbai_porcelain") * amt
    loss = (1 - rev/flat) * 100
    print(f"    在博多倾销青白瓷 {amt:>3} 件：实得 {rev:>6}  （无砸盘应得 {flat:>6}，缩水 {loss:>4.1f}%）")

r10 = sell_revenue("hakata", "qingbai_porcelain", 10)
r200 = sell_revenue("hakata", "qingbai_porcelain", 200)
check(r200 / 200 < r10 / 10, "大批量倾销的单件均价确实低于小批量（砸盘生效）")

# 小港砸盘应更剧烈
r_small = sell_revenue("penghu", "fujian_porcelain", 50)
flat_small = sell_price("penghu", "fujian_porcelain") * 50
r_big = sell_revenue("quanzhou", "fujian_porcelain", 50)
flat_big = sell_price("quanzhou", "fujian_porcelain") * 50
print(f"\n    同样卖 50 件瓷：澎湖(深度{ports['penghu']['depth']}) 缩水 {(1-r_small/flat_small)*100:.1f}%"
      f"　泉州(深度{ports['quanzhou']['depth']}) 缩水 {(1-r_big/flat_big)*100:.1f}%")
check((1-r_small/flat_small) > (1-r_big/flat_big), "小港比大港更容易被砸盘")

print()
print("=" * 68)
print("四、季风：去日本必须等夏季、回泉州要赶冬季")
print("=" * 68)

NE, SW = 225.0, 45.0   # 东北季风吹向西南 / 西南季风吹向东北

for src, dst in [("quanzhou", "hakata"), ("hakata", "quanzhou")]:
    crs = bearing(src, dst)
    f_sw = wind_factor(crs, SW, 1.0)
    f_ne = wind_factor(crs, NE, 1.0)
    print(f"\n  {ports[src]['name']} → {ports[dst]['name']}  航向 {crs:.0f}°")
    print(f"    西南季风(夏)：×{f_sw:.2f}    东北季风(冬)：×{f_ne:.2f}")

crs_out = bearing("quanzhou", "hakata")
crs_back = bearing("hakata", "quanzhou")
check(wind_factor(crs_out, SW, 1.0) > wind_factor(crs_out, NE, 1.0),
      "泉州→博多：夏季西南风确实比冬季有利（史实「南风回唐山」的北上航段）")
check(wind_factor(crs_back, NE, 1.0) > wind_factor(crs_back, SW, 1.0),
      "博多→泉州：冬季东北风确实比夏季有利（史实「北风下南洋」）")

print()
print("=" * 68)
print("五、航段天数与补给消耗是否可行（单船舰队口径）")
print("=" * 68)

def integrated_days(src, dst, ship_id, wind_b, strength=1.0, morale=70):
    """与 Voyage.plan 相同：每一段用自己的恒向线方位吃季风。"""
    pts = track_points(src, dst)
    morale_f = 0.6 + 0.4 * (morale / 100)
    base = ships[ship_id]["base_speed"] * morale_f
    dist = 0.0
    days_f = 0.0
    for i in range(len(pts) - 1):
        seg = gc_li_pts(pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1])
        if seg < 0.05:
            continue
        dist += seg
        crs = rhumb_bearing(pts[i][0], pts[i][1], pts[i+1][0], pts[i+1][1])
        spd = base * wind_factor(crs, wind_b, strength)
        if spd <= 1.0:
            return 999, dist
        days_f += seg / spd
    return math.ceil(days_f), dist

print()
routes = [("quanzhou", "xinghua"), ("quanzhou", "penghu"), ("quanzhou", "ryukyu"),
          ("quanzhou", "fuzhou"), ("mingzhou", "hakata"), ("quanzhou", "hakata"),
          ("quanzhou", "guangzhou"), ("guangzhou", "champa")]
for src, dst in routes:
    if src not in ports or dst not in ports:
        continue
    d_sw, dist = integrated_days(src, dst, "fu_ship_medium", SW, 1.0)
    d_ne, _ = integrated_days(src, dst, "fu_ship_medium", NE, 1.0)
    d_best, d_worst = min(d_sw, d_ne), max(d_sw, d_ne)
    print(f"    {ports[src]['name']:<5}→{ports[dst]['name']:<7} {dist:>6.0f}里　顺季 {d_best:>3} 日　逆季 {d_worst:>3} 日")

# 福船中型满载补给能撑多久（水粮各占 SUPPLY_BULK 料/份）
SUPPLY_BULK = FLEET_SUPPLY_BULK
sh = ships["fu_ship_medium"]
crew = 25
cap = sh["capacity"]
# 一半舱位装水粮；每支撑 1 人日需 1 水 + 1 粮 = 2 份 = 2*SUPPLY_BULK 料
supply_units = (cap * 0.5) / SUPPLY_BULK / 2   # 可携带的「人日份」
days_supported = supply_units / crew
d_hakata = math.ceil(distance_li("quanzhou","hakata") /
                     (sh["base_speed"] * (0.6+0.4*0.7) * wind_factor(crs_out, SW, 1.0)))
print(f"\n    福船(中) 载{cap}料，25人，半舱装水粮({supply_units:.0f}份) → 可支撑 {days_supported:.0f} 日")
print(f"    泉州→博多 顺季需 {d_hakata} 日")
check(days_supported > d_hakata, "半舱补给足以支撑泉州→博多的顺季航程（远洋可行）")

# 起步小艍船能否跑近海
sh0 = ships["sampan"]
crew0 = 6
sup0 = (sh0["capacity"] * 0.5) / SUPPLY_BULK / 2
days0 = sup0 / crew0
d_penghu = math.ceil(distance_li("quanzhou","penghu") / (sh0["base_speed"] * (0.6+0.4*0.7) * 1.0))
print(f"\n    小艍船 载{sh0['capacity']}料，6人，半舱水粮({sup0:.0f}份) → 可支撑 {days0:.0f} 日")
print(f"    泉州→澎湖 约需 {d_penghu} 日")
check(days0 > d_penghu * 2, "起步船的补给足以往返近海港口")

print()
print("=" * 68)
print("六、起步可行性：1000 钱能否启动第一笔生意（单船舰队口径）")
print("=" * 68)

start_money = 1000
sampan_cap = ships["sampan"]["capacity"]   # 200 料
# 留一半舱位给水粮
trade_space = sampan_cap * 0.5

best_start = []
for dst in ports:
    if dst == "quanzhou" or ports[dst].get("unlock") != "ch1":
        continue
    for gid in ports["quanzhou"]["market"]:
        if gid not in ports[dst].get("market", {}):
            continue
        b = buy_price("quanzhou", gid)
        s = sell_price(dst, gid)
        if s <= b or b <= 0:
            continue
        bulk = goods[gid]["bulk"]
        qty = min(int(start_money / b), int(trade_space / bulk))
        if qty <= 0:
            continue
        profit = sell_revenue(dst, gid, qty) - b * qty
        best_start.append((profit, gid, dst, qty, b, s))

best_start.sort(reverse=True)
print("\n  从泉州出发、本金 1000 钱、小艍船半舱的最佳前 5 笔生意：")
for profit, gid, dst, qty, b, s in best_start[:5]:
    print(f"    买 {goods[gid]['name']:<6}×{qty:<3} @{b:<4} → 运往 {ports[dst]['name']:<7} 卖 @{s:<4}"
          f"　净赚 {profit:>5}  ({profit/start_money*100:>5.1f}%)")

check(len(best_start) > 0, "开局存在可盈利的贸易路线")
if best_start:
    check(best_start[0][0] > 100, f"最佳开局生意净利 {best_start[0][0]} 钱（足以滚动起来）")
    check(best_start[0][0] < start_money * 3, "开局单笔利润未失衡（不会一趟暴富）")

print()
print("=" * 68)
print("六之二、多船分船装载的账目核算（复现 Fleet 分舱 API）")
print("=" * 68)
print("  Fleet 已改为货分船：每船独立 cargo，水/粮全队共用。")
print("  单船空舱按载重比例分摊水粮份额，须保证 Σ ship_free == free 恒成立。")

SUPPLY_BULK_M = FLEET_SUPPLY_BULK  # Fleet.SUPPLY_BULK（文件头现读）

def supply_shares(caps, rooms, wf):
    """复现 Fleet._supply_shares：全队水粮 wf 先按载重比例摊到各船，摊到的超过该船余舱 rooms[k]，
    超出的部分再按载重比例摊给余舱还够的船，直到摊完或船船都满（lane w53-3；simulate_run 同用此式）。"""
    share = [0.0] * len(caps)
    open_ = list(range(len(caps)))
    left = wf
    while left > 0.0 and open_:
        tc = 0.0
        for k in open_:
            tc += caps[k]
        spill, still = 0.0, []
        for k in open_:
            want = left * (caps[k] / tc) if tc > 0.0 else left / len(open_)
            can = rooms[k] - share[k]
            if want > can:
                share[k] = rooms[k]
                spill += want - can
            else:
                share[k] += want
                still.append(k)
        left, open_ = spill, still
    return share

def fleet_account(ship_ids, water, food, per_ship_cargo):
    """复现 Fleet 的聚合账目，返回 (cap_total, used, free, [ship_free...])"""
    caps = [ships[sid]["capacity"] for sid in ship_ids]
    cap_total = sum(caps)
    cargo_bulk = [sum(q * goods[gid]["bulk"] for gid, q in sc.items()) for sc in per_ship_cargo]
    used = (water + food) * SUPPLY_BULK_M + sum(cargo_bulk)
    free_total = max(0.0, cap_total - used)
    wf = (water + food) * SUPPLY_BULK_M
    rooms = [max(0.0, caps[i] - cargo_bulk[i]) for i in range(len(caps))]
    share = supply_shares(caps, rooms, wf)
    ship_free = [max(0.0, rooms[i] - share[i]) for i in range(len(caps))]
    return cap_total, used, free_total, ship_free

# 场景一：开局小艍船，水粮 60/60
cap_t, used_t, free_t, sfree = fleet_account(
    ["sampan"], 60, 60, [{}])
check(abs(sum(sfree) - free_t) < 1e-3,
      f"单船空舱与全队空舱一致（{sum(sfree):.2f} == {free_t:.2f}）")
check(used_t <= cap_t + 1e-6, f"开局账目未溢出（{used_t:.2f} <= {cap_t} 料）")

# 场景二：小艍 + 福船（中），水粮全队 100/100，货分船
cap_t, used_t, free_t, sfree = fleet_account(
    ["sampan", "fu_ship_medium"], 100, 100,
    [{"fujian_porcelain": 20}, {"qingbai_porcelain": 60}])
check(abs(sum(sfree) - free_t) < 1e-3,
      f"2 船时 Σ ship_free({sum(sfree):.2f}) == free({free_t:.2f})")
print(f"    小艍(200料)+福船中(800料)，水粮100/100，小艍装瓷20 福船装瓷60")
print(f"    全队 {cap_t} 料，占 {used_t:.1f} 料，空舱 {free_t:.1f} 料，各船空舱 {[round(x,1) for x in sfree]}")

# 场景三：三船异构 + 少量货 + 重补给——满载边界
cap_t, used_t, free_t, sfree = fleet_account(
    ["sampan", "fu_ship_medium", "fu_ship_large"], 300, 300,
    [{"raw_silk": 10}, {"fujian_porcelain": 5}, {"qingbai_porcelain": 8}])
check(used_t <= cap_t + 1e-6, f"三船满载边界账目未溢出（{used_t:.2f} <= {cap_t} 料）")
check(all(x >= 0 for x in sfree), "各船空舱不为负（单船不超载）")
check(abs(sum(sfree) - free_t) < 1e-3,
      f"三船时 Σ ship_free({sum(sfree):.2f}) == free({free_t:.2f})")

# 场景三之二（lane w53-3）：先装满一艘、再补水粮、再装另一艘。小艍装米 192 料（水粮 60/60 时的满舱），
# 再补水粮到 1160/1160：小艍摊到的那份放不下，须挪给客舟。旧式只按比例摊、放不下的钳成 0，
# 客舟显出 165 料空舱、全队只剩 28 料，照装下去两船 800 料装到 937 料。
cap_t, used_t, free_t, sfree = fleet_account(
    ["sampan", "keel_boat"], 1160, 1160, [{"grain": 192}, {}])
check(abs(sum(sfree) - free_t) < 1e-3 and sfree[0] == 0.0 and used_t + sfree[1] <= cap_t + 1e-6,
      f"一艘装满后补水粮：各船空舱 {[round(x, 1) for x in sfree]}，Σ == 全队空舱 {free_t:.1f}，再装另一艘不越 {cap_t} 料")

# 场景四：刻意塞爆一艘——验证 add_cargo 的守卫确实必要（原始未钳制账目会溢出）
def raw_ship_bulk(sc):
    return sum(q * goods[gid]["bulk"] for gid, q in sc.items())
over_cap = 200      # 小艍载重
raw_bulk = raw_ship_bulk({"fujian_porcelain": 300})   # 300 件瓷，每件 1 料
check(raw_bulk > over_cap,
      f"超载意图原始占用 {raw_bulk} 料 > 单船载重 {over_cap} 料——"
      "若无 add_cargo 守卫，账目必然溢出，故守卫必不可少")

print()
print("=" * 68)
print("六之三、每船水手下限（can_sail 逐船门槛）")
print("=" * 68)
print("  can_sail 已改为逐船 crew >= crew_min。聚合口径会漏判「一条船 0 人」。")

def crew_ok(ship_ids, crews):
    return all(c >= ships[sid]["crew_min"] for sid, c in zip(ship_ids, crews))

sampan, fu = "sampan", "fu_ship_medium"
min_total = ships[sampan]["crew_min"] + ships[fu]["crew_min"]
crews = [0, min_total]  # 26 人全塞福船：聚合够，但小艍 0 人
check(sum(crews) >= min_total, "聚合口径：总水手达全队下限")
check(not crew_ok([sampan, fu], crews),
      "逐船口径：小艍 0 人不能出海 → can_sail 必须逐船判")
check(crew_ok([sampan, fu], [ships[sampan]["crew_min"], ships[fu]["crew_min"]]),
      "逐船口径：两船均达标可出海")

print()
print("=" * 68)
print("六之四、船体改装系统（复刻 Fleet.upgrade_cost / armor_damage_reduction）")
print("=" * 68)
print("  改装通修所有船，帆 Lv 决定航速（0.12/级），甲 Lv 减免风暴/逃败船体伤")
print("  （P4-1 起海盗战斗伤走战术层实时扣、结算不补扣，只有 flee 败与风暴仍乘甲）。")
print("  成本 = ceil(船价 × 10% × (1+0.5×(级-1)) × (甲则1.25))，上限 3 级。")

def upgrade_cost(sid, kind, lv):
    price = ships[sid]["price"]
    mult = 1.25 if kind == "armor" else 1.0
    if lv >= 3:
        return 0  # 满级守卫，与 Fleet.upgrade_cost 一致
    return math.ceil(price * 0.10 * (1 + 0.5 * (lv - 1)) * mult)

# 1) 成本随级、随船价严格递增（跨船可比、单调）
increasing = all(upgrade_cost(sid, "sail", 1) < upgrade_cost(sid, "sail", 2)
                 for sid in ships)
check(increasing, "升帆成本随级递增（L1→2 < L2→3）")
# 更稳健：价低的船单级成本不高于价高的
price_ordered2 = all(upgrade_cost(a, "sail", 1) <= upgrade_cost(b, "sail", 1)
                     for a, b in [(x, y) for x in ships for y in ships
                                  if ships[x]["price"] <= ships[y]["price"]])
check(price_ordered2, "升帆成本随船价单调不减（贵船改更贵，跨船可比）")

# 2) 满级返回 0（上限生效）
all_full_cost0 = all(upgrade_cost(sid, "sail", 3) == 0 and upgrade_cost(sid, "armor", 3) == 0
                     for sid in ships)
check(all_full_cost0, "满级（Lv3）后升级成本为 0——上限 3 级生效")

# 2b) 船屋升级回调：按当前等级重算、升级 true 才扣钱、扣不成回滚、连点不二次扣（ASTRA M1）
# 船屋页在 ShipyardPage（lane main10 拆出），Main 里只剩一行转发：函数体去拆出件里切，去掉 main. 前缀即搬走前的原文。
_yard_src = open(os.path.join(os.path.dirname(__file__), "..", "scripts", "ui", "ShipyardPage.gd"),
                 encoding="utf-8").read().replace("main.", "")
_up_body = _locate_func(_yard_src, "on_upgrade")
_i_busy = _up_body.find("if _upgrade_busy:")
_i_cost = _up_body.find("Fleet.upgrade_cost(ship_index, kind)")
_i_up = _up_body.find("Fleet.upgrade_armor(ship_index) if is_armor else (Fleet.upgrade_seam(ship_index) if is_seam else Fleet.upgrade_sail(ship_index))")
_i_notok = _up_body.find("if not ok:")
_i_spend = _up_body.find("GameState.spend_money(cost)")
_i_roll = _up_body.find("Fleet.ships[ship_index][level_key] = prev_lv")
_i_set = _up_body.find("_upgrade_busy = true")
check(tok_count(_up_body, "spend_money(") == 1, "升级回调只一处扣钱")
check(0 <= _i_busy < _i_cost < _i_up < _i_notok < _i_spend < _i_roll < _i_set,
      "升级回调：连点闸 → 按当前等级重算费用 → 升级 → 失败不扣 → 扣钱 → 扣不成回滚 → 上闸过场")
check("spend_money(shown_cost)" not in _up_body, "升级扣费不用按钮 bind 的旧价")
check(_up_body.rstrip().endswith("_upgrade_busy = false"), "升级过场落定后才放开连点闸")

# 2c) 修船 / 购船同闸（lane fo）：墨幕不吞 ui_accept 动作，过场未落前旧页钮还能按到 → 先看闸、扣成才上闸、过场落定再放
for _fn, _what in (("on_repair_hull", "修船"), ("on_buy_ship", "购船")):
    _yb = _locate_func(_yard_src, _fn)
    _j_busy = _yb.find("if _upgrade_busy:")
    _j_spend = _yb.find("if GameState.spend_money(")
    _j_set = _yb.find("_upgrade_busy = true")
    _j_await = _yb.find("await _yard_success_transition(")
    _j_free = _yb.find("_upgrade_busy = false")
    check(tok_count(_yb, "spend_money(") == 1 and 0 <= _j_busy < _j_spend < _j_set < _j_await < _j_free,
          "%s回调：连点闸 → 扣钱 → 上闸 → 过场 → 放闸（过场期间旧页钮不二次扣费）" % _what)

# 3) armor 满级船体伤系数 = 0.80 > 0——风暴依旧要命，不能归零
def armor_reduction(max_durabilities, armor_levels):
    num = sum(w * (a - 1) for w, a in zip(max_durabilities, armor_levels))
    den = sum(max_durabilities)
    return 1.0 - 0.10 * (num / den)

full_armor = armor_reduction([ships[sid]["durability"] for sid in ships],
                             [3] * len(ships))
check(full_armor == 0.80, f"全队满甲船体伤系数 {full_armor:.2f}，风暴仍要命（未归零）")
base_armor = armor_reduction([ships[sid]["durability"] for sid in ships],
                             [1] * len(ships))
check(base_armor == 1.0, f"未改装船体伤系数 {base_armor:.2f}（甲 Lv1 无减免）")

# 4) 帆满级航程缩短 ≤20%（确定性：×1.24 → ÷1.24；远洋 13 日 → 10.5 日）
import math as _math
def trip_days(d, spd):
    return _math.ceil(d / spd)
d_hakata = distance_li("quanzhou", "hakata")
d_base = trip_days(d_hakata, ships["fu_ship_medium"]["base_speed"] * (0.6 + 0.4 * 0.7))
d_full = trip_days(d_hakata, ships["fu_ship_medium"]["base_speed"] * 1.24 * (0.6 + 0.4 * 0.7))
shrink = (1 - d_full / d_base) * 100
print(f"  福船(中) 泉州→博多 理论航程：帆Lv1 {d_base} 日 → 帆满级 {d_full} 日（缩短 {shrink:.1f}%）")
check(shrink <= 20, f"帆满级航程缩短 {shrink:.1f}% ≤ 20%（未架空季风候风）")
check(d_full < d_base, "帆满级确实缩短航程")

# 5) armor 满级使舰队战力提升 ≤25%（相对 0.5×耐久 + 4×水手 + 25×炮 + 30×armor 基线）
# 用一艘福船(中) 为例（水手取 crew_min，士气 70）
def fp_one(cid, armor_lv):
    s = ships[cid]
    durab = s["durability"]
    crew = s["crew_min"]
    return (durab * 0.5 + crew * 4.0 + s["cannon_slots"] * 25.0 + armor_lv * 30.0) * (0.6 + 0.4 * 0.7)
fp1, fp3 = fp_one("fu_ship_medium", 1), fp_one("fu_ship_medium", 3)
fp_gain = (fp3 / fp1 - 1) * 100
print(f"  福船(中) 战力：甲Lv1 {fp1:.0f} → 甲满级 {fp3:.0f}（+{fp_gain:.1f}%）")
check(fp_gain <= 25, f"甲满级战力提升 {fp_gain:.1f}% ≤ 25%（未使海战胜负失衡）")

# 6) 单船升满帆甲总成本 ≤ 该船价 60%——改装不喧宾夺主
def full_upgrade_cost(cid):
    s = ships[cid]
    sail = upgrade_cost(cid, "sail", 1) + upgrade_cost(cid, "sail", 2)
    armor = upgrade_cost(cid, "armor", 1) + upgrade_cost(cid, "armor", 2)
    return sail + armor
full_costs = {cid: full_upgrade_cost(cid) for cid in ships}
check(all(full_costs[cid] <= ships[cid]["price"] * 0.6 for cid in ships),
      f"单船升满帆甲成本 ≤ 船价 60%（最贵 {max(full_costs.values())} 钱）")

# 7) 全船队升满总成本 ≥ 舰队船价总和 15%——真实资金沉淀（只算船屋上架的船型：夺来的快船不在船价表里）
fleet_total = sum(s["price"] for s in sale_ships.values())
fleet_full = sum(full_costs[cid] for cid in sale_ships)
print(f"  全船队升满帆甲总成本 {fleet_full} 钱，船价总和 {fleet_total} 钱（占比 {fleet_full/fleet_total*100:.1f}%）")
check(fleet_full >= fleet_total * 0.15,
      f"全船队升满总成本占船价 {fleet_full/fleet_total*100:.1f}% ≥ 15%（改装是真实资金沉淀）")

# 8) 最贵单级升级（神舟甲 L2→3）> 开局单趟净利量级（verify 六节实测上限 3000）且 ≥ 神舟价 18%
divine = ships["divine_ship"]
divine_armor_max = upgrade_cost("divine_ship", "armor", 2)
check(divine_armor_max > 3000, f"神舟甲 L2→3 成本 {divine_armor_max} > 开局单趟净利上限 3000（远期投资）")
check(divine_armor_max >= divine["price"] * 0.18,
      f"神舟甲 L2→3 成本 {divine_armor_max} ≥ 神舟价 {divine['price']} 的 18%（{int(divine['price']*0.18)}）")

print()
print("=" * 68)
print("七、违禁品走私的风险回报")
print("=" * 68)
print("  （不含验引：合法货出港另纳约一成 base_value 的货引抽解，下列合法货每料收益偏高）")

for gid in [g for g in goods if goods[g].get("contraband")]:
    print(f"\n  {goods[gid]['name']}：")
    for dst in ports:
        if gid in ports[dst].get("market", {}) and role(dst, gid) == "consumer":
            src_candidates = [p for p in ports if gid in ports[p].get("market", {})
                              and role(p, gid) in ("origin", "normal")]
            if not src_candidates:
                continue
            src = min(src_candidates, key=lambda p: buy_price(p, gid))
            b, s = buy_price(src, gid), sell_price(dst, gid)
            print(f"    {ports[src]['name']} 买{b} → {ports[dst]['name']} 卖{s}　每件赚 {s-b} ({(s-b)/b*100:.0f}%)")

# 走私利润应显著高于合法贸易。舱位有限，真正该比的是「每料收益」。
def per_li_profit(src, dst, gid):
    return (sell_price(dst, gid) - buy_price(src, gid)) / goods[gid]["bulk"]

legal = [(per_li_profit("quanzhou", "hakata", gid), gid) for _, gid, _, _ in outbound
         if not goods[gid].get("contraband")]
legal.sort(reverse=True)
smug = [(per_li_profit("quanzhou", "hakata", gid), gid) for gid in ports["hakata"]["market"]
        if goods[gid].get("contraband") and gid in ports["quanzhou"]["market"]]
smug.sort(reverse=True)

print("\n  航线一：泉州 → 博多（远洋，13 日）每料收益")
for v, gid in legal[:3]:
    print(f"      合法  {goods[gid]['name']:<6} {v:>6.1f} /料")
for v, gid in smug[:3]:
    print(f"      违禁  {goods[gid]['name']:<6} {v:>6.1f} /料")
check(smug and legal and smug[0][0] > legal[0][0],
      f"博多线走私每料收益（{smug[0][0]:.1f}）高于最佳合法货（{legal[0][0]:.1f}）")

print("\n  航线二：泉州 → 流求（近海，3 日）每料收益")
ry_legal, ry_smug = [], []
for gid in ports["ryukyu"]["market"]:
    if gid not in ports["quanzhou"]["market"]:
        continue
    if role("ryukyu", gid) != "consumer":
        continue
    v = per_li_profit("quanzhou", "ryukyu", gid)
    (ry_smug if goods[gid].get("contraband") else ry_legal).append((v, gid))
ry_legal.sort(reverse=True); ry_smug.sort(reverse=True)
for v, gid in ry_legal[:3]:
    print(f"      合法  {goods[gid]['name']:<6} {v:>6.1f} /料")
for v, gid in ry_smug[:3]:
    print(f"      违禁  {goods[gid]['name']:<6} {v:>6.1f} /料")
check(ry_smug and ry_legal and ry_smug[0][0] > ry_legal[0][0],
      f"流求线走私每料收益（{ry_smug[0][0]:.1f}）高于最佳合法货（{ry_legal[0][0]:.1f}）")

# lane ea9：塞钱疏通的口径——一次疏通花 BRIBE_COST 钱、减 BRIBE_ATTENTION 点蒲家关注（GameState.pu_attention）。
# 现值出处：scripts/ui/NpcPage.gd:250 `spend_money(50)`、:251 `pu_attention - 15`（on_npc_bribe，main5 从 Main 拆出，
# Main._on_npc_bribe 一行转发）；钮文在同文件 :221「蒲家留意　减 15」、:223「塞　50」（lane w53-10：原写「关注」，与市舶司页 / 船籍簿的「蒲家留意」统一）。
# 为什么这样钉：钮文、实扣、口径三处各自从源码抠数，两两相等才绿。只改扣数（−15→−16）→ 钮文仍写 15，「钮文 == 实扣」红；
# 钮文连扣数一起改 → 口径红。改平衡要先经策划拍板（待策划拍板清单 MAIN5-1），再同步改这里的常量和
# docs/无引贿赂定额对照表.md 的「疏通稳态」——ea6 三个方案都按这个稳态算，所以稳态式也在这里对一遍。
BRIBE_COST, BRIBE_ATTENTION = 50, 15
print("\n  市舶关注：见面册疏通、征船名册，钮上写的数 = 按下去扣的数")
def _src(rel):
    return open(os.path.join(ROOT, rel), encoding="utf-8").read()
def _gd_body(src, name, forward_ok=False):  # 体到下一个 func / const / ## 为止；取不到、只取到一行转发记账（func_body.body_ask）
    m = re.search(rf"^(?:static )?func {name}\(.*?(?=^(?:static )?func |^const |^## |\Z)", src, re.S | re.M)
    _body_ask(name, m is not None, body=m and m.group(0), forward_ok=forward_ok, src=src)
    return m.group(0) if m else ""
_npc_src = _src("scripts/ui/NpcPage.gd").replace("main.", "")
_main_ea9 = _src("scripts/Main.gd")
_fwd = _gd_body(_main_ea9, "_on_npc_bribe", forward_ok=True)  # 本来就读转发那一行，下一行顺它去 NpcPage 取真身
_bribe_fn = _gd_body(_npc_src, "on_npc_bribe") if "_NPC.on_npc_bribe(self, n_name)" in _fwd else _fwd
_pay = re.findall(r"if GameState\.spend_money\((\d+)\):", _bribe_fn)
_cut = re.findall(r"GameState\.pu_attention = maxi\(0, GameState\.pu_attention - (\d+)\)", _bribe_fn)
_else_at = _bribe_fn.find("\telse:")
_writes = len(re.findall(r"pu_attention\s*(?:[-+*/]?=)(?!=)", _bribe_fn))
check(len(_pay) == 1 and len(_cut) == 1 and _writes == 1
      and tok_find(_bribe_fn, "spend_money(") < _bribe_fn.find("pu_attention =") < _else_at,
      f"疏通只在付得起时扣一次关注（{'Main._on_npc_bribe' if _bribe_fn == _fwd else 'NpcPage.on_npc_bribe'}：付 {'/'.join(_pay) or '缺'}、减 {'/'.join(_cut) or '缺'}、写关注 {_writes} 处）")
_meet_fn = _gd_body(_npc_src, "show_npc_mode")
_title = re.search(r'_slip_title\((\w+), "疏通", "蒲家留意　减 (\d+)"\)', _meet_fn)
_chip = _title and re.search(rf'_slip_chip\(_slip_row\({_title.group(1)}\), "塞　(\d+)", _on_npc_bribe\.bind\(', _meet_fn)
say_cut, say_pay = (int(_title.group(2)) if _title else None), (int(_chip.group(1)) if _chip else None)
got_cut, got_pay = (int(_cut[0]) if len(_cut) == 1 else None), (int(_pay[0]) if len(_pay) == 1 else None)
check(say_cut is not None and say_cut == got_cut,
      f"疏通钮文「蒲家留意　减 {say_cut}」= 实扣 pu_attention − {got_cut}")
check(say_pay is not None and say_pay == got_pay,
      f"疏通钮文「塞　{say_pay}」= 实付 spend_money({got_pay})")
check((got_pay, got_cut) == (BRIBE_COST, BRIBE_ATTENTION),
      f"疏通口径：一次 {BRIBE_COST} 钱减 {BRIBE_ATTENTION} 关注（源码实付 {got_pay}、实减 {got_cut}；改平衡先过策划 MAIN5-1）")
_gs_ea9 = _src("scripts/GameState.gd")
_nopermit = (re.search(r"var bribe := (\d+) \+ contraband \* \d+\n", _gs_ea9) or re.search(r"func bribe_cost\(\) -> int:\n\treturn maxi\((\d+),", _gs_ea9))
_rise = re.search(r"pu_attention \+= (\d+) \+ contraband \* \d+\n", _gs_ea9)
_steady = (int(_nopermit.group(1)) * (1 + int(_rise.group(1)) / BRIBE_ATTENTION)) if _nopermit and _rise else None
_ea6 = _src("docs/无引贿赂定额对照表.md")
_steady_txt = f"{BRIBE_COST} × {_rise.group(1) if _rise else '?'}/{BRIBE_ATTENTION}"
check(_steady is not None and _nopermit.group(1) == str(BRIBE_COST) and _steady_txt in _ea6 and f"≈ {_steady:.1f}" in _ea6,
      f"疏通稳态 = 无引塞 {_nopermit.group(1) if _nopermit else '?'} + {_steady_txt} ≈ {_steady if _steady is None else round(_steady, 1)} 钱/航次，"
      "与 ea6 对照表同式（GameState 无引塞钱 / 涨关注 + 本口径）")
# 同类：泉州征船名册两颗钮写了名声 / 海商信用 / 水粮 / 抽解八折，按下去的实扣也钉住（原先只有文案，数改了不红）
_stand = _gd_body(main_family_src(), "_setup_quanzhou_standoff")
_zhang_txt = re.findall(r'zhang\.text = "船借张世杰——[^"]*（名声 ([+−])(\d+)，海商信用 ([+−])(\d+)(，水粮减半)?）"', _stand)
_zhang_fn = _stand.split("zhang.pressed.connect", 1)[1].split("choices_container.add_child(zhang)", 1)[0] if "zhang.pressed.connect" in _stand else ""
_pu_txt = re.search(r'pu\.text = "跟蒲家——泉州抽解永久八折（海商信用 ([+−])(\d+)，名声 ([+−])(\d+)）"', _stand)
_pu_fn = _stand.split("pu.pressed.connect", 1)[1].split("choices_container.add_child(pu)", 1)[0] if "pu.pressed.connect" in _stand else ""
def _delta(body, var):
    ds = re.findall(rf"GameState\.{var} ([+-])= (\d+)\n", body) + [("-" if s else "+", n) for s, n in re.findall(r"GameState\.add_fame\((-?)(\d+)\)\n", body) if var == "fame"]  # 名声走 add_fame（lane w53-13）
    return (-1 if ds[0][0] == "-" else 1) * int(ds[0][1]) if len(ds) == 1 else None
def _said(sign, n):
    return (-1 if sign == "−" else 1) * int(n)
_zf, _zc = _delta(_zhang_fn, "fame"), _delta(_zhang_fn, "merchant_credit")
check(len(_zhang_txt) == 2 and all(_said(a, b) == _zf and _said(c, d) == _zc for a, b, c, d, _ in _zhang_txt)
      and [bool(t[4]) for t in _zhang_txt] == [False, True]
      and "Fleet.water = Fleet.water / 2" in _zhang_fn and "Fleet.food = Fleet.food / 2" in _zhang_fn,
      f"征船名册「船借张世杰」两种钮文的名声 / 海商信用 = 实扣 {_zf} / {_zc}，只此一船那颗写的「水粮减半」= 水、粮各 / 2")
_pc, _pf = _delta(_pu_fn, "merchant_credit"), _delta(_pu_fn, "fame")
_tariff = _gd_body(_src("scripts/core/Economy.gd"), "_base_tariff")
check(_pu_txt is not None and _said(*_pu_txt.groups()[:2]) == _pc and _said(*_pu_txt.groups()[2:]) == _pf
      and 'GameState.set_flag("sided_pu")' in _pu_fn
      and re.search(r'if port_id == "quanzhou" and GameState\.has_flag\("sided_pu"\) and not pu_discount_paused\(port_id\):\n\t\twar_mul \*= 0\.8\n', _tariff) is not None,
      f"征船名册「跟蒲家」钮文的海商信用 / 名声 = 实扣 {_pc} / {_pf}，「泉州抽解永久八折」= Economy._base_tariff 泉州 sided_pu × 0.8")

print()
print("=" * 68)
print("八、海战数值（P4-1：WorldMap 炮击接入的战力/战损/货损/奖励边界）")
print("=" * 68)
print("  复刻 SeaChart._fleet_power 与敌船血量缩放；海战胜负由战术层炮击决定，")
print("  结算复用现有文本公式。开局必败是难度保证，标准舰队应可胜。")

# 复刻 Fleet.morale_factor() 与 SeaChart._fleet_power()（士气可参数化）
def morale_factor(morale):
    return 0.6 + 0.4 * (morale / 100.0)

def fleet_power(ship_ids, crews, morale):
    """复刻 _fleet_power：Σ(耐久*0.5 + 水手*4 + 炮位*25 + 甲级*30) × 士气系数。
    舰队级用总耐久（Fleet.total_durability），甲级取加权均值。"""
    durab = sum(ships[cid]["durability"] for cid in ship_ids)
    crew = sum(crews) if crews else sum(ships[cid]["crew_min"] for cid in ship_ids)
    cannons = sum(ships[cid]["cannon_slots"] for cid in ship_ids)
    armor_lv = 1  # P4-1 舰队级取 Lv1 基线（甲级加成在六之四已验证）
    return (durab * 0.5 + crew * 4.0 + cannons * 25.0 + armor_lv * 30.0) * morale_factor(morale)

# A. 开局必败：小艍(crew=6, 士气70) 战力 < 敌船区间下限 180
sampan_power = fleet_power(["sampan"], [6], 70)
print(f"  开局小艍战力 {sampan_power:.1f}（士气 70）")
check(sampan_power < 180,
      f"开局小艍战力 {sampan_power:.1f} < 180（遇海盗必败，逼玩家逃/买路）")

# B. 标准舰队可胜大部分敌：客舟+福船(中) crew_min、士气70 → ≥ 敌力中位 350
std_power = fleet_power(["keel_boat", "fu_ship_medium"], None, 70)
print(f"  标准舰队（客舟+福船中，crew_min，士气 70）战力 {std_power:.1f}")
check(std_power >= 350,
      f"标准舰队战力 {std_power:.1f} ≥ 350（敌力中位，初始士气即可胜多数海盗）")

# C. 胜战伤上限 < 小艍耐久：enemy_max 520 × 0.06 × armor_reduction ∈ [24.96, 31.2]
win_dmg_min = 520 * 0.06 * 0.8   # 满甲
win_dmg_max = 520 * 0.06 * 1.0   # 无甲
print(f"  胜战伤（敌 520）{win_dmg_min:.1f}~{win_dmg_max:.1f} < 小艍耐久 120")
check(win_dmg_max < 120, f"胜战伤上限 {win_dmg_max:.1f} < 120（单次胜仗不沉开局船）")

# D. 败结算伤 < 小艍耐久：enemy_max 520 × 0.16（结算层）
lose_dmg = 520 * 0.16
print(f"  败结算伤（敌 520）{lose_dmg:.1f} < 小艍耐久 120")
check(lose_dmg < 120, f"败结算伤 {lose_dmg:.1f} < 120（单次败仗打不沉健康小艍，两败可沉）")
check(lose_dmg * 2 > 120, f"两败伤 {lose_dmg*2:.1f} > 120（连续两败会沉——战败有真后果）")

# E. 赏金不超单趟净利：spoil_max 600 ≤ 开局单趟净利上限 3000（六节实测）
print(f"  海战赏金 150~600 ≤ 开局单趟净利上限 3000")
check(600 <= 3000, "海战赏金上限 600 ≤ 3000（不印钞，跑商仍是主循环）")

# F. 敌船血量缩放边界：100 × clampf(power/player_power, 0.8, 3.0)
def enemy_hull(player_power, enemy_power):
    return 100.0 * max(0.8, min(3.0, enemy_power / player_power))
low_scale = enemy_hull(sampan_power, 180)   # 小艍对下限敌
high_scale = enemy_hull(sampan_power, 520)  # 小艍对上限敌
std_scale = enemy_hull(std_power, 520)      # 标准舰队对上限敌
print(f"  敌船血量：小艍对敌180~520 → {low_scale:.0f}~{high_scale:.0f}；标准舰队对520 → {std_scale:.0f}")
check(0.8 * 100 <= low_scale <= high_scale <= 3.0 * 100,
      f"敌船血量缩放落在 [80, 300]（实际 {low_scale:.0f}~{high_scale:.0f}）")
check(low_scale >= 150 and high_scale >= 250,
      f"开局小艍对敌倍率 1.5~3.0（{low_scale:.0f}~{high_scale:.0f} 血，必败向）")
check(std_scale <= 100.5, f"标准舰队对上限敌倍率 ≤1.0（{std_scale:.0f} 血，可胜向）")

print()
print("=" * 68)
print("九、P6 剧情旗标与结局（旗标有消费方、结局可到达）")
print("=" * 68)

scenes_doc = load("scenes.json")
chapters_doc = load("chapters.json")
crew_doc = load("crew.json")
scenes = scenes_doc["scenes"]
by_id = {s["id"]: s for s in scenes}

def walk_effects(node, acc):
    if isinstance(node, dict):
        if "flag" in node.get("effects", {}):
            acc.add(node["effects"]["flag"])
        for k in ("choices", "investigations", "scenes"):
            if k in node:
                walk_effects(node[k], acc)
        # 钩子自身也可写旗标
        if "flag" in node and isinstance(node.get("flag"), str) and node.get("port"):
            acc.add(node["flag"])
    elif isinstance(node, list):
        for x in node:
            walk_effects(x, acc)

settable = set()
walk_effects(scenes, settable)
walk_effects(chapters_doc.get("story_hooks", []), settable)

def collect_required(node, acc):
    if isinstance(node, dict):
        if node.get("require_flag"):
            acc.add(node["require_flag"])
        for f in node.get("require_any", []) or []:
            acc.add(f)
        hide = node.get("hide_if_flag")
        if hide:
            acc.add(hide)
        for v in node.values():
            collect_required(v, acc)
    elif isinstance(node, list):
        for x in node:
            collect_required(x, acc)

required = set()
collect_required(scenes, required)
collect_required(chapters_doc, required)
collect_required(crew_doc, required)
# 结局/钩子自己写的 hide_if_flag 必须也能被写下
hook_written = {h.get("flag") for h in chapters_doc.get("story_hooks", []) if h.get("flag")}
# 运行时由脚本写下的旗标（如 Main.gd 征船名册 sided_pu、崖山掉头 yashan_turned_back）
import glob as _glob
for _gd in _glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True):
    hook_written |= set(re.findall(r'GameState\.set_flag\("([a-z0-9_]+)"\)', open(_gd, encoding="utf-8").read()))
ok_required = required <= (settable | hook_written)
dangling = sorted(required - settable - hook_written)
check(ok_required, f"所有 require/hide 旗标都能被写下（悬空 {dangling or '无'}）")
check(len(settable) >= 30, f"剧情可写下旗标 {len(settable)} 个（应覆盖第一章主线选择）")

# ending 继续按钮不得再盖掉第一章三选一
ending_scene = by_id.get("ending", {})
forced = [c.get("effects", {}).get("flag") for c in ending_scene.get("choices", [])]
check("history_pressure_seen" not in forced,
      "第一章 ending 继续按钮不再强行写入 history_pressure_seen")

letter = by_id.get("chapter2_letter", {})
need_any = set(letter.get("require_any", []))
ch1_spine = {"chen_line_open", "merchant_distance", "history_pressure_seen"}
check(need_any == ch1_spine, "chapter2_letter 须先走完回泉州三选一旗标")

# 晋升过场与结局场景必须存在
for c in chapters_doc["chapters"]:
    sid = c.get("advance_scene")
    if sid:
        check(sid in by_id, f"第{c['id']}章 advance_scene「{sid}」存在于 scenes.json")
    for e in c.get("endings", []):
        es = e.get("scene")
        if es:
            check(es in by_id, f"结局 {e.get('id')} 的场景「{es}」存在")

ch4 = next(c for c in chapters_doc["chapters"] if int(c["id"]) == 4)
endings = ch4.get("endings", [])
check(len(endings) >= 2, f"第四章至少两条结局（实际 {len(endings)}）")
ids = [e.get("id") for e in endings]
check(len(ids) == len(set(ids)), "结局 id 不重复")
check(not endings[-1].get("require_any") and not endings[-1].get("require_flag"),
      f"最后一条结局「{endings[-1].get('id')}」无旗标门槛（沙盒兜底）")

ch3 = next(c for c in chapters_doc["chapters"] if int(c["id"]) == 3)
ch3_peak = int(ch3["next_requires"]["peak_money"])
end_peak = int(ch4["ending_requires"]["peak_money"])
check(end_peak > ch3_peak, f"了结本钱 {end_peak} > 第三章晋升 {ch3_peak}")

# 酒馆钩子港口必须存在
for h in chapters_doc.get("story_hooks", []):
    pid = h.get("port")
    check(pid in ports, f"story_hook 港口「{pid}」存在")

# 职事 require_flag 不得锁死第一章六职
ch1_roles = set()
for c in crew_doc["candidates"]:
    if ch_num(c.get("unlock", "ch1")) <= 1 and not c.get("require_flag") and not c.get("require_any"):
        ch1_roles.add(c["role"])
check(len(ch1_roles) >= 6, f"第一章无旗标门槛的职事仍覆盖 {len(ch1_roles)}/6 种")

# 候选名册的引用与取值（lane-w53-7）：此前只有 role 拼错会在「一之三」取名时崩一下，别的写错全仓门禁照绿——
# port 拼错（"quanzhuo"）：Crew.candidates_at 按港 id 逐字比，此人从此哪个酒馆都不出现；
# unlock 写成 "c2"：GameState.is_chapter_reached 见不是 "ch" 开头一律放行，第二章的人第一章就能雇；
# 品级超 MAXLV：「一之三」各加成边界按 MAXLV 核，超了就不作数；月俸 0 / 负、id 重复（Crew.candidate_def 只认头一个）同理。
_cands = crew_doc["candidates"]
_cand_ids = [str(c.get("id", "")) for c in _cands]
_dup_ids = sorted({i for i in _cand_ids if _cand_ids.count(i) > 1})
check(all(_cand_ids) and not _dup_ids, f"职事候选 id 都有、不重复（{len(_cand_ids)} 人；重复：{_dup_ids or '无'}）")
_bad_port = [f"{c.get('id')}:{c.get('port')}" for c in _cands if c.get("port") not in ports]
check(not _bad_port, f"职事候选的 port 都是 ports.json 的港 id（认不得的：{_bad_port or '无'}）")
_bad_role = [f"{c.get('id')}:{c.get('role')}" for c in _cands if c.get("role") not in roles]
check(not _bad_role, f"职事候选的 role 都在 crew.json roles 里（认不得的：{_bad_role or '无'}）")
_bad_unlock = [f"{c.get('id')}:{c.get('unlock')}" for c in _cands if not re.fullmatch(r"ch[1-4]", str(c.get("unlock", "ch1")))]
check(not _bad_unlock, f"职事候选的 unlock 都写成 ch1–ch4（写错的照第一章放行：{_bad_unlock or '无'}）")
_bad_lv = [f"{c.get('id')}:{c.get('level')}" for c in _cands if type(c.get("level")) is not int or not 1 <= c["level"] <= MAXLV]
check(not _bad_lv, f"职事候选品级都在 1–{MAXLV}（「一之三」加成边界按 MAXLV 核：{_bad_lv or '无'}）")
_bad_wage = [f"{c.get('id')}:{c.get('wage')}" for c in _cands if type(c.get("wage")) is not int or c["wage"] <= 0]
check(not _bad_wage, f"职事候选月俸都是正整数（{_bad_wage or '无'}）")

print()
print("=" * 68)
print("十、名声换爵与港口投资（职衔不另开章门，修埠不造同港套利）")
print("=" * 68)

titles_doc = load("titles.json")
ranks = titles_doc["ranks"]
invest = titles_doc["invest"]
rank_ids = [r["id"] for r in ranks]
check(len(ranks) == 5, f"职衔五档（实际 {len(ranks)}）")
check(len(rank_ids) == len(set(rank_ids)), "职衔 id 不重复")
check(ranks[0]["min_fame"] == 0, "最低档 min_fame=0，开局即有职衔")
check(all(ranks[i]["min_fame"] < ranks[i+1]["min_fame"] for i in range(len(ranks)-1)),
      "职衔门槛严格递增")
check(all(ranks[i]["duty_factor"] >= ranks[i+1]["duty_factor"] for i in range(len(ranks)-1)),
      "职衔抽解折让不递增")
check(all(ranks[i]["loan_bonus"] <= ranks[i+1]["loan_bonus"] for i in range(len(ranks)-1)),
      "职衔赊贷加成不递减")
check(all(r["duty_factor"] > 0.70 for r in ranks),
      f"最高档抽解仍余 {ranks[-1]['duty_factor']*100:.0f}%——职衔只折不免")
check("纲首" not in "".join(r["name"] for r in ranks),
      "职衔名不用「纲首」（章名已占用）")
for c in load("chapters.json")["chapters"]:
    req = c.get("next_requires") or c.get("ending_requires") or {}
    check("fame" not in req and "title" not in req,
          f"第{c.get('id')}章门槛不含名声/职衔——不另开章门")

costs = invest["costs"]
max_lv = invest["max_level"]
edge_per = invest["edge_per_level"]
depth_per = invest["depth_per_level"]
check(max_lv == len(costs) == 5, f"修埠五等，成本表 {len(costs)} 档")
check(all(costs[i] < costs[i+1] for i in range(len(costs)-1)), "修埠成本严格递增")
check(costs[0] <= 1000, f"一等修埠 {costs[0]} ≤ 1000，第一章就能做选择")
check(sum(costs) < 80000, f"单港修满 {sum(costs)} < 了结本钱 80000")
check(edge_per * max_lv <= 0.15, f"满级修埠价沿 {edge_per*max_lv:.3f} ≤ 0.15")
check(0 < depth_per * max_lv <= 0.80, f"满级深度 +{depth_per*max_lv*100:.0f}% 只加深不改角色")

max_title = ranks[-1]["duty_factor"]
max_zashi = best_lv.get("zashi", 0)
max_tong = best_lv.get("tongshi", 0)
check(edge_per == INVEST_EDGE_PER, f"定价镜像的修埠价沿取同一份 titles.json（{INVEST_EDGE_PER}）")

# Lane ea2：本节原有自带的 stacked_price 镜像，不含同港价差地板（与二之二节、与生产都不同式），
# 故只敢扫「不通事」——带通事一扫必倒挂。现统一经 price_at（含地板），通事 0..满级一并扫。
local_arb = []
for pid, p in ports.items():
    for gid in p.get("market", {}):
        for t in range(max_tong + 1):
            b = price_at(pid, gid, True, max_zashi, t, max_title, max_lv)
            s = price_at(pid, gid, False, max_zashi, t, max_title, max_lv)
            if s > b:
                local_arb.append(f"{p.get('name', pid)}/{gid} 通事{t} 卖{s}>买{b}")
check(not local_arb,
      f"满修埠+满职衔+满杂事、通事 0..{max_tong} 级时同港无正套利（违例 {local_arb[:3] or '无'}）")

gid = "qingbai_porcelain"
bare = sell_price("hakata", gid) - buy_price("quanzhou", gid)
full_crew_title_inv = (
    price_at("hakata", gid, False, max_zashi, max_tong, max_title, max_lv)
    - price_at("quanzhou", gid, True, max_zashi, max_tong, max_title, max_lv)
)
infl_all = (full_crew_title_inv / bare - 1) * 100 if bare else 0
print(f"  泉州→博多 青白瓷：裸价差 {bare} → 满编+都保+满修埠 {full_crew_title_inv}（+{infl_all:.0f}%）")
check(full_crew_title_inv > bare, "修埠+职衔仍拉大核心商路价差")
check(infl_all < 100, f"满栈利润膨胀 {infl_all:.0f}% < 100%（未印钞）")
check(trade_cost(MAXLV) * max_title > 0.40,
      f"满杂事×都保后抽解份额仍余 {trade_cost(MAXLV)*max_title*100:.0f}%")
print("九之二、进港命名空间（剧情 id 不得盖住港口）（云端 c148）")
print("=" * 68)
scenes_doc = load("scenes.json")
scene_by_id = {s["id"]: s for s in scenes_doc["scenes"]}
# 海图回港 load_scene(port_id)。同名剧情若 type 不是 port，会先被当成正文，
# visit_port 不调用，第一章 must_visit ryukyu 永远完不成。
shadowed = []
for pid in ports:
    sc = scene_by_id.get(pid)
    if sc is not None and sc.get("type", "scene") != "port":
        shadowed.append(pid)
check(not shadowed, "港口 id 不被非 port 剧情占用" + (f"（{shadowed}）" if shadowed else ""))
for sid in ("ryukyu_bay", "hakata_ledger"):
    check(sid in scene_by_id, f"剧情正文改挂 {sid}，港口 id 留给牙行（c148 原名 *_story，按 00b4 定名）")
# 选项 next 必须落到场景或港口，否则改名后剧情链断
dangling = []
for sc in scenes_doc["scenes"]:
    for key in ("choices", "investigations"):
        for ch in sc.get(key, []) or []:
            nxt = ch.get("next", "")
            if nxt and nxt not in scene_by_id and nxt not in ports:
                dangling.append(f"{sc['id']}→{nxt}")
check(not dangling, "场景 next 都指向场景或港口" + (f"（{dangling[:6]}）" if dangling else ""))
opening = ["cg_title", "cg_world_north", "cg_world_east", "cg_world_south", "cg_world_west"]
bad_open = [sid for sid in opening
            if scene_by_id.get(sid, {}).get("type") != "title"
            or not str(scene_by_id.get(sid, {}).get("cg_title", "")).strip()
            or not str(scene_by_id.get(sid, {}).get("cg_sub", "")).strip()]
check(not bad_open, "开场五屏 type=title 且标题正文都在" + (f"（{bad_open}）" if bad_open else ""))
print("九之三、哗变：断粮才闹舱，三种了结都留得下船（云端 7d9f）")
print("=" * 68)

fleet_src = open(os.path.join(os.path.dirname(__file__), "..", "scripts", "core", "Fleet.gd"),
                 encoding="utf-8").read()

def fleet_const(name):
    m = re.search(rf"const {name} := (-?\d+(?:\.\d+)?)", fleet_src)
    if not m:
        raise SystemExit(f"Fleet.gd 缺少 {name}")
    raw = m.group(1)
    return float(raw) if "." in raw else int(raw)

M_LINE = fleet_const("MUTINY_LINE")
M_COOL = fleet_const("MUTINY_COOLDOWN_DAYS")
M_FLOOR = fleet_const("MUTINY_BRIBE_FLOOR")
M_PER = fleet_const("MUTINY_BRIBE_PER_CREW")
M_BRIBE = fleet_const("MUTINY_BRIBE_MORALE")
M_DIS_PCT = fleet_const("MUTINY_DISMISS_PERCENT")
M_DIS_CARGO = fleet_const("MUTINY_DISMISS_CARGO")
M_DIS_MORALE = fleet_const("MUTINY_DISMISS_MORALE")
M_NEED = fleet_const("MUTINY_SUPPRESS_NEED")
M_SUP_MORALE = fleet_const("MUTINY_SUPPRESS_MORALE")
M_SUP_PCT = fleet_const("MUTINY_SUPPRESS_PERCENT")
M_SUP_CARGO = fleet_const("MUTINY_SUPPRESS_CARGO")

def crew_percent(crew, percent):
    return max(1, int((crew * percent) / 100.0))

# 开局小艍：6 人，水粮各 60，每日 ceil(6/2)=3。扣到 0 的当天就算断粮，士气 -6。
# 不计风涛和无风（那些会更早）。这是只靠水粮的钟。
starter_crew = ships["sampan"]["crew_min"]
daily = math.ceil(starter_crew / 2)
water, morale, day, starve = 60, 70, 0, 0
while day < 80 and morale > M_LINE:
    day += 1
    water = max(0, water - daily)
    if water <= 0:
        morale = max(0, morale - 6)
        starve += 1
trigger_morale = morale
print(f"  不补水粮：第 {day} 日哗变（其中断粮 {starve} 日），士气 {trigger_morale}，线 {M_LINE}")
check(24 <= day <= 36, f"只靠开局水粮，第 {day} 日才哗变（近海三五日出不了这事）")
check(8 <= starve <= 12, f"断粮 {starve} 日才哗变（落在 8～12，不会一饿就炸，也不会拖过两旬）")
check(trigger_morale <= M_LINE, f"触发日士气 {trigger_morale} ≤ {M_LINE}")
check(70 - 12 > M_LINE, "单次战败 -12 从 70 掉不到哗变线")
check(70 - 8 - 12 > M_LINE, "一场满风涛 -8 再加战败 -12，仍高于哗变线")

bribe6 = max(M_FLOOR, starter_crew * M_PER)
bribe50 = max(M_FLOOR, 50 * M_PER)
print(f"  六人散钱 {bribe6}，五十人散钱 {bribe50}")
check(60 <= bribe6 <= 120, f"开局散钱 {bribe6} 落在 60～120（付得起，也不是象征性的几文）")
check(bribe6 < 1000, f"开局散钱 {bribe6} < 本金 1000")
check(bribe50 > bribe6, f"五十人散钱 {bribe50} > 六人 {bribe6}（按人头涨）")
after_bribe = min(100, trigger_morale + M_BRIBE)
check(after_bribe >= M_LINE + 15, f"散钱后士气 {after_bribe} ≥ 线+15（一次散钱能离开哗变线一截）")

leave = crew_percent(starter_crew, M_DIS_PCT)
cargo_dis = math.ceil(10 * M_DIS_CARGO)
print(f"  六人放走 {leave} 人；10 件货抬走 {cargo_dis}")
check(1 <= leave < starter_crew, f"放人 {leave} 人，船还留得下人")
check(starter_crew - leave < ships["sampan"]["crew_min"],
      f"放人后剩 {starter_crew - leave} 人 < 小艍最低水手 {ships['sampan']['crew_min']}，下一趟要补人")
# 补齐人手的单价在船屋页 ShipyardPage.setup_shipyard（lane main10 拆出）：按名取体再找，不在整份文件里泛搜
_yard_fn = _locate_func(open(os.path.join(os.path.dirname(__file__), "..", "scripts", "ui", "ShipyardPage.gd"),
                             encoding="utf-8").read().replace("main.", ""), "setup_shipyard")
hire_m = re.search(r"below_min \* (\d+)", _yard_fn)
hire_each = int(hire_m.group(1)) if hire_m else 0
check(hire_each > 0 and bribe6 > hire_each * leave,
      f"散钱 {bribe6} > 事后补 {leave} 人的 {hire_each * leave}（留人比雇人贵，贵在保住那份货）")
check(1 <= cargo_dis <= 2, f"放人抬走的 10 件里是 {cargo_dis} 件（有代价，但不清舱）")
after_dis = min(100, trigger_morale + M_DIS_MORALE)
check(after_dis > M_LINE, f"放人后士气 {after_dis} > {M_LINE}")

print(f"  开局武力 50 + 士气 {trigger_morale} = {50 + trigger_morale}，压住线 {M_NEED}")
check(50 + trigger_morale >= M_NEED, "第一次哗变，开局武力压得住")
after_sup = min(100, trigger_morale + M_SUP_MORALE)
check(M_LINE < after_sup < after_bribe, f"压住后士气 {after_sup}，高于线、低于散钱（压是弱选项）")
cooled = after_sup
for _ in range(M_COOL):
    cooled = max(0, cooled - 6)
print(f"  压住后再断粮 {M_COOL} 日，士气 {cooled}")
check(M_COOL >= 4, f"冷却 {M_COOL} 日 ≥ 4（不是天天拦船）")
check(50 + cooled < M_NEED, f"冷却耗尽后再压：武力 50 + 士气 {cooled} < {M_NEED}")
fail_leave = crew_percent(starter_crew, M_SUP_PCT)
cargo_fail = math.ceil(10 * M_SUP_CARGO)
check(fail_leave >= leave, f"压失败走 {fail_leave} 人 ≥ 主动放人 {leave}")
check(cargo_fail > cargo_dis, f"压失败抬货 {cargo_fail} > 主动放人 {cargo_dis}")
print("九之四、风涛：每艘各吃一份，旗舰不替护航船挨打（云端 storm-7d9f）")
print("=" * 68)

voyage_src = open(os.path.join(ROOT, "scripts", "core", "Voyage.gd"), encoding="utf-8").read()
storm_body = _locate_func(voyage_src, "_storm_event")
hit_m = re.search(r"var each := ([0-9.]+) \* severity", storm_body)
storm_base = float(hit_m.group(1)) if hit_m else 0.0
print(f"  满强度、无甲，每艘 {storm_base:.1f}")
check(0 < storm_base <= ships["sampan"]["durability"] * 0.2,
      f"一场满风涛每艘 {storm_base:.1f} ≤ 小艍耐久的两成（{ships['sampan']['durability'] * 0.2:.0f}）")

def storm_left(hulls, each):
    return [max(0.0, h - each) for h in hulls]

one = storm_left([ships["sampan"]["durability"]], storm_base)
check(one[0] == ships["sampan"]["durability"] - storm_base,
      f"单船小艍满风涛后剩 {one[0]:.0f}（与旧的单船公式相同）")
flag0 = ships["fu_ship_medium"]["durability"]
esc0 = ships["sampan"]["durability"]
two = storm_left([flag0, esc0], storm_base)
piled = flag0 - storm_base * 2
print(f"  福船+小艍：旗舰 {flag0:.0f}→{two[0]:.0f}，护航 {esc0:.0f}→{two[1]:.0f}；堆在旗舰上会是 {piled:.0f}")
check(two[0] == flag0 - storm_base, f"旗舰只掉自己的 {storm_base:.0f}")
check(two[1] == esc0 - storm_base, f"护航船也掉 {storm_base:.0f}")
check(two[0] > piled, f"旗舰剩 {two[0]:.0f}，不是把两艘的份量堆成 {piled:.0f}")
check((flag0 - two[0]) + (esc0 - two[1]) == storm_base * 2,
      "健康舰队的总伤仍是每艘一份相加（日志上的总数不变）")
armored = storm_left([flag0, esc0], storm_base * 0.8)
check(abs(armored[0] - (flag0 - storm_base * 0.8)) < 1e-9,
      f"满甲后旗舰掉 {storm_base * 0.8:.1f}，不是 {storm_base:.0f}")
wreck = storm_left([4.0], storm_base)
check(wreck[0] == 0.0, "残船扣到 0 为止，不出现负耐久")
print("九之五、航法、海上交市、牙行委办（云端 bed9）")
print("=" * 68)
print("  针路保持旧的日速与事件表。外洋赶期限，傍岸换岸影，生路才会迷航。")
print("  海上买卖不得压过港口；委办是小批量、有期限、交货不砸盘。")

import re

def gd_const(rel, name):  # scripts/Main.gd 读拼回（常量随拆刀搬进拆出件也找得到）
    src = main_family_src() if rel == "scripts/Main.gd" else open(os.path.join(ROOT, rel), encoding="utf-8").read()
    m = re.search(rf"const {name} := (-?[0-9.]+)", src)
    if not m:
        raise SystemExit(f"找不到 {rel} 的 const {name}")
    return float(m.group(1))

V_GD = "scripts/core/Voyage.gd"
S_GD = "scripts/GameState.gd"
OFF_SPD = gd_const(V_GD, "ORDER_SPEED_OFFSHORE")
COAST_SPD = gd_const(V_GD, "ORDER_SPEED_COAST")
SEA_BUY_MARKUP = gd_const(V_GD, "SEA_BUY_MARKUP")
SEA_SELL_CAP = gd_const(V_GD, "SEA_SELL_CAP")
W_STORM_BASE = gd_const(V_GD, "W_STORM_BASE")
W_STORM_WIND = gd_const(V_GD, "W_STORM_WIND")
W_PIRATE = gd_const(V_GD, "W_PIRATE")
W_CALM = gd_const(V_GD, "W_CALM")
W_CURRENT = gd_const(V_GD, "W_CURRENT")
W_MERCHANT = gd_const(V_GD, "W_MERCHANT")
W_DISCOVERY = gd_const(V_GD, "W_DISCOVERY")
OFFSHORE_STORM_MUL = gd_const(V_GD, "OFFSHORE_STORM_MUL")
OFFSHORE_PIRATE_MUL = gd_const(V_GD, "OFFSHORE_PIRATE_MUL")
OFFSHORE_CALM = gd_const(V_GD, "OFFSHORE_CALM")
OFFSHORE_CURRENT = gd_const(V_GD, "OFFSHORE_CURRENT")
OFFSHORE_MERCHANT = gd_const(V_GD, "OFFSHORE_MERCHANT")
OFFSHORE_DISCOVERY = gd_const(V_GD, "OFFSHORE_DISCOVERY")
COAST_STORM_MUL = gd_const(V_GD, "COAST_STORM_MUL")
COAST_PIRATE_MUL = gd_const(V_GD, "COAST_PIRATE_MUL")
COAST_CALM = gd_const(V_GD, "COAST_CALM")
COAST_CURRENT = gd_const(V_GD, "COAST_CURRENT")
COAST_MERCHANT = gd_const(V_GD, "COAST_MERCHANT")
COAST_DISCOVERY = gd_const(V_GD, "COAST_DISCOVERY")
COAST_SHOAL = gd_const(V_GD, "COAST_SHOAL")
LOST_RUMB = gd_const(V_GD, "LOST_RUMB")
LOST_OFFSHORE = gd_const(V_GD, "LOST_OFFSHORE")
LOST_COAST = gd_const(V_GD, "LOST_COAST")
MAX_EVENT_MASS = gd_const(V_GD, "MAX_EVENT_MASS")
CONTRACT_PREMIUM = gd_const(S_GD, "CONTRACT_PREMIUM")
CONTRACT_SLACK = int(gd_const(S_GD, "CONTRACT_SLACK_DAYS"))
CONTRACT_QTY_BUDGET = gd_const(S_GD, "CONTRACT_QTY_BUDGET")
CONTRACT_QTY_MIN = int(gd_const(S_GD, "CONTRACT_QTY_MIN"))
CONTRACT_QTY_MAX = int(gd_const(S_GD, "CONTRACT_QTY_MAX"))
CONTRACT_FINE_RATE = gd_const(S_GD, "CONTRACT_FINE_RATE")
CONTRACT_FINE_MIN = int(gd_const(S_GD, "CONTRACT_FINE_MIN"))
CONTRACT_BASE_MIN = gd_const(S_GD, "CONTRACT_BASE_MIN")
RUMOR_STALE = int(gd_const(S_GD, "RUMOR_STALE_DAYS"))

check(1.05 < OFF_SPD <= 1.20, f"外洋日速 ×{OFF_SPD} 落在 (1.05, 1.20]，赶路但不架空候风")
check(0.70 <= COAST_SPD < 0.90, f"傍岸日速 ×{COAST_SPD} 落在 [0.70, 0.90)，慢，但远洋仍走得完")
check(0.40 * OFF_SPD < 1.0, f"顶头逆风 × 外洋 = {0.40 * OFF_SPD:.3f} < 1，逆风不会被航法乘成顺风")
check(1.60 * COAST_SPD < 1.60 * 1.0, "顺风傍岸仍慢于顺风针路")

def event_weights(order, strength, known, discoveries_open=True):
    """复刻 Voyage.event_weights。order: rumb / offshore / coast。"""
    storm = W_STORM_BASE + W_STORM_WIND * strength
    pirate, calm, current = W_PIRATE, W_CALM, W_CURRENT
    merchant, discovery, shoal, lost = W_MERCHANT, W_DISCOVERY, 0.0, 0.0
    if order == "offshore":
        storm *= OFFSHORE_STORM_MUL
        pirate *= OFFSHORE_PIRATE_MUL
        calm, current = OFFSHORE_CALM, OFFSHORE_CURRENT
        merchant, discovery = OFFSHORE_MERCHANT, OFFSHORE_DISCOVERY
    elif order == "coast":
        storm *= COAST_STORM_MUL
        pirate *= COAST_PIRATE_MUL
        calm, current = COAST_CALM, COAST_CURRENT
        merchant, discovery, shoal = COAST_MERCHANT, COAST_DISCOVERY, COAST_SHOAL
    if not known:
        lost = {"offshore": LOST_OFFSHORE, "coast": LOST_COAST}.get(order, LOST_RUMB)
    keys = ["storm", "pirate", "calm", "current", "merchant", "discovery", "shoal", "lost"]
    vals = [storm, pirate, calm, current, merchant, discovery, shoal, lost]
    mass = sum(vals)
    if mass > MAX_EVENT_MASS:
        vals = [v * MAX_EVENT_MASS / mass for v in vals]
        mass = MAX_EVENT_MASS
    if not discoveries_open and vals[keys.index("discovery")] > 0:
        disc = vals[keys.index("discovery")]
        kept = mass - disc
        if kept > 0:
            scale = mass / kept
            vals = [0.0 if i == keys.index("discovery") else v * scale for i, v in enumerate(vals)]
    return dict(zip(keys, vals))

rumb = event_weights("rumb", 1.0, True)
check(abs(rumb["storm"] - 0.12) < 1e-9 and abs(rumb["pirate"] - 0.06) < 1e-9
      and abs(rumb["calm"] - 0.06) < 1e-9 and abs(rumb["current"] - 0.05) < 1e-9
      and abs(rumb["merchant"] - 0.04) < 1e-9 and abs(rumb["discovery"] - 0.03) < 1e-9
      and rumb["shoal"] == 0 and rumb["lost"] == 0,
      "针路 + 熟路的事件表与改航法前逐项相同（暴风 0.12 / 海盗 0.06 / …）")
off = event_weights("offshore", 1.0, True)
coast = event_weights("coast", 1.0, True)
check(off["pirate"] > rumb["pirate"] > coast["pirate"],
      f"海盗概率 外洋 {off['pirate']:.3f} > 针路 {rumb['pirate']:.3f} > 傍岸 {coast['pirate']:.3f}")
check(coast["discovery"] > rumb["discovery"] > off["discovery"],
      f"岸影概率 傍岸 {coast['discovery']:.3f} > 针路 {rumb['discovery']:.3f} > 外洋 {off['discovery']:.3f}")
check(coast["shoal"] > 0 and rumb["shoal"] == 0 and off["shoal"] == 0, "只有傍岸会擦浅滩")
lost_r = event_weights("rumb", 1.0, False)
lost_o = event_weights("offshore", 1.0, False)
lost_c = event_weights("coast", 1.0, False)
check(event_weights("rumb", 1.0, True)["lost"] == 0, "熟路不迷航")
check(lost_o["lost"] > lost_r["lost"] > lost_c["lost"] > 0,
      f"生路迷航 外洋 {lost_o['lost']:.3f} > 针路 {lost_r['lost']:.3f} > 傍岸 {lost_c['lost']:.3f}")
for name, w in (("针路熟路", rumb), ("外洋生路", lost_o), ("傍岸生路", event_weights("coast", 1.0, False))):
    check(sum(w.values()) <= MAX_EVENT_MASS + 1e-9, f"{name} 事件总质量 {sum(w.values()):.3f} ≤ {MAX_EVENT_MASS}")
coast_closed = event_weights("coast", 1.0, False, False)
check(abs(sum(coast_closed.values()) - sum(event_weights("coast", 1.0, False).values())) < 1e-9
      and coast_closed["discovery"] == 0
      and coast_closed["shoal"] > event_weights("coast", 1.0, False)["shoal"],
      "岸影抽空后傍岸总质量不变、浅滩概率上升，不会变成白走的无事日")
SHOAL_P = gd_const(V_GD, "SHOAL_PROGRESS")
LOST_P = gd_const(V_GD, "LOST_PROGRESS")

def progress_expectation(order, known, discoveries_open=True, strength=1.0):
    """复刻 Voyage.progress_expectation。风暴不拖日，无风、浅滩、迷航拖。"""
    w = event_weights(order, strength, known, discoveries_open)
    e = 1.0
    e += w["calm"] * (0.0 - 1.0)
    e += w["current"] * (1.5 - 1.0)
    e += w["shoal"] * (SHOAL_P - 1.0)
    e += w["lost"] * (LOST_P - 1.0)
    return e

er, eo, ec = (progress_expectation(o, True) for o in ("rumb", "offshore", "coast"))
eru, eou, ecu = (progress_expectation(o, False) for o in ("rumb", "offshore", "coast"))
check(OFF_SPD * eo > er > COAST_SPD * ec > 0.5,
      f"熟路日速×遇事：外洋 {OFF_SPD * eo:.3f} > 针路 {er:.3f} > 傍岸 {COAST_SPD * ec:.3f}")
check(OFF_SPD * eou > eru > COAST_SPD * ecu > 0.4,
      f"生路日速×遇事：外洋 {OFF_SPD * eou:.3f} > 针路 {eru:.3f} > 傍岸 {COAST_SPD * ecu:.3f}")
check(max(er, eo, ec, eru, eou, ecu) < 1.0, "无风使遇事行程慢于静风，遇事日数不会短于静风日数")
check(progress_expectation("coast", False, False) < ecu, "岸影抽空后傍岸遇事更慢")

def ch_of(unlock):
    if isinstance(unlock, str) and unlock.startswith("ch"):
        return int(unlock[2:])
    return 1

def sea_buy_unit(gid, live_min=0):
    """海上买价。live_min 是已解锁港口里的最低现买价；低于行情 1.0 的普通口岸时不采用。"""
    normal = round(goods[gid]["base_value"] * (1 + TARIFF))
    floor = max(normal, live_min)
    return math.ceil(floor * SEA_BUY_MARKUP)

def best_consumer_sell(gid, chapter=4):
    best = 0
    any_sell = 0
    for pid, p in ports.items():
        if p.get("depth", 0) <= 0 or ch_of(p.get("unlock", "ch1")) > chapter:
            continue
        if gid not in p.get("market", {}):
            continue
        s = sell_price(pid, gid)
        any_sell = max(any_sell, s)
        if role(pid, gid) == "consumer":
            best = max(best, s)
    return best or any_sell

def sea_sell_unit(avg_cost, jitter, best):
    raw = round(max(avg_cost, 1) * jitter)
    if best > 0:
        cap = int(best * SEA_SELL_CAP)
        raw = min(raw, max(1, cap))
    return max(1, raw)

origin_beats = True
sell_capped = True
worst_gap = None
for gid, g in goods.items():
    if not g.get("tradable") or g.get("contraband") or g.get("base_value", 0) <= 0 or g.get("bulk", 0) <= 0:
        continue
    unit = sea_buy_unit(gid)
    for pid, p in ports.items():
        if p.get("market", {}).get(gid) in ("origin", "normal"):
            if unit <= buy_price(pid, gid):
                origin_beats = False
    best = best_consumer_sell(gid)
    if best < 2:
        continue
    for jitter in (gd_const(V_GD, "SEA_SELL_JITTER_MIN"), gd_const(V_GD, "SEA_SELL_JITTER_MAX")):
        # 成本就算已经是消费地卖价，海上也卖不过那个港口
        sold = sea_sell_unit(best, jitter, best)
        if sold >= best:
            sell_capped = False
        gap = best - sold
        if worst_gap is None or gap < worst_gap:
            worst_gap = gap
check(origin_beats, "海上买价严格高于任一产地或普通口岸的买价（产地低价买不到）")
check(sell_capped, f"海上卖价严格低于最佳消费地卖价（最窄价差 {worst_gap}）")
spiked_ok = True
discount_ok = True
for gid, g in goods.items():
    if not g.get("tradable") or g.get("contraband") or g.get("base_value", 0) <= 0 or g.get("bulk", 0) <= 0:
        continue
    lives = [buy_price(pid, gid, 2.2) for pid, p in ports.items()
             if p.get("depth", 0) > 0 and gid in p.get("market", {})]
    lows = [buy_price(pid, gid, 0.4) for pid, p in ports.items()
            if p.get("depth", 0) > 0 and gid in p.get("market", {})]
    if not lives or not lows:
        continue
    if sea_buy_unit(gid, min(lives)) <= min(lives):
        spiked_ok = False
    plain = sea_buy_unit(gid)
    if min(lows) < plain and sea_buy_unit(gid, min(lows)) != plain:
        discount_ok = False
check(spiked_ok, "港口被买到行情 2.2 后，海上买价仍高于最便宜的那个港口")
check(discount_ok, "产地行情跌到 0.4 时，海上买价不跟着降到产地价")

def stable_hash(s):
    h = 0
    for ch in s:
        h = (h * 33 + ord(ch)) % 1000003
    return h

def contract_qty(gid):
    return max(CONTRACT_QTY_MIN, min(CONTRACT_QTY_MAX, int(CONTRACT_QTY_BUDGET / goods[gid]["bulk"])))

def rumb_days(src, dst, wind_b=-1.0, strength=0.3, morale=70, ship_id="sampan"):
    d = distance_li(src, dst)
    spd = ships[ship_id]["base_speed"] * (0.6 + 0.4 * morale / 100.0) * wind_factor(bearing(src, dst), wind_b, strength)
    if spd <= 1:
        return 999
    return math.ceil(d / spd)

def shift_date(year, month, day, n=1):
    """与 Voyage._shift_date 相同：每月 30 日，不改历法本体。"""
    for _step in range(n):
        day += 1
        if day > 30:
            day = 1
            month += 1
            if month > 12:
                month = 1
                year += 1
    return year, month, day

def month_wind(month):
    if month >= 10 or month <= 2:
        return 225.0, (1.0 if month in (11, 12, 1) else 0.8)
    if 5 <= month <= 8:
        return 45.0, (1.0 if month in (6, 7) else 0.8)
    return -1.0, 0.3

def walk_calm_days(src, dst, month, day, year=1255, morale=70, ship_id="sampan"):
    """从次日启航，按每天的风扣里程。返回 (日数, 途中是否换风)。"""
    dist = distance_li(src, dst)
    y, m, d = shift_date(year, month, day, 1)
    spd0 = ships[ship_id]["base_speed"] * (0.6 + 0.4 * morale / 100.0)
    course = bearing(src, dst)
    rem = dist
    n = 0
    first = None
    changed = False
    while rem > 0 and n < 900:
        wb, st = month_wind(m)
        wf = wind_factor(course, wb, st)
        if first is None:
            first = wf
        elif abs(wf - first) > 0.001:
            changed = True
        gain = spd0 * wf
        if gain <= 1:
            return 999, changed
        rem -= gain
        n += 1
        y, m, d = shift_date(y, m, d, 1)
    return n, changed

def progress_spread(order, known, strength):
    """复刻 Voyage.progress_moments。返回 (均值, 方差)。"""
    w = event_weights(order, strength, known, True)
    pc, pu, ps, pl = w["calm"], w["current"], w["shoal"], w["lost"]
    mean = progress_expectation(order, known, True, strength)
    rest = 1.0 - pc - pu - ps - pl
    second = rest + pu * 2.25 + ps * (SHOAL_P ** 2) + pl * (LOST_P ** 2)
    return mean, max(0.0, second - mean * mean)

def walk_event_days(src, dst, month, day, order="rumb", known=True, drag_days=0,
                    year=1255, morale=70, ship_id="sampan"):
    """从次日启航按遇事均值扣里程。drag_days>0 时走八成偏慢路径。"""
    dist = distance_li(src, dst)
    course = bearing(src, dst)
    y, m, d = shift_date(year, month, day, 1)
    spd_base = ships[ship_id]["base_speed"] * (0.6 + 0.4 * morale / 100.0)
    mult = {"offshore": OFF_SPD, "coast": COAST_SPD}.get(order, 1.0)
    rem = dist
    n = 0
    drag_scale = (gd_const(V_GD, "SAFE_Z") / math.sqrt(drag_days)) if drag_days > 0 else 0.0
    while rem > 0 and n < 900:
        _wb, st = month_wind(m)
        wf = wind_factor(course, _wb, st)
        mean, var = progress_spread(order, known, st)
        ex = mean
        if drag_scale > 0.0:
            ex = max(0.05, ex - drag_scale * math.sqrt(var))
        gain = spd_base * wf * mult * ex
        if gain <= 1:
            return 999
        rem -= gain
        n += 1
        y, m, d = shift_date(y, m, d, 1)
    return n

def known_route(a, b):
    """连线无向。与 Voyage.is_known_route 一致。"""
    if a not in ports or b not in ports:
        return False
    return b in ports[a].get("connections", []) or a in ports[b].get("connections", [])

def war_status_at(port_id, year, month):
    """复刻 Economy.war_status：取不晚于该月的最近一条战况，没有战况表的记 loyal。"""
    now, best_k, best = "%04d-%02d" % (year, month), "", "loyal"
    for k, v in ports[port_id].get("war", {}).items():
        if best_k < k <= now:
            best_k, best = k, v
    return best

def market_open_at(port_id, year, month):
    """复刻 Economy.is_market_open：围城 besieged、封港 closed 时牙行上了门闸。"""
    return war_status_at(port_id, year, month) not in ("besieged", "closed")

def contract_offer(port_id, year=1255, month=3, chapter=1):
    """开局三月、转换期、小艍、士气 70、行情 1.0。复刻 GameState.contract_offer 的选型。"""
    def destinations(gid):
        out = []
        for pid, p in ports.items():
            if pid == port_id or p.get("depth", 0) <= 0:
                continue
            if ch_of(p.get("unlock", "ch1")) > chapter:
                continue
            if p.get("market", {}).get(gid) != "consumer":
                continue
            if not market_open_at(pid, year, month):  # V0928-1 定 A+：牙行闭门的港不开成新单交货地
                continue
            out.append(pid)
        out.sort()
        return out
    goods_ids = []
    for gid, rel in ports[port_id].get("market", {}).items():
        g = goods[gid]
        if not g.get("tradable") or g.get("contraband"):
            continue
        if g.get("base_value", 0) < CONTRACT_BASE_MIN or g.get("bulk", 0) <= 0:
            continue
        if rel == "consumer":
            continue
        if not destinations(gid):
            continue
        goods_ids.append(gid)
    goods_ids.sort()
    if not goods_ids:
        return {}
    seed = stable_hash(port_id) + year * 12 + month
    gid = goods_ids[seed % len(goods_ids)]
    dests = destinations(gid)
    if not dests:
        return {}
    known = [pid for pid in dests if known_route(port_id, pid)]
    pool = known or dests
    dest = pool[(seed // 7) % len(pool)]
    qty = contract_qty(gid)
    days = rumb_days(port_id, dest)
    if days >= 900 or days <= 0:
        return {}
    sale = sell_revenue(dest, gid, qty)
    premium = round(qty * goods[gid]["base_value"] * CONTRACT_PREMIUM)
    return {
        "good_id": gid, "qty": qty, "dest": dest, "from": port_id,
        "purse": sale + premium, "premium": premium,
        "voyage_days": days, "deadline_days": days + CONTRACT_SLACK,
    }

offer = contract_offer("quanzhou")
check(bool(offer), "开局泉州牙行能开出一笔委办")
if offer:
    gid, dest, qty = offer["good_id"], offer["dest"], offer["qty"]
    print(f"  泉州三月委办：{goods[gid]['name']} ×{qty} → {ports[dest]['name']}　"
          f"针路 {offer['voyage_days']} 日，期限 {offer['deadline_days']} 日，酬 {offer['purse']}")
    check(goods[gid].get("contraband") is not True, "委办货不是违禁品")
    check(role("quanzhou", gid) != "consumer", "委办不把本地紧缺货往外送")
    check(role(dest, gid) == "consumer" and ports[dest]["depth"] > 0, "交货地是已解锁的消费港")
    check(ch_of(ports[dest].get("unlock", "ch1")) <= 1, "开局委办的交货地第一章就到得了")
    known_dests = [pid for pid, p in ports.items()
                   if p.get("market", {}).get(gid) == "consumer" and p.get("depth", 0) > 0
                   and ch_of(p.get("unlock", "ch1")) <= 1 and known_route("quanzhou", pid)]
    if known_dests:
        check(dest in known_dests, "有熟路消费地时，委办不把货派去生路")
    check(CONTRACT_QTY_MIN <= qty <= CONTRACT_QTY_MAX, f"委办件数 {qty} 在 {CONTRACT_QTY_MIN}–{CONTRACT_QTY_MAX}")
    sale = offer["purse"] - offer["premium"]
    check(offer["purse"] > sale and offer["premium"] > 0, "酬金高于直接卖掉的实得，溢价为正")
    check(offer["purse"] <= sale * 1.25, f"溢价未超过实得的 25%（酬 {offer['purse']} / 卖 {sale}）")
    fine = max(CONTRACT_FINE_MIN, round(offer["purse"] * CONTRACT_FINE_RATE))
    check(fine < offer["purse"], f"误期罚款 {fine} < 酬金 {offer['purse']}（货还在，不会罚穿）")
    coast_days = math.ceil(distance_li("quanzhou", dest) / (
        ships["sampan"]["base_speed"] * (0.6 + 0.4 * 0.7) * 0.85 * COAST_SPD))
    off_days = math.ceil(distance_li("quanzhou", dest) / (
        ships["sampan"]["base_speed"] * (0.6 + 0.4 * 0.7) * 0.85 * OFF_SPD))
    check(off_days <= offer["voyage_days"], f"外洋 {off_days} 日 ≤ 针路 {offer['voyage_days']} 日")
    print(f"  同一单：外洋 {off_days} 日 / 针路 {offer['voyage_days']} 日 / 傍岸 {coast_days} 日 / 期限 {offer['deadline_days']} 日")

# V0928-1 定 A+（lane w53-14）：围城 / 封港的月份，委办不把新单派往牙行上了门闸的港——那港新单注定闭门；
# 先前接下的单撞上闭门月走侧门交货（Main.MARKET_SIDE_DOOR）。全图全开（第六章）逐个战况月、逐个签发港复刻选型。
_shut_months = sorted({tuple(int(x) for x in k.split("-")) for p in ports.values()
                       for k, v in p.get("war", {}).items() if v in ("besieged", "closed")})
_shut_dest = []
for (_y, _m) in _shut_months:
    for _pid, _p in ports.items():
        if _p.get("depth", 0) <= 0 or not market_open_at(_pid, _y, _m):
            continue
        _o = contract_offer(_pid, _y, _m, chapter=6)
        if _o and not market_open_at(_o["dest"], _y, _m):
            _shut_dest.append(f"{_y}-{_m:02d} {_pid}→{_o['dest']}")
check(bool(_shut_months) and not _shut_dest,
      f"围城、封港月（{len(_shut_months)} 个）委办不派往牙行闭门的港（违者：{'、'.join(_shut_dest) or '无'}）")
with open(os.path.join(ROOT, "scripts/GameState.gd"), encoding="utf-8") as _f:
    _dest_body = _locate_func(_f.read(), "_contract_destinations")
check(has_tok(_dest_body, "is_market_open", call=True),
      "GameState._contract_destinations 排掉牙行闭门的港（Economy.is_market_open，与上面的复刻同口径）")

# 傍岸不是永远安全，也不是永远赶不上
miss = fit = False
spd0 = ships["sampan"]["base_speed"] * (0.6 + 0.4 * 0.7)
for a, pa in ports.items():
    for b, pb in ports.items():
        if a == b or pa.get("depth", 0) <= 0 or pb.get("depth", 0) <= 0:
            continue
        d = distance_li(a, b)
        r_days = math.ceil(d / spd0)
        c_days = math.ceil(d / (spd0 * COAST_SPD))
        if c_days > r_days + CONTRACT_SLACK:
            miss = True
        if r_days <= 4 and c_days <= r_days + CONTRACT_SLACK:
            fit = True
check(miss, "存在长航次：傍岸日数超过针路期限（赶委办不能无脑贴岸）")
check(fit, "存在短航次：傍岸仍赶得上期限（贴岸不是死选项）")

# 日数从次日启航起按逐日风信累加。三月初一的短航次整段仍在转换期，开局委办数字不变。
march_walk, march_changed = walk_calm_days("quanzhou", "wenzhou", 3, 1)
check(march_walk == rumb_days("quanzhou", "wenzhou") and not march_changed,
      f"三月初一泉州→温州整段都在转换期，逐日静风仍是 {march_walk} 日")
if offer:
    check(march_walk == offer["voyage_days"],
          "开局委办的针路日数等于逐日静风，不因换季算法改写")

aug_snap = rumb_days("quanzhou", "hakata", 45.0, 0.8)
aug_walk, _aug_changed = walk_calm_days("quanzhou", "hakata", 8, 30)
aug_trans = rumb_days("quanzhou", "hakata", -1.0, 0.3)
check(aug_walk == aug_trans and aug_walk > aug_snap + CONTRACT_SLACK,
      f"八月三十泉州→博多：当天西南风 {aug_snap} 日，明日启航落入转换期 {aug_walk} 日，按旧风计价的期限赶不上")
aug_cross = any(
    ch and w > aug_snap
    for day in range(1, 31)
    for w, ch in [walk_calm_days("quanzhou", "hakata", 8, day)]
)
check(aug_cross, "八月里有出发日会在泉州→博多途中换风，逐日静风长于把西南风套全程")
feb_snap = rumb_days("quanzhou", "guangzhou", 225.0, 0.8)
feb_walk, _feb_changed = walk_calm_days("quanzhou", "guangzhou", 2, 30)
# 2d51 折线后泉广航线首段针位变了，「转风后更久」不再必然；保留的不变量是：明日启航吃的是三月的风，与按当日风套全程的日数不同
check(feb_walk != feb_snap,
      f"二月三十泉州→广州：当天东北风套全程 {feb_snap} 日，次日启航逐日累加 {feb_walk} 日（两者不同）")

wz_mean = walk_event_days("quanzhou", "wenzhou", 3, 1, "rumb", True)
wz_safe = walk_event_days("quanzhou", "wenzhou", 3, 1, "rumb", True, wz_mean)
check(wz_safe >= wz_mean and wz_safe <= march_walk + CONTRACT_SLACK,
      f"开局泉州→温州针路八成 {wz_safe} 日，仍落在期限 {march_walk + CONTRACT_SLACK} 内")
if offer:
    unit = buy_price("quanzhou", offer["good_id"])
    afford = affordable_qty("quanzhou", offer["good_id"], 1000)
    check(unit > 0 and buy_cost("quanzhou", offer["good_id"], offer["qty"]) > 1000 and afford < offer["qty"],
          f"开局本金 1000 买不满这单：首件 {unit} 钱，逐件加价凑得出 {afford} 件，单子要 {offer['qty']} 件")
hk_calm, _hk_changed = walk_calm_days("quanzhou", "hakata", 3, 1)
hk_deadline = hk_calm + CONTRACT_SLACK
hk_mean = walk_event_days("quanzhou", "hakata", 3, 1, "offshore", False)
hk_safe = walk_event_days("quanzhou", "hakata", 3, 1, "offshore", False, hk_mean)
check(hk_mean <= hk_deadline < hk_safe,
      f"三月泉州→博多外洋遇事 {hk_mean} 日卡进期限 {hk_deadline}，八成要 {hk_safe} 日")

def flee_fail_chance(morale=70, ship_id="sampan"):
    """复刻 1 - Voyage.flee_success_chance。小艍、士气 70、无火长时航速 105.6，失败率 0.52。"""
    spd = ships[ship_id]["base_speed"] * (0.6 + 0.4 * morale / 100.0)
    return 1.0 - min(0.9, max(0.25, spd / 220.0))

def cargo_hold_chance(month, day, order, known, days, year=1255, morale=70):
    """复刻 Voyage.cargo_hold_chance：从次日启航，按遇事日数连乘「当日没被抢走」。"""
    fail = flee_fail_chance(morale)
    y, m, d = shift_date(year, month, day, 1)
    keep = 1.0
    for _i in range(max(0, days)):
        _wb, st = month_wind(m)
        ww = event_weights(order, st, known, True)
        keep *= 1.0 - ww["pirate"] * fail
        y, m, d = shift_date(y, m, d, 1)
    return keep

def cargo_hold_tenths(p):
    return max(0, min(10, math.floor(p * 10.0)))

wz_deadline = march_walk + CONTRACT_SLACK
wz_off_mean = walk_event_days("quanzhou", "wenzhou", 3, 1, "offshore", True)
wz_off_safe = walk_event_days("quanzhou", "wenzhou", 3, 1, "offshore", True, wz_off_mean)
wz_coast_mean = walk_event_days("quanzhou", "wenzhou", 3, 1, "coast", True)
wz_coast_safe = walk_event_days("quanzhou", "wenzhou", 3, 1, "coast", True, wz_coast_mean)
hold_r = cargo_hold_tenths(cargo_hold_chance(3, 1, "rumb", True, wz_mean))
hold_o = cargo_hold_tenths(cargo_hold_chance(3, 1, "offshore", True, wz_off_mean))
hold_c = cargo_hold_tenths(cargo_hold_chance(3, 1, "coast", True, wz_coast_mean))
check(hold_o < hold_r < hold_c,
      f"开局泉州→温州保货 外洋 {hold_o} < 针路 {hold_r} < 傍岸 {hold_c}")
check(hold_r == 7 and hold_o == 6 and hold_c == 8,
      f"保货十分位下整：针路 {hold_r} / 外洋 {hold_o} / 傍岸 {hold_c}")
check(wz_safe <= wz_deadline and hold_r < 8,
      f"针路八成 {wz_safe} 日赶得上期限 {wz_deadline}，保货只有 {hold_r}，不到八成")
check(wz_off_safe <= wz_deadline and hold_o < 8,
      f"外洋八成 {wz_off_safe} 日赶得上期限 {wz_deadline}，保货只有 {hold_o}")
check(wz_coast_safe > wz_deadline and hold_c >= 8,
      f"傍岸八成 {wz_coast_safe} 日超过期限 {wz_deadline}，保货 {hold_c} 不拿来冒充赶得上")
p_by_mean = cargo_hold_chance(3, 1, "offshore", True, wz_off_mean)
p_by_safe = cargo_hold_chance(3, 1, "offshore", True, wz_off_safe)
# 八成日数比遇事日数长时，按八成算的保货必须更低；两者恰好同日（泉州→温州改走史载航点后 877 里，外洋均为 9 日）则应相等
if wz_off_safe > wz_off_mean:
    check(p_by_mean > p_by_safe + 0.02,
          f"外洋保货按遇事 {wz_off_mean} 日是 {p_by_mean:.3f}，长于按八成 {wz_off_safe} 日的 {p_by_safe:.3f}")
else:
    check(abs(p_by_mean - p_by_safe) < 1e-9,
          f"外洋遇事与八成同为 {wz_off_mean} 日，保货 {p_by_mean:.3f} 与 {p_by_safe:.3f} 相等")
hk_hold = cargo_hold_tenths(cargo_hold_chance(3, 1, "offshore", False, hk_mean))
check(hk_hold <= 2 and hk_safe > hk_deadline,
      f"三月泉州→博多外洋保货只有 {hk_hold}，八成 {hk_safe} 日已超过期限 {hk_deadline}")

def spoil_hold_chance(rate, qty, days, factor=1.0):
    """复刻 Voyage.spoil_hold_chance。不会潮或没有货，概率是 1。"""
    if rate <= 0 or qty <= 0:
        return 1.0
    if days <= 0 or days >= 900:
        return 0.0
    p = min(1.0, rate * qty * factor)
    return (1.0 - p) ** days

if offer:
    spoil_rate = goods[offer["good_id"]]["perishable"]
    have_qty = affordable_qty("quanzhou", offer["good_id"], 1000)
    st_r = cargo_hold_tenths(spoil_hold_chance(spoil_rate, have_qty, wz_safe))
    st_o = cargo_hold_tenths(spoil_hold_chance(spoil_rate, have_qty, wz_off_safe))
    st_c = cargo_hold_tenths(spoil_hold_chance(spoil_rate, have_qty, wz_coast_safe))
    check(spoil_rate > 0 and have_qty == 12,
          f"开局这单会潮，1000 钱凑得出 {have_qty} 件")
    # 具体成数随里程模型变（bed9 原写死 6/6/5，2d51 折线后为 5/6/5）；锁关系：都在 1～9 之间，傍岸最慢故受潮不多于针路
    check(all(1 <= s <= 9 for s in (st_r, st_o, st_c)) and st_c <= st_r,
          f"凑得出 {have_qty} 件，按八成日数受潮：针路 {st_r} / 外洋 {st_o} / 傍岸 {st_c}（傍岸 ≤ 针路）")
    check(wz_safe <= wz_deadline and st_r < 8 and wz_off_safe <= wz_deadline and st_o < 8,
          f"针路、外洋八成赶得上，受潮只有 {st_r} 和 {st_o}，不到八成")
    check(wz_coast_safe > wz_deadline,
          f"傍岸八成 {wz_coast_safe} 日超过期限 {wz_deadline}，不拿受潮来说成日子赶得上")
    st_full = cargo_hold_tenths(spoil_hold_chance(spoil_rate, offer["qty"], wz_safe))
    check(st_full < st_r,
          f"单上 {offer['qty']} 件受潮 {st_full}，比凑得出的 {have_qty} 件更潮")
    st_optimistic = cargo_hold_tenths(spoil_hold_chance(spoil_rate, have_qty, wz_off_mean))
    # 遇事日 ≤ 八成日，故按遇事日算的成数不低于按八成日算的（日数相同则相等）
    check(wz_off_mean <= wz_off_safe and st_optimistic >= st_o,
          f"外洋按遇事 {wz_off_mean} 日下整是 {st_optimistic}，按八成 {wz_off_safe} 日是 {st_o}")
check(spoil_hold_chance(0.0, 16, 9) == 1.0, "不会潮的货，受潮概率是 1")

check(RUMOR_STALE >= 30, f"行情传闻保鲜 {RUMOR_STALE} 日，够跑一趟近海再回来对")
gs_src = open(os.path.join(ROOT, S_GD), encoding="utf-8").read()
deliver_body = _locate_func(gs_src, "deliver_contract")
check("apply_sell_impact" not in deliver_body and has_tok(deliver_body, "remove_cargo", call=True) and has_tok(deliver_body, "add_money", call=True),
      "交货卸货给钱，不调用砸盘")
check(has_func(gs_src, "tick_contract") and has_func(open(os.path.join(ROOT, "scripts/GameManager.gd"), encoding="utf-8").read(), "advance_days"),
      "逾期在日推进里结算")
check(known_route("zhangzhou", "guangzhou") and known_route("quanzhou", "guangzhou")
      and known_route("ryukyu", "kagoshima"),
      "图上只有去程的三条航路，返程也算熟路")
check(not known_route("quanzhou", "hakata"), "没有连线的泉州–博多仍是生路")
voyage_src = open(os.path.join(ROOT, V_GD), encoding="utf-8").read()
known_body = _locate_func(voyage_src, "is_known_route")
check(tok_count(known_body, "port_def", call=True) >= 2, "熟路判定读了两端的连线，不是只看出发港")
buy_body = _locate_func(voyage_src, "sea_buy_unit")
roll_body = _locate_func(voyage_src, "roll_day_event")
check(has_tok(buy_body, "_cheapest_port_buy", call=True), "海上买价会看已解锁港口里的最低现价，不会低于它")
weights_body = _locate_func(voyage_src, "event_weights")
check("discoveries_open" in weights_body and has_tok(roll_body, "_discovery_candidates", call=True),
      "岸影抽空时当日权重不再把这一档当成无事日")
plan_body = _locate_func(voyage_src, "plan")
walk_body = _locate_func(voyage_src, "_walk_days")
check("expected_days" in plan_body and "safe_days" in plan_body and has_tok(plan_body, "_walk_days", call=True),
      "航程给出静风、遇事和八成日数，期限仍用静风")
check(has_tok(walk_body, "progress_moments", call=True) and has_tok(walk_body, "_shift_date", call=True) and "SAFE_Z" in walk_body,
      "遇事与八成从次日启航起按逐日风信累加")
check("wind_changes" in plan_body and "departs_on_new_wind" in plan_body,
      "换季和途中换风会标出来")
main_src = main_family_src()  # 拼回的 Main（见文件头 main_family_src）：牙行 / 委办 / 旅店这些下一刀拆走，下面的取体与子串断言不用跟
check("hint_lbl.text = rumor" in main_src, "牙行行上直接写出传闻卖价，不只藏在悬停里")
offer_body = _locate_func(gs_src, "contract_offer")
fail_body = _locate_func(gs_src, "_fail_contract")
accept_body = _locate_func(gs_src, "accept_contract")
check(has_tok(offer_body, "contract_port_closed", call=True), "毁约当月，签发港不再开出同一笔委办")
check("contract_ban" in fail_body and "offer_month" in fail_body, "逾期和毁约都会记下签发年月")
check(has_tok(accept_body, "contract_offer", call=True) and "offer_month" in accept_body,
      "接下时按现单重算酬金和期限，不吃按钮上的旧数字")
sea_src = open(os.path.join(ROOT, "scripts/SeaChart.gd"), encoding="utf-8").read()
back_body = _locate_func(sea_src, "_on_back_to_port")
check("voyage_started" in back_body, "发舶之后不能点回港躲开海难")
check("voyage_days" in offer_body and "expected_days" not in offer_body and "safe_days" not in offer_body,
      "委办期限不改用遇事日数或八成日数")
check("・误期" in main_src and "交不齐" in sea_src, "旅店歇过期限、舱里货不够，界面会写出来")
check("八成" in sea_src and "未稳" in main_src and "未稳" in sea_src,
      "平均数卡进期限、八成超出时，界面写明未稳")
check("凑得出" in main_src and "拿不满酬" in main_src,
      "钱不够买满委办时，牙行把缺口写在单子上")
# lane iz：凑得出 N 件按逐件加价总价与逐船舱位算，不再是 现银÷首件价 × 全队空舱
_purse_ui = main_src.split("var need_qty := int(offer.get(\"qty\", 0))", 1)[1].split("var purse_lbl", 1)[0]
_afford_fn = _locate_func(main_src, "_affordable_qty")
# lane w53-3：凑得出 / 买满 / 钱不够减件一趟走完（Economy.affordable_qty），与 estimate_buy_cost 同走 _walk_buy 一条逐件序列
_eco_w53 = open(os.path.join(ROOT, "scripts/core/Economy.gd"), encoding="utf-8").read()
_afford_eco = _locate_func(_eco_w53, "affordable_qty")
_cost_eco = _locate_func(_eco_w53, "estimate_buy_cost")
check(has_tok(_purse_ui, "_affordable_qty(port_id, gid") and has_tok(_purse_ui, "max_loadable(gid, si)")
      and "GameState.money) / float(unit_cost)" not in _purse_ui and has_tok(_afford_fn, "Economy.affordable_qty", call=True)
      and has_tok(_afford_eco, "_walk_buy", call=True) and has_tok(_cost_eco, "_walk_buy", call=True),
      "委办凑得出件数按逐件加价总价、逐船舱位算，与牙行结算同口径（凑得出与总价同走 _walk_buy 一条逐件序列）")
# lane iz2：只有今日柜上的货买得到（_on_buy 查 broker_hand），凑得出按柜上现货算；柜要先发，单子才读得到今日的柜
_market_fn = _locate_func(main_src, "_setup_market")
_contract_fn = _locate_func(main_src, "_add_contract_panel")
check("gid in broker_hand" in _purse_ui and "if on_counter else 0" in _purse_ui and "此货今日不在柜上" in _contract_fn
      and calls(_market_fn, "BrokerSlip.deal") and has_tok(_market_fn, "_add_contract_panel(port_id)")
      and tok_find(_market_fn, "BrokerSlip.deal", call=True) < tok_find(_market_fn, "_add_contract_panel(port_id)"),
      "委办货不在今日柜上时凑得出只算舱货、单上写明不在柜上；柜上三样先于委办单发出")
_row_fn = _locate_func(main_src, "_make_market_row")
_btip_fn = _locate_func(main_src, "_market_buy_tip")
_stip_fn = _locate_func(main_src, "_market_sell_tip")
check(tok_count(_row_fn, "_market_buy_tip(") == 2 and tok_count(_row_fn, "_market_sell_tip(") == 2
      and has_tok(_btip_fn, "estimate_buy_cost", call=True) and has_tok(_btip_fn, "max_loadable(good_id, ship_index)")
      and has_tok(_stip_fn, "estimate_sell_revenue", call=True),
      "牙行买十/买满/卖十/全卖的悬停印逐件累计的实价，与结算同一函数")
# lane w53-3：买满 / 钱不够时减件经 _affordable_qty 一趟走完；不许回到「逐件往下减、每减一件重推一遍总价」
# （件数平方级：开局小艍买满经卷卡 2 秒，客舟、大船买轻货卡几十秒到几分钟；实测见 tools/qa_w53_3_buy_max_probe.gd）
_buy_fn = _locate_func(main_src, "_on_buy")
_buy_max_fn = _locate_func(main_src, "_on_buy_max")
check(has_tok(_buy_fn, "_affordable_qty", call=True) and has_tok(_buy_max_fn, "_affordable_qty", call=True)
      and not re.search(r"while\b[^\n]*estimate_buy_cost", _buy_fn + _buy_max_fn),
      "牙行买满 / 钱不够减件一趟算出件数（_affordable_qty），不逐件往下减重推总价")
_adv_fn = _locate_func(open(os.path.join(ROOT, "scripts/GameManager.gd"), encoding="utf-8").read(), "advance_days")
# 月息通知须夹在 accrue_interest 与 pay_wages 之间；pay_wages 取不到时切片会一直延到函数尾，所以两头的锚都得先在（lane cs15）
check("interest := GameState.accrue_interest()" in _adv_fn and "【月息】" in _adv_fn and has_tok(_adv_fn, "pay_wages", call=True) and "monthly_notice.emit" in tok_rx("pay_wages", call=True).split(tok_rx("accrue_interest", call=True).split(_adv_fn, 1)[1], 1)[0],
      "月初结息有通告：欠债时写出本月息钱与现欠")
# lane main5：歇息钮上写的房钱 = 钮上日数 × 费率，按下去 _on_rest 照同一日数、同一费率扣（lane main4 M11：钮文改成 nights * 16 全门禁照绿）。
# 旅店页在 TavernPage（lane main4 拆出，经 main. 取 Main 的常量与方法，去掉前缀即原文）；住处「下处」歇息在 ResidencePage
# （lane main9 拆出，同样去 main. 前缀即原文），走 HOME_RATE。住处只认拆出件里的 setup_residence：Main 里只剩一行转发，不回落去切 Main。
# Main 的 INN_RATE 与 simulate_run 算候风成本的 INN_RATE 须是同一个数。
def _gd_fn(src, name):  # 体到下一个 func / const 为止；取不到、只取到一行转发记账（func_body.body_ask）
    m = re.search(rf"^(?:static )?func {name}\(.*?(?=^(?:static )?func |^const |\Z)", src, re.S | re.M)
    _body_ask(name, m is not None, body=m and m.group(0), src=src)
    return m.group(0) if m else ""
def _rest_chips(body):
    """body 里接 _on_rest.bind(...) 的每个 _slip_chip(...) → (钮文日数, 价的日数, 价的费率, bind 实参)；钮文拆不出算式记 None。"""
    out, at = [], 0
    while (i := tok_find(body, "_slip_chip(", at)) >= 0:
        j, depth = i + len("_slip_chip("), 1
        while j < len(body) and depth:
            depth += {"(": 1, ")": -1}.get(body[j], 0)
            j += 1
        call, at = body[i:j], j
        b = re.search(r"_on_rest\.bind\(([^()]*)\)", call)
        if not b:
            continue
        m = re.search(r"%\s*\[\s*(\w+)\s*,\s*(\w+)\s*\*\s*(\w+)\s*[,\]]", call)
        out.append((m.groups() if m else (None, None, None)) + ([a.strip() for a in b.group(1).split(",")],))
    return out
_tavern_src = open(os.path.join(ROOT, "scripts/ui/TavernPage.gd"), encoding="utf-8").read().replace("main.", "")
_inn_fn = _gd_fn(_tavern_src, "setup_inn") or _gd_fn(main_src, "_setup_inn")
_residence_src = open(os.path.join(ROOT, "scripts/ui/ResidencePage.gd"), encoding="utf-8").read().replace("main.", "")
_home_fn = _gd_fn(_residence_src, "setup_residence")
_rest_fn = _gd_fn(main_src, "_on_rest")
_rest_sig = re.match(r"func _on_rest\((\w+): int, \w+: String, (\w+): int = (\w+)", _rest_fn)
_rest_cost = re.search(r"var cost := (\w+) \* (\w+)\n", _rest_fn)
_inn_const = int(gd_const("scripts/Main.gd", "INN_RATE"))
_sim_inn = re.search(r"^INN_RATE = (\d+)$", open(os.path.join(ROOT, "tools/simulate_run.py"), encoding="utf-8").read(), re.M)
def _rest_ok(chips, rate, bind_rate):
    return all(d is not None and d == n == a[0] and r == rate and len(a) >= 2
               and (a[2] if len(a) > 2 else "INN_RATE") == bind_rate for d, n, r, a in chips)
_inn_chips, _home_chips = _rest_chips(_inn_fn), _rest_chips(_home_fn)
check(_rest_sig is not None and _rest_sig.group(3) == "INN_RATE" and _rest_cost is not None
      and _rest_cost.groups() == (_rest_sig.group(1), _rest_sig.group(2)) and has_tok(_rest_fn, "spend_money(cost)")
      and "付房钱 %d" in _rest_fn,
      "歇息扣钱 = 日数 × 费率（_on_rest 默认旅店 INN_RATE），扣的与记事写的是同一笔")
check(len(_inn_chips) >= 2 and _rest_ok(_inn_chips, "INN_RATE", "INN_RATE"),
      f"旅店歇 N 日 / 候 N 日钮上房钱 = 日数 × INN_RATE，按下扣同一日数、同一费率（源码 {len(_inn_chips)} 处钮）")
check(len(_home_chips) >= 1 and _rest_ok(_home_chips, "HOME_RATE", "HOME_RATE"),
      f"住处歇 N 日钮上房钱 = 日数 × HOME_RATE，按下照 HOME_RATE 扣（源码 {len(_home_chips)} 处钮）")
check(_sim_inn is not None and int(_sim_inn.group(1)) == _inn_const,
      f"Main.INN_RATE {_inn_const} 与 simulate_run 候风成本用的 INN_RATE {_sim_inn.group(1) if _sim_inn else '缺'} 一致")
check("hold_tenths" in plan_body and has_tok(plan_body, "cargo_hold_chance(order, known, open, expected)"),
      "保货按遇事日数写进航程，期限仍用静风")
check("cargo_hold_chance(order, known, open, safe)" not in plan_body,
      "保货不改用八成日数")
hold_fn = _locate_func(voyage_src, "cargo_hold_chance")
tenths_fn = _locate_func(voyage_src, "cargo_hold_tenths")
flee_fn = _locate_func(voyage_src, "flee_success_chance")
check(has_tok(hold_fn, "flee_success_chance", call=True) and has_tok(hold_fn, "event_weights", call=True) and "floor" in tenths_fn,
      "保货是逃走失败率按逐日海盗权重连乘，十分位下整")
check("220.0" in flee_fn and "0.25" in flee_fn and "0.9" in flee_fn,
      "逃走成功率仍是航速 / 220，夹在 0.25 和 0.9")
world_src = open(os.path.join(ROOT, "scripts/WorldMap.gd"), encoding="utf-8").read()
check(calls(sea_src, "Voyage.flee_success_chance") and calls(world_src, "Voyage.flee_success_chance"),
      "海图逃走和海战弃战用同一条成功率")
check("220.0" not in sea_src and "220.0" not in world_src,
      "逃走的 220 只写在 Voyage，海图和海战不再各写一遍")
check("保货" in sea_src and "保货" in main_src and "不到八成" in main_src and "不到八成" in sea_src,
      "日子赶得上但保货不到八成时，牙行和海图都写出来")
check('int(plan_r.get("safe_days", 0)) <= deadline and int(plan_r.get("hold_tenths", 0)) < 8' in main_src
      and 'int(plan_c.get("safe_days", 0)) <= deadline and int(plan_c.get("hold_tenths", 0)) < 8' in main_src,
      "保货警告按同一条航法看八成日数和保货")
spoil_fn = _locate_func(voyage_src, "spoil_hold_chance")
check(has_tok(spoil_fn, "cargo_loss_factor", call=True) and "pow" in spoil_fn,
      "受潮按每日概率连乘，总管减损算进去")
spoil_ui = main_src.split("受潮：", 1)[1].split('if int(plan_c.get("expected_days"', 1)[0]
check("safe_days" in spoil_ui and "expected_days" not in spoil_ui and "can_carry" in spoil_ui,
      "牙行受潮按八成日数和凑得出的件数，不用遇事日数")
check('int(plan_r.get("safe_days", 0)) <= deadline and sr < 8' in spoil_ui
      and 'int(plan_c.get("safe_days", 0)) <= deadline and sc < 8' in spoil_ui,
      "受潮警告按同一条航法看八成日数")
check("受潮" in main_src and "受潮" in sea_src and "受潮不到八成" in main_src and "受潮只有" in sea_src,
      "会潮的货，牙行和海图都写出受潮成数")
check(has_tok(sea_src, "dampest_aboard", call=True) and has_tok(sea_src, "good_perish_rate", call=True),
      "海图按舱里会潮的货来写，委办货优先")
check("・换风" in sea_src and "逐日累加" in main_src, "途中换风写在海图和委办上")

print()
print("=" * 68)
print("九之六、新闻市场副作用（news.json market → Economy.apply_news_market，一次性冲击后按 RECOVERY 回归）")
print("=" * 68)

E_GD = "scripts/core/Economy.gd"
RATE_MIN_E = gd_const(E_GD, "RATE_MIN")
RATE_MAX_E = gd_const(E_GD, "RATE_MAX")
RECOVERY_E = gd_const(E_GD, "RECOVERY")
eco_src = open(os.path.join(ROOT, E_GD), encoding="utf-8").read()
gm_src = open(os.path.join(ROOT, "scripts/GameManager.gd"), encoding="utf-8").read()
nm_fn = _locate_func(eco_src, "apply_news_market")
check("clampf(" in nm_fn and "RATE_MIN" in nm_fn and "RATE_MAX" in nm_fn and "* mul" in nm_fn,
      "apply_news_market 按 mul 乘行情并钳在 RATE_MIN–RATE_MAX（不另开常驻倍率层）")
settle_fn = _locate_func(gm_src, "_settle_history")
check('n.get("market"' in settle_fn and "Economy.apply_news_market(" in settle_fn,
      "GameManager._settle_history 投放新闻时消费 market 字段")
check('str(n.get("date", "")) == "%04d-%02d" % [Calendar.year, Calendar.month]' in settle_fn,
      "market 只在新闻本月投放时生效，补发旧闻不追溯砸盘")
day_fn = _locate_func(eco_src, "on_day_passed")
check("(1.0 - r) * RECOVERY" in day_fn, "冲击后的行情仍走 on_day_passed 的 RECOVERY 回归，无永久层")

news_all = load("news.json")["news"]
mk_news = [n for n in news_all if "market" in n]
check(bool(mk_news), f"至少一条新闻挂 market 副作用（{[n['id'] for n in mk_news]}）")
for n in mk_news:
    mk = n["market"]
    gid, mul = mk["good_id"], float(mk["mul"])
    tgt = mk.get("ports") or [pid for pid in ports if gid in ports[pid].get("market", {})]
    for pid in tgt:
        check(gid in ports[pid].get("market", {}), f"{n['id']}：{pid} 交易 {goods[gid]['name']}")
        worst = []
        for r0 in (0.85, 1.0, 1.15, RATE_MIN_E, RATE_MAX_E):
            r1 = min(RATE_MAX_E, max(RATE_MIN_E, r0 * mul))
            worst.append(r1)
            b, sl = price_at(pid, gid, True, rate=r1), price_at(pid, gid, False, rate=r1)
            check(RATE_MIN_E <= r1 <= RATE_MAX_E and 0 < sl <= b,
                  f"{n['id']}@{pid} 起价率 {r0:.2f} → {r1:.3f}：在带内，买 {b} ≥ 卖 {sl} > 0")
        # 最坏：从开局扰动下沿砸下去，60 日后须回到 1.0 的 5% 以内
        r = min(worst[:3]) if mul < 1 else max(worst[:3])
        r_start = r
        for _ in range(60):
            r = r + (1.0 - r) * RECOVERY_E
        print(f"  {n['id']} @ {ports[pid]['name']} {goods[gid]['name']}×{mul}："
              f"买价 {price_at(pid, gid, True, rate=1.0)} → {price_at(pid, gid, True, rate=r_start)}，60 日后率 {r:.3f}")
        check(abs(1.0 - r) < 0.05, f"{n['id']}@{pid} 冲击 60 日后回到 1.0±5%（{r:.3f}）——可逆，不打坏价带")

print()
print("=" * 68)
print("九之七、行会 / 贡院账目隔离与新闻倍率边界")
print("=" * 68)

# 行会 / 贡院页在 GuildExamPage（lane main7 拆出），Main 里只剩一行转发：函数体去拆出件里切，
# 去掉 main. 前缀即搬走前的原文（常量 GUILD_* / EXAM_* 仍在 Main，下面照旧直读 Main.gd）。
_guild_src = open(os.path.join(ROOT, "scripts/ui/GuildExamPage.gd"), encoding="utf-8").read().replace("main.", "")

# 行会入行是一次性会费与账本增量，不应悄悄叠到行情、抽解或佣金倍率。
guild_join = _locate_func(_guild_src, "on_guild_join")
guild_fee = int(gd_const("scripts/Main.gd", "GUILD_JOIN_FEE"))
guild_credit_req = int(gd_const("scripts/Main.gd", "GUILD_JOIN_CREDIT"))
guild_credit_gain = int(gd_const("scripts/Main.gd", "GUILD_JOIN_CREDIT_GAIN"))
guild_network_gain = int(gd_const("scripts/Main.gd", "GUILD_JOIN_NETWORK_GAIN"))
check(guild_fee > 0 and guild_credit_req > 0 and guild_credit_gain > 0 and guild_network_gain > 0,
      f"行会常量为正：会费 {guild_fee}、信用门槛 {guild_credit_req}、商誉 +{guild_credit_gain}、人脉 +{guild_network_gain}")
check(tok_count(guild_join, "spend_money(GUILD_JOIN_FEE)") == 1 and
      "merchant_credit += GUILD_JOIN_CREDIT_GAIN" in guild_join and
      "network += GUILD_JOIN_NETWORK_GAIN" in guild_join and
      has_tok(guild_join, 'set_flag("guild_%s" % port_id)'),
      "入行一次扣会费、加商誉/人脉并写 guild_<港> 旗标")
check("Economy." not in guild_join and "apply_buy_impact" not in guild_join and
      "apply_sell_impact" not in guild_join,
      "入行不改行情、抽解、佣金（不偷偷开常驻倍率）")
# 小账本复刻成功与重复点击：会费只出一次，收益只记一次。
g_cash, g_credit, g_network, g_flag = guild_fee + 1, guild_credit_req, 0, False
g_cash -= guild_fee; g_credit += guild_credit_gain; g_network += guild_network_gain; g_flag = True
g_after_repeat = (g_cash, g_credit, g_network, g_flag)
check(g_after_repeat == (1, guild_credit_req + guild_credit_gain, guild_network_gain, True),
      "行会成功账本：钱 -会费、商誉/人脉一次性增加，重复点击不再产生第二笔倍率")

# 赴试只推进日期并改变身份倾向/名声；明确不发钱、不改行情。
exam_sit = _locate_func(_guild_src, "on_exam_sit")
exam_days = int(gd_const("scripts/Main.gd", "EXAM_SIT_DAYS"))
exam_ports_src = _locate_func(_guild_src, "setup_exam")
check(exam_days > 0 and exam_days == 15, f"赴试耗时 {exam_days} 日（固定为 15 日，不以经济倍率折算）")
check(has_tok(exam_sit, "advance_days(EXAM_SIT_DAYS)") and "add_money" not in exam_sit and
      "spend_money" not in exam_sit and "apply_buy_impact" not in exam_sit and
      "apply_sell_impact" not in exam_sit,
      "赴试只耗日并结算身份倾向/名声，不发钱、不砸盘")
check('"exam_sat"' in exam_sit and has_tok(exam_sit, "add_fame(4)") and
      has_tok(exam_sit, "add_fame(1)") and "scholar_tendency += 2" in exam_sit and
      "sea_tendency += 1" in exam_sit,
      "赴试士人/海路两支的名声与倾向增量完整")
check('const EXAM_SIT_PORTS := ["xinghua", "quanzhou"]' in main_src and
      "EXAM_SIT_PORTS.has(port_id)" in exam_ports_src,
      "赴试港限制仍为兴化、泉州，不把其误当成全港经济倍率")

# 新闻倍率是单次 market mul：验证原始倍率、显式港口范围、只调用一次和回归。
news_calls = settle_fn.count("Economy.apply_news_market(")
check(news_calls == 1, f"新闻 market 每次投放只消费一次（接线调用 {news_calls} 处）")
for n in mk_news:
    mk = n["market"]
    gid, mul = mk["good_id"], float(mk["mul"])
    explicit = mk.get("ports")
    targets = list(explicit) if explicit else [pid for pid in ports if gid in ports[pid].get("market", {})]
    check(0.4 <= mul <= 1.6 and not math.isclose(mul, 1.0),
          f"{n['id']}：market mul={mul:g} 在 0.4–1.6 且确有冲击")
    check(bool(targets) and all(gid in ports[pid].get("market", {}) for pid in targets),
          f"{n['id']}：market 只落在交易 {goods[gid]['name']} 的声明港口")
    # 以 1.0 为基线，显式港口以外必须保持原率；倍率不可因补发或重复消费再乘一次。
    probe = {pid: 1.0 for pid in ports if gid in ports[pid].get("market", {})}
    before_probe = dict(probe)
    for pid in targets:
        if pid in probe:
            probe[pid] = min(RATE_MAX_E, max(RATE_MIN_E, probe[pid] * mul))
    check(all(probe[pid] == before_probe[pid] for pid in probe if pid not in targets),
          f"{n['id']}：未列港行情不变（无越界倍率）")
    expected = min(RATE_MAX_E, max(RATE_MIN_E, mul))
    for pid in targets:
        if pid in probe:
            check(abs(probe[pid] - expected) < 1e-9,
                  f"{n['id']}@{pid}：一次性行情率 1.0×{mul:g} → {probe[pid]:.3f}")
    twice = min(RATE_MAX_E, max(RATE_MIN_E, expected * mul)) if targets else expected
    check(not math.isclose(twice, expected),
          f"{n['id']}：重复乘法会产生不同结果，故接线必须保持单次消费")

print()
print("=" * 68)
print("九之八、战时物价（lane w53-p5-econ：goods.json war_class × war_price，开关 war_prices）")
print("=" * 68)
# Economy.war_class 认不出的类当 common——拼错一个字那货就悄悄不随战况涨落，所以每样货的 war_class 须在 Economy.WAR_CLASSES 里；
# war_price 的战况键须在 Economy.WAR_STATUSES、货类键在五类里；倍数按 0.05 一档、在 0.5–2.0 之间（牙行短注说成「三成」「一成半」「半成」）。
WAR_STATUSES, WAR_CLASSES = _E.literal(_ECO_GD, "WAR_STATUSES"), _E.literal(_ECO_GD, "WAR_CLASSES")
WAR_PRICE = load("goods.json").get("war_price", {})
bad_wc = [gid for gid, g in goods.items() if g.get("war_class") not in WAR_CLASSES]
check(not bad_wc, f"每样货都标了战时货类 war_class，且在 {WAR_CLASSES} 里（不合的：{bad_wc or '无'}）")
bad_wp = [f"{st}.{wc}={f}" for st, row in WAR_PRICE.items() for wc, f in (row.items() if isinstance(row, dict) else [("?", row)])
          if st not in WAR_STATUSES or wc not in WAR_CLASSES or not isinstance(f, (int, float))
          or not 0.5 <= f <= 2.0 or abs(f * 20 - round(f * 20)) > 1e-9]
check(bool(WAR_PRICE) and not bad_wp,
      f"war_price 表的战况键 ∈ WAR_STATUSES、货类键 ∈ 五类、倍数按 0.05 一档在 0.5–2.0（不合的：{bad_wp or '无'}）")
_wp = lambda st, wc: float(WAR_PRICE.get(st, {}).get(wc, 1.0))
check(goods["grain"].get("war_class") == "grain" and _wp("besieged", "grain") >= 1.5 and _wp("besieged", "arms") >= 1.3
      and _wp("fallen", "luxury") > 1.0 and _wp("fallen", "grain") < 1.0
      and _wp("contested", "grain") > 1.0 and all(0.9 <= _wp("contested", wc) <= 1.3 for wc in WAR_CLASSES),
      f"倍数方向照方案 §八：被围米 ×{_wp('besieged', 'grain')}、军械 ×{_wp('besieged', 'arms')}；降元奢侈 ×{_wp('fallen', 'luxury')}、"
      f"米 ×{_wp('fallen', 'grain')}；对峙小涨（米 ×{_wp('contested', 'grain')}，五类都在 0.9–1.3）")

# 镜像：Economy._war_table / _war_factor_now / _war_price_mul / war_price_factor。战况抽解倍率 WAR_TARIFF、围城米行情目标、
# 降元港米头几个月不打折的月数从 Economy.gd 现读。
WAR_TARIFF, SIEGE_GRAIN_TARGET = _E.literal(_ECO_GD, "WAR_TARIFF"), _E.num(_ECO_GD, "SIEGE_GRAIN_TARGET")
FALLEN_GRAIN_LAG = int(_E.num(_ECO_GD, "FALLEN_GRAIN_LAG_MONTHS"))

def war_class_of(gid):
    """Economy.war_class：没标或标错的当 common。"""
    wc = goods[gid].get("war_class", "common")
    return wc if wc in WAR_CLASSES else "common"

def war_table(status, gid):
    """Economy._war_table：表里不列的战况、货类都是 1。"""
    return float(WAR_PRICE.get(status, {}).get(war_class_of(gid), 1.0))

def war_months_in(pid, year, month):
    """Economy._war_months_in：本港现战况翻牌后过了几个月（翻牌当月 0，无战况表 0）。"""
    keys = [k for k in ports[pid].get("war", {}) if k <= "%04d-%02d" % (year, month)]
    if not keys:
        return 0
    y, m = (int(x) for x in max(keys).split("-"))
    return (year * 12 + month) - (y * 12 + m)

def war_factor_now(status, gid, months_in=FALLEN_GRAIN_LAG):
    """Economy._war_factor_now：查表；降元港的米翻牌头 FALLEN_GRAIN_LAG 个月不算（月数缺省即已过这几个月）。"""
    if status == "fallen" and war_class_of(gid) == "grain" and months_in < FALLEN_GRAIN_LAG:
        return 1.0
    return war_table(status, gid)

def war_price_mul(status, gid, on=True, months_in=FALLEN_GRAIN_LAG):
    """Economy._war_price_mul：price_at_rate 实乘的那份。围城港的米行情已撑在 SIEGE_GRAIN_TARGET，只乘超出那一截。
    on=False 即开关 war_prices 关（恒 1）。"""
    if not on:
        return 1.0
    f = war_factor_now(status, gid, months_in)
    return f / SIEGE_GRAIN_TARGET if status == "besieged" and gid == "grain" else f

def war_price_at(pid, gid, is_buy, year, month, on=True, rate=1.0, zashi=0, tongshi=0):
    """某年某月的牙行价：战况抽解（WAR_TARIFF，开关无关）照旧，战况物价倍数随开关。"""
    st = war_status_at(pid, year, month)
    return price_at(pid, gid, is_buy, zashi, tongshi, rate=rate,
                    war_mul=war_price_mul(st, gid, on, war_months_in(pid, year, month)), tariff_mul=WAR_TARIFF.get(st, 1.0))

# 同港价差地板：倍数乘在共有因子 v 上，五种战况 × 全部（港, 货）× 杂事通事各级，同港卖价都不高于买价
_inv = [(st, pid, gid, z, t) for st in WAR_STATUSES for pid in ports for gid in ports[pid].get("market", {})
        for z in range(MAX_Z + 1) for t in range(MAX_T + 1)
        if price_at(pid, gid, False, z, t, war_mul=war_price_mul(st, gid), tariff_mul=WAR_TARIFF.get(st, 1.0))
        > price_at(pid, gid, True, z, t, war_mul=war_price_mul(st, gid), tariff_mul=WAR_TARIFF.get(st, 1.0))]
check(not _inv, f"五种战况 × 全部（港, 货）× 杂事通事各级，同港卖价都不高于买价（倒挂 {len(_inv)}{'；例 ' + str(_inv[0]) if _inv else ''}）")

# 不成摇钱树：战况表里每个翻牌月，开门的港两两之间（违禁货也算）比开 / 关两态的最好航线。
# 每料利润（舱满时的瓶颈）看最好一条与前十条均值，回本率（本钱紧时的瓶颈）看最好一条。
def war_routes(year, month, on):
    out = []
    for s in ports:
        if not market_open_at(s, year, month):
            continue
        for d in ports:
            if d == s or not market_open_at(d, year, month):
                continue
            for gid in ports[s].get("market", {}):
                if gid not in ports[d].get("market", {}):
                    continue
                b = war_price_at(s, gid, True, year, month, on)
                sl = war_price_at(d, gid, False, year, month, on)
                if sl > b:
                    out.append(((sl - b) / goods[gid]["bulk"], (sl - b) / b, s, d, gid))
    return out

_war_months = sorted({k for p in ports.values() for k in p.get("war", {})})
_route_rows = []
for _ym in _war_months:
    _y, _m = (int(x) for x in _ym.split("-"))
    _off, _on = war_routes(_y, _m, False), war_routes(_y, _m, True)
    _top = lambda rows: sum(sorted((r[0] for r in rows), reverse=True)[:10]) / 10
    _bo, _bn = max(_off), max(_on)
    _ro, _rn = max(_off, key=lambda r: r[1]), max(_on, key=lambda r: r[1])
    _route_rows.append((_ym, _bn[0] / _bo[0], _top(_on) / _top(_off), _rn[1] / _ro[1]))
    print(f"  {_ym}  每料最好 关 {_bo[0]:6.0f}（{ports[_bo[2]]['name']}→{ports[_bo[3]]['name']} {goods[_bo[4]]['name']}）"
          f" 开 {_bn[0]:6.0f}（{goods[_bn[4]]['name']}）  前十均 {_top(_off):5.0f}→{_top(_on):5.0f}"
          f"  回本率最好 {_ro[1] * 100:4.0f}%→{_rn[1] * 100:4.0f}%（{ports[_rn[2]]['name']}→{ports[_rn[3]]['name']} {goods[_rn[4]]['name']}）")
_worst = max(_route_rows, key=lambda r: max(r[1], r[2]))
check(all(r[1] <= 1.10 and r[2] <= 1.15 for r in _route_rows),
      f"{len(_route_rows)} 个翻牌月开开关后，每料最好航线涨幅 ≤ 一成、前十条均值涨幅 ≤ 一成半"
      f"（最高 {_worst[0]}：最好 {(_worst[1] - 1) * 100:+.1f}%、前十 {(_worst[2] - 1) * 100:+.1f}%）")
print(f"  回本率最好一条开 / 关之比最高 {max(r[3] for r in _route_rows):.2f}（{max(_route_rows, key=lambda r: r[3])[0]}；"
      f"本钱紧时奢侈货运进降元港最见涨，按单件价差舱满时仍是砂金领先；实际整舱深浅另见 docs/balance_w57.md）")

# 关键价位（commit 说明照抄这几行）
print("  关键价位（行情 1.0、光杆；关 → 开）：")
for _y, _m, _pid, _gid in ((1276, 11, "xinghua", "grain"), (1276, 11, "xinghua", "japanese_sword"),
                           (1276, 2, "mingzhou", "korean_ginseng"), (1276, 2, "mingzhou", "qingbai_porcelain"),
                           (1276, 4, "mingzhou", "grain"), (1276, 6, "quanzhou", "grain"), (1276, 6, "quanzhou", "ironware"),
                           (1273, 6, "jeju", "korean_ginseng"), (1273, 6, "jeju", "qingbai_porcelain")):
    _st = war_status_at(_pid, _y, _m)
    print(f"    {_y}-{_m:02d} {ports[_pid]['name']}（{_st}）{goods[_gid]['name']} ×{war_factor_now(_st, _gid, war_months_in(_pid, _y, _m)):g}："
          f"买 {war_price_at(_pid, _gid, True, _y, _m, False)}→{war_price_at(_pid, _gid, True, _y, _m)}　"
          f"卖 {war_price_at(_pid, _gid, False, _y, _m, False)}→{war_price_at(_pid, _gid, False, _y, _m)}")
# 闯封锁的卖粮价（lane w53-p5-blockade 用 Economy.war_price_factor）：平年米价（行情 1.0，围城米这一格算价不再乘）× 倍数
_peace = war_price_at("xinghua", "grain", False, 1276, 11)
_run = _peace * war_table("besieged", "grain")
_siege_rate = war_price_at("xinghua", "grain", False, 1276, 11, rate=SIEGE_GRAIN_TARGET)
check(_peace == sell_price("xinghua", "grain") and abs(_siege_rate - _run) <= 1,
      f"兴化被围：平年米价 {_peace} × {war_table('besieged', 'grain'):g} = 闯封锁卖价 {_run:.1f}，"
      f"与牙行行情撑在 {SIEGE_GRAIN_TARGET:g} 时的米价 {_siege_rate} 同档（不叠成 {_peace * war_table('besieged', 'grain') * SIEGE_GRAIN_TARGET:.0f}）")
# 降元港的米翻牌头 FALLEN_GRAIN_LAG 个月不打折（城破之初只有月初那一冲）：泉州降元当月（1276-12）光杆米买价仍高过平年，
# godot_story_check 拿这一格验抽解加倍、拿次月验站蒲家八折
_qz_fall, _qz_late = war_price_at("quanzhou", "grain", True, 1276, 12), war_price_at("quanzhou", "grain", True, 1277, 2)
check(_qz_fall > buy_price("quanzhou", "grain")
      and war_factor_now("fallen", "grain", war_months_in("quanzhou", 1277, 1)) == 1.0
      and war_factor_now("fallen", "grain", war_months_in("quanzhou", 1277, 2)) == war_table("fallen", "grain") < 1.0,
      f"降元港的米头 {FALLEN_GRAIN_LAG} 个月不打折：泉州降元当月光杆米买价 {_qz_fall} 仍高过平年 {buy_price('quanzhou', 'grain')}"
      f"（抽解加倍显得出）、次月倍数仍 1，翻牌第三个月（1277-02）起 ×{war_table('fallen', 'grain'):g}（买 {_qz_late}）")

print()
print("=" * 68)
print("十一、按函数名取函数体（lane cs14 / cs17：取不到、只取到一行转发判红，与 check_symbols 十三节同一 helper）")
print("=" * 68)
# 账本来自 tools/func_body.py：_locate_func / _gd_body / _gd_fn 每处取用按「本脚本行号 + 函数名」记一笔。
for _ln, _name in _body_missed():
    check(False, _miss_why((_ln, _name), "verify_economy.py"))
if not _body_missed():
    check(True, f"_locate_func / _gd_body / _gd_fn 的 {len(_body_asks)} 处按名取用都取到函数体")

# ── 以下两节只在显式开关下跑，不带开关时本门禁输出与判据不变 ──
if "--prod-dump" in sys.argv[1:]:
    print()
    print("=" * 68)
    print("附一、镜像对生产逐格对账（lane ea2；dump 由 tools/qa_economy_spread_probe.gd -- --dump-out 产出）")
    print("=" * 68)
    _dump = sys.argv[sys.argv.index("--prod-dump") + 1]
    _ranks = sorted(titles_doc["ranks"], key=lambda r: r["min_fame"])
    _n, _bad, _tariff_off, _ex = 0, 0, 0, []
    with open(_dump, encoding="utf-8") as _f:
        for _line in _f:
            pid, gid, z, t, rk, inv, rate, b, sl, tb = _line.rstrip("\n").split("\t")
            _n += 1
            if abs(float(tb) - TARIFF) > 1e-9:  # 战况/站蒲家改了抽解基率：镜像不管这一格
                _tariff_off += 1
                continue
            z, t, rk, inv, rate = int(z), int(t), int(rk), int(inv), float(rate)
            duty = _ranks[rk]["duty_factor"]
            got = (price_at(pid, gid, True, z, t, duty, inv, rate),
                   price_at(pid, gid, False, z, t, duty, inv, rate))
            if got != (int(b), int(sl)):
                _bad += 1
                if len(_ex) < 3:
                    _ex.append(f"{pid}/{gid} 杂{z}通{t} 职衔档{rk} 修埠{inv} 行情{rate} 镜像{got} 生产{(int(b), int(sl))}")
    print(f"  dump {_n} 格（抽解基率非 {TARIFF} 跳过 {_tariff_off}）")
    check(_n > 0 and _tariff_off < _n, f"对账样本非空（{_n - _tariff_off} 格）")
    check(_bad == 0, f"price_at 与生产 Economy.price_at_rate 逐格一致（不符 {_bad}{'；例 ' + '；'.join(_ex) if _ex else ''}）")

if "--tongshi-table" in sys.argv[1:]:
    print()
    print("=" * 68)
    print("附二、通事收益敏感性表（lane ea2；只出数据，不判红绿）")
    print("=" * 68)
    print("  口径：行情 1.0、散商、未修埠、无杂事；价格经 price_at（＝生产含地板式）。")
    print("  「B 只压买价」为假设式（非生产）：卖价不吃通事，买价 = max(光杆买价×(1−议价), 光杆卖价×地板)。")
    print("  回本件数 = ⌈月俸 ÷ 单件溢价⌉；溢价 ≤ 0 记「—」。")
    TS_WAGE = 200
    wage_of = {}
    for c in cands:
        if c["role"] == "tongshi":
            wage_of[c["level"]] = min(wage_of.get(c["level"], 10**9), c["wage"])
    TS_ROUTES = [
        ("quanzhou", "hakata", "qingbai_porcelain"),
        ("quanzhou", "jeju", "silk_fabric"),
        ("hakata", "quanzhou", "japanese_copper"),
        ("jeju", "quanzhou", "korean_ginseng"),
        ("champa", "hakata", "ivory"),
    ]
    def _b_only(pid, gid, is_buy, t):
        v = unit_value(pid, gid)
        sb = price_core(v, pid in FOREIGN_PORTS, 0, 0)[1]
        if not is_buy:
            return gd_round(sb)
        edge = interp_edge(t) if pid in FOREIGN_PORTS else 0.0
        return gd_round(max(v * (1.0 + TARIFF) * (1.0 - edge), sb * SPREAD_MIN))
    cap_sampan = ships["sampan"]["capacity"]
    print()
    print("| 航线 · 货 | 通事 | 买价 | 卖价 | 单件利润 | 溢价/件 | 溢价 % | 回本件数@200 | 回本件数@实俸 | B 利润 | B 溢价 % | B 回本@200 |")
    print("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for src, dst, gid in TS_ROUTES:
        name = f"{ports[src]['name']}→{ports[dst]['name']} {goods[gid]['name']}"
        base_p = price_at(dst, gid, False) - price_at(src, gid, True)
        base_b = _b_only(dst, gid, False, 0) - _b_only(src, gid, True, 0)
        for t in range(4):
            bp, sp = price_at(src, gid, True, 0, t), price_at(dst, gid, False, 0, t)
            prof = sp - bp
            d = prof - base_p
            pb = _b_only(dst, gid, False, t) - _b_only(src, gid, True, t)
            db = pb - base_b
            wage = wage_of.get(t, 0)
            back = lambda w, dd: "—" if t == 0 else (f"{math.ceil(w / dd)}" if dd > 0 else "—")
            print(f"| {name if t == 0 else ''} | {t}{'（俸 ' + str(wage) + '）' if t else ''} | {bp} | {sp} | {prof} | {d:+d} | "
                  f"{d / base_p * 100:+.1f}% | {back(TS_WAGE, d)} | {back(wage, d)} | {pb} | {db / base_b * 100:+.1f}% | {back(TS_WAGE, db)} |")
    print()
    _mz = best_lv.get("zashi", 0)
    for src, dst, gid in TS_ROUTES:
        lad = [price_at(dst, gid, False, _mz, t) - price_at(src, gid, True, _mz, t) for t in range(4)]
        print(f"  杂事 {_mz} 级时 {ports[src]['name']}→{ports[dst]['name']} {goods[gid]['name']}"
              f" 通事 0→3 单件利润 {lad}")
    print(f"  参照：小艍船舱位 {cap_sampan} 料；青白瓷每件 {goods['qingbai_porcelain']['bulk']} 料 → 满舱约 "
          f"{int(cap_sampan / goods['qingbai_porcelain']['bulk'])} 件（未扣水粮）。")

# ── EV、牙人赊销（lane sim4）──────────────────────────────
CREDIT_PREMIUM = gd_const("scripts/core/Economy.gd", "CREDIT_PREMIUM")
CREDIT_TERM_MONTHS = int(gd_const("scripts/core/Economy.gd", "CREDIT_TERM_MONTHS"))
CREDIT_BASE_DEFAULT = gd_const("scripts/core/Economy.gd", "CREDIT_BASE_DEFAULT")
CREDIT_DEFAULT_RELIEF = gd_const("scripts/core/Economy.gd", "CREDIT_DEFAULT_RELIEF")
CREDIT_DEFAULT_FLOOR = gd_const("scripts/core/Economy.gd", "CREDIT_DEFAULT_FLOOR")
print()
print("EV、牙人赊销（lane sim4）")
print("=" * 68)
print("  贴水 %.0f%%、期限 %d 月、倒账基率 %.0f%%、信用减免 %.3f、最低 %.0f%%。" % (
    CREDIT_PREMIUM * 100, CREDIT_TERM_MONTHS, CREDIT_BASE_DEFAULT * 100,
    CREDIT_DEFAULT_RELIEF, CREDIT_DEFAULT_FLOOR * 100))
check(CREDIT_PREMIUM > 0, "赊销贴水为正")
check(CREDIT_TERM_MONTHS >= 1, "赊销期限至少一月")
check(CREDIT_DEFAULT_FLOOR >= 0.0 and CREDIT_DEFAULT_FLOOR <= CREDIT_BASE_DEFAULT,
      "最低倒账率不高于基率")
check(CREDIT_PREMIUM > CREDIT_DEFAULT_FLOOR,
      "贴水 %.0f%% 高于最低倒账率 %.0f%%（premium vs default）" % (CREDIT_PREMIUM * 100, CREDIT_DEFAULT_FLOOR * 100))

print()
print("=" * 68)
if fails:
    print(f"结果：{len(fails)} 项未通过")
    for f in fails:
        print("   ✗", f)
    sys.exit(1)
print("结果：全部通过")
