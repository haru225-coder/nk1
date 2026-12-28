extends SceneTree
## Milestone 3D-1（2026 真 3D 物理海疆内核 · 泉州湾切片）双模验收探针。
## 无头校验：
##   - SeaWaveField 确定性与零全局随机流消耗
##   - SeaGeoHeight 泉州湾真实地理掩膜/SDF/海床深度（陆地>0、航道<0、外海<0）
##   - SeaShip3D 船模加载、四点浮力波动、升帆位移、直撞真实海岸阻挡不穿陆
##   - SeaCamera3D 缩放/俯角夹紧与防穿水
##   - 4 档物理天气光照预设切换零报错
## 有窗口截图（-- --shots <dir>）：导出 4 张 1280x720 实景图。

const TAG := "QA_SEA3D_M1"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const WaveFieldScript := preload("res://scripts/sea3d/SeaWaveField.gd")
const GeoHeightScript := preload("res://scripts/sea3d/SeaGeoHeight.gd")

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


func _save_shot(name: String) -> void:
	if _shots_dir == "" or DisplayServer.get_name() == "headless":
		return
	await _frames(6)
	await RenderingServer.frame_post_draw
	var path := _shots_dir.path_join(name)
	var err := root.get_texture().get_image().save_png(path)
	_check(err == OK, "导出截图 %s（err=%d）" % [name, err])


func _run() -> void:
	root.size = VIEW
	var is_headless := (DisplayServer.get_name() == "headless")
	if _shots_dir != "" and not is_headless:
		DirAccess.make_dir_recursive_absolute(_shots_dir)

	print("== A、纯逻辑波浪场与真实地理 SDF 核验（headless=%s）" % str(is_headless))
	_sec_wave_and_geo()

	print("== B、SeaWorld3D 泉州湾实景、浮力、海岸碰撞与镜头")
	await _sec_world(is_headless)

	_report()


func _sec_wave_and_geo() -> void:
	seed(1260)
	var want := randi()
	seed(1260)
	var wf = WaveFieldScript.new()
	wf.configure(Vector2(-0.62, 0.78), 0.62)
	var s0: Dictionary = wf.sample_height_and_normal(12.0, -8.0, 1.5, 1.0)
	var s1: Dictionary = wf.sample_height_and_normal(12.0, -8.0, 3.2, 1.0)
	var got := randi()
	_check(got == want, "SeaWaveField 零消耗全局随机流（%d == %d）" % [got, want])
	_check(absf(float(s0["height"]) - float(s1["height"])) > 0.01,
		"Gerstner 8 波段随时间演化（h0=%.3f h1=%.3f）" % [float(s0["height"]), float(s1["height"])])
	var n0: Vector3 = s0["normal"]
	_check(absf(n0.length() - 1.0) < 0.01 and n0.y > 0.3, "波面法线单位化且朝上（n=%s）" % str(n0))

	var geo = GeoHeightScript.new()
	var ok_load: bool = geo.load_sources(118.78, 24.78, 20.0)
	_check(ok_load, "SeaGeoHeight 加载投影与 mapdata_2048.png")
	if not ok_load:
		return
	var bi: Dictionary = geo.bake_region(0.0, 0.0, 6400.0, 256)
	var lr := float(bi.get("land_ratio", 0.0))
	_check(lr > 0.12 and lr < 0.78, "泉州湾烘焙兼有真实陆地与开阔海面（land_ratio=%.3f min_h=%.1f max_h=%.1f）" % [
		lr, float(bi.get("min_h", 0.0)), float(bi.get("max_h", 0.0)),
	])
	var inland_w: Vector2 = geo.lonlat_to_world(118.45, 25.00)
	var sea_w: Vector2 = geo.lonlat_to_world(119.02, 24.55)
	var t_in: Dictionary = geo.sample_terrain(inland_w.x, inland_w.y)
	var t_sea: Dictionary = geo.sample_terrain(sea_w.x, sea_w.y)
	_check(bool(t_in["is_land"]) and float(t_in["sdf_m"]) > 20.0 and float(t_in["height"]) > 5.0,
		"闽南内陆采样确为陆地山体（sdf=%.1f h=%.1f）" % [float(t_in["sdf_m"]), float(t_in["height"])])
	_check((not bool(t_sea["is_land"])) and float(t_sea["sdf_m"]) < -100.0 and float(t_sea["depth_m"]) > 10.0,
		"台湾海峡外海采样确为深水（sdf=%.1f depth=%.1f）" % [float(t_sea["sdf_m"]), float(t_sea["depth_m"])])


func _sec_world(is_headless: bool) -> void:
	var scene := load("res://scenes/SeaWorld3D.tscn") as PackedScene
	_check(scene != null, "加载 res://scenes/SeaWorld3D.tscn")
	if scene == null:
		return
	var world: Node3D = scene.instantiate()
	root.add_child(world)
	await _frames(8)

	var diag: Dictionary = world.call("get_diagnostics")
	_check(bool(diag.get("initialized", false)), "SeaWorld3D 初始化完成")
	var ci: Dictionary = diag.get("coast_info", {})
	_check(int(ci.get("tris", 0)) > 50000 and bool(ci.get("beacon_ok", false)),
		"立体海岸网格与宋式灯塔就位（tris=%d beacon=%s）" % [int(ci.get("tris", 0)), str(ci.get("beacon_ok", false))])

	var ship: Node3D = world.get("ship")
	var rig_cam: Node3D = world.get("rig_cam")
	var ocean: Node3D = world.get("ocean")
	var geo = world.get("geo")
	ship.set("manual_control", false)
	var start_pos := ship.global_position

	# 1. 导出 4 张 1280x720 对比视角（在模拟位移前拍第 1 帧开场定格）
	if not is_headless:
		world.call("set_weather_preset", "clear")
		world.call("set_camera_orbit", 0.0, -9.5, 29.0, true)
		await _save_shot("s3d_01_horizon_coast.png")

		# 转向东南台湾海峡纯水天一色真地平线
		world.call("set_camera_orbit", 162.0, -7.5, 31.0, true)
		await _save_shot("s3d_02_open_horizon.png")

		# 暮色近岸光影与拍岸浪
		world.call("set_weather_preset", "dusk")
		world.call("set_camera_orbit", -24.0, -8.5, 26.0, true)
		await _save_shot("s3d_03_dusk_fog_coast.png")

		# 高空俯瞰真实泉州湾海岸线轮廓
		world.call("set_weather_preset", "clear")
		world.call("set_camera_orbit", 18.0, -28.0, 210.0, true)
		await _save_shot("s3d_04_high_overview.png")

	# 2. 四点浮力与升帆前进验证
	var y_samples: Array[float] = []
	ship.call("set_gear", 2)
	for step in range(45):
		var t_sim := float(step) * 0.12
		ocean.call("set_ocean_time", t_sim)
		ship.call("step_physics", 0.08, 0.0, t_sim)
		y_samples.append(float(ship.call("get_buoyancy_state")["y"]))
	var moved := start_pos.distance_to(ship.global_position)
	var y_min := y_samples[0]
	var y_max := y_samples[0]
	for v in y_samples:
		y_min = minf(y_min, v)
		y_max = maxf(y_max, v)
	_check(moved > 10.0, "升 2 档帆有效前进位移（moved=%.2fm）" % moved)
	_check((y_max - y_min) > 0.04, "四点波浪浮力实时起伏（dy=%.3fm）" % (y_max - y_min))

	# 3. 真实海岸线防穿陆物理碰撞验证
	var bpos: Vector3 = ci.get("beacon_pos", Vector3.ZERO)
	if bool(ci.get("beacon_ok", false)):
		var to_land := Vector2(bpos.x, bpos.z)
		var open_start: Vector2 = geo.find_open_water_near(to_land.x + 120.0, to_land.y + 120.0, -140.0, 800.0)
		ship.global_position = Vector3(open_start.x, 0.0, open_start.y)
		var dir_l := to_land - open_start
		ship.set("heading_rad", atan2(dir_l.x, -dir_l.y))
		ship.call("set_gear", 2)
		for step in range(180):
			ship.call("step_physics", 0.08, 0.0, float(step) * 0.08)
		var final_t: Dictionary = geo.sample_terrain(ship.global_position.x, ship.global_position.z)
		_check(float(final_t["sdf_m"]) < 0.0,
			"直撞泉州湾真实海岸线被物理阻挡未穿陆（final_sdf=%.2fm）" % float(final_t["sdf_m"]))

	# 4. 镜头夹紧与防穿水验证
	rig_cam.call("set_orbit", 0.0, -2.0, 10.0, true)
	var cs: Dictionary = rig_cam.call("get_camera_state")
	var cp: Vector3 = cs["pos"]
	_check(float(cs["dist"]) >= 14.0 and float(cs["pitch_deg"]) <= -4.0 and cp.y >= 1.5,
		"镜头距/俯角夹紧且防穿水（dist=%.1f pitch=%.1f cam_y=%.2f）" % [
			float(cs["dist"]), float(cs["pitch_deg"]), cp.y,
		])

	# 5. 四档天气预设切换
	for pid in ["morning", "clear", "dusk", "yashan_fog"]:
		var pr: Dictionary = world.call("set_weather_preset", pid)
		_check(pr.has("label"), "天气预设切换正常：%s（%s）" % [pid, str(pr.get("label", ""))])

	root.remove_child(world)
	world.free()


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
