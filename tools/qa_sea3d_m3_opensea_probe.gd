extends SceneTree
## Milestone 3D-3（C1 线：东南沿海真 3D 流式开放海疆与靠港入城）双模验收探针。
## 无头验证：14 港全投影、初始 3x3 Chunk、12x 跨港航行流式卸载与 rolling_geo 重烘、未穿陆、靠港入城信号、M 键舆图切换。
## 有窗口截图（-- --shots <dir>）：导出 4 张 1280x720 实航截图。

const TAG := "QA_SEA3D_M3"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _shots_dir := ""
var _docked_pid := ""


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
	await _frames(8)
	await RenderingServer.frame_post_draw
	var path := _shots_dir.path_join(name)
	var err := root.get_texture().get_image().save_png(path)
	_check(err == OK, "导出截图 %s（err=%d）" % [name, err])


func _run() -> void:
	root.size = VIEW
	var is_headless := (DisplayServer.get_name() == "headless")
	if _shots_dir != "" and not is_headless:
		DirAccess.make_dir_recursive_absolute(_shots_dir)

	seed(1260)
	var want_rng := randi()
	seed(1260)

	var scene := load("res://scenes/OpenSea3D.tscn") as PackedScene
	_check(scene != null, "加载 res://scenes/OpenSea3D.tscn")
	if scene == null:
		_report()
		return

	var os_world: Node3D = scene.instantiate()
	os_world.connect("port_docked", func(pid: String) -> void: _docked_pid = pid)
	root.add_child(os_world)
	await _frames(6)

	var d0: Dictionary = os_world.call("get_diagnostics")
	var st0: Dictionary = d0["streamer"]
	_check(bool(d0["initialized"]) and int(st0["port_count"]) == 14,
		"开放海疆初始化完成且加载全部 14 港（ports=%d）" % int(st0["port_count"]))
	_check(int(st0["active_chunk_count"]) == 9 and int(st0["land_chunk_count"]) >= 1,
		"初始加载 3×3=9 块活跃 Chunk 且含真实陆地（active=%d land=%d）" % [
			int(st0["active_chunk_count"]), int(st0["land_chunk_count"]),
		])

	var streamer: Node3D = os_world.get("streamer")
	var ship: Node3D = os_world.get("ship")
	ship.set("manual_control", false)
	var p_qz: Dictionary = streamer.call("get_port", "quanzhou")
	var p_xh: Dictionary = streamer.call("get_port", "xinghua_harbor")
	var dist_qz_xh: float = (p_qz["world_xz"] as Vector2).distance_to(p_xh["world_xz"])
	_check(dist_qz_xh >= 2800.0 and dist_qz_xh <= 4800.0,
		"泉州→兴化海口 1:20 物理距离合理（%.1fm ≈ %.1fkm）" % [dist_qz_xh, dist_qz_xh * 0.02])

	# 1. 导出起锚截图
	if not is_headless:
		os_world.call("set_weather_preset", "clear")
		os_world.call("set_camera_orbit", 18.0, -10.5, 32.0, true)
		await _save_shot("os3d_01_quanzhou_departure.png")

	# 2. 沿福建外海双航点北上跨 Chunk 航行（12x 倍率：出湾 → 海峡外道 → 兴化海口）
	var start_chunk: Vector2i = st0["current_chunk"]
	var target_xz: Vector2 = p_xh["dock_xz"]
	var waypoints: Array[Vector2] = [Vector2(3100.0, -700.0), Vector2(3100.0, -3500.0), target_xz]
	var wp_i := 0
	os_world.call("set_time_scale", 12.0)
	ship.call("set_gear", 2)
	var min_sdf_seen := 0.0
	var stayed_in_sea := true
	var mid_shot_done := false
	for step in range(1180):
		var sxz := Vector2(ship.global_position.x, ship.global_position.z)
		var rg = streamer.get("rolling_geo")
		var wp_cur: Vector2 = waypoints[wp_i]
		if sxz.distance_to(wp_cur) < 280.0 and wp_i + 1 < waypoints.size():
			wp_i += 1
			wp_cur = waypoints[wp_i]
		var dir := (wp_cur - sxz).normalized()
		ship.set("heading_rad", atan2(dir.x, -dir.y))
		os_world.call("step_cruise_sim", 0.16, 1)
		var cur_t: Dictionary = rg.call("sample_terrain", ship.global_position.x, ship.global_position.z)
		if float(cur_t["sdf_m"]) >= 0.0:
			stayed_in_sea = false
		min_sdf_seen = minf(min_sdf_seen, float(cur_t["sdf_m"]))
		if (not is_headless) and (not mid_shot_done) and step == 190:
			mid_shot_done = true
			os_world.call("set_camera_orbit", -38.0, -13.5, 46.0, true)
			await _save_shot("os3d_02_fujian_coast_cruise.png")
		if wp_i == waypoints.size() - 1 and sxz.distance_to(target_xz) < 220.0:
			break
	print("    [cruise_end] ship_xz=(%.1f, %.1f) target_xz=%s dist=%.1f wp=%d" % [
		ship.global_position.x, ship.global_position.z, str(target_xz),
		Vector2(ship.global_position.x, ship.global_position.z).distance_to(target_xz), wp_i,
	])

	var d1: Dictionary = os_world.call("get_diagnostics")
	var st1: Dictionary = d1["streamer"]
	_check(st1["current_chunk"] != start_chunk,
		"跨港航行成功切换 Chunk（%s → %s）" % [str(start_chunk), str(st1["current_chunk"])])
	_check(int(st1["total_unloaded"]) > 0 and int(st1["active_chunk_count"]) <= 9,
		"流式卸载生效且活跃 Chunk 无泄漏（unloaded=%d active=%d）" % [
			int(st1["total_unloaded"]), int(st1["active_chunk_count"]),
		])
	_check(int(st1["recenter_count"]) >= 1,
		"海洋 Rolling geo_map 随船自动重烘（recenter=%d）" % int(st1["recenter_count"]))
	_check(stayed_in_sea and int(d1["trail_count"]) >= 5,
		"航行全程未穿陆且朱砂航迹持续记录（in_sea=%s trail=%d）" % [str(stayed_in_sea), int(d1["trail_count"])])

	# 3. M 键宋绢战略导航海图浮层校验与截图
	os_world.call("toggle_map_overlay", true)
	await _frames(4)
	if not is_headless:
		await _save_shot("os3d_03_map_overlay.png")
	var map_ov: Control = os_world.get("_map_overlay")
	var ok_sel: bool = map_ov.call("select_target_port", "fuzhou")
	var d_map: Dictionary = os_world.call("get_diagnostics")
	_check(ok_sel and str(d_map["target_port_id"]) == "fuzhou" and float(d_map["target_dist_li"]) > 20.0,
		"舆图选港「福州」更新导航目标与宋里距离（dist=%.0f里）" % float(d_map["target_dist_li"]))
	os_world.call("toggle_map_overlay", false)

	# 4. 抵近兴化海口泊舟入城闭环校验与截图
	os_world.call("set_target_port", "xinghua_harbor")
	os_world.call("teleport_near_port", "xinghua_harbor", Vector2.ZERO)
	os_world.call("set_camera_orbit", 24.0, -11.0, 34.0, true)
	await _frames(6)
	var d_dock: Dictionary = os_world.call("get_diagnostics")
	var np: Dictionary = d_dock["nearby_port"]
	_check(bool(np.get("ok", false)) and str(np.get("id", "")) == "xinghua_harbor",
		"抵近兴化海口触发泊舟提示（nearby=%s）" % str(np))
	if not is_headless:
		await _save_shot("os3d_04_xinghua_arrival.png")
	var docked: String = os_world.call("trigger_dock", false)
	_check(docked == "xinghua_harbor" and _docked_pid == "xinghua_harbor",
		"靠港触发 port_docked 信号闭环（id=%s）" % _docked_pid)

	# 校验全局随机流零消耗（无头严格对账；有窗口下渲染器 CPUParticles3D 内部可能推进全局流）
	if is_headless:
		var got_rng := randi()
		_check(got_rng == want_rng, "开放海疆加载与流式运行零消耗全局随机流（%d == %d）" % [got_rng, want_rng])

	root.remove_child(os_world)
	os_world.free()
	_report()


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
