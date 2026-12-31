extends SceneTree

var _run_done := false
## 主流程 3D 开放海疆入口 & B 线 3D 海战开关双轨验证探针。
## 支持无头与有窗口模式（-- --shots <dir> 导出 1280x720 对比截图）。

const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const CombatSwitchesScript := preload("res://scripts/combat/CombatSwitches.gd")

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


func _settle(frames: int = 4) -> void:
	for _i in range(frames):
		await process_frame


func _save_shot(name: String) -> void:
	if _shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	await _settle(4)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var path := _shot_dir.path_join(name)
		var err := img.save_png(path)
		_check(err == OK, "保存截图 %s" % name)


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


func _reset_port(gs: Node, gm: Node, cal: Node, fleet: Node, crew: Node, eco: Node, port_id: String) -> void:
	gs.from_dict({})
	gs.chapter = 2
	gs.money = 12000
	gs.visited_ports = ["xinghua", "quanzhou", "fuzhou"]
	gs.loaded_with_beats = true
	for b in gm.port_beats_data.get("beats", []):
		gs.beat_mark(str((b as Dictionary).get("entry", "")))
	gs.last_port = port_id
	cal.from_dict({"year": 1266, "month": 3, "day": 15})
	crew.from_dict({})
	eco.from_dict({})
	fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	fleet.add_ship("keel_boat", "福船试航")
	fleet.ships[0]["crew"] = 20
	fleet.at_sea = false
	gm.depart_permit = false
	gm.depart_note = ""


func _run_guarded() -> void:
	await _run()
	if not _run_done:
		quit(1)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var cine_src: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)

	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	var crew := root.get_node("Crew")
	var eco := root.get_node("Economy")

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _settle(6)

	# --- Suite 1: 泉州（默认坊市→回岸带）与福州（传统岸带）双轨入口 & 1280×720 零越界重叠 & 守城/终局屏蔽 ---
	print("== S1 岸带双轨入口与 1280×720 布局")
	for pid in ["quanzhou", "fuzhou"]:
		_reset_port(gs, gm, cal, fleet, crew, eco, pid)
		main.load_scene(pid)
		await _settle(4)
		if pid == "quanzhou":
			var tmv_def: Control = main.get("_town_map_view")
			var btn_t3d := _find_button_by_name(tmv_def, "BtnLeavePort3D")
			_check(tmv_def != null and tmv_def.visible and btn_t3d != null and btn_t3d.text == "亲航", "quanzhou 默认弹出坊市且底栏含「亲航」钮")
			main.call("_on_town_return_shore")
			await _settle(3)
		var btn_classic := _find_button_by_text(main.port_mode, "看风")
		var btn_3d := _find_button_by_name(main.port_mode, "SailOpenSea3D")
		_check(btn_classic != null and btn_3d != null and btn_3d.text == "亲航", "%s 岸带同时显示「看风」与「亲航」" % pid)
		var actions: Node = main.port_mode.find_child("ShoreActions", true, false)
		var vis_rects: Array[Rect2] = []
		var bad_bounds := 0
		var overlaps := 0
		if actions != null:
			for c in actions.get_children():
				if c is Button and (c as Control).visible:
					var r := (c as Control).get_global_rect()
					if r.position.x < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
						bad_bounds += 1
					for pr in vis_rects:
						if r.intersects(pr):
							overlaps += 1
					vis_rects.append(r)
		_check(bad_bounds == 0 and overlaps == 0, "%s 1280×720 ShoreActions 零越界零重叠 (越界=%d 重叠=%d)" % [pid, bad_bounds, overlaps])
		if pid == "quanzhou":
			await _save_shot("01_shore_quanzhou_3d_entry.png")

	# 守城态（兴化军围城，须设 renamed_wenlong + 1276-11 兴化 besieged）与终局态不出「亲航」
	_reset_port(gs, gm, cal, fleet, crew, eco, "xinghua")
	gs.flags["renamed_wenlong"] = true
	cal.from_dict({"year": 1276, "month": 11, "day": 15})
	gs.siege_begin()
	main.load_scene("xinghua")
	await _settle(4)
	_check(str(main._shore_mode) == "siege" and _find_button_by_name(main.port_mode, "SailOpenSea3D") == null, "守城态不渲染「亲航」")
	gs.siege = {}
	gs.flags.erase("renamed_wenlong")
	gs.finish("测试终局", "")
	main.load_scene("quanzhou")
	await _settle(4)
	_check(_find_button_by_name(main.port_mode, "SailOpenSea3D") == null, "终局态不渲染「亲航」")
	_suites.append("S1")

	# --- Suite 2: 出港门槛拦截一致性 ---
	print("== S2 出港门槛拦截（终局/缺水手/缺水粮）")
	_reset_port(gs, gm, cal, fleet, crew, eco, "quanzhou")
	gs.finish("测试终局", "")
	var r_end: Dictionary = main.call("_on_set_sail_3d", false)
	_check(not bool(r_end.get("ok", true)) and str(r_end.get("reason", "")) == "ended" and not fleet.at_sea, "终局态拦截亲航")

	_reset_port(gs, gm, cal, fleet, crew, eco, "quanzhou")
	fleet.ships[0]["crew"] = 0
	var r_crew: Dictionary = main.call("_on_set_sail_3d", false)
	_check(not bool(r_crew.get("ok", true)) and str(r_crew.get("reason", "")) == "crew" and not fleet.at_sea, "缺水手拦截亲航")

	_reset_port(gs, gm, cal, fleet, crew, eco, "quanzhou")
	fleet.water = 0
	fleet.food = 0
	var r_sup: Dictionary = main.call("_on_set_sail_3d", false)
	_check(not bool(r_sup.get("ok", true)) and str(r_sup.get("reason", "")) == "supply" and not fleet.at_sea, "水粮不足两日拦截亲航")
	_suites.append("S2")

	# --- Suite 3: 放行 -> OpenSea3D 开局 -> 靠港回 Main 闭环 ---
	print("== S3 验引放行与 OpenSea3D 往返闭环")
	_reset_port(gs, gm, cal, fleet, crew, eco, "quanzhou")
	var r_ok: Dictionary = main.call("_on_set_sail_3d", false)
	_check(bool(r_ok.get("ok", false)) and fleet.at_sea and str(gm.depart_note) != "", "条件充足时放行并置 Fleet.at_sea=true 且写入 depart_note")
	_check(bool(main.has_method("_on_town_leave_port_3d")), "Main.gd 暴露 _on_town_leave_port_3d 回调")

	# 验证泉州坊市底栏「亲航」按钮与信号
	main.load_scene("quanzhou")
	await _settle(3)
	main.call("_open_town_map", "houzhu_dock")
	await _settle(3)
	var tmv: Control = main.get("_town_map_view")
	var btn_town_3d := _find_button_by_name(tmv, "BtnLeavePort3D")
	_check(btn_town_3d != null and btn_town_3d.text == "亲航", "泉州坊市底栏含「亲航」按钮")
	var sig_hit := {"n": 0}
	if tmv != null:
		tmv.connect("leave_port_3d_requested", func() -> void: sig_hit["n"] += 1)
	if btn_town_3d != null:
		btn_town_3d.pressed.emit()
	_check(int(sig_hit["n"]) >= 1, "点击坊市「亲航」触发 leave_port_3d_requested 信号")
	main.call("_close_town_map", true)
	_suites.append("S3")

	# 切出 Main，实例化 OpenSea3D 验证以 last_port=quanzhou 起航 & 靠港闭环
	print("== S4 OpenSea3D 起航与靠港闭环")
	main.queue_free()
	await _settle(3)
	_reset_port(gs, gm, cal, fleet, crew, eco, "quanzhou")
	fleet.at_sea = true
	var sea3d: Node = (load("res://scenes/OpenSea3D.tscn") as PackedScene).instantiate()
	root.add_child(sea3d)
	await _settle(6)
	var diag: Dictionary = sea3d.call("get_diagnostics")
	_check(bool(diag.get("initialized", false)) and str(diag.get("target_port_id", "")) != "quanzhou", "OpenSea3D 自泉州起航且目标港不自指 (%s)" % str(diag.get("target_port_id", "")))
	await _save_shot("02_opensea_from_main.png")
	sea3d.call("teleport_near_port", "xinghua_harbor", Vector2.ZERO)
	sea3d.call("set_target_port", "xinghua_harbor")
	var docked: Array[String] = []
	sea3d.connect("port_docked", func(pid: String) -> void: docked.append(pid))
	var d_pid: String = str(sea3d.call("trigger_dock", false))
	_check(d_pid == "xinghua_harbor" and docked.has("xinghua_harbor"), "OpenSea3D 靠港发出 port_docked('xinghua_harbor')")
	sea3d.queue_free()
	await _settle(3)
	_suites.append("S4")

	# --- Suite 5: CombatSwitches 默认关与 override 辅助方法 ---
	print("== S5 CombatSwitches 默认与 SeaChart 无头保护")
	CombatSwitchesScript.reset()
	_check(not bool(CombatSwitchesScript.DEFAULTS.get("combat_3d_stage", true)), "DEFAULTS.combat_3d_stage 保持 false")
	_check(not CombatSwitchesScript.has_override("combat_3d_stage"), "reset 后无 override")
	CombatSwitchesScript.set_on("combat_3d_stage", true)
	_check(CombatSwitchesScript.has_override("combat_3d_stage") and CombatSwitchesScript.on("combat_3d_stage"), "set_on 登记 override 且生效")
	CombatSwitchesScript.clear_override("combat_3d_stage")
	_check(not CombatSwitchesScript.has_override("combat_3d_stage") and not CombatSwitchesScript.on("combat_3d_stage"), "clear_override 后回落默认值 false")
	# headless 下 SeaChart._stage3d_before_battle 不改写开关
	var sc_node: Node = (load("res://scripts/SeaChart.gd") as GDScript).new()
	sc_node.call("_stage3d_before_battle")
	if DisplayServer.get_name() == "headless":
		_check(not CombatSwitchesScript.on("combat_3d_stage"), "headless 下 SeaChart._stage3d_before_battle 保持 false")
	else:
		_check(CombatSwitchesScript.on("combat_3d_stage"), "有窗口实机下 SeaChart._stage3d_before_battle 自动开启 3D 海战")
		sc_node.call("_stage3d_after_battle")
		_check(not CombatSwitchesScript.has_override("combat_3d_stage"), "战毕 _stage3d_after_battle 精准清掉自动 override")
	sc_node.free()
	_suites.append("S5")

	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("qa_main_3d_entry_probe: %s suites=%d passes=%d fails=%d" % ["PASS" if _fails == 0 else "FAIL", _suites.size(), _passes, _fails])
	_run_done = true
	quit(0 if _fails == 0 else 1)
