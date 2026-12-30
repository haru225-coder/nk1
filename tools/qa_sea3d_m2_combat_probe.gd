extends SceneTree
## Milestone 3D-2（B 线：海战 WorldMap 接入 2026 真 3D 物理海疆舞台）双模验收探针。
## 无头模式验证：默认关闭零破坏、纯逻辑海域区分与零随机流消耗、开启 3D 同步船只/弹道/层序、F8 热切回 2D 精准还原。
## 有窗口模式（-- --shots <dir>）：导出 4 张 1280x720 3D 实景海战截图。

const TAG := "QA_SEA3D_M2"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const CombatStage := preload("res://tools/combat_probe_stage.gd")
const Stage3DScript := preload("res://scripts/sea3d/CombatStage3D.gd")
const Switches := preload("res://scripts/combat/CombatSwitches.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _shots_dir := ""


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
	Switches.reset()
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


func _save_shot(name: String) -> void:
	if _shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(8)
	await RenderingServer.frame_post_draw
	var path := _shots_dir.path_join(name)
	var err := root.get_texture().get_image().save_png(path)
	_check(err == OK, "导出截图 %s（err=%d）" % [name, err])


func _spawn_battle(sea_name: String, wind_bearing: float, wind_strength: float) -> Dictionary:
	var gm: Node = root.get_node_or_null("GameManager")
	var fleet: Node = root.get_node_or_null("Fleet")
	if fleet != null:
		fleet.set("ships", [{"type": "fu_ship_medium", "name": "福船", "crew": 80,
			"sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 240, "max_durability": 240}])
		fleet.set("morale", 72)
	gm.pending_battle = {
		"battle": true, "power": 300.0, "player_power": 400.0,
		"enemy": [{"type": "sea_falcon", "count": 2}], "sea_name": sea_name,
		"sea_seed": 7, "wind_bearing": wind_bearing, "wind_strength": wind_strength,
		"source": {"scene": "sea3d_m2_probe"},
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
	await _frames(6)
	_park(ship, foes)
	await _frames(6)
	return {"wm": wm, "ship": ship, "foes": foes, "gm": gm}


func _park(ship: Node2D, foes: Array) -> void:
	if ship == null or not is_instance_valid(ship):
		return
	var offs := [Vector2(-190, -290), Vector2(210, -340)]
	for i in range(foes.size()):
		var f: Node2D = foes[i]
		if f == null or not is_instance_valid(f):
			continue
		f.global_position = ship.global_position + offs[i % offs.size()]
		f.rotation = deg_to_rad(135.0 if i == 0 else -125.0)
		if f is CharacterBody2D:
			(f as CharacterBody2D).velocity = Vector2.ZERO


func _spawn_mock_volley(wm: Node2D, ship: Node2D, foes: Array) -> void:
	var cb_scene := load("res://scenes/Cannonball.tscn") as PackedScene
	if cb_scene == null or foes.is_empty():
		return
	for i in range(2):
		var foe: Node2D = foes[i % foes.size()]
		var from := ship.global_position + Vector2(0.0, -20.0)
		var to := foe.global_position
		var b: Area2D = cb_scene.instantiate()
		b.set("shooter", ship)
		b.call("configure", {
			"weapon": "huopao" if i == 0 else "nu",
			"name": "火砲" if i == 0 else "床子弩",
			"path": "lob" if i == 0 else "direct",
			"origin": from,
			"landing": to,
			"flight_time": 2.4,
			"low_from": 0.0,
			"apex": 165.0 if i == 0 else 0.0,
			"fire": 0.8 if i == 0 else 0.0,
			"hull": 10.0, "amount": 10.0, "crew": 0.0, "sail": 0.0, "splash": 0.0, "quality": 1.0, "heavy": (i == 0),
		})
		wm.add_child(b)


func _run() -> void:
	root.size = VIEW
	var is_headless := (DisplayServer.get_name() == "headless")
	if _shots_dir != "" and not is_headless:
		DirAccess.make_dir_recursive_absolute(_shots_dir)

	print("== A、默认双轨开关与纯静态海域映射（headless=%s）" % str(is_headless))
	_check(not Switches.on("combat_3d_stage"), "combat_3d_stage 默认关闭（零破坏既有 2D 门禁）")

	seed(1260)
	var want := randi()
	seed(1260)
	var l_min: Dictionary = Stage3DScript.sea_location_for("泉州外海", "min", "clear")
	var l_open: Dictionary = Stage3DScript.sea_location_for("博多外海", "kuroshio", "clear")
	var l_ya: Dictionary = Stage3DScript.sea_location_for("崖山海面", "open", "fog")
	var got := randi()
	_check(got == want, "sea_location_for 零消耗全局随机流（%d == %d）" % [got, want])
	_check(bool(l_min["has_coast"]) and str(l_min["weather_preset"]) == "clear", "闽海配置有真实海岸且晴朗")
	_check(not bool(l_open["has_coast"]), "东海外洋配置为纯水天一色无岸大洋")
	_check(bool(l_ya["has_coast"]) and str(l_ya["weather_preset"]) == "yashan_fog", "崖山海面配置为重雾有岸")

	print("== B、默认关闭进入 WorldMap（2D 原样完好）")
	Switches.set_on("combat_3d_stage", false)
	var s0 := await _spawn_battle("泉州外海", 60.0, 72.0)
	var wm0: Node2D = s0["wm"]
	var ocean0 := wm0.get_node_or_null("Ocean") as CanvasItem
	var haze0 := wm0.get_node_or_null("SeaHaze") as CanvasLayer
	_check(wm0.get_node_or_null("CombatStage3DLayer") == null and ocean0 != null and ocean0.visible and haze0 != null and haze0.visible,
		"默认关闭时未建 3D 层且 2D Ocean / SeaHaze 原样可见")
	CombatStage.teardown(self, wm0, s0["gm"])
	await _secs(0.1)

	print("== C、开启 combat_3d_stage 进入三海域真 3D 实景海战")
	Switches.set_on("combat_3d_stage", true)

	# 1. 泉州外海晴日
	var s1 := await _spawn_battle("泉州外海", 60.0, 72.0)
	var wm1: Node2D = s1["wm"]
	var st1: Node = Stage3DScript.of(wm1)
	_check(st1 != null, "泉州外海已挂载 CombatStage3D")
	var d1: Dictionary = st1.call("get_stage_state")
	_check(
		bool(d1["enabled"]) and bool(d1["has_coast"])
		and int(d1["layer_index"]) >= 0 and int(d1["layer_index"]) < int(d1["hud_index"])
		and int(d1["ship_count"]) >= 3 and int(d1["enemy_count"]) == 2,
		"3D 层位于 HUD 之下且同步旗舰+双敌（idx=%d<%d ships=%d foes=%d）" % [
			int(d1["layer_index"]), int(d1["hud_index"]), int(d1["ship_count"]), int(d1["enemy_count"]),
		]
	)
	var ocean1 := wm1.get_node_or_null("Ocean") as CanvasItem
	var haze1 := wm1.get_node_or_null("SeaHaze") as CanvasLayer
	_check(ocean1 != null and (not ocean1.visible) and haze1 != null and (not haze1.visible),
		"3D 开启时 2D Ocean / SeaHaze 已隐藏防重影")

	if not is_headless:
		st1.call("set_camera_orbit", 16.0, -16.0, 40.0, true)
		await _save_shot("c3d_01_min_coast_battle.png")
		st1.call("set_camera_orbit", -32.0, -34.0, 78.0, true)
		await _save_shot("c3d_04_tactical_high_angle.png")

	# 抛射弹丸 3D 同步校验
	_spawn_mock_volley(wm1, s1["ship"], s1["foes"])
	await _frames(4)
	var d_proj: Dictionary = st1.call("get_stage_state")
	_check(int(d_proj["projectile_count"]) >= 1, "3D 抛射火砲/矢石实时同步（proj=%d）" % int(d_proj["projectile_count"]))

	# 接舷拉近 & 脱钩恢复巡航距校验
	var orig_dist := float((st1.get("_rig_cam") as Node).get("target_dist"))
	wm1.set("boarding", true)
	st1.call("_process", 0.016)
	var board_dist := float((st1.get("_rig_cam") as Node).get("target_dist"))
	wm1.set("boarding", false)
	st1.call("_process", 0.016)
	var restore_dist := float((st1.get("_rig_cam") as Node).get("target_dist"))
	_check(absf(board_dist - 24.0) < 0.1 and absf(restore_dist - orig_dist) < 0.1,
		"接舷拉近 24m 并在退出后恢复巡航距（%.1f→%.1f→%.1f）" % [orig_dist, board_dist, restore_dist])

	# 屏外敌舰方位标校验（将敌舰拉到镜头后方触发离屏指示）
	var foes1: Array = s1["foes"]
	if not foes1.is_empty() and is_instance_valid(foes1[0]):
		var saved_fpos: Vector2 = (foes1[0] as Node2D).global_position
		(foes1[0] as Node2D).global_position = (s1["ship"] as Node2D).global_position + Vector2(0.0, 2600.0)
		await _frames(4)
		var ov := st1.get("_overlay") as Control
		if ov != null:
			ov.queue_redraw()
		await _frames(2)
		var d_off: Dictionary = st1.call("get_stage_state")
		_check(int(d_off.get("offscreen_indicators", 0)) >= 1,
			"镜头后方敌舰生成屏外朱砂方位标（count=%d）" % int(d_off.get("offscreen_indicators", 0)))
		(foes1[0] as Node2D).global_position = saved_fpos
		await _frames(2)

	# 热切回 2D 还原校验
	st1.call("set_enabled", false)
	await _frames(2)
	var spr1 := (s1["ship"] as Node).get_node_or_null("Sprite2D") as CanvasItem
	_check(ocean1.visible and haze1.visible and spr1 != null and spr1.visible,
		"热切回 2D 后 Ocean / SeaHaze / 旗舰 Sprite2D 精准恢复可见")
	CombatStage.teardown(self, wm1, s1["gm"])
	await _secs(0.1)

	# 2. 博多东海外洋（无岸 + 齐射截图）
	var s2 := await _spawn_battle("博多外海", 225.0, 88.0)
	var wm2: Node2D = s2["wm"]
	var st2: Node = Stage3DScript.of(wm2)
	var d2: Dictionary = st2.call("get_stage_state")
	_check(bool(d2["enabled"]) and (not bool(d2["has_coast"])), "东海外洋为纯水天一色无岸 3D 海战")
	_spawn_mock_volley(wm2, s2["ship"], s2["foes"])
	await _frames(28)
	if not is_headless:
		st2.call("set_camera_orbit", 36.0, -14.0, 42.0, true)
		await _save_shot("c3d_02_open_sea_volley.png")
	CombatStage.teardown(self, wm2, s2["gm"])
	await _secs(0.1)

	# 3. 崖山重雾海面
	var s3 := await _spawn_battle("崖山海面", 210.0, 76.0)
	var wm3: Node2D = s3["wm"]
	var st3: Node = Stage3DScript.of(wm3)
	var d3: Dictionary = st3.call("get_stage_state")
	_check(bool(d3["enabled"]) and bool(d3["has_coast"]) and str(d3["weather_preset"]) == "yashan_fog",
		"崖山海面为有岸重雾 3D 海战（preset=%s）" % str(d3["weather_preset"]))
	if not is_headless:
		st3.call("set_camera_orbit", 12.0, -14.0, 42.0, true)
		await _save_shot("c3d_03_yashan_fog_battle.png")
	CombatStage.teardown(self, wm3, s3["gm"])
	await _secs(0.1)

	Switches.reset()
	_report()


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
