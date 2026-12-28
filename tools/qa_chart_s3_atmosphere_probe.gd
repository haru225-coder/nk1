extends SceneTree
## S3 外洋氛围压迫感 + 遭遇前置演出（0.8–1.0s）探针（headless + 有窗口截图双模）。
## 用法：
##   无头断言：godot --headless --path . -s res://tools/qa_chart_s3_atmosphere_probe.gd
##   导出截图：godot --path . -s res://tools/qa_chart_s3_atmosphere_probe.gd -- --shots <输出目录>
## 末行 QA_CHART_S3 PASS|FAIL cases=N fails=M；fails>0 退 1；本进程 SCRIPT ERROR 也判红。
## -s 下勿写 autoload 标识符，一律通过 root.get_node_or_null 读取。

const TAG := "QA_CHART_S3"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const AtmosScript := preload("res://scripts/chart/ChartAtmosphereLayer.gd")
const SoundScript := preload("res://scripts/chart/ChartSoundscape.gd")
const PrecursorScript := preload("res://scripts/chart/EncounterPrecursor.gd")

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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var is_headless := (DisplayServer.get_name() == "headless")
	print("== A、S3 独立零 autoload 参数与分类校验（headless=%s）" % str(is_headless))
	_sec_standalone()

	print("== B、SeaChart.tscn 1280x720 集成、声景与前置演出防阻塞校验")
	await _sec_seachart()

	_report()


func _sec_standalone() -> void:
	# 1. 氛围层三策参数递增
	var p_coast: Dictionary = AtmosScript.profile_for_order(2)
	var p_rumb: Dictionary = AtmosScript.profile_for_order(0)
	var p_off: Dictionary = AtmosScript.profile_for_order(1)
	_check(
		float(p_coast["vignette"]) == 0.0
		and float(p_coast["vignette"]) < float(p_rumb["vignette"])
		and float(p_rumb["vignette"]) < float(p_off["vignette"])
		and float(p_coast["fog_density"]) < float(p_rumb["fog_density"])
		and float(p_rumb["fog_density"]) < float(p_off["fog_density"]),
		"航法三策氛围暗角与雾度严格递增（vig %.2f/%.2f/%.2f fog %.2f/%.2f/%.2f）" % [
			float(p_coast["vignette"]), float(p_rumb["vignette"]), float(p_off["vignette"]),
			float(p_coast["fog_density"]), float(p_rumb["fog_density"]), float(p_off["fog_density"]),
		]
	)

	# 2. 声景三策分化
	var s_coast: Dictionary = SoundScript.profile_for_order(2)
	var s_rumb: Dictionary = SoundScript.profile_for_order(0)
	var s_off: Dictionary = SoundScript.profile_for_order(1)
	_check(
		str(s_coast["amb_stream"]).ends_with("amb_port.ogg") and not bool(s_coast["lowpass_enabled"])
		and str(s_rumb["amb_stream"]).ends_with("amb_sea.ogg") and not bool(s_rumb["lowpass_enabled"])
		and str(s_off["amb_stream"]).ends_with("amb_fog.ogg") and bool(s_off["keel_active"])
		and bool(s_off["lowpass_enabled"]) and float(s_off["lowpass_cutoff_hz"]) <= 1600.0,
		"航法三策声景分化配置正确（coast=amb_port rumb=amb_sea offshore=amb_fog+keel+LP%.0fHz）" % float(s_off["lowpass_cutoff_hz"])
	)

	# 3. 遭遇前置分类与时长区间（0.8–1.0s）
	var c_storm := str(PrecursorScript.classify_event_kind(3))
	var c_pirate := str(PrecursorScript.classify_event_kind(4))
	var c_merchant := str(PrecursorScript.classify_event_kind(5))
	var c_req := str(PrecursorScript.classify_event_kind(10))
	var c_patrol := str(PrecursorScript.classify_event_kind(11))
	var c_refugee := str(PrecursorScript.classify_event_kind(12))
	var c_blockade := str(PrecursorScript.classify_event_kind(13))
	var c_quiet := str(PrecursorScript.classify_event_kind(1)) + str(PrecursorScript.classify_event_kind(2)) \
		+ str(PrecursorScript.classify_event_kind(6)) + str(PrecursorScript.classify_event_kind(7)) \
		+ str(PrecursorScript.classify_event_kind(8))
	_check(
		c_storm == "storm" and c_pirate == "sail_hostile" and c_patrol == "sail_hostile" and c_blockade == "sail_hostile"
		and c_merchant == "sail_neutral" and c_req == "sail_neutral" and c_refugee == "sail_neutral"
		and c_quiet == "",
		"遭遇前置事件分类与 Voyage.EventKind 对齐（storm/hostile/neutral/quiet）"
	)
	_check(
		float(PrecursorScript.DURATION_STORM) >= 0.8 and float(PrecursorScript.DURATION_STORM) <= 1.0
		and float(PrecursorScript.DURATION_SAIL) >= 0.8 and float(PrecursorScript.DURATION_SAIL) <= 1.0,
		"前置演出时长处于 0.8–1.0s（storm=%.2fs sail=%.2fs）" % [
			float(PrecursorScript.DURATION_STORM), float(PrecursorScript.DURATION_SAIL),
		]
	)


func _sec_seachart() -> void:
	var cine: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine != null:
		cine.set("auto_opening", false)
		cine.set("opening_seen", true)
	var gs: Node = root.get_node_or_null("GameState")
	var cal: Node = root.get_node_or_null("Calendar")
	var fleet: Node = root.get_node_or_null("Fleet")
	var ad: Node = root.get_node_or_null("AudioDirector")
	var voy: Node = root.get_node_or_null("Voyage")
	if gs == null or cal == null or fleet == null or ad == null or voy == null:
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
	var ep: Node = map.get("encounter_precursor") if map != null else null
	var ss: Node = chart.get("_soundscape")
	_check(atmos != null and ep != null and ss != null, "atmosphere_layer / encounter_precursor / _soundscape 均已挂载")

	# 1. 层级硬校验：氛围层严格低于地名、港名、船标与 UI
	if map != null and atmos != null:
		var l_labels: Node = map.get("layer_labels")
		var l_ports: Node = map.get("layer_ports")
		var ship: Node = map.get("ship")
		var below_all := (
			atmos.get_index() < l_labels.get_index()
			and atmos.get_index() < l_ports.get_index()
			and atmos.get_index() < ship.get_index()
			and (atmos as CanvasItem).z_index <= 0
		)
		_check(below_all, "氛围层渲染顺序严格位于地名 / 港名 / 船标 / 罗盘 / UI 之下（idx=%d < labels=%d, ports=%d, ship=%d）" % [
			atmos.get_index(), l_labels.get_index(), l_ports.get_index(), ship.get_index(),
		])

	# 2. 三策切换同步校验（氛围 + 声景 + 低通滤镜）
	chart.call("_on_order_pressed", 2)  # 傍岸
	await _frames(2)
	var a_coast: Dictionary = atmos.call("get_state")
	var sc_coast: Dictionary = ss.call("get_state")
	_check(str(a_coast["profile_id"]) == "coast" and str(sc_coast["profile_id"]) == "coast" and not bool(sc_coast["lowpass_attached"]),
		"切「傍岸」：氛围清透、声景切 amb_port 且未挂低通")

	chart.call("_on_order_pressed", 1)  # 外洋
	await _frames(2)
	var a_off: Dictionary = atmos.call("get_state")
	var sc_off: Dictionary = ss.call("get_state")
	var amb_ok := true
	if DisplayServer.get_name() == "headless":
		var active_layers: Dictionary = ad.call("get_active_ambient_layers")
		amb_ok = active_layers.has("chart_order_amb") and str(active_layers["chart_order_amb"].get("stream_path", "")).ends_with("amb_fog.ogg")
	_check(str(a_off["profile_id"]) == "offshore" and str(sc_off["profile_id"]) == "offshore" and bool(sc_off["lowpass_attached"]) and amb_ok,
		"切「外洋」：氛围压暗、声景切 amb_fog 且 Amb 总线低通已挂载（ad_ok=%s lp=%s）" % [str(amb_ok), str(sc_off["lowpass_attached"])])

	# 3. 有窗口导出 4 张 1280x720 对比截图
	if _shots_dir != "" and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(_shots_dir)
		await _export_shots(chart, map, ep, atmos)

	# 4. 遭遇前置防阻塞校验（默认 0s 直通 + 强制开启后空格 / 点击立即跳过）
	chart.call("_on_order_pressed", 0)
	await _frames(2)
	var ep_panel: Control = chart.get("event_panel")
	var kinds: Dictionary = (voy.get_script() as Script).get_script_constant_map().get("EventKind", {})
	var ev_storm := {"kind": int(kinds["STORM"]), "title": "风涛", "text": "探针风涛", "severity": 1}
	var ev_pirate := {"kind": int(kinds["PIRATE"]), "title": "海寇", "text": "探针海寇"}

	# 4a. 默认模式 0 秒直通（headless 及 -s 探针均自动跳过前置）
	chart.call("set_force_encounter_precursor", false)
	ep_panel.visible = false
	var t0 := Time.get_ticks_msec()
	chart.call("_present_encounter", ev_storm)
	await _frames(2)
	var dt_ms := Time.get_ticks_msec() - t0
	_check(ep_panel.visible and dt_ms < 150 and not bool(chart.call("is_encounter_precursor_active")),
		"默认自动化/headless 下遭遇风暴 0 秒直通弹窗（耗时 %d ms）" % dt_ms)
	ep_panel.visible = false

	# 4b. 强制开启前置 + 空格键跳过风暴
	chart.call("set_force_encounter_precursor", true)
	chart.call("_present_encounter", ev_storm)
	await _frames(2)
	var active_before_space := bool(chart.call("is_encounter_precursor_active")) and not ep_panel.visible
	var k_space := InputEventKey.new()
	k_space.keycode = KEY_SPACE
	k_space.physical_keycode = KEY_SPACE
	k_space.pressed = true
	chart.call("_input", k_space)
	await _frames(3)
	_check(active_before_space and ep_panel.visible and bool(chart.call("was_last_precursor_skipped")) and not bool(chart.call("is_encounter_precursor_active")),
		"前置风暴演出期间按空格立即跳过并弹出事件面板")
	ep_panel.visible = false

	# 4c. 强制开启前置 + 鼠标左键跳过海寇
	chart.call("_present_encounter", ev_pirate)
	await _frames(2)
	var active_before_click := bool(chart.call("is_encounter_precursor_active")) and not ep_panel.visible
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = Vector2(640, 360)
	mb.global_position = Vector2(640, 360)
	chart.call("_input", mb)
	await _frames(3)
	_check(active_before_click and ep_panel.visible and bool(chart.call("was_last_precursor_skipped")) and not bool(chart.call("is_encounter_precursor_active")),
		"前置海寇演出期间点击立即跳过并弹出事件面板")
	chart.call("set_force_encounter_precursor", false)

	# 5. 离树清理校验（无残留环境层与低通滤镜）
	var amb_idx := AudioServer.get_bus_index(&"Amb")
	var fx_before := AudioServer.get_bus_effect_count(amb_idx) if amb_idx >= 0 else 0
	chart.call("_on_order_pressed", 1)
	await _frames(2)
	root.remove_child(chart)
	chart.free()
	await _frames(2)
	var fx_after := AudioServer.get_bus_effect_count(amb_idx) if amb_idx >= 0 else 0
	var active_after: Dictionary = ad.call("get_active_ambient_layers")
	_check(not active_after.has("chart_order_amb") and fx_after <= fx_before,
		"离树后清理 chart_order_amb 与 Amb 低通滤镜（bus_fx %d → %d）" % [fx_before, fx_after])

	root.remove_child(main)
	main.free()


func _export_shots(chart: Node, map: Node, ep: Node, atmos: Node) -> void:
	# 选中第一张手牌以展示航线与罗盘
	var hand: PackedStringArray = chart.get("_hand")
	if not hand.is_empty():
		chart.call("_select_heading", hand[0])
	# 1. 傍岸清透态
	chart.call("_on_order_pressed", 2)
	map.call("set_course_order_atmosphere", 2, true)
	await _frames(10)
	var p1 := _shots_dir.path_join("s3_coast_clear.png")
	await RenderingServer.frame_post_draw
	var e1 := root.get_texture().get_image().save_png(p1)
	_check(e1 == OK, "导出截图 %s（err=%d）" % [p1, e1])

	# 2. 外洋压迫感态
	chart.call("_on_order_pressed", 1)
	map.call("set_course_order_atmosphere", 1, true)
	await _frames(10)
	var st_off: Dictionary = atmos.call("get_state")
	var p2 := _shots_dir.path_join("s3_offshore_atmosphere.png")
	await RenderingServer.frame_post_draw
	var e2 := root.get_texture().get_image().save_png(p2)
	_check(e2 == OK and float(st_off["vignette"]) > 0.3, "导出外洋氛围截图 %s（vig=%.2f err=%d）" % [p2, float(st_off["vignette"]), e2])

	# 3. 风暴积云与瞬闪前置预告（定格 t=0.35 主闪峰值）
	var anc: Dictionary = map.call("compute_encounter_anchor")
	ep.call("set_preview_progress", "storm", anc["pos"], anc["heading"], anc["zoom"], 0.35)
	await _frames(6)
	var p3 := _shots_dir.path_join("s3_precursor_storm.png")
	await RenderingServer.frame_post_draw
	var e3 := root.get_texture().get_image().save_png(p3)
	_check(e3 == OK, "导出风暴前置预告截图 %s（err=%d）" % [p3, e3])

	# 4. 海寇帆影与朱砂警讯涟漪前置预告（定格 t=0.56）
	ep.call("set_preview_progress", "sail_hostile", anc["pos"], anc["heading"], anc["zoom"], 0.56)
	await _frames(6)
	var p4 := _shots_dir.path_join("s3_precursor_pirate.png")
	await RenderingServer.frame_post_draw
	var e4 := root.get_texture().get_image().save_png(p4)
	_check(e4 == OK, "导出海寇帆影预告截图 %s（err=%d）" % [p4, e4])

	ep.call("cancel")
	await _frames(2)


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
