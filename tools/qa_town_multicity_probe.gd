extends SceneTree

var _run_done := false
## M5-B 五城鸟瞰坊市联合验证探针（quanzhou / xinghua / guangzhou / wenzhou / hakata）。
## 支持无头与有窗口模式（-- --shots <dir> 导出兴化、广州、温州、博多 1280x720 实景截图）。

const TAG := "QA_TOWN_MULTICITY"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TownRoadGraphScript := preload("res://scripts/town/TownRoadGraph.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownMapViewScript := preload("res://scripts/ui/TownMapView.gd")
var TownRuntimeScript: GDScript = null
var DistrictsBook: GDScript = null

var _passes := 0
var _fails := 0
var _suites := PackedStringArray()
var _tally: ScriptErrTally = null
var _shot_dir := ""


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--shots" and i + 1 < args.size():
			_shot_dir = args[i + 1]
	call_deferred("_run_guarded")


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("  ✓ " + msg)
	else:
		_fails += 1
		printerr("  ✗ " + msg)


func _settle(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(name: String) -> void:
	if _shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	await _settle(4)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var err := img.save_png(_shot_dir.path_join(name))
		_check(err == OK, "保存截图 %s" % name)


func _find_button_by_text(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and (node as Button).text == text and not node.is_queued_for_deletion():
		return node as Button
	for c in node.get_children():
		var hit := _find_button_by_text(c, text)
		if hit != null:
			return hit
	return null


func _find_button_by_name(node: Node, target: String) -> Button:
	if node == null:
		return null
	if node is Button and node.name == target and not node.is_queued_for_deletion():
		return node as Button
	for c in node.get_children():
		var hit := _find_button_by_name(c, target)
		if hit != null:
			return hit
	return null


func _reset_port(gs: Node, gm: Node, cal: Node, fleet: Node, crew: Node, eco: Node, port_id: String, visited: Array, year: int = 1266, month: int = 3, day: int = 15) -> void:
	ProjectSettings.set_setting(TownRuntimeScript.DEFAULT_SETTING_KEY, false)
	gs.from_dict({})
	gs.chapter = 2
	gs.money = 12000
	gs.visited_ports = visited.duplicate()
	gs.loaded_with_beats = true
	for b in gm.port_beats_data.get("beats", []):
		gs.beat_mark(str((b as Dictionary).get("entry", "")))
	gs.last_port = port_id
	cal.from_dict({"year": year, "month": month, "day": day})
	crew.from_dict({})
	eco.from_dict({})
	fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	fleet.add_ship("keel_boat", "试航福船")
	fleet.ships[0]["crew"] = 20
	DistrictsBook.wipe()


func _has_npc_at(resolved: Dictionary, lm_id: String, npc_id: String) -> bool:
	for rec in resolved.get(lm_id, []):
		if rec is Dictionary and str(rec.get("npc_id", "")) == npc_id:
			return true
	return false


func _has_npc_anywhere(resolved: Dictionary, npc_id: String) -> bool:
	for lm_id in resolved.keys():
		if _has_npc_at(resolved, str(lm_id), npc_id):
			return true
	return false


func _run_guarded() -> void:
	await _run()
	if not _run_done:
		quit(1)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	TownRuntimeScript = load("res://scripts/town/TownRuntime.gd") as GDScript
	DistrictsBook = load("res://scripts/core/Districts.gd") as GDScript
	var cine_src: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)

	# --- Suite 1: 五城数据与调度底座 ---
	print("== S1 五城数据与确定性 NPC 调度底座")
	var expected_entries := {
		"quanzhou": "houzhu_dock",
		"xinghua": "hanjiang_ferry",
		"guangzhou": "fuxu_dock",
		"wenzhou": "shuomen_dock",
		"hakata": "hakata_beach",
	}
	for pid in ["quanzhou", "xinghua", "guangzhou", "wenzhou", "hakata"]:
		var md: Dictionary = TownRuntimeScript.load_map_data(pid)
		var g = TownRoadGraphScript.build(md)
		_check(g.node_ids().size() == 12 and g.is_graph_connected(), "%s 12 地标单连通" % pid)
		var ctx := {
			"year": 1266, "month": 3, "day": 15,
			"monsoon": "calm", "war_status": "peace", "time_slot": "any",
			"active_companion_ids": ["lin_hua"],
		}
		var res: Dictionary = TownNpcSchedulerScript.resolve_all(pid, ctx)
		var dups := TownNpcSchedulerScript.find_duplicates(res)
		_check(dups.is_empty(), "%s 调度零重复 (%s)" % [pid, str(dups)])
		_check(_has_npc_at(res, str(expected_entries[pid]), "lin_hua"), "%s 在船伙伴驻于 %s" % [pid, expected_entries[pid]])

	# 兴化陈瓒 1277-11 卒年后下线
	var xh_after: Dictionary = TownNpcSchedulerScript.resolve_all("xinghua", {
		"year": 1277, "month": 11, "day": 15,
		"monsoon": "ne", "war_status": "peace", "time_slot": "any",
	})
	_check(not _has_npc_anywhere(xh_after, "chen_zan"), "兴化 1277-11 后陈瓒按史实卒年下线")
	_suites.append("S1")

	# --- Suite 2: 四新城独立 TownMapView 1280×720 渲染验证与截图 ---
	print("== S2 兴化/广州/温州/博多独立 TownMapView 1280×720 布局与界画验证")
	var screen_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var view_cases := [
		["xinghua", "xh", "xinghua_yamen", "dusk"],
		["guangzhou", "gz", "gz_shibo", "mist_rain"],
		["wenzhou", "wz", "wz_shibo", "dawn"],
		["hakata", "hk", "joten_temple", "dusk"],
	]
	for vc in view_cases:
		var pid := str(vc[0])
		var pfx := str(vc[1])
		var brief_lm := str(vc[2])
		var mood := str(vc[3])
		var md: Dictionary = TownRuntimeScript.load_map_data(pid)
		var meta: Dictionary = TownRuntimeScript.build_meta_labels(pid)
		var ctx := {
			"year": 1266, "month": 3, "day": 15,
			"monsoon": "sw" if pid == "guangzhou" else "calm",
			"war_status": "peace", "time_slot": "any",
			"tokens": 3, "tokens_max": 3,
			"active_companion_ids": ["lin_hua"],
			"current_landmark": str(expected_entries[pid]),
		}
		var res: Dictionary = TownNpcSchedulerScript.resolve_all(pid, ctx)
		var v: Control = TownMapViewScript.new()
		v.position = Vector2.ZERO
		v.size = Vector2(1280, 720)
		root.add_child(v)
		v.setup(md, res, ctx, meta)
		await _settle(3)
		_check(bool(v.has_bg_texture()), "%s 已加载正式界画贴图" % pid)
		var top_r: Rect2 = v.get_top_bar_rect()
		var bot_r: Rect2 = v.get_bottom_bar_rect()
		var lm_rects: Dictionary = v.get_all_landmark_rects()
		var lm_ids: Array = lm_rects.keys()
		var oob := 0
		var ov := 0
		for i in range(lm_ids.size()):
			var ra: Rect2 = lm_rects[lm_ids[i]]
			if not screen_rect.encloses(ra) or ra.intersects(top_r) or ra.intersects(bot_r):
				oob += 1
				printerr("  OOB %s.%s rect=%s" % [pid, str(lm_ids[i]), str(ra)])
			for j in range(i + 1, lm_ids.size()):
				var rb: Rect2 = lm_rects[lm_ids[j]]
				if ra.intersects(rb):
					ov += 1
					printerr("  OV %s %s <-> %s" % [pid, str(lm_ids[i]), str(lm_ids[j])])
		_check(lm_ids.size() == 12 and oob == 0 and ov == 0, "%s 12 地标零越界零重叠 (越界=%d 重叠=%d)" % [pid, oob, ov])

		var b_oob := 0
		for b in v.get_npc_bubble_rects():
			var br: Rect2 = b["rect"]
			if not screen_rect.encloses(br) or br.intersects(top_r) or br.intersects(bot_r):
				b_oob += 1
		_check(b_oob == 0, "%s NPC 气泡零越界不压顶底栏 (越界=%d)" % [pid, b_oob])
		await _save_shot("%s_01_overview.png" % pfx)

		v.select_landmark(brief_lm, true)
		await _settle(2)
		var br_rect: Rect2 = v.get_brief_rect()
		_check(bool(v.is_brief_open()) and br_rect.end.x < 640.0, "%s 右半屏地标 %s 简签避让至左半屏" % [pid, brief_lm])
		await _save_shot("%s_02_brief.png" % pfx)
		v.close_brief()
		v.set_ambient_preset(mood)
		await _save_shot("%s_03_%s.png" % [pfx, mood])
		v.queue_free()
		await _settle(2)
	_suites.append("S2")

	# --- Suite 3: Main.tscn 兴化与广州实机接线闭环 ---
	print("== S3 Main.tscn 兴化与广州双轨实机接线闭环")
	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	var crew := root.get_node("Crew")
	var eco := root.get_node("Economy")

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _settle(6)

	# 3a: 广州（通用设施港）
	_reset_port(gs, gm, cal, fleet, crew, eco, "guangzhou", ["xinghua", "quanzhou", "guangzhou"], 1266, 3, 15)
	main.load_scene("guangzhou")
	await _settle(4)
	_check(_find_button_by_text(main.port_mode, "坊市全图") != null and _find_button_by_name(main.port_mode, "SailOpenSea3D") != null, "广州岸带同时挂有「坊市全图」与「亲航」")
	var gz_meta: Dictionary = TownRuntimeScript.build_meta_labels("guangzhou")
	var gz_facs: Dictionary = gz_meta.get("facilities", {})
	_check(gz_facs.size() == 9 and str(gz_facs.get("city_market", {}).get("title", "")) == "牙行", "广州通用设施元数据完整回落 (9/9)")

	main.call("_open_town_map", "fuxu_dock")
	await _settle(3)
	var tmv: Control = main.get("_town_map_view")
	_check(tmv != null and tmv.visible, "打开广州 TownMapView 成功")
	main.call("_on_town_facility_requested", "city_market", "xiangyao_market")
	await _settle(3)
	_check(str(main.current_scene_id) == "guangzhou_market" and not tmv.visible, "广州坊市直进 guangzhou_market")
	var lm_gz := _find_button_by_text(main, "离开")
	if lm_gz != null:
		lm_gz.pressed.emit()
	await _settle(4)
	_check(tmv.visible and str(gs.town_landmark) == "xiangyao_market", "离开广州牙行回到原地标 xiangyao_market")

	main.call("_on_town_district_requested", "gz_fuxu", "fuxu_dock")
	await _settle(3)
	_check(main.find_child("DistrictHotspotView", true, false) != null, "广州坊市进入扶胥油画热区")
	var ld_gz := _find_button_by_text(main, "离开")
	if ld_gz != null:
		ld_gz.pressed.emit()
	await _settle(4)
	_check(tmv.visible and str(gs.town_landmark) == "fuxu_dock", "离开扶胥热区回到原地标 fuxu_dock")

	main.call("_on_town_special_event_requested", "nanhai_temple")
	await _settle(2)
	_check(int(gs.town_get_ap()) == 2 and bool(gs.town_is_done("special_open:nanhai_temple")), "三月赴南海波罗诞专市扣 1 筹")
	main.call("_close_town_map", true)

	# 3b: 兴化序章（未到过泉州） vs 踏足泉州后 vs 1276-11 守城态
	_reset_port(gs, gm, cal, fleet, crew, eco, "xinghua", ["xinghua"], 1266, 3, 15)
	main.load_scene("xinghua")
	await _settle(4)
	_check(_find_button_by_text(main.port_mode, "坊市全图") != null, "兴化寻常岸带挂有「坊市全图」")
	var xh_actions: Node = main.port_mode.find_child("ShoreActions", true, false)
	var xh_oob := 0
	var xh_ov := 0
	var rects: Array[Rect2] = []
	if xh_actions != null:
		for c in xh_actions.get_children():
			if c is Button and (c as Control).visible:
				var r := (c as Control).get_global_rect()
				if r.position.x < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
					xh_oob += 1
				for pr in rects:
					if r.intersects(pr):
						xh_ov += 1
				rects.append(r)
	_check(xh_oob == 0 and xh_ov == 0, "兴化 1280×720 ShoreActions 零越界零重叠 (越界=%d 重叠=%d)" % [xh_oob, xh_ov])

	main.call("_open_town_map", "east_gate_guild")
	await _settle(3)
	main.call("_on_town_facility_requested", "city_guild", "east_gate_guild")
	await _settle(3)
	_check(str(main.current_scene_id) == "city_guild", "兴化序章（未访泉州）坊市进 city_guild 调查页")

	_reset_port(gs, gm, cal, fleet, crew, eco, "xinghua", ["xinghua", "quanzhou"], 1266, 3, 15)
	main.load_scene("xinghua")
	await _settle(3)
	main.call("_open_town_map", "xinghua_market")
	await _settle(2)
	main.call("_on_town_facility_requested", "city_market", "xinghua_market")
	await _settle(3)
	_check(str(main.current_scene_id) == "xinghua_market", "踏足泉州后兴化坊市进动态牙行 xinghua_market")
	var lm_xh := _find_button_by_text(main, "离开")
	if lm_xh != null:
		lm_xh.pressed.emit()
	await _settle(4)
	_check(main.get("_town_map_view").visible and str(gs.town_landmark) == "xinghua_market", "离开兴化牙行回到原地标 xinghua_market")
	main.call("_close_town_map", true)

	_reset_port(gs, gm, cal, fleet, crew, eco, "xinghua", ["xinghua", "quanzhou"], 1276, 11, 15)
	gs.flags["renamed_wenlong"] = true
	gs.siege_begin()
	main.load_scene("xinghua")
	await _settle(4)
	_check(str(main._shore_mode) == "siege" and _find_button_by_text(main.port_mode, "坊市全图") == null and not bool(main.call("_should_auto_open_town_map", "xinghua")), "兴化 1276-11 守城态不出「坊市全图」且不自动打开坊市")

	# 3c: 温州（通用设施港）
	_reset_port(gs, gm, cal, fleet, crew, eco, "wenzhou", ["xinghua", "quanzhou", "wenzhou"], 1266, 3, 15)
	main.load_scene("wenzhou")
	await _settle(4)
	_check(_find_button_by_text(main.port_mode, "坊市全图") != null and _find_button_by_name(main.port_mode, "SailOpenSea3D") != null, "温州岸带同时挂有「坊市全图」与「亲航」")
	var wz_meta: Dictionary = TownRuntimeScript.build_meta_labels("wenzhou")
	_check((wz_meta.get("facilities", {}) as Dictionary).size() == 9, "温州通用设施元数据完整回落 (9/9)")
	main.call("_open_town_map", "shuomen_dock")
	await _settle(2)
	main.call("_on_town_district_requested", "wz_jiangxin", "jiangxin_isle")
	await _settle(3)
	_check(main.find_child("DistrictHotspotView", true, false) != null, "温州坊市进入江心屿油画热区")
	var ld_wz := _find_button_by_text(main, "离开")
	if ld_wz != null:
		ld_wz.pressed.emit()
	await _settle(3)
	_check(main.get("_town_map_view").visible and str(gs.town_landmark) == "jiangxin_isle", "离开江心屿热区回到原地标 jiangxin_isle")
	main.call("_on_town_special_event_requested", "jiangxin_isle")
	await _settle(2)
	_check(int(gs.town_get_ap()) == 2 and bool(gs.town_is_done("special_open:jiangxin_isle")), "十五赴江心屿佛会扣 1 筹")
	main.call("_close_town_map", true)

	# 3d: 博多唐房（通用设施港）
	_reset_port(gs, gm, cal, fleet, crew, eco, "hakata", ["xinghua", "quanzhou", "hakata"], 1266, 3, 15)
	main.load_scene("hakata")
	await _settle(4)
	_check(_find_button_by_text(main.port_mode, "坊市全图") != null and _find_button_by_name(main.port_mode, "SailOpenSea3D") != null, "博多岸带同时挂有「坊市全图」与「亲航」")
	var hk_meta: Dictionary = TownRuntimeScript.build_meta_labels("hakata")
	_check((hk_meta.get("facilities", {}) as Dictionary).size() == 9, "博多通用设施元数据完整回落 (9/9)")
	main.call("_open_town_map", "hakata_beach")
	await _settle(2)
	main.call("_on_town_district_requested", "hk_tobo", "tobo_street")
	await _settle(3)
	_check(main.find_child("DistrictHotspotView", true, false) != null, "博多坊市进入唐房街油画热区")
	var ld_hk := _find_button_by_text(main, "离开")
	if ld_hk != null:
		ld_hk.pressed.emit()
	await _settle(3)
	_check(main.get("_town_map_view").visible and str(gs.town_landmark) == "tobo_street", "离开唐房街热区回到原地标 tobo_street")
	main.call("_on_town_special_event_requested", "joten_temple")
	await _settle(2)
	_check(int(gs.town_get_ap()) == 2 and bool(gs.town_is_done("special_open:joten_temple")), "十五赴承天禅茶会扣 1 筹")
	main.call("_close_town_map", true)
	# 3e: 默认开关开启（nk1/town_map_default = true）五城自动弹出与顶栏全局钮零越界
	print("== S4 五城默认自动弹出 TownMapView 与全局钮校验")
	for pid in ["quanzhou", "xinghua", "guangzhou", "wenzhou", "hakata"]:
		_reset_port(gs, gm, cal, fleet, crew, eco, pid, ["xinghua", "quanzhou", pid], 1266, 3, 15)
		ProjectSettings.set_setting(TownRuntimeScript.DEFAULT_SETTING_KEY, true)
		main.load_scene(pid)
		await _settle(4)
		var v_def: Control = main.get("_town_map_view")
		var nav_ok := true
		for nm in ["BtnLedger", "BtnCompanions", "BtnSave", "BtnCodex"]:
			var nb := _find_button_by_name(v_def, nm)
			if nb == null or not nb.visible:
				nav_ok = false
				continue
			var r := nb.get_global_rect()
			if r.position.x < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
				nav_ok = false
		_check(v_def != null and v_def.visible and nav_ok, "%s 默认进港自动弹坊市且顶栏全局钮可见零越界" % pid)
		main.call("_close_town_map", true)
	_suites.append("S3")
	_suites.append("S4")

	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d passes=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _passes, _fails])
	_run_done = true
	quit(0 if _fails == 0 else 1)
