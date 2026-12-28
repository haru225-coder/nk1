extends SceneTree
## S4 进出港 0.4s 镜头过渡与四态终验探针（headless + 有窗口截图双模）。
## 用法：
##   无头断言：godot --headless --path . -s res://tools/qa_chart_s4_transition_probe.gd
##   导出截图：godot --path . -s res://tools/qa_chart_s4_transition_probe.gd -- --shots <输出目录>
## 末行 QA_CHART_S4 PASS|FAIL cases=N fails=M；fails>0 退 1；本进程 SCRIPT ERROR 也判红。
## -s 下勿写 autoload 标识符，一律通过 root.get_node_or_null 读取。

const TAG := "QA_CHART_S4"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TransitionScript := preload("res://scripts/chart/ChartPortTransition.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _shots_dir := ""
var _reset_hits := 0
var _last_finished_kind := ""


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


func _on_test_reset() -> void:
	_reset_hits += 1


func _on_test_finished(kind: String) -> void:
	_last_finished_kind = kind


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var is_headless := (DisplayServer.get_name() == "headless")
	print("== A、ChartPortTransition 独立契约与复位校验（headless=%s）" % str(is_headless))
	await _sec_standalone()

	print("== B、SeaChart.tscn 1280x720 集成、零投影漂移与进出港声景校验")
	await _sec_seachart()

	_report()


func _sec_standalone() -> void:
	var pt: Node = TransitionScript.new()
	var stage := Control.new()
	stage.size = Vector2(1280, 720)
	var veil := ColorRect.new()
	veil.size = Vector2(1280, 720)
	stage.add_child(veil)
	root.add_child(stage)
	root.add_child(pt)
	pt.call("attach", stage, veil, _on_test_reset)
	pt.connect("transition_finished", _on_test_finished)

	_check(
		absf(float(TransitionScript.DURATION) - 0.40) < 0.001
		and float(TransitionScript.DEPART_START_SCALE) > 1.0
		and float(TransitionScript.ARRIVE_TARGET_SCALE) > 1.0,
		"过渡常数精确（duration=0.40s depart=%.2f arrive=%.2f）" % [
			float(TransitionScript.DEPART_START_SCALE), float(TransitionScript.ARRIVE_TARGET_SCALE),
		]
	)

	# 1. 默认模式（headless 及 -s 探针）0 秒瞬切归零
	_reset_hits = 0
	_last_finished_kind = ""
	var instant_ok := bool(pt.call("should_instant"))
	pt.call("play_depart", Vector2(320, 240))
	var st_d: Dictionary = pt.call("get_state")
	var dep_reset := (stage.scale == Vector2.ONE and stage.pivot_offset == Vector2.ZERO and _last_finished_kind == "depart" and _reset_hits == 1)
	pt.call("play_arrive", Vector2(960, 480), false)
	var arr_reset := (stage.scale == Vector2.ONE and stage.pivot_offset == Vector2.ZERO and _last_finished_kind == "arrive" and _reset_hits == 2)
	_check(instant_ok and dep_reset and arr_reset and not bool(st_d["active"]),
		"默认自动化/headless 下进出港 0 秒瞬切归零（instant=%s resets=%d）" % [str(instant_ok), _reset_hits])

	# 2. 显式开启后验证 0.40s 过渡中态与结束后精准复位
	pt.call("set_force_enabled", true)
	_last_finished_kind = ""
	_reset_hits = 0
	pt.call("play_depart", Vector2(400, 300))
	await _frames(2)
	var mid_d: Dictionary = pt.call("get_state")
	var mid_d_ok := bool(mid_d["active"]) and (mid_d["scale"] as Vector2).x > 1.01
	await create_timer(0.55).timeout
	await _frames(2)
	var end_d_ok := (not bool(pt.call("is_active"))) and stage.scale == Vector2.ONE and stage.pivot_offset == Vector2.ZERO and stage.position == Vector2.ZERO and _last_finished_kind == "depart" and _reset_hits >= 1
	_check(mid_d_ok and end_d_ok,
		"出航 0.40s 微拉远：中态 scale=%.3f，结束精准复位归零" % (mid_d["scale"] as Vector2).x)

	_last_finished_kind = ""
	_reset_hits = 0
	pt.call("play_arrive", Vector2(880, 420), false)
	await create_timer(0.18).timeout
	var mid_a: Dictionary = pt.call("get_state")
	var mid_a_ok := bool(mid_a["active"]) and (mid_a["scale"] as Vector2).x > 1.01
	await create_timer(0.42).timeout
	await _frames(2)
	var end_a_ok := (not bool(pt.call("is_active"))) and stage.scale == Vector2.ONE and stage.pivot_offset == Vector2.ZERO and stage.position == Vector2.ZERO and not veil.visible and _last_finished_kind == "arrive" and _reset_hits >= 1
	_check(mid_a_ok and end_a_ok,
		"抵港 0.40s 微推近：中态 scale=%.3f，结束精准复位并隐藏薄雾" % (mid_a["scale"] as Vector2).x)

	root.remove_child(pt)
	pt.free()
	root.remove_child(stage)
	stage.free()


func _sec_seachart() -> void:
	var cine: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine != null:
		cine.set("auto_opening", false)
		cine.set("opening_seen", true)
	var gs: Node = root.get_node_or_null("GameState")
	var cal: Node = root.get_node_or_null("Calendar")
	var fleet: Node = root.get_node_or_null("Fleet")
	var ad: Node = root.get_node_or_null("AudioDirector")
	if gs == null or cal == null or fleet == null or ad == null:
		_check(false, "autoload 不全")
		return

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(6)
	gs.chapter = 4
	gs.last_port = "quanzhou"
	gs.visited_ports = ["quanzhou", "zhangzhou", "guangzhou", "champa"]
	gs.draft_salt = 0
	fleet.from_dict({"ships": [], "water": 600, "food": 600})
	fleet.add_ship("keel_boat", "旗舰")
	cal.from_dict({"year": 1260, "month": 11, "day": 1})

	var chart: Control = (load("res://scenes/SeaChart.tscn") as PackedScene).instantiate()
	root.add_child(chart)
	await _frames(14)

	var map: Node = chart.get("map")
	var stage: Control = chart.get("_map_stage")
	var mc: Control = chart.get("map_container")
	var pt: Node = chart.get("_port_transition")
	var ss: Node = chart.get("_soundscape")
	_check(stage != null and mc != null and mc.get_parent() == stage and pt != null,
		"SeaChart 已挂载 _map_stage 壳层且兼容保留 map_container 成员")

	# 1. 有窗口导出 1280x720 四态终验截图
	if _shots_dir != "" and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(_shots_dir)
		await _export_four_state_shots(chart, map, pt)

	# 2. 零投影漂移 & 出航 / 抵港音效钩子 & 低通自动卸除
	var cam: Camera2D = map.get("camera")
	var zoom_before := cam.zoom.x
	var hand: PackedStringArray = chart.get("_hand")
	var dest := str(hand[0]) if not hand.is_empty() else "zhangzhou"
	chart.call("_select_heading", dest)
	chart.call("_on_order_pressed", 1)  # 外洋（挂低通 + amb_fog）
	await _frames(2)

	var pt_state0: Dictionary = chart.call("get_port_transition_state")
	var resets_0 := int(pt_state0.get("reset_count", 0))
	chart.call("_on_sail_pressed")
	await _frames(2)
	var ss_dep: Dictionary = ss.call("get_state")
	var pt_dep: Dictionary = chart.call("get_port_transition_state")
	_check(str(ss_dep.get("last_port_cue", "")) == "depart" and int(pt_dep.get("reset_count", 0)) > resets_0 and stage.scale == Vector2.ONE,
		"出航发舶触发 depart 音效钩子并瞬切归零（cue=%s scale=%s）" % [str(ss_dep.get("last_port_cue", "")), str(stage.scale)])

	# 模拟抵港
	chart.set("sailing", true)
	fleet.set("at_sea", true)
	chart.call("_arrive")
	await _frames(2)
	var ss_arr: Dictionary = ss.call("get_state")
	var title_txt := str((chart.get("event_title") as Label).text)
	var amb_ok := true
	if DisplayServer.get_name() == "headless":
		var layers: Dictionary = ad.call("get_active_ambient_layers")
		amb_ok = layers.has("chart_order_amb") and str(layers["chart_order_amb"].get("stream_path", "")).ends_with("amb_port.ogg")
	_check(
		title_txt == "到　港"
		and str(ss_arr.get("last_port_cue", "")) == "arrive"
		and not bool(ss_arr.get("lowpass_attached", true))
		and amb_ok
		and stage.scale == Vector2.ONE
		and stage.pivot_offset == Vector2.ZERO,
		"抵港同步设「到　港」、切近岸 amb_port、卸除外洋低通并精准复位（lp=%s amb_ok=%s）" % [
			str(ss_arr.get("lowpass_attached", true)), str(amb_ok),
		]
	)

	# 校验 ChartProjection / camera 不被过渡壳层篡改
	var p_pos: Vector2 = map.call("port_screen_pos", dest)
	_check(p_pos.is_finite() and absf(cam.zoom.x - zoom_before) <= 1.25 and stage.scale == Vector2.ONE,
		"过渡结束后海图壳层完全归零且港口投影查询稳定（screen_pos=%s）" % str(p_pos.round()))

	root.remove_child(chart)
	chart.free()
	root.remove_child(main)
	main.free()


func _export_four_state_shots(chart: Node, map: Node, pt: Node) -> void:
	var hand: PackedStringArray = chart.get("_hand")
	var dest := str(hand[0]) if not hand.is_empty() else "champa"
	var origin := str(chart.get("origin_port"))
	var ep: Node = map.get("encounter_precursor")
	var atmos: Node = map.get("atmosphere_layer")

	chart.call("_select_heading", dest)
	chart.call("_on_order_pressed", 0)  # 针路
	map.call("set_course_order_atmosphere", 0, true)
	map.call("frame_ports", [origin, dest], 0.30, 0.0)
	await _frames(8)

	# 1. 出航离港态（微拉远定格 t=0.22，轴心锁定起锚港）
	var dep_anchor: Vector2 = map.call("port_screen_pos", origin)
	pt.call("set_preview_progress", "depart", dep_anchor, 0.22)
	await _frames(4)
	var p1 := _shots_dir.path_join("s4_01_depart_ne_rumb.png")
	await RenderingServer.frame_post_draw
	var e1 := root.get_texture().get_image().save_png(p1)
	_check(e1 == OK, "导出四态终验图 1/4 出航离港：%s（err=%d）" % [p1, e1])
	pt.call("reset_transform")
	await _frames(3)

	# 2. 外洋航行态（暗角海雾 + 朱砂航迹 t=0.52 + 外洋拨签锁定）
	chart.call("_on_order_pressed", 1)  # 外洋
	map.call("set_course_order_atmosphere", 1, true)
	var compass: Control = chart.get("compass")
	compass.call("set_sailing", true)
	compass.call("set_orders_disabled", true)
	map.call("_set_ship_progress", 0.52)
	map.call("_redraw_all")
	await _frames(8)
	var p2 := _shots_dir.path_join("s4_02_offshore_sailing_trail.png")
	await RenderingServer.frame_post_draw
	var e2 := root.get_texture().get_image().save_png(p2)
	var st_off: Dictionary = atmos.call("get_state")
	_check(e2 == OK and float(st_off["vignette"]) > 0.3, "导出四态终验图 2/4 外洋航行：%s（err=%d）" % [p2, e2])

	# 3. 外洋风暴前置预告态（定格 t=0.35）
	var anc: Dictionary = map.call("compute_encounter_anchor")
	ep.call("set_preview_progress", "storm", anc["pos"], anc["heading"], anc["zoom"], 0.35)
	await _frames(6)
	var p3 := _shots_dir.path_join("s4_03_storm_precursor.png")
	await RenderingServer.frame_post_draw
	var e3 := root.get_texture().get_image().save_png(p3)
	_check(e3 == OK, "导出四态终验图 3/4 风暴前置：%s（err=%d）" % [p3, e3])
	ep.call("cancel")

	# 4. 抵港入城态（航迹走满 t=1.0 + 向目标港微推近定格 t=0.65）
	map.call("_set_ship_progress", 1.0)
	map.call("_redraw_all")
	chart.call("_on_order_pressed", 2)  # 靠港回清透近岸
	map.call("set_course_order_atmosphere", 2, true)
	await _frames(6)
	var arr_anchor: Vector2 = map.call("port_screen_pos", dest)
	pt.call("set_preview_progress", "arrive", arr_anchor, 0.65)
	await _frames(4)
	var p4 := _shots_dir.path_join("s4_04_arrive_port_zoom.png")
	await RenderingServer.frame_post_draw
	var e4 := root.get_texture().get_image().save_png(p4)
	_check(e4 == OK, "导出四态终验图 4/4 抵港入城：%s（err=%d）" % [p4, e4])

	# 复位并恢复未航行状态供 B 组继续验证
	pt.call("reset_transform")
	compass.call("set_sailing", false)
	compass.call("set_orders_disabled", false)
	map.call("_set_ship_progress", 0.0)
	await _frames(3)


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
