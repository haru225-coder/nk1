extends SceneTree
## AB 联合地平线视觉专项探针（headless + 有窗口截图双模）。
## 覆盖：
##   A. SeaAtmosphere.horizon_profile_for 5 档海域/天气区分 + 全局随机流零消耗 + ChartAtmosphereLayer.horizon_haze 递增
##   B. WorldMap（泉州闽海晴 / 东海外洋劲风 / 崖山雾天）层级、远屿开关、近景淡退、接舷 focus 及 SeaChart 三策远岚联动
##   C. 有窗口导出 5 张 1280x720 对比截图（-- --shots <dir>）
## 用法：
##   无头：godot --headless --path . -s res://tools/qa_sea_horizon_probe.gd
##   截图：godot --path . -s res://tools/qa_sea_horizon_probe.gd -- --shots <输出目录>
## 末行 QA_SEA_HORIZON PASS|FAIL cases=N fails=M；fails>0 退 1；本进程 SCRIPT ERROR 也判红。

const TAG := "QA_SEA_HORIZON"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const CombatStage := preload("res://tools/combat_probe_stage.gd")
const AtmosScript := preload("res://scripts/combat/SeaAtmosphere.gd")
const ChartAtmosScript := preload("res://scripts/chart/ChartAtmosphereLayer.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _shots_dir := ""
var _cam: Camera2D = null


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	_parse_args()
	call_deferred("_run_guarded")


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--shots" and i + 1 < args.size():
			_shots_dir = args[i + 1]


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_check(false, "主流程跑到收尾（%s）" % _tally.abort_note())
		_report()


func _check(ok: bool, msg: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		_fails += 1
		print("  ✗ " + msg)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _secs(s: float) -> void:
	await create_timer(s).timeout


func _run() -> void:
	root.size = VIEW
	var is_headless := (DisplayServer.get_name() == "headless")
	if _shots_dir != "" and not is_headless:
		DirAccess.make_dir_recursive_absolute(_shots_dir)

	print("== A、纯逻辑海域/天气区分与确定性校验（headless=%s）" % str(is_headless))
	_sec_profiles()

	print("== B、WorldMap 三海域实景地平线与拉近/接舷淡退")
	await _sec_worldmap(is_headless)

	print("== C、SeaChart 外洋海天远岚三策联动")
	await _sec_seachart(is_headless)

	_report()


func _sec_profiles() -> void:
	var p_min: Dictionary = AtmosScript.horizon_profile_for("min", "clear", "泉州外海", 0.55)
	var p_kuro_clear: Dictionary = AtmosScript.horizon_profile_for("kuroshio", "clear", "东海外洋", 0.55)
	var p_nan_clear: Dictionary = AtmosScript.horizon_profile_for("nanhai", "clear", "占城外海", 0.55)
	var p_kuro_gale: Dictionary = AtmosScript.horizon_profile_for("kuroshio", "clear", "东海外洋", 0.78)
	var p_yashan: Dictionary = AtmosScript.horizon_profile_for("open", "fog", "崖山海面", 0.70)

	_check(
		str(p_min["preset_id"]) == "coastal_clear" and float(p_min["island_amount"]) > 0.4,
		"闽海晴天呈 coastal_clear 且带远屿剪影（island=%.2f）" % float(p_min["island_amount"])
	)
	_check(
		str(p_kuro_clear["preset_id"]) == "open_clear" and float(p_kuro_clear["island_amount"]) == 0.0,
		"东海外洋晴天呈 open_clear 且纯水天一色（island=%.2f）" % float(p_kuro_clear["island_amount"])
	)
	_check(
		float(p_nan_clear["island_amount"]) == 0.0,
		"南海晴天纯水天一色（island=%.2f）" % float(p_nan_clear["island_amount"])
	)
	_check(
		str(p_kuro_gale["preset_id"]) == "gale" and float(p_kuro_gale["island_amount"]) == 0.0,
		"东海外洋劲风呈 gale 且纯水天一色（island=%.2f）" % float(p_kuro_gale["island_amount"])
	)
	_check(
		str(p_yashan["preset_id"]) == "yashan_fog" and float(p_yashan["island_amount"]) > 0.5 and float(p_yashan["fog_amount"]) > 0.5,
		"崖山雾天呈 yashan_fog（island=%.2f fog=%.2f）" % [float(p_yashan["island_amount"]), float(p_yashan["fog_amount"])]
	)

	# 全局随机流确定性校验：调用地平线计算绝不消耗全局随机流
	seed(1260)
	var want := randi()
	seed(1260)
	AtmosScript.horizon_profile_for("min", "clear", "泉州外海", 0.55)
	AtmosScript.horizon_profile_for("kuroshio", "clear", "东海外洋", 0.55)
	AtmosScript.horizon_profile_for("nanhai", "clear", "占城外海", 0.55)
	AtmosScript.horizon_profile_for("kuroshio", "clear", "东海外洋", 0.78)
	AtmosScript.horizon_profile_for("open", "fog", "崖山海面", 0.70)
	var got := randi()
	_check(got == want, "horizon_profile_for 零消耗全局随机流（%d == %d）" % [got, want])

	# 海图三策远岚递增
	var c_coast: Dictionary = ChartAtmosScript.profile_for_order(2)
	var c_rumb: Dictionary = ChartAtmosScript.profile_for_order(0)
	var c_off: Dictionary = ChartAtmosScript.profile_for_order(1)
	_check(
		is_equal_approx(float(c_coast["horizon_haze"]), 0.14)
		and is_equal_approx(float(c_rumb["horizon_haze"]), 0.22)
		and is_equal_approx(float(c_off["horizon_haze"]), 0.38)
		and float(c_coast["horizon_haze"]) < float(c_rumb["horizon_haze"])
		and float(c_rumb["horizon_haze"]) < float(c_off["horizon_haze"]),
		"海图三策海天远岚严格递增（coast=%.2f rumb=%.2f offshore=%.2f）" % [
			float(c_coast["horizon_haze"]), float(c_rumb["horizon_haze"]), float(c_off["horizon_haze"]),
		]
	)


func _spawn_battle(sea_name: String, wind_bearing: float, wind_strength: float) -> Dictionary:
	var gm: Node = root.get_node_or_null("GameManager")
	var fleet: Node = root.get_node_or_null("Fleet")
	if fleet != null:
		fleet.set("ships", [{"type": "fuchuan", "name": "福船", "crew": 80,
			"sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 200, "max_durability": 200}])
		fleet.set("morale", 70)
	gm.pending_battle = {
		"battle": true, "power": 300.0, "player_power": 400.0,
		"enemy": [{"type": "sea_falcon", "count": 2}], "sea_name": sea_name,
		"sea_seed": 7, "wind_bearing": wind_bearing, "wind_strength": wind_strength,
		"source": {"scene": "sea_horizon_probe"},
	}
	var wm: Node2D = (load("res://scenes/WorldMap.tscn") as PackedScene).instantiate()
	root.add_child(wm)
	var wm_ref: WeakRef = weakref(wm)
	CombatStage.freeze_enemy_fire(wm)
	var ship: Node2D = wm.get("ship")
	var foes: Array = []
	for c in wm.get_children():
		if String(c.name).begins_with("PirateShip"):
			foes.append(c)
	_park(ship, foes)
	await CombatStage.wait_until(self, func() -> bool: return CombatStage.letterbox_under(self, wm_ref.get_ref()) == null, 8000)
	await _frames(8)
	_park(ship, foes)
	await _frames(6)
	return {"wm": wm, "ship": ship, "foes": foes, "gm": gm}


func _park(ship: Node2D, foes: Array) -> void:
	if ship == null or not is_instance_valid(ship):
		return
	var offs := [Vector2(280, 90), Vector2(-320, 120)]
	for i in range(foes.size()):
		var f: Node2D = foes[i]
		if f == null or not is_instance_valid(f):
			continue
		f.global_position = ship.global_position + offs[i % offs.size()]
		if f is CharacterBody2D:
			(f as CharacterBody2D).velocity = Vector2.ZERO
		var wp := f.get_node_or_null("WakeParticles") as CPUParticles2D
		if wp != null:
			wp.restart()
			wp.emitting = false


func _take_cam(wm: Node, at: Vector2, zoom: float) -> void:
	if _cam == null or not is_instance_valid(_cam):
		_cam = Camera2D.new()
		_cam.name = "HorizonProbeCam"
		wm.add_child(_cam)
	elif _cam.get_parent() != wm:
		if _cam.get_parent() != null:
			_cam.get_parent().remove_child(_cam)
		wm.add_child(_cam)
	_cam.global_position = at
	_cam.zoom = Vector2(zoom, zoom)
	_cam.make_current()


func _release_cam(wm: Node) -> void:
	if _cam != null and is_instance_valid(_cam):
		if _cam.get_parent() == wm:
			wm.remove_child(_cam)
		_cam.queue_free()
	_cam = null


func _save_shot(name: String) -> void:
	if _shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(4)
	await RenderingServer.frame_post_draw
	var path := _shots_dir.path_join(name)
	var err := root.get_texture().get_image().save_png(path)
	_check(err == OK, "导出截图 %s（err=%d）" % [name, err])


func _sec_worldmap(is_headless: bool) -> void:
	# 1. 泉州闽海晴（wind_strength=72 低于大风两散线 98）
	var s1 := await _spawn_battle("泉州外海", 60.0, 72.0)
	var wm1: Node2D = s1["wm"]
	var ship1: Node2D = s1["ship"]
	var foes1: Array = s1["foes"]
	var atm1: Node = wm1.get_node_or_null("SeaAtmosphere")
	var haze_layer: Node = wm1.get_node_or_null("SeaHaze")
	var hud_layer: Node = wm1.get_node_or_null("CanvasLayer")
	_check(atm1 != null and haze_layer != null and hud_layer != null and haze_layer.get_index() < hud_layer.get_index(),
		"SeaHaze 位于 HUD CanvasLayer 之下（idx=%d < hud=%d）" % [
			haze_layer.get_index() if haze_layer != null else -1,
			hud_layer.get_index() if hud_layer != null else -1,
		])
	_take_cam(wm1, ship1.global_position + Vector2(0, -140), 0.46)
	await _frames(8)
	var hs1: Dictionary = atm1.call("get_horizon_state")
	_check(
		str(hs1.get("region_id", "")) == "min"
		and float(hs1.get("island_amount", 0.0)) > 0.4
		and float(hs1.get("horizon_amount", 0.0)) > 0.9,
		"泉州闽海宽景：region=%s island=%.2f horizon=%.2f" % [
			str(hs1.get("region_id", "")), float(hs1.get("island_amount", 0.0)), float(hs1.get("horizon_amount", 0.0)),
		]
	)
	if not is_headless:
		await _save_shot("h_01_combat_coastal_min.png")

	# 近景拉近淡退验证
	_take_cam(wm1, ship1.global_position + Vector2(40, 0), 1.4)
	await _frames(8)
	var hs_close: Dictionary = atm1.call("get_horizon_state")
	_check(float(hs_close.get("horizon_amount", 1.0)) < 0.05,
		"拉近镜头 zoom=1.40 时地平线自动淡退（horizon=%.3f）" % float(hs_close.get("horizon_amount", 1.0)))
	if not is_headless:
		await _save_shot("h_04_combat_close_fade.png")

	# 接舷 focus 验证
	if not foes1.is_empty() and is_instance_valid(foes1[0]):
		AtmosScript.boarding_drama(wm1, ship1, foes1[0])
		await _frames(4)
		var hs_focus: Dictionary = atm1.call("get_horizon_state")
		_check(float(hs_focus.get("focus", 0.0)) >= 0.95,
			"接舷触发 focus 收紧并淡退地平线（focus=%.2f）" % float(hs_focus.get("focus", 0.0)))

	_release_cam(wm1)
	CombatStage.teardown(self, wm1, s1["gm"])
	await _secs(0.1)

	# 2. 东海外洋（SeaState.REGIONS 中匹配「博多」→ kuroshio；wind_strength=95 低于 98，不触发两散）
	var s2 := await _spawn_battle("博多外海", 225.0, 95.0)
	var wm2: Node2D = s2["wm"]
	var ship2: Node2D = s2["ship"]
	var atm2: Node = wm2.get_node_or_null("SeaAtmosphere")
	_take_cam(wm2, ship2.global_position + Vector2(0, -140), 0.46)
	await _frames(8)
	var hs2: Dictionary = atm2.call("get_horizon_state")
	_check(
		str(hs2.get("region_id", "")) == "kuroshio"
		and float(hs2.get("island_amount", 1.0)) == 0.0,
		"东海外洋（博多）劲风：region=%s preset=%s island=%.2f（纯水天一色）" % [
			str(hs2.get("region_id", "")), str(hs2.get("preset_id", "")), float(hs2.get("island_amount", 1.0)),
		]
	)
	if not is_headless:
		await _save_shot("h_02_combat_open_sea.png")
	_release_cam(wm2)
	CombatStage.teardown(self, wm2, s2["gm"])
	await _secs(0.1)

	# 3. 崖山港湾雾天
	var s3 := await _spawn_battle("崖山海面", 210.0, 82.0)
	var wm3: Node2D = s3["wm"]
	var ship3: Node2D = s3["ship"]
	var atm3: Node = wm3.get_node_or_null("SeaAtmosphere")
	_take_cam(wm3, ship3.global_position + Vector2(0, -140), 0.46)
	await _frames(8)
	var hs3: Dictionary = atm3.call("get_horizon_state")
	_check(
		str(hs3.get("preset_id", "")) == "yashan_fog"
		and float(hs3.get("island_amount", 0.0)) > 0.5
		and float(hs3.get("fog_amount", 0.0)) > 0.5,
		"崖山雾天：preset=%s island=%.2f fog=%.2f" % [
			str(hs3.get("preset_id", "")), float(hs3.get("island_amount", 0.0)), float(hs3.get("fog_amount", 0.0)),
		]
	)
	if not is_headless:
		await _save_shot("h_03_combat_yashan_fog.png")
	_release_cam(wm3)
	CombatStage.teardown(self, wm3, s3["gm"])
	await _secs(0.1)


func _sec_seachart(is_headless: bool) -> void:
	var cine: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine != null:
		cine.set("auto_opening", false)
		cine.set("opening_seen", true)
	var gs: Node = root.get_node_or_null("GameState")
	var cal: Node = root.get_node_or_null("Calendar")
	var fleet: Node = root.get_node_or_null("Fleet")
	if gs == null or cal == null or fleet == null:
		_check(false, "autoload 不全")
		return

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(6)
	gs.chapter = 4
	gs.last_port = "quanzhou"
	gs.draft_salt = 0
	fleet.from_dict({"ships": [], "water": 600, "food": 600})
	fleet.add_ship("keel_boat", "旗舰")
	cal.from_dict({"year": 1260, "month": 11, "day": 1})

	var chart: Control = (load("res://scenes/SeaChart.tscn") as PackedScene).instantiate()
	root.add_child(chart)
	await _frames(14)

	var map: Node = chart.get("map")
	var atmos: Node = map.get("atmosphere_layer") if map != null else null
	var l_labels: Node = map.get("layer_labels") if map != null else null
	var l_ports: Node = map.get("layer_ports") if map != null else null
	var ship: Node = map.get("ship") if map != null else null
	_check(
		atmos != null and l_labels != null and l_ports != null and ship != null
		and atmos.get_index() < l_labels.get_index()
		and atmos.get_index() < l_ports.get_index()
		and atmos.get_index() < ship.get_index(),
		"海图氛围远岚层严格位于地名 / 港名 / 船标 / 罗盘之下"
	)

	var vals := {}
	for pair in [[2, "coast", 0.14], [0, "rumb", 0.22], [1, "offshore", 0.38]]:
		chart.call("_on_order_pressed", int(pair[0]))
		map.call("set_course_order_atmosphere", int(pair[0]), true)
		await _frames(2)
		var st: Dictionary = atmos.call("get_state")
		vals[str(pair[1])] = float(st.get("horizon_haze", -1.0))
	_check(
		is_equal_approx(float(vals["coast"]), 0.14)
		and is_equal_approx(float(vals["rumb"]), 0.22)
		and is_equal_approx(float(vals["offshore"]), 0.38),
		"海图三策切换同步更新 horizon_haze（%s）" % str(vals)
	)

	if not is_headless:
		var hand: PackedStringArray = chart.get("_hand")
		if not hand.is_empty():
			chart.call("_select_heading", hand[0])
		chart.call("_on_order_pressed", 1)
		map.call("set_course_order_atmosphere", 1, true)
		await _frames(10)
		await _save_shot("h_05_seachart_offshore_haze.png")

	root.remove_child(chart)
	chart.free()
	root.remove_child(main)
	main.free()


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
