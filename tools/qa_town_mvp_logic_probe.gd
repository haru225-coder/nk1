extends SceneTree
## M1 泉州鸟瞰坊市 MVP 纯逻辑无头探针。
## 覆盖：T1 BFS 路网与折点、T2 特殊坊市轮开与战时戒严、T3 四层 NPC 调度与防重、T4 time_slot 兼容。

const TownRoadGraphScript := preload("res://scripts/town/TownRoadGraph.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")

var _passes := 0
var _fails := 0
var _ran_suites := PackedStringArray()
var _run_done := false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		printerr("FAIL: " + label)


func _read_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(txt)
	return data if data is Dictionary else {}


func _find_npc_landmarks(resolved: Dictionary, npc_id: String) -> Array:
	var hits: Array = []
	for lm_id in resolved.keys():
		var arr: Variant = resolved[lm_id]
		if arr is Array:
			for rec in arr:
				if rec is Dictionary and str(rec.get("npc_id", "")) == npc_id:
					hits.append(rec)
	return hits


func _landmark_map(map_data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for lm in map_data.get("landmarks", []):
		if lm is Dictionary:
			out[str(lm["id"])] = lm
	return out


func _has_point_near(poly: PackedVector2Array, target: Vector2, eps: float = 0.001) -> bool:
	for p in poly:
		if p.distance_to(target) <= eps:
			return true
	return false


func _is_reversed_poly(a: PackedVector2Array, b: PackedVector2Array, eps: float = 0.001) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if a[i].distance_to(b[b.size() - 1 - i]) > eps:
			return false
	return true


func _no_adjacent_dups(poly: PackedVector2Array, eps: float = 0.0001) -> bool:
	for i in range(poly.size() - 1):
		if poly[i].distance_to(poly[i + 1]) < eps:
			return false
	return true


func _lm_pos(map_data: Dictionary, lid: String) -> Vector2:
	for lm in map_data.get("landmarks", []):
		if lm is Dictionary and str(lm.get("id", "")) == lid:
			var p: Variant = lm.get("pos", [0.0, 0.0])
			if p is Array and p.size() >= 2:
				return Vector2(float(p[0]), float(p[1]))
	return Vector2.ZERO


func _test_t1_road_graph(map_data: Dictionary) -> void:
	var g = TownRoadGraphScript.build(map_data)
	_check(g.node_ids().size() == 12, "T1 节点数应为 12")
	_check(g.is_graph_connected(), "T1 泉州路网应单连通")

	var p_dock := _lm_pos(map_data, "houzhu_dock")
	var p_kiln := _lm_pos(map_data, "cizao_kiln")
	var p_ly := _lm_pos(map_data, "luoyang_jiuri")

	var same_nodes: PackedStringArray = g.find_node_path("houzhu_dock", "houzhu_dock")
	var same_poly: PackedVector2Array = g.find_polyline("houzhu_dock", "houzhu_dock")
	_check(same_nodes.size() == 1 and same_nodes[0] == "houzhu_dock", "T1 同点节点路径")
	_check(same_poly.size() == 1 and same_poly[0].distance_to(p_dock) < 0.001, "T1 同点单点折线")

	var hop_wps: PackedVector2Array = g.edge_waypoints("houzhu_dock", "shunji_shrine")
	var hop_fwd: PackedVector2Array = g.find_polyline("houzhu_dock", "shunji_shrine")
	var hop_rev: PackedVector2Array = g.find_polyline("shunji_shrine", "houzhu_dock")
	var hop_has_wps := true
	for wp in hop_wps:
		if not _has_point_near(hop_fwd, wp):
			hop_has_wps = false
	_check(hop_fwd.size() == 2 + hop_wps.size() and hop_has_wps, "T1 单跳正向含折点")
	_check(_is_reversed_poly(hop_fwd, hop_rev), "T1 单跳正反折线严格互逆")

	var uniq_fwd: PackedStringArray = g.find_node_path("cizao_kiln", "kaiyuan_temple")
	var uniq_rev: PackedStringArray = g.find_node_path("kaiyuan_temple", "cizao_kiln")
	var uniq_poly_fwd: PackedVector2Array = g.find_polyline("cizao_kiln", "kaiyuan_temple")
	var uniq_poly_rev: PackedVector2Array = g.find_polyline("kaiyuan_temple", "cizao_kiln")
	_check(uniq_fwd.size() == 4 and uniq_rev.size() == 4, "T1 唯一 3 跳路径长度")
	var uniq_has_wps := true
	for i in range(uniq_fwd.size() - 1):
		for wp in g.edge_waypoints(uniq_fwd[i], uniq_fwd[i + 1]):
			if not _has_point_near(uniq_poly_fwd, wp):
				uniq_has_wps = false
	_check(uniq_has_wps and uniq_poly_fwd[0].distance_to(p_kiln) < 0.001 and uniq_poly_fwd[uniq_poly_fwd.size() - 1].distance_to(_lm_pos(map_data, "kaiyuan_temple")) < 0.001, "T1 3 跳折线含沿途折点")
	_check(_is_reversed_poly(uniq_poly_fwd, uniq_poly_rev), "T1 3 跳正反折线严格倒序互逆")
	_check(_no_adjacent_dups(uniq_poly_fwd), "T1 折线无相邻重复点")

	var long_fwd: PackedStringArray = g.find_node_path("cizao_kiln", "luoyang_jiuri")
	var long_rev: PackedStringArray = g.find_node_path("luoyang_jiuri", "cizao_kiln")
	var long_poly_fwd: PackedVector2Array = g.find_polyline("cizao_kiln", "luoyang_jiuri")
	var long_poly_rev: PackedVector2Array = g.find_polyline("luoyang_jiuri", "cizao_kiln")
	_check(long_fwd.size() == 6 and long_rev.size() == 6, "T1 跨城 5 跳最短节点数=6")
	_check(long_poly_fwd.size() >= 8 and _no_adjacent_dups(long_poly_fwd), "T1 跨城折线含多折点且无重复")
	var long_has_wps := true
	for i in range(long_fwd.size() - 1):
		for wp in g.edge_waypoints(long_fwd[i], long_fwd[i + 1]):
			if not _has_point_near(long_poly_fwd, wp):
				long_has_wps = false
	_check(long_has_wps, "T1 跨城折线含沿途各边折点")
	_check(_no_adjacent_dups(long_poly_rev) and long_poly_rev[0].distance_to(p_ly) < 0.001, "T1 跨城逆向折线起点正确")

	# 反向检验每条边的 waypoints 均严格出现在相邻两地标之间。
	for i in range(long_rev.size() - 1):
		var wps: PackedVector2Array = g.edge_waypoints(long_rev[i], long_rev[i + 1])
		for wp in wps:
			_check(_has_point_near(long_poly_rev, wp), "T1 逆向路径含边折点 %s->%s" % [long_rev[i], long_rev[i + 1]])

	var broken_map := map_data.duplicate(true)
	var kept_roads: Array = []
	for e in broken_map.get("roads", []):
		if str(e.get("from", "")) != "cizao_kiln" and str(e.get("to", "")) != "cizao_kiln":
			kept_roads.append(e)
	broken_map["roads"] = kept_roads
	var bg = TownRoadGraphScript.build(broken_map)
	_check(not bg.is_graph_connected(), "T1 断图检测 is_graph_connected=false")
	_check(bg.find_node_path("cizao_kiln", "houzhu_dock").is_empty(), "T1 断图节点路径为空")
	var fb: PackedVector2Array = bg.find_polyline("cizao_kiln", "houzhu_dock")
	_check(fb.size() == 2 and fb[0].distance_to(p_kiln) < 0.001 and fb[1].distance_to(p_dock) < 0.001, "T1 断图折线安全降级为两点直线")
	_ran_suites.append("T1")


func _test_t2_special_open(lms: Dictionary) -> void:
	var r1 := TownNpcSchedulerScript.eval_special_open(lms["kaiyuan_temple"], {"month": 2, "day": 1, "war_status": "peace"})
	var r2 := TownNpcSchedulerScript.eval_special_open(lms["shunji_shrine"], {"month": 2, "day": 15, "war_status": "peace"})
	var r3 := TownNpcSchedulerScript.eval_special_open(lms["kaiyuan_temple"], {"month": 2, "day": 2, "war_status": "peace"})
	_check(bool(r1["open"]) and bool(r2["open"]), "T2 初一十五庙市开放")
	_check(not bool(r3["open"]) and str(r3["stamp"]) == "未逢市期", "T2 非初一十五庙市盖未逢市期")

	var f1 := TownNpcSchedulerScript.eval_special_open(lms["fanfang_quarter"], {"month": 2, "day": 3, "war_status": "peace"})
	var f2 := TownNpcSchedulerScript.eval_special_open(lms["fanfang_quarter"], {"month": 6, "day": 4, "war_status": "peace"})
	var f3 := TownNpcSchedulerScript.eval_special_open(lms["fanfang_quarter"], {"month": 2, "day": 4, "war_status": "peace"})
	_check(bool(f1["open"]) and bool(f2["open"]), "T2 蕃坊逢三八或西南风季开放")
	_check(not bool(f3["open"]) and str(f3["stamp"]) == "未逢集期", "T2 蕃坊平日盖未逢集期")

	var k1 := TownNpcSchedulerScript.eval_special_open(lms["cizao_kiln"], {"month": 2, "day": 5, "war_status": "peace"})
	var k2 := TownNpcSchedulerScript.eval_special_open(lms["cizao_kiln"], {"month": 2, "day": 10, "war_status": "peace"})
	var k3 := TownNpcSchedulerScript.eval_special_open(lms["cizao_kiln"], {"month": 2, "day": 6, "war_status": "peace"})
	_check(bool(k1["open"]) and bool(k2["open"]), "T2 磁灶窑逢五十开窑")
	_check(not bool(k3["open"]) and str(k3["stamp"]) == "待开窑", "T2 磁灶窑平日盖待开窑")

	var j1 := TownNpcSchedulerScript.eval_special_open(lms["luoyang_jiuri"], {"month": 4, "day": 3, "war_status": "peace"})
	var j2 := TownNpcSchedulerScript.eval_special_open(lms["luoyang_jiuri"], {"month": 10, "day": 3, "war_status": "peace"})
	var j3 := TownNpcSchedulerScript.eval_special_open(lms["luoyang_jiuri"], {"month": 7, "day": 3, "war_status": "peace"})
	_check(bool(j1["open"]) and bool(j2["open"]), "T2 九日山四月十月祈风开放")
	_check(not bool(j3["open"]) and str(j3["stamp"]) == "非祈风季", "T2 九日山七月盖非祈风季")

	var s1 := TownNpcSchedulerScript.eval_special_open(lms["fanfang_quarter"], {"month": 2, "day": 3, "war_status": "besieged"})
	var s2 := TownNpcSchedulerScript.eval_special_open(lms["kaiyuan_temple"], {"month": 2, "day": 1, "war_status": "besieged"})
	_check(not bool(s1["open"]) and bool(s1["siege_closed"]) and str(s1["stamp"]) == "战时戒严", "T2 围城关闭非必要商市")
	_check(bool(s2["open"]) and not bool(s2["siege_closed"]), "T2 围城保留 open_when_siege=true 庙市")
	_ran_suites.append("T2")


func _test_t3_scheduler() -> void:
	var catalog := TownNpcSchedulerScript.load_catalog()
	var qz_pool: Dictionary = {}
	var comps: Dictionary = catalog.get("companions", {})
	for cid in comps.keys():
		var rec: Dictionary = comps[cid]
		var duty: Variant = rec.get("duty", {})
		if duty is Dictionary and str(duty.get("home_port", "")) == "quanzhou":
			qz_pool[str(cid)] = true

	var c_war := {"year": 1266, "month": 3, "day": 15, "monsoon": "calm", "war_status": "contested"}
	var r_war := TownNpcSchedulerScript.resolve_all("quanzhou", c_war)
	_check(TownNpcSchedulerScript.find_duplicates(r_war).is_empty(), "T3 战时上下文零重复")
	var pu_w := _find_npc_landmarks(r_war, "pu_shougeng")
	_check(pu_w.size() == 1 and str(pu_w[0]["landmark"]) == "shibo_office", "T3 蒲寿庚战时坐镇市舶司")

	var c_15 := {"year": 1266, "month": 3, "day": 15, "monsoon": "calm", "war_status": "peace"}
	var r_15 := TownNpcSchedulerScript.resolve_all("quanzhou", c_15)
	_check(TownNpcSchedulerScript.find_duplicates(r_15).is_empty(), "T3 初十五上下文零重复")
	var pu_15 := _find_npc_landmarks(r_15, "pu_shougeng")
	_check(pu_15.size() == 1 and str(pu_15[0]["landmark"]) == "fanfang_quarter", "T3 蒲寿庚十五赴蕃坊")

	var c_def := {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace"}
	var r_def := TownNpcSchedulerScript.resolve_all("quanzhou", c_def)
	_check(TownNpcSchedulerScript.find_duplicates(r_def).is_empty(), "T3 默认上下文零重复")
	var pu_def := _find_npc_landmarks(r_def, "pu_shougeng")
	_check(pu_def.size() == 1 and str(pu_def[0]["landmark"]) == "shibo_office", "T3 蒲寿庚默认市舶司")
	var lin_even := _find_npc_landmarks(r_def, "merchant_lin")
	_check(lin_even.size() == 1 and str(lin_even[0]["landmark"]) == "jubao_market", "T3 林阿舶偶日赴聚宝街")

	var c_ne := {"year": 1266, "month": 11, "day": 3, "monsoon": "ne", "war_status": "peace"}
	var r_ne := TownNpcSchedulerScript.resolve_all("quanzhou", c_ne)
	var lin_ne := _find_npc_landmarks(r_ne, "merchant_lin")
	_check(lin_ne.size() == 1 and str(lin_ne[0]["landmark"]) == "houzhu_dock", "T3 林阿舶季风驻后渚码头")

	var c_odd := {"year": 1266, "month": 3, "day": 3, "monsoon": "calm", "war_status": "peace"}
	var r_odd := TownNpcSchedulerScript.resolve_all("quanzhou", c_odd)
	var lin_odd := _find_npc_landmarks(r_odd, "merchant_lin")
	_check(lin_odd.size() == 1 and str(lin_odd[0]["landmark"]) == "citong_lane", "T3 林阿舶默认驻刺桐巷")

	# P0 生死门禁
	var r_1275 := TownNpcSchedulerScript.resolve_all("quanzhou", {"year": 1275, "month": 1, "day": 3, "monsoon": "calm", "war_status": "peace"})
	_check(_find_npc_landmarks(r_1275, "merchant_lin").is_empty(), "T3 林阿舶 1275 年卒后退场")
	var r_127701 := TownNpcSchedulerScript.resolve_all("quanzhou", {"year": 1277, "month": 1, "day": 3, "monsoon": "calm", "war_status": "peace"})
	var r_127702 := TownNpcSchedulerScript.resolve_all("quanzhou", {"year": 1277, "month": 2, "day": 3, "monsoon": "calm", "war_status": "peace"})
	_check(_find_npc_landmarks(r_127701, "lin_hua").size() == 1, "T3 林华 1277-01 仍在场")
	_check(_find_npc_landmarks(r_127702, "lin_hua").is_empty(), "T3 林华 1277-02 起退场")

	# 在船伙伴防冲突
	var c_onboard := {
		"year": 1266,
		"month": 3,
		"day": 3,
		"monsoon": "calm",
		"war_status": "peace",
		"active_companion_ids": ["lin_hua", "pu_shougeng"],
	}
	var r_onboard := TownNpcSchedulerScript.resolve_all("quanzhou", c_onboard)
	_check(TownNpcSchedulerScript.find_duplicates(r_onboard).is_empty(), "T3 在船伙伴上下文全局零重复")
	var lh_ob := _find_npc_landmarks(r_onboard, "lin_hua")
	var ps_ob := _find_npc_landmarks(r_onboard, "pu_shougeng")
	_check(lh_ob.size() == 1 and str(lh_ob[0]["landmark"]) == "houzhu_dock" and str(lh_ob[0]["layer"]) == "onboard", "T3 在船林华仅现身于后渚码头")
	_check(ps_ob.size() == 1 and str(ps_ob[0]["landmark"]) == "houzhu_dock" and str(ps_ob[0]["layer"]) == "onboard", "T3 在船蒲寿庚仅现身于后渚码头")

	# P1 剧情钉位高于在船与日常且防重
	var c_pin := {
		"year": 1266,
		"month": 3,
		"day": 3,
		"monsoon": "calm",
		"war_status": "peace",
		"active_companion_ids": ["lin_hua"],
		"story_pins": [{"npc_id": "lin_hua", "landmark": "kaiyuan_temple", "status": "寻碑线索", "badge": "主线"}],
	}
	var r_pin := TownNpcSchedulerScript.resolve_all("quanzhou", c_pin)
	_check(TownNpcSchedulerScript.find_duplicates(r_pin).is_empty(), "T3 P1 钉位上下文零重复")
	var lh_pin := _find_npc_landmarks(r_pin, "lin_hua")
	_check(lh_pin.size() == 1 and str(lh_pin[0]["landmark"]) == "kaiyuan_temple" and str(lh_pin[0]["layer"]) == "story_pin" and bool(lh_pin[0]["pinned"]), "T3 P1 覆盖在船位且不双现")

	# P0 生死高于 P1 与在船
	var c_dead_override := {
		"year": 1277,
		"month": 3,
		"day": 3,
		"monsoon": "calm",
		"war_status": "peace",
		"active_companion_ids": ["lin_hua"],
		"story_pins": [{"npc_id": "lin_hua", "landmark": "kaiyuan_temple", "status": "寻碑线索", "badge": "主线"}],
	}
	var r_dead := TownNpcSchedulerScript.resolve_all("quanzhou", c_dead_override)
	_check(_find_npc_landmarks(r_dead, "lin_hua").is_empty(), "T3 P0 生死高于 P1 与在船")

	# P3 过客池确定性与防重
	var r_odd_2 := TownNpcSchedulerScript.resolve_all("quanzhou", c_odd)
	var v1: Array = []
	var v2: Array = []
	for lm_id in r_odd.keys():
		for rec in r_odd[lm_id]:
			if str(rec.get("layer", "")) == "visitor":
				v1.append("%s@%s" % [rec["npc_id"], lm_id])
				_check(qz_pool.has(str(rec["npc_id"])), "T3 过客来自泉州伙伴池")
	for lm_id in r_odd_2.keys():
		for rec in r_odd_2[lm_id]:
			if str(rec.get("layer", "")) == "visitor":
				v2.append("%s@%s" % [rec["npc_id"], lm_id])
	v1.sort()
	v2.sort()
	_check(v1.size() == 2 and v1 == v2, "T3 P3 过客池每日 2 人且结果确定一致")
	_check(TownNpcSchedulerScript.find_duplicates(r_odd_2).is_empty(), "T3 复跑全局零重复")
	_ran_suites.append("T3")


func _test_t4_time_slot(map_data: Dictionary) -> void:
	var r_def := TownNpcSchedulerScript.resolve_all("quanzhou", {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace"})
	var r_any := TownNpcSchedulerScript.resolve_all("quanzhou", {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace", "time_slot": "any"})
	var pu_d := _find_npc_landmarks(r_def, "pu_shougeng")
	var pu_a := _find_npc_landmarks(r_any, "pu_shougeng")
	_check(pu_d.size() == 1 and pu_a.size() == 1 and str(pu_d[0]["landmark"]) == str(pu_a[0]["landmark"]), "T4 缺省与 time_slot=any 一致")

	var mem_sched := {
		"schema_version": 1,
		"port_id": "quanzhou",
		"time_slots": ["any", "morning", "noon", "dusk"],
		"residents": [
			{
				"npc_id": "test_npc",
				"name": "测人",
				"rules": [
					{"id": "r_morn", "when": {"time_slot": "morning"}, "landmark": "houzhu_dock", "status": "晨泊"},
					{"id": "r_dusk", "when": {"time_slot": "dusk"}, "landmark": "citong_lane", "status": "暮饮"},
					{"id": "r_any", "when": {"time_slot": "any"}, "landmark": "shibo_office", "status": "常驻"},
				],
			}
		],
		"visitor_pool": {"daily_count": 0, "preferred_landmarks": ["citong_lane"]},
	}
	var rm := TownNpcSchedulerScript.resolve_from_data(map_data, mem_sched, {"year": 1266, "month": 3, "day": 4, "time_slot": "morning"})
	var rd := TownNpcSchedulerScript.resolve_from_data(map_data, mem_sched, {"year": 1266, "month": 3, "day": 4, "time_slot": "dusk"})
	var rn := TownNpcSchedulerScript.resolve_from_data(map_data, mem_sched, {"year": 1266, "month": 3, "day": 4, "time_slot": "noon"})
	_check(str(_find_npc_landmarks(rm, "test_npc")[0]["landmark"]) == "houzhu_dock", "T4 morning 精准切至 houzhu_dock")
	_check(str(_find_npc_landmarks(rd, "test_npc")[0]["landmark"]) == "citong_lane", "T4 dusk 精准切至 citong_lane")
	_check(str(_find_npc_landmarks(rn, "test_npc")[0]["landmark"]) == "shibo_office", "T4 noon 回落至 any 规则 shibo_office")
	_ran_suites.append("T4")


func _init() -> void:
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _run_done:
		printerr("FAIL: _run 未跑到收尾（脚本错误中断）")
		quit(1)


func _run() -> void:
	var map_data := _read_json("res://data/town_maps/quanzhou.json")
	_check(not map_data.is_empty(), "读取 data/town_maps/quanzhou.json 成功")
	var lms := _landmark_map(map_data)
	_test_t1_road_graph(map_data)
	_test_t2_special_open(lms)
	_test_t3_scheduler()
	_test_t4_time_slot(map_data)
	_check(_ran_suites.size() == 4, "全部 4 组测试套件均已执行完成")
	_check(_passes >= 50, "断言总数达标 >= 50")
	_run_done = true
	print("qa_town_mvp_logic_probe: %s suites=%d passes=%d fails=%d" % ["PASS" if _fails == 0 else "FAIL", _ran_suites.size(), _passes, _fails])
	quit(0 if _fails == 0 else 1)
