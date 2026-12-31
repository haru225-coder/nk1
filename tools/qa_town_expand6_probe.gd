extends SceneTree

var _run_done := false
## M5-C/D 六城鸟瞰坊市联合验证探针：
## mingzhou / fuzhou / zhangzhou / xinghua_harbor / penghu / ryukyu
## 支持无头与有窗口模式（-- --shots <dir> 导出六城 1280×720 实景总览截图及代表性简签/氛围图）。

const TAG := "QA_TOWN_EXPAND6"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TownRoadGraphScript := preload("res://scripts/town/TownRoadGraph.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownMapViewScript := preload("res://scripts/ui/TownMapView.gd")
var TownRuntimeScript: GDScript = null
var DistrictsBook: GDScript = null

const EXPAND_PORTS := [
	"mingzhou",
	"fuzhou",
	"zhangzhou",
	"xinghua_harbor",
	"penghu",
	"ryukyu",
]

const EXPECTED_ENTRIES := {
	"mingzhou": "mz_sanjiang_dock",
	"fuzhou": "fz_minjiang_dock",
	"zhangzhou": "zz_jiulong_dock",
	"xinghua_harbor": "xhh_ninghai_ferry",
	"penghu": "ph_yugang",
	"ryukyu": "rk_jetty",
}

const BRIEF_CASES := {
	"mingzhou": ["mz_dongjin_bridge", "dusk"],
	"fuzhou": ["fz_gushan", "mist_rain"],
	"zhangzhou": ["zz_yanhuo", "dawn"],
	"xinghua_harbor": ["xhh_shunji_temple", "dusk"],
	"penghu": ["ph_yuzhai", "mist_rain"],
	"ryukyu": ["rk_gusuku", "dawn"],
}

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


func _reset_port(gs: Node, gm: Node, cal: Node, fleet: Node, crew: Node, eco: Node, port_id: String, year: int = 1266, month: int = 3, day: int = 15) -> void:
	ProjectSettings.set_setting(TownRuntimeScript.DEFAULT_SETTING_KEY, false)
	gs.from_dict({})
	gs.chapter = 4
	gs.money = 12000
	gs.visited_ports = ["xinghua", "quanzhou", port_id]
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

	# --- Suite 1: 六城路网与调度底座 ---
	print("== S1 六城路网与确定性 NPC 调度底座")
	for pid in EXPAND_PORTS:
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
		_check(_has_npc_at(res, str(EXPECTED_ENTRIES[pid]), "lin_hua"), "%s 在船伙伴驻于 %s" % [pid, EXPECTED_ENTRIES[pid]])

	# 兴化海口断臂老兵 1267-11 史实卒年下线
	var xhh_after: Dictionary = TownNpcSchedulerScript.resolve_all("xinghua_harbor", {
		"year": 1267, "month": 11, "day": 15,
		"monsoon": "ne", "war_status": "peace", "time_slot": "any",
	})
	_check(not _has_npc_anywhere(xhh_after, "veteran"), "兴化海口 1267-11 后断臂老兵按史实卒年下线")
	_suites.append("S1")

	# --- Suite 2: 六城独立 TownMapView 1280×720 渲染与布局验证 ---
	print("== S2 六城独立 TownMapView 1280×720 界画与布局验证")
	var screen_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
	for pid in EXPAND_PORTS:
		var md: Dictionary = TownRuntimeScript.load_map_data(pid)
		var meta: Dictionary = TownRuntimeScript.build_meta_labels(pid)
		var bc: Array = BRIEF_CASES[pid]
		var brief_lm := str(bc[0])
		var mood := str(bc[1])
		var ctx := {
			"year": 1266, "month": 3, "day": 15,
			"monsoon": "calm",
			"war_status": "peace", "time_slot": "any",
			"tokens": 3, "tokens_max": 3,
			"active_companion_ids": ["lin_hua"],
			"current_landmark": str(EXPECTED_ENTRIES[pid]),
			"has_districts": false,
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
				printerr("  BUBBLE_OOB %s.%s rect=%s" % [pid, str(b["landmark_id"]), str(br)])
		_check(b_oob == 0, "%s NPC 气泡零越界不压顶底栏 (越界=%d)" % [pid, b_oob])
		await _save_shot("%s_overview.png" % pid)

		v.select_landmark(brief_lm, true)
		await _settle(2)
		var br_rect: Rect2 = v.get_brief_rect()
		_check(bool(v.is_brief_open()) and br_rect.end.x < 640.0, "%s 右半屏地标 %s 简签避让至左半屏" % [pid, brief_lm])
		if pid in ["mingzhou", "xinghua_harbor"]:
			await _save_shot("%s_brief.png" % pid)
		v.close_brief()
		v.set_ambient_preset(mood)
		if pid in ["fuzhou", "penghu"]:
			await _save_shot("%s_%s.png" % [pid, mood])
		v.queue_free()
		await _settle(2)
	_suites.append("S2")

	# --- Suite 3: Main.tscn 六城双轨实机接线闭环 ---
	print("== S3 Main.tscn 六城实机双轨接线闭环")
	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	var crew := root.get_node("Crew")
	var eco := root.get_node("Economy")

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _settle(6)

	# 逐城检查寻常港页岸带按钮与 1280×720 零越界零重叠
	for pid in EXPAND_PORTS:
		_reset_port(gs, gm, cal, fleet, crew, eco, pid, 1266, 3, 15)
		main.load_scene(pid)
		await _settle(4)
		var has_town_btn := _find_button_by_text(main.port_mode, "坊市全图") != null
		var has_dist_btn := _find_button_by_text(main.port_mode, "城中各处") != null
		_check(has_town_btn and not has_dist_btn, "%s 寻常港页有「坊市全图」且无空白「城中各处」" % pid)
		var acts: Node = main.port_mode.find_child("ShoreActions", true, false)
		var a_oob := 0
		var a_ov := 0
		var rects: Array[Rect2] = []
		if acts != null:
			for c in acts.get_children():
				if c is Button and (c as Control).visible:
					var r := (c as Control).get_global_rect()
					if r.position.x < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
						a_oob += 1
						printerr("  ACT_OOB %s.%s rect=%s" % [pid, (c as Button).text, str(r)])
					for pr in rects:
						if r.intersects(pr):
							a_ov += 1
					rects.append(r)
		_check(a_oob == 0 and a_ov == 0, "%s ShoreActions 零越界零重叠 (越界=%d 重叠=%d)" % [pid, a_oob, a_ov])

	# 六城完整下钻闭环（设施往返 / 专市扣筹 / NPC 深谈往返 / 隐藏坊市名录）
	var drill_cases := [
		["mingzhou", "mz_sanjiang_dock", "mz_market", "city_market", "mz_tiantong", "ye_shibo", "mz_shibo", 15],
		["fuzhou", "fz_minjiang_dock", "fz_fanfang", "city_market", "fz_gushan", "wang_gangzhong", "fz_gongping", 15],
		["zhangzhou", "zz_jiulong_dock", "zz_shichang", "city_market", "zz_chenghuang", "huang_quan", "zz_yanhuo", 15],
		["xinghua_harbor", "xhh_ninghai_ferry", "xhh_boat_beach", "city_shipyard", "xhh_shunji_temple", "veteran_son", "xhh_wine_shed", 15],
		["penghu", "ph_yugang", "ph_shichang", "city_market", "ph_tianhou", "niu_lver", "ph_yugang", 15],
		["ryukyu", "rk_jetty", "rk_market", "city_market", "rk_temple", "pilot_ana", "rk_pilot", 15],
	]
	for dc in drill_cases:
		var pid := str(dc[0])
		var entry_lm := str(dc[1])
		var fac_lm := str(dc[2])
		var fac_id := str(dc[3])
		var sp_lm := str(dc[4])
		var npc_id := str(dc[5])
		var npc_lm := str(dc[6])
		var day_n := int(dc[7])
		_reset_port(gs, gm, cal, fleet, crew, eco, pid, 1266, 3, day_n)
		main.load_scene(pid)
		await _settle(3)
		main.call("_open_town_map", entry_lm)
		await _settle(3)
		var tmv: Control = main.get("_town_map_view")
		_check(tmv != null and tmv.visible, "%s 打开 TownMapView 成功" % pid)
		var dir_btn := _find_button_by_name(tmv, "BtnDirectory")
		_check(dir_btn != null and not dir_btn.visible, "%s 无活城区时已隐藏「坊市名录」" % pid)

		# 进动态设施并返回原地标
		main.call("_on_town_facility_requested", fac_id, fac_lm)
		await _settle(3)
		var expected_scene := "%s_%s" % [pid, fac_id.trim_prefix("city_")]
		_check(str(main.current_scene_id) == expected_scene and not tmv.visible, "%s 坊市直进 %s" % [pid, expected_scene])
		var leave_f := _find_button_by_text(main, "离开")
		if leave_f != null:
			leave_f.pressed.emit()
		await _settle(4)
		_check(tmv.visible and str(gs.town_landmark) == fac_lm, "%s 离开 %s 回到原地标 %s" % [pid, expected_scene, fac_lm])

		# 赴当期专市扣 1 筹
		main.call("_on_town_special_event_requested", sp_lm)
		await _settle(2)
		_check(int(gs.town_get_ap()) == 2 and bool(gs.town_is_done("special_open:" + sp_lm)), "%s 赴专市 %s 扣 1 筹并记账" % [pid, sp_lm])

		# 拜访 NPC 并返回原地标
		main.call("_on_town_npc_requested", npc_id, npc_lm)
		await _settle(3)
		_check(main.npc_mode.visible and not tmv.visible, "%s 坊市直进 NPC %s 对话页" % [pid, npc_id])
		var leave_n := _find_button_by_text(main.npc_mode, "离开")
		if leave_n != null:
			leave_n.pressed.emit()
		await _settle(4)
		_check(tmv.visible and str(gs.town_landmark) == npc_lm, "%s 离开 NPC 返回原地标 %s" % [pid, npc_lm])
		main.call("_close_town_map", true)

	# 兴化海口围城态不自动开坊市
	_reset_port(gs, gm, cal, fleet, crew, eco, "xinghua_harbor", 1276, 11, 15)
	gs.flags["renamed_wenlong"] = true
	gs.siege_begin()
	main.load_scene("xinghua_harbor")
	await _settle(4)
	_check(not bool(main.call("_should_auto_open_town_map", "xinghua_harbor")), "兴化海口围城态不自动打开坊市")
	_suites.append("S3")

	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d passes=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _passes, _fails])
	_run_done = true
	quit(0 if _fails == 0 else 1)
