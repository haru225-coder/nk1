extends SceneTree
## S1 航海海图视听升级专项探针（无头 + 有窗口 1280×720 双模）：
##   S1-1 古海图宋绢本青绿滤镜开关（不改 terrain_4096.png / ChartTerrain.gdshader）
##   S1-2 独立海域流动季风层（陆地 0 命中、ne/sw/calm 三态差异与相位推进）
##   S1-3 朱砂生长航迹精确切分（t=0 / 0.45 / 1.0 偏差 < 0.5px）
##   有窗口且设 NK1_S1_SHOT_DIR 时输出 ne / sw / calm 三张 1280×720 对比截图。

const TAG := "QA_CHART_S1"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")

var _cases := 0
var _fails := 0
var _suites := PackedStringArray()
var _tally: ScriptErrTally
var _reported := false


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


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
		printerr("  ✗ " + msg)


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _cases, _fails])
	quit(1 if _fails > 0 else 0)


func _settle(n: int = 4) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(shot_dir: String, filename: String) -> void:
	if shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await _settle(4)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var err := img.save_png(shot_dir.path_join(filename))
		_check(err == OK, "保存截图 %s" % filename)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var gs: Node = root.get_node("GameState")
	var cal: Node = root.get_node("Calendar")
	var fleet: Node = root.get_node("Fleet")
	gs.from_dict({})
	gs.chapter = 3
	gs.visited_ports = ["xinghua", "quanzhou", "fuzhou", "guangzhou", "mingzhou", "champa"]
	gs.last_port = "quanzhou"
	cal.from_dict({"year": 1266, "month": 12, "day": 10})
	fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	fleet.add_ship("fu_ship_medium", "试航")
	fleet.ships[0]["crew"] = 40

	var chart: Control = (load("res://scenes/SeaChart.tscn") as PackedScene).instantiate()
	root.add_child(chart)
	await _settle(6)
	var map: Node2D = chart.get("map")
	_check(map != null, "SeaChart 成功挂载 MapView")
	if map == null:
		_report()
		return

	# --- S1-1 古海图绢纹滤镜开关 ---
	print("== S1-1 古海图绢纹滤镜开关")
	var silk: Sprite2D = map.get("silk_overlay")
	var terrain: Sprite2D = map.get("terrain")
	_check(silk != null and terrain != null and terrain.material is ShaderMaterial, "terrain 与 silk_overlay 均存在")
	_check(bool(map.get("silk_filter_enabled")) == true, "silk_filter_enabled 默认为 true")
	map.call("set_silk_filter_enabled", false)
	_check(bool(map.get("silk_filter_enabled")) == false and not silk.visible, "关闭绢纹开关生效")
	map.call("set_silk_filter_enabled", true)
	var expect_vis := DisplayServer.get_name() != "headless"
	_check(bool(map.get("silk_filter_enabled")) == true and silk.visible == expect_vis, "重新开启绢纹开关生效（headless 静默）")
	_suites.append("S1-1")

	# 准备一段展示航线：泉州 -> 广州，船置 45% 位置
	chart.set("origin_port", "quanzhou")
	chart.set("selected_port", "guangzhou")
	chart.set("sailing", true)
	chart.call("_sync_map")
	map.call("frame_ports", ["quanzhou", "guangzhou"], 0.28, 0.0, "quanzhou")
	await _settle(3)
	var pose45: Array = map.call("route_pose", 0.45)
	map.get("ship").visible = true
	map.set("ship_visible", true)
	map.get("ship").position = pose45[0]
	map.get("ship").rotation = pose45[1]
	map.set("ship_progress", 0.45)
	map.call("set_monsoon_state", "ne", 225.0, 0.9)
	await _settle(3)

	# --- S1-2 流动季风层海域裁剪与三态验证 ---
	print("== S1-2 流动季风层海域裁剪与三态验证")
	var ml: Node2D = map.get("monsoon_layer")
	_check(ml != null, "MonsoonWindLayer 已挂载")
	var shot_dir := OS.get_environment("NK1_S1_SHOT_DIR").strip_edges()
	if not shot_dir.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(shot_dir)

	cal.from_dict({"year": 1266, "month": 12, "day": 10})
	chart.call("_refresh_status")
	map.call("set_monsoon_state", "ne", 225.0, 0.9)
	ml.call("compute_visible_streams")
	var st_ne: Dictionary = ml.call("get_last_stats")
	print("  [diag] ne=", st_ne, " has_mask=", ml.get("_has_mask"), " vp_size=", map.get_viewport_rect().size, " ml_vis=", ml.visible, " z=", ml.z_index)
	var p0 := float(ml.get("phase"))
	ml.call("step_phase", 0.5)
	var p1 := float(ml.get("phase"))
	_check(p1 > p0, "step_phase 正常推进季风相位（%.3f -> %.3f）" % [p0, p1])
	_check(int(st_ne["land_hits"]) == 0, "东北风海域裁剪陆地命中=0（得 %d）" % int(st_ne["land_hits"]))
	_check(int(st_ne["stream_count"]) >= 12, "东北风产生足够流线（得 %d）" % int(st_ne["stream_count"]))
	await _save_shot(shot_dir, "s1_ne_monsoon.png")

	cal.from_dict({"year": 1266, "month": 6, "day": 10})
	chart.call("_refresh_status")
	map.call("set_calendar", 6, 1266)
	map.call("set_monsoon_state", "sw", 45.0, 0.9)
	ml.call("compute_visible_streams")
	var st_sw: Dictionary = ml.call("get_last_stats")
	print("  [diag] sw=", st_sw)
	_check(int(st_sw["land_hits"]) == 0, "西南风海域裁剪陆地命中=0（得 %d）" % int(st_sw["land_hits"]))
	_check(int(st_sw["stream_count"]) >= 12, "西南风产生足够流线（得 %d）" % int(st_sw["stream_count"]))
	var dot := (st_ne["dir"] as Vector2).dot(st_sw["dir"] as Vector2)
	_check(dot < -0.9, "东北风与西南风风向近似反向（dot=%.3f）" % dot)
	await _save_shot(shot_dir, "s1_sw_monsoon.png")

	cal.from_dict({"year": 1266, "month": 4, "day": 10})
	chart.call("_refresh_status")
	map.call("set_calendar", 4, 1266)
	map.call("set_monsoon_state", "calm", -1.0, 0.3)
	ml.call("compute_visible_streams")
	var st_calm: Dictionary = ml.call("get_last_stats")
	print("  [diag] calm=", st_calm)
	_check(int(st_calm["land_hits"]) == 0, "平静季风海域裁剪陆地命中=0（得 %d）" % int(st_calm["land_hits"]))
	_check(int(st_calm["stream_count"]) < int(st_ne["stream_count"]), "平静季风流线稀疏于盛行风（%d < %d）" % [int(st_calm["stream_count"]), int(st_ne["stream_count"])])
	await _save_shot(shot_dir, "s1_calm_monsoon.png")
	_suites.append("S1-2")

	# --- S1-3 朱砂生长航迹精确切分 ---
	print("== S1-3 朱砂生长航迹精确切分")
	var sp0: Dictionary = map.call("split_route_at_progress", 0.0)
	_check((sp0["walked"] as PackedVector2Array).is_empty() and (sp0["remaining"] as PackedVector2Array).size() >= 2,
		"t=0.0 时已走段为空且剩余段覆盖全程")
	var sp45: Dictionary = map.call("split_route_at_progress", 0.45)
	var walked45: PackedVector2Array = sp45["walked"]
	var rem45: PackedVector2Array = sp45["remaining"]
	var head45: Vector2 = pose45[0]
	_check(walked45.size() >= 2 and rem45.size() >= 2, "t=0.45 时已走与剩余均非空")
	_check(walked45[walked45.size() - 1].distance_to(head45) < 0.5,
		"t=0.45 已走段末端贴合船标（偏差 %.3f px）" % walked45[walked45.size() - 1].distance_to(head45))
	_check(rem45[0].distance_to(head45) < 0.5,
		"t=0.45 剩余段起点衔接船标（偏差 %.3f px）" % rem45[0].distance_to(head45))
	var sp1: Dictionary = map.call("split_route_at_progress", 1.0)
	var walked1: PackedVector2Array = sp1["walked"]
	var end_pose: Array = map.call("route_pose", 1.0)
	_check((sp1["remaining"] as PackedVector2Array).is_empty() and walked1[walked1.size() - 1].distance_to(end_pose[0] as Vector2) < 0.5,
		"t=1.0 时剩余段为空且已走段抵目的港")
	_suites.append("S1-3")

	_check(_suites.size() == 3, "全部 3 组 S1 套件均已执行完成")
	chart.queue_free()
	await _settle(2)
	_report()
