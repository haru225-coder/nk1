extends SceneTree

var _run_done := false
## M5-E 收官三城鸟瞰坊市联合验证探针（jeju / kagoshima / champa）及全图 14/14 港覆盖硬断言。
## 支持无头与有窗口模式（-- --shots <dir> 导出三城 1280×720 实景总览截图及简签/氛围图）。

const TAG := "QA_TOWN_EXPAND3"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TownRoadGraphScript := preload("res://scripts/town/TownRoadGraph.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownMapViewScript := preload("res://scripts/ui/TownMapView.gd")
var TownRuntimeScript: GDScript = null
var DistrictsBook: GDScript = null

const EXPAND_PORTS := [
	"jeju",
	"kagoshima",
	"champa",
]

const EXPECTED_ENTRIES := {
	"jeju": "jj_ferry",
	"kagoshima": "kg_bonotsu",
	"champa": "cp_harbor",
}

const BRIEF_CASES := {
	"jeju": ["jj_stone", "dawn"],
	"kagoshima": ["kg_shrine", "dusk"],
	"champa": ["cp_bridge", "mist_rain"],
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

	# --- Suite 1: 全图 14/14 港覆盖硬断言 + 收官三城路网与调度底座 ---
	print("== S1 全图 14/14 港覆盖与三城确定性 NPC 调度底座")
	var ports_root: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/ports.json"))
	var all_ports: Array = ports_root.get("ports", []) if ports_root is Dictionary else []
	_check(all_ports.size() == 14, "ports.json 现役港口数 = 14 (实测 %d)" % all_ports.size())
	var covered := 0
	for p in all_ports:
		if not (p is Dictionary):
			continue
		var pid := str(p.get("id", ""))
		var ok_map: bool = bool(TownRuntimeScript.has_town_map(pid))
		if ok_map:
			covered += 1
		var md: Dictionary = TownRuntimeScript.load_map_data(pid)
		var g = TownRoadGraphScript.build(md)
		_check(ok_map and g.node_ids().size() == 12 and g.is_graph_connected(), "全图港 %s 具备 12 地标单连通坊市" % pid)
		var ctx_all := {
			"year": 1266, "month": 3, "day": 15,
			"monsoon": "calm", "war_status": "peace", "time_slot": "any",
			"active_companion_ids": ["lin_hua"],
		}
		var res_all: Dictionary = TownNpcSchedulerScript.resolve_all(pid, ctx_all)
		var dups_all := TownNpcSchedulerScript.find_duplicates(res_all)
		_check(dups_all.is_empty(), "全图港 %s 调度零重复 (%s)" % [pid, str(dups_all)])
	_check(covered == 14, "全图鸟瞰坊市覆盖 14/14 (%d/14)" % covered)

	for pid in EXPAND_PORTS:
		var ctx := {
			"year": 1266, "month": 3, "day": 15,
			"monsoon": "calm", "war_status": "peace", "time_slot": "any",
			"active_companion_ids": ["lin_hua"],
		}
		var res: Dictionary = TownNpcSchedulerScript.resolve_all(pid, ctx)
		_check(_has_npc_at(res, str(EXPECTED_ENTRIES[pid]), "lin_hua"), "%s 在船伙伴驻于 %s" % [pid, EXPECTED_ENTRIES[pid]])
	_suites.append("S1")

	# --- Suite 2: 三城独立 TownMapView 1280×720 界画与布局验证 ---
	print("== S2 三城独立 TownMapView 1280×720 界画与布局验证")
	var screen_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
	for pid in EXPAND_PORTS:
		var md: Dictionary = TownRuntimeScript.load_map_data(pid)
		var meta: Dictionary = TownRuntimeScript.build_meta_labels(pid)
		var bc: Array = BRIEF_CASES[pid]
		var brief_lm := str(bc[0])
		var mood := str(bc[1])
		var ctx := {
			"year": 1266, "month": 3, "day": 15,
			"monsoon": "sw" if pid == "champa" else "calm",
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
		await _save_shot("%s_brief.png" % pid)
		v.close_brief()
		v.set_ambient_preset(mood)
		await _save_shot("%s_%s.png" % [pid, mood])
		v.queue_free()
		await _settle(2)
	_suites.append("S2")

	# --- Suite 3: Main.tscn 三城双轨实机接线闭环 ---
	print("== S3 Main.tscn 三城实机双轨接线闭环")
	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	var crew := root.get_node("Crew")
	var eco := root.get_node("Economy")

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _settle(6)

	var drill_cases := [
		["jeju", "jj_ferry", "jj_market", "city_market", "jj_temple", "jin_tanluo", "jj_market", 15],
		["kagoshima", "kg_bonotsu", "kg_sulfur", "city_market", "kg_shrine", "takezaki_suenaga", "kg_gun", 15],
		["champa", "cp_harbor", "cp_market", "city_market", "cp_tower", "zeng_yan", "cp_office", 15],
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

		main.call("_open_town_map", entry_lm)
		await _settle(3)
		var tmv: Control = main.get("_town_map_view")
		_check(tmv != null and tmv.visible, "%s 打开 TownMapView 成功" % pid)
		var dir_btn := _find_button_by_name(tmv, "BtnDirectory")
		_check(dir_btn != null and not dir_btn.visible, "%s 无活城区时已隐藏「坊市名录」" % pid)

		main.call("_on_town_facility_requested", fac_id, fac_lm)
		await _settle(3)
		var expected_scene := "%s_%s" % [pid, fac_id.trim_prefix("city_")]
		_check(str(main.current_scene_id) == expected_scene and not tmv.visible, "%s 坊市直进 %s" % [pid, expected_scene])
		var leave_f := _find_button_by_text(main, "离开")
		if leave_f != null:
			leave_f.pressed.emit()
		await _settle(4)
		_check(tmv.visible and str(gs.town_landmark) == fac_lm, "%s 离开 %s 回到原地标 %s" % [pid, expected_scene, fac_lm])

		main.call("_on_town_special_event_requested", sp_lm)
		await _settle(2)
		_check(int(gs.town_get_ap()) == 2 and bool(gs.town_is_done("special_open:" + sp_lm)), "%s 赴专市 %s 扣 1 筹并记账" % [pid, sp_lm])

		main.call("_on_town_npc_requested", npc_id, npc_lm)
		await _settle(3)
		_check(main.npc_mode.visible and not tmv.visible, "%s 坊市直进 NPC %s 对话页" % [pid, npc_id])
		var leave_n := _find_button_by_text(main.npc_mode, "离开")
		if leave_n != null:
			leave_n.pressed.emit()
		await _settle(4)
		_check(tmv.visible and str(gs.town_landmark) == npc_lm, "%s 离开 NPC 返回原地标 %s" % [pid, npc_lm])
		main.call("_close_town_map", true)
	_suites.append("S3")

	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d passes=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _passes, _fails])
	_run_done = true
	quit(0 if _fails == 0 else 1)
