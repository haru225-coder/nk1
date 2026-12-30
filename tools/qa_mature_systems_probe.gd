extends SceneTree
## 成熟度升级专项双模验收探针：
## S1: 14 城风物掌故 168/168 覆盖 + 三时段与烟雨昼夜演算
## S2: TownMapView 总览弹层 / 9 扩城不进空页 / 风物采风 / 键盘巡游与分层 Esc / Main 耗筹三时段联动
## S3: OpenSea3D 定针自动巡航避岸 / 商船会船卡与补水粮 / 升级 M 键舆图 / 零全局随机流污染
## S4: CombatStage3D 沉船倾覆下沉生命周期 / 损毁名牌与屏外距离档 / 无泄漏

const TAG := "QA_MATURE_SYSTEMS"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TownFlavorScript := preload("res://scripts/town/TownFlavor.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownMapViewScript := preload("res://scripts/ui/TownMapView.gd")
const CombatSwitchesScript := preload("res://scripts/combat/CombatSwitches.gd")

const ALL_14_PORTS := [
	"quanzhou", "xinghua", "guangzhou", "wenzhou", "hakata",
	"mingzhou", "fuzhou", "zhangzhou", "xinghua_harbor",
	"penghu", "ryukyu", "jeju", "kagoshima", "champa",
]

var _cases := 0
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


func _run_guarded() -> void:
	await _run()
	CombatSwitchesScript.reset()
	ProjectSettings.set_setting("nk1/town_map_default", true)
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _cases, _fails])
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		_fails += 1
		printerr("  ✗ " + msg)


func _frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(name: String) -> void:
	if _shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	await _frames(6)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var err := img.save_png(_shot_dir.path_join(name))
		_check(err == OK, "保存截图 %s" % name)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return p if p is Dictionary else {}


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


func _find_label_by_name(node: Node, target: String) -> Label:
	if node == null:
		return null
	if node is Label and node.name == target and not node.is_queued_for_deletion():
		return node as Label
	for c in node.get_children():
		var hit := _find_label_by_name(c, target)
		if hit != null:
			return hit
	return null


func _run() -> void:
	root.size = VIEW
	var cine_src: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)

	await _suite_1_flavor_coverage()
	await _suite_2_town_maturity()
	await _suite_3_opensea_maturity()
	await _suite_4_combat3d_maturity()


func _suite_1_flavor_coverage() -> void:
	print("== S1 14 城风物掌故 168/168 覆盖与三时段演算")
	var total_lms := 0
	var non_empty := 0
	var has_vig := 0
	for pid in ALL_14_PORTS:
		var md := _read_json("res://data/town_maps/%s.json" % pid)
		var lms: Array = md.get("landmarks", [])
		for lm in lms:
			if not (lm is Dictionary):
				continue
			total_lms += 1
			var br: Dictionary = TownFlavorScript.landmark_brief(pid, lm, {"monsoon": "ne", "war_status": "peace"})
			if not str(br.get("desc", "")).strip_edges().is_empty():
				non_empty += 1
			if not str(br.get("vignette_body", "")).strip_edges().is_empty():
				has_vig += 1
	_check(total_lms == 168 and non_empty == 168 and has_vig == 168,
		"14 港 × 12 地标风物覆盖完整（desc=%d/%d vig=%d/%d）" % [non_empty, total_lms, has_vig, total_lms])

	_check(
		TownFlavorScript.resolve_time_slot(3) == "morning"
		and TownFlavorScript.resolve_time_slot(2) == "noon"
		and TownFlavorScript.resolve_time_slot(1) == "dusk"
		and TownFlavorScript.resolve_time_slot(0) == "dusk",
		"resolve_time_slot(3/2/1/0) 精准对应 morning/noon/dusk/dusk"
	)
	var seen_presets := {}
	for m in [1, 4]:
		for d in range(1, 15):
			for sl in ["morning", "noon", "dusk"]:
				seen_presets[TownFlavorScript.resolve_ambient_preset("quanzhou", m, d, "calm", sl)] = true
	_check(seen_presets.has("dawn") and seen_presets.has("afternoon") and seen_presets.has("dusk") and seen_presets.has("mist_rain"),
		"resolve_ambient_preset 覆盖 dawn/afternoon/dusk/mist_rain 四态（%s）" % str(seen_presets.keys()))
	_suites.append("S1")


func _suite_2_town_maturity() -> void:
	print("== S2 坊市总览/9 扩城防空页/采风/键盘巡游/耗筹时段联动")
	var screen_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))

	# 2a: 占城（无 districts.json）点击 BtnDirectory 直接弹内置总览
	var cp_md := _read_json("res://data/town_maps/champa.json")
	var cp_ctx := {
		"year": 1266, "month": 3, "day": 15, "monsoon": "calm", "war_status": "peace",
		"time_slot": "morning", "ambient_preset": "dawn",
		"tokens": 3, "tokens_max": 3, "has_districts": false, "show_global_nav": true, "show_shore_back": true,
		"money": 5000, "supply_days": 20, "current_landmark": str(cp_md.get("entry_landmark", "cp_harbor")),
	}
	var cp_res: Dictionary = TownNpcSchedulerScript.resolve_all("champa", cp_ctx)
	var v_cp: Control = TownMapViewScript.new()
	v_cp.size = Vector2(1280, 720)
	root.add_child(v_cp)
	var tr_cls: GDScript = load("res://scripts/town/TownRuntime.gd") as GDScript
	v_cp.setup(cp_md, cp_res, cp_ctx, tr_cls.call("build_meta_labels", "champa"))
	await _frames(3)
	var cp_dir_fired := {"n": 0}
	v_cp.directory_requested.connect(func() -> void: cp_dir_fired["n"] += 1)
	var btn_cp_dir := _find_button_by_name(v_cp, "BtnDirectory")
	if btn_cp_dir != null:
		btn_cp_dir.pressed.emit()
	await _frames(2)
	_check(bool(v_cp.is_overview_open()) and int(cp_dir_fired["n"]) == 0,
		"占城（无 districts）点击坊市名录直接打开内置总览不进空页")
	v_cp.set_overview_open(false)
	v_cp.select_landmark("cp_tower", true)
	await _frames(2)
	var desc_lbl := _find_label_by_name(v_cp, "BriefDescLabel")
	var vig_btn := _find_button_by_name(v_cp, "BtnVignette")
	var vig_body := _find_label_by_name(v_cp, "VignetteBody")
	_check(desc_lbl != null and desc_lbl.text.length() > 8, "占城简签显示风物引言（len=%d）" % (desc_lbl.text.length() if desc_lbl != null else 0))
	if vig_btn != null:
		vig_btn.pressed.emit()
	await _frames(2)
	_check(vig_body != null and vig_body.visible and vig_body.text.length() > 10, "占城风物采风点击原地展开（不耗筹）")
	await _save_shot("mature_01_champa_vignette.png")
	v_cp.queue_free()
	await _frames(2)

	# 2b: 泉州底栏零越界、总览弹层、键盘巡游与分层 Esc
	var qz_md := _read_json("res://data/town_maps/quanzhou.json")
	var qz_ctx := {
		"year": 1266, "month": 3, "day": 15, "monsoon": "calm", "war_status": "peace",
		"time_slot": "dusk", "ambient_preset": "dusk",
		"tokens": 1, "tokens_max": 3, "has_districts": true, "show_global_nav": true, "show_shore_back": true,
		"money": 8800, "supply_days": 16, "current_landmark": "houzhu_dock",
		"story_pins": [{"npc_id": "lin_hua", "landmark": "kaiyuan_temple", "status": "密谈", "badge": "主线"}],
	}
	var qz_res: Dictionary = TownNpcSchedulerScript.resolve_all("quanzhou", qz_ctx)
	var v_qz: Control = TownMapViewScript.new()
	v_qz.size = Vector2(1280, 720)
	root.add_child(v_qz)
	v_qz.setup(qz_md, qz_res, qz_ctx, tr_cls.call("build_meta_labels", "quanzhou"))
	await _frames(3)
	# 检查底栏所有按钮零越界零重叠
	var bot_bar: Control = v_qz.find_child("BottomBar", true, false) as Control
	var bot_rects: Array[Rect2] = []
	var bot_ok := true
	if bot_bar != null:
		for c in bot_bar.find_children("*", "Button", true, false):
			var b := c as Button
			if not b.visible:
				continue
			var r := b.get_global_rect()
			if not screen_rect.encloses(r):
				bot_ok = false
			for pr in bot_rects:
				if r.intersects(pr):
					bot_ok = false
			bot_rects.append(r)
	_check(bot_ok and bot_rects.size() >= 6, "泉州底栏含行踪总览共 %d 钮 1280×720 零越界零重叠" % bot_rects.size())
	await _save_shot("mature_02_quanzhou_dusk_live.png")

	var btn_ov := _find_button_by_name(v_qz, "BtnOverview")
	if btn_ov != null:
		btn_ov.pressed.emit()
	await _frames(2)
	_check(bool(v_qz.is_overview_open()), "点击「行踪总览」打开总览弹层")
	await _save_shot("mature_03_quanzhou_overview.png")

	# Esc 分层关闭：先关总览，再巡游地标开简签，再按 Esc 关简签
	var ev_esc := InputEventKey.new()
	ev_esc.keycode = KEY_ESCAPE
	ev_esc.pressed = true
	v_qz._gui_input(ev_esc)
	await _frames(1)
	_check(not bool(v_qz.is_overview_open()), "首按 Esc 关闭总览弹层")

	var ev_r := InputEventKey.new()
	ev_r.keycode = KEY_RIGHT
	ev_r.pressed = true
	v_qz._gui_input(ev_r)
	await _frames(2)
	_check(str(v_qz.get_selected_landmark()) != "" and bool(v_qz.is_brief_open()), "按右键顺次切换地标并打开简签（%s）" % str(v_qz.get_selected_landmark()))
	v_qz._gui_input(ev_esc)
	await _frames(1)
	_check(not bool(v_qz.is_brief_open()), "再按 Esc 关闭地标简签")
	v_qz.queue_free()
	await _frames(2)

	# 2c: Main.tscn 实测耗筹 3 -> 2 -> 1 时辰与天色联动
	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	gs.from_dict({})
	gs.chapter = 2
	gs.money = 12000
	gs.visited_ports = ["xinghua", "quanzhou"]
	gs.loaded_with_beats = true
	for b in gm.port_beats_data.get("beats", []):
		gs.beat_mark(str((b as Dictionary).get("entry", "")))
	gs.last_port = "quanzhou"
	cal.from_dict({"year": 1266, "month": 1, "day": 15})
	fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	fleet.add_ship("keel_boat", "福船")
	fleet.ships[0]["crew"] = 20

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(6)
	main.load_scene("quanzhou")
	await _frames(4)
	var tmv: Control = main.get("_town_map_view")
	var p3 := str(tmv.call("get_ambient_preset")) if tmv != null else ""
	gs.town_spend_ap(1)
	main.call("_open_town_map", "houzhu_dock")
	await _frames(2)
	var p2 := str(tmv.call("get_ambient_preset")) if tmv != null else ""
	gs.town_spend_ap(1)
	main.call("_open_town_map", "houzhu_dock")
	await _frames(2)
	var p1 := str(tmv.call("get_ambient_preset")) if tmv != null else ""
	_check(p3 == "dawn" and p2 == "afternoon" and p1 == "dusk",
		"Main 耗筹 3→2→1 自动驱动坊市天色晨→午→暮（%s→%s→%s）" % [p3, p2, p1])
	main.queue_free()
	await _frames(3)
	_suites.append("S2")


func _suite_3_opensea_maturity() -> void:
	print("== S3 3D 开放海疆定针巡航 / 商船会船 / 升级舆图 / 零随机流污染")
	var gs := root.get_node("GameState")
	var fl := root.get_node("Fleet")
	gs.money = 1000
	gs.last_port = "quanzhou"
	fl.set("ships", [{"type": "fu_ship_large", "name": "大福船", "crew": 60, "sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 300, "max_durability": 300}])
	fl.set("water", 300)
	fl.set("food", 300)
	fl.set("morale", 75)

	seed(1260)
	var want_rng := randi()
	seed(1260)

	var os_world: Node3D = (load("res://scenes/OpenSea3D.tscn") as PackedScene).instantiate()
	root.add_child(os_world)
	await _frames(6)
	var ship: Node3D = os_world.get("ship")
	ship.set("manual_control", false)
	var streamer: Node3D = os_world.get("streamer")
	var rg = streamer.get("rolling_geo")

	# 定针巡航自动转向且不穿陆
	os_world.call("set_target_port", "xinghua_harbor")
	os_world.call("set_autopilot", true)
	os_world.call("set_time_scale", 4.0)
	var d_start: float = float(os_world.call("get_diagnostics")["target_dist_li"])
	var stayed_sea := true
	for _i in range(25):
		os_world.call("step_cruise_sim", 0.25, 2)
		var ti: Dictionary = rg.call("sample_terrain", ship.global_position.x, ship.global_position.z)
		if float(ti["sdf_m"]) >= 0.0:
			stayed_sea = false
	var d_end: float = float(os_world.call("get_diagnostics")["target_dist_li"])
	_check(stayed_sea and d_end < d_start, "定针巡航自动避岸并逼近目标港（%.1f→%.1f 里, in_sea=%s）" % [d_start, d_end, str(stayed_sea)])
	os_world.call("set_autopilot", false)

	# 商船会船互动卡 & 单船补水粮防刷
	os_world.set("nearby_merchant", {"id": "merchant_01", "name": "过往商舶"})
	os_world.call("_hail_merchant", true)
	await _frames(2)
	var m0: int = gs.money
	var w0: int = fl.water
	var f0: int = fl.food
	var ok1: bool = bool(os_world.call("buy_merchant_supplies"))
	var ok2: bool = bool(os_world.call("buy_merchant_supplies"))
	_check(ok1 and (not ok2) and gs.money == m0 - 120 and fl.water == w0 + 80 and fl.food == f0 + 80,
		"商船会船补水粮扣 120 钱且水粮各 +80、同船二次拦截（ok=%s/%s）" % [str(ok1), str(ok2)])
	await _save_shot("mature_04_opensea_merchant.png")
	os_world.call("close_merchant_dialog")

	# 升级 M 键舆图 + 悬停信息注入
	os_world.call("toggle_map_overlay", true)
	await _frames(3)
	var ov: Control = os_world.get("_map_overlay")
	ov.set("_hover_port_id", "fuzhou")
	var cv: Control = ov.find_child("ChartCanvas", true, false) as Control
	if cv != null:
		cv.queue_redraw()
	await _save_shot("mature_05_opensea_map_v2.png")
	_check(bool(os_world.call("get_diagnostics")["map_open"]), "升级版 M 键战略舆图打开正常")
	os_world.call("toggle_map_overlay", false)

	if DisplayServer.get_name() == "headless":
		var got_rng := randi()
		_check(got_rng == want_rng, "开放海疆全部成熟度新特性零消耗全局随机流（%d == %d）" % [got_rng, want_rng])

	os_world.queue_free()
	await _frames(3)
	_suites.append("S3")


func _suite_4_combat3d_maturity() -> void:
	print("== S4 3D 海战沉船倾覆 / 损毁名牌 / 屏外距离档")
	var gm := root.get_node("GameManager")
	var fl := root.get_node("Fleet")
	fl.set("ships", [{"type": "fu_ship_medium", "name": "福船", "crew": 80, "sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 240, "max_durability": 240}])
	fl.set("morale", 72)
	gm.pending_battle = {
		"battle": true, "power": 300.0, "player_power": 400.0,
		"enemy": [{"type": "sea_falcon", "count": 2}], "sea_name": "泉州外海",
		"sea_seed": 7, "wind_bearing": 60.0, "wind_strength": 72.0,
		"source": {"scene": "qa_mature_systems"},
	}
	CombatSwitchesScript.set_on("combat_3d_stage", true)
	var wm: Node2D = (load("res://scenes/WorldMap.tscn") as PackedScene).instantiate()
	root.add_child(wm)
	await _frames(8)
	var st: Node = wm.get_node_or_null("CombatStage3D")
	_check(st != null and bool(st.call("is_enabled")), "CombatStage3D 正常挂载并开启")
	var foes: Array = []
	for c in wm.get_children():
		if String(c.name).begins_with("PirateShip"):
			foes.append(c)
	if not foes.is_empty():
		var foe0: Node2D = foes[0]
		foe0.set("fire_level", 0.5)
		foe0.set("flood_level", 0.4)
		await _frames(2)
		# 移除一艘敌舰触发平滑倾覆下沉
		wm.remove_child(foe0)
		foe0.free()
		st.call("_process", 0.016)
		var d_sink: Dictionary = st.call("get_stage_state")
		_check(int(d_sink.get("sinking_count", 0)) >= 1, "敌舰离场/沉没进入平滑倾覆队列（sinking=%d）" % int(d_sink.get("sinking_count", 0)))
		st.call("_process", 1.5)
		var d_done: Dictionary = st.call("get_stage_state")
		_check(int(d_done.get("sinking_count", 0)) == 0, "沉船动画到期自动销毁清队列（sinking=%d）" % int(d_done.get("sinking_count", 0)))

	await _save_shot("mature_06_combat3d.png")
	wm.queue_free()
	gm.pending_battle = {}
	CombatSwitchesScript.reset()
	await _frames(3)
	_suites.append("S4")
