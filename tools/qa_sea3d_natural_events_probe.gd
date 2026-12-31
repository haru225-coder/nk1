extends SceneTree
## 自然航行触发探针：不强制触发，用真实 OpenSea3D 推进路径模拟 1× 航行 5 分钟，
## 固定种子统计自然事件次数、触发率与事件间隔，并验证泊位区抑制与目标港距优先。

const ScriptErrTally = preload("res://tools/script_err_tally.gd")
const SEEDS := [1260, 1261, 1262, 2026, 7, 13, 99, 314, 2718, 4242]
const SIM_SECONDS := 300
const EXPECT_MIN_SEEDS := 8

var _tally: Logger = null
var _reported := false
var _checks := 0
var _fails: Array = []
var _os: Node3D = null
var _director = null
var _ship: Node3D = null
var _target_id := ""
var _open_pos := Vector2.ZERO


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	_report()


func _report() -> void:
	if _reported:
		return
	_reported = true
	for v in _tally.verdicts():
		_expect(bool(v[0]), str(v[1]))
	if _os != null and is_instance_valid(_os):
		root.remove_child(_os)
		_os.free()
	var ok := _fails.is_empty()
	if not ok:
		for f in _fails:
			print("FAIL: ", f)
	print("QA_SEA3D_NATURAL_EVENTS %s cases=%d fails=%d" % ["PASS" if ok else "FAIL", _checks, _fails.size()])
	await process_frame
	quit(0 if ok else 1)


func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)


func _init_fleet() -> void:
	var fl := root.get_node("Fleet")
	fl.set("ships", [{"type": "fu_ship_medium", "name": "福船", "crew": 40,
		"sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 240, "max_durability": 240}])
	fl.set("water", 400)
	fl.set("food", 400)
	fl.set("morale", 72)
	fl.set("mutiny_cooldown", 0)


func _reset_world(seed_value: int, ship_xz: Vector2) -> void:
	var gs = root.get_node("GameState")
	var cal = root.get_node("Calendar")
	var voy = root.get_node("Voyage")
	var eco = root.get_node("Economy")
	var fl = root.get_node("Fleet")
	fl.set("at_sea", true)
	fl.set("water", 400)
	fl.set("food", 400)
	fl.set("morale", 72)
	fl.set("mutiny_cooldown", 0)
	gs.set("money", 1000)
	gs.set("fame", 0)
	gs.get("discoveries_found").clear()
	gs.get("discoveries_reported").clear()
	gs.get("treasures_owned").clear()
	gs.get("treasures_donated").clear()
	gs.get("treasure_leads").clear()
	gs.get("rumors").clear()
	gs.set("contract", {})
	cal.set("year", 1275)
	cal.set("month", 3)
	cal.set("day", 12)
	eco.set("sea_here", _target_id)
	voy.call("begin_voyage")
	_director.call("begin_voyage")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_director.set("_rng", rng)
	_director.set("time_scale", 1.0)
	_os.set("time_scale", 1.0)
	_ship.set("global_position", Vector3(ship_xz.x, 0.0, ship_xz.y))
	_os.set("target_port_id", _target_id)
	_os.call("_sync_director_ctx")


func _find_open_pos(ports: Array, target_xz: Vector2) -> Vector2:
	var best := target_xz + Vector2(900.0, 900.0)
	var best_min := -1.0
	for r in [600.0, 900.0, 1200.0, 1600.0, 2000.0, 2600.0]:
		var rr := float(r)
		for k in range(16):
			var ang := TAU * float(k) / 16.0
			var cand: Vector2 = target_xz + Vector2(cos(ang), sin(ang)) * rr
			var md := INF
			for p in ports:
				if p is Dictionary:
					var dxz = (p as Dictionary).get("dock_xz", null)
					if dxz is Vector2:
						var dxz2: Vector2 = dxz
						md = minf(md, cand.distance_to(dxz2))
			if md > best_min:
				best_min = md
				best = cand
	return best


func _finish_choice(kind: int) -> String:
	match kind:
		4, 10:
			return "evade"
		5:
			return "ignore"
		6, 14:
			return "bypass"
		7:
			return "bribe"
		11:
			return "escape"
		12:
			return "share"
		13:
			return "turn_back"
	return "correct"


func _resolve_active() -> void:
	var kind := int(_director.call("get_active_kind"))
	if kind == 0:
		return
	_director.call("resolve", _finish_choice(kind))
	if int(_director.call("get_active_kind")) != 0:
		for alt in ["correct", "ignore", "bypass", "evade"]:
			_director.call("resolve", alt)
			if int(_director.call("get_active_kind")) == 0:
				break
	if int(_director.call("get_active_kind")) != 0:
		_director.call("_force_abort_active")


func _simulate(seed_value: int, ship_xz: Vector2, seconds: int) -> Dictionary:
	_reset_world(seed_value, ship_xz)
	var times: Array = []
	var clocks: Array = []
	var kinds: Array = []
	for t in range(seconds):
		_os.call("_sync_director_ctx")
		_director.call("tick", 1.0, _os.call("_director_state"))
		if int(_director.call("get_active_kind")) != 0:
			times.append(float(t))
			clocks.append(float(_director.get("_voyage_clock_hours")))
			kinds.append(int(_director.call("get_active_kind")))
			_resolve_active()
		_os.call("step_day_advance", 24.0 / 180.0)
		if int(_director.call("get_active_kind")) != 0:
			times.append(float(t))
			clocks.append(float(_director.get("_voyage_clock_hours")))
			kinds.append(int(_director.call("get_active_kind")))
			_resolve_active()
	var min_gap_h := INF
	for i in range(1, clocks.size()):
		min_gap_h = minf(min_gap_h, float(clocks[i]) - float(clocks[i - 1]))
	return {"times": times, "clocks": clocks, "kinds": kinds, "count": times.size(), "min_gap_h": min_gap_h}


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	_init_fleet()
	_os = (load("res://scenes/OpenSea3D.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(_os)
	for _i in range(6):
		await process_frame
	_director = _os.get("event_director")
	_ship = _os.get("ship") as Node3D
	_expect(_director != null and _ship != null, "OpenSea3D 装配真实事件导演器与船")
	if _director == null or _ship == null:
		return

	# 目标港与泊位区规则（直接验证导演器侧规避逻辑）
	var streamer = _os.get("streamer")
	var ports: Array = streamer.call("get_ports_info") if streamer != null and streamer.has_method("get_ports_info") else []
	_expect(ports.size() > 0, "海图流送器提供港口列表")
	_target_id = "xinghua"
	var tp: Dictionary = streamer.call("get_port", _target_id) if streamer != null and not ports.is_empty() else {}
	if tp.is_empty() and not ports.is_empty():
		_target_id = str((ports[0] as Dictionary).get("id", ""))
		tp = ports[0]
	var txz: Variant = tp.get("dock_xz", Vector2.ZERO) if tp is Dictionary else Vector2.ZERO
	_expect(txz is Vector2, "取得目标港泊位坐标")
	var target_xz: Vector2 = txz if txz is Vector2 else Vector2.ZERO
	_open_pos = _find_open_pos(ports, target_xz)
	var merged_near := {"port_distance": 80.0, "target_port_distance": 900.0, "to_id": _target_id}
	var td_res := float(_director.call("_resolve_target_port_distance", merged_near))
	_expect(absf(td_res - 900.0) < 0.01, "优先采用目标港距离而非最近港距离（%.1f）" % td_res)
	_expect(not bool(_director.call("_is_in_target_berth", merged_near, td_res)), "最近港 <350m 但目标港 900m 不误判泊位区")
	var merged_berth := {"port_distance": 900.0, "target_port_distance": 120.0, "to_id": _target_id}
	var td_berth := float(_director.call("_resolve_target_port_distance", merged_berth))
	_expect(td_berth < 350.0 and bool(_director.call("_is_in_target_berth", merged_berth, td_berth)),
		"目标港 <350m 正确判为泊位区")
	var merged_unknown := {"port_distance": 0.0, "host": null, "ship": null}
	var td_unknown := float(_director.call("_resolve_target_port_distance", merged_unknown))
	_expect(td_unknown < 0.0 and not bool(_director.call("_is_in_target_berth", {"nearby_port": {}, "to_id": ""}, td_unknown)),
		"港口缺失返回 0 不再当作贴港压制")

	var triggered_seeds := 0
	var total_events := 0
	var max_per_seed := 0
	var min_gap_overall := INF
	var all_ok_spacing := true
	var detail: Array = []
	for s in SEEDS:
		var r := _simulate(int(s), _open_pos, SIM_SECONDS)
		var cnt := int(r["count"])
		if cnt > 0:
			triggered_seeds += 1
		total_events += cnt
		max_per_seed = maxi(max_per_seed, cnt)
		var gap := float(r["min_gap_h"])
		if gap < INF:
			min_gap_overall = minf(min_gap_overall, gap)
			if gap < 5.9:
				all_ok_spacing = false
		detail.append("seed=%d events=%d kinds=%s gap=%.1fh" % [int(s), cnt, str(r["kinds"]), gap if gap < INF else -1.0])
	for line in detail:
		print("  ", line)
	print("  natural trigger: %d/%d seeds, total=%d, max=%d, min_gap=%.1fh" % [triggered_seeds, SEEDS.size(), total_events, max_per_seed, min_gap_overall])
	_expect(triggered_seeds >= EXPECT_MIN_SEEDS, "5 分钟内多数（≥%d/%d）种子自然触发至少 1 次" % [EXPECT_MIN_SEEDS, SEEDS.size()])
	_expect(total_events >= EXPECT_MIN_SEEDS and total_events <= SEEDS.size() * 5, "总事件数合理不刷屏（%d）" % total_events)
	_expect(max_per_seed <= 5, "单次航程事件不密集（最多 %d 次）" % max_per_seed)
	_expect(all_ok_spacing and min_gap_overall >= 5.9, "相邻自然事件间隔遵守最小间隔（%.1f 游戏小时）" % min_gap_overall)

	# 泊位区不刷阻挡事件：贴着目标港模拟 5 分钟应为 0
	var berth_pos: Vector2 = target_xz
	var berth_res := _simulate(int(SEEDS[0]), berth_pos, SIM_SECONDS)
	_expect(int(berth_res["count"]) == 0, "目标港 350m 泊位区内自然航行不触发事件（实际 %d）" % int(berth_res["count"]))
