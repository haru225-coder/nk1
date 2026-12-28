extends SceneTree
## S2 宋式二十四山向动态水罗盘 HUD 与航法三策拨签探针（headless + 有窗口截图双模）。
## 用法：
##   无头断言：godot --headless --path . -s res://tools/qa_compass_widget_probe.gd
##   导出截图：godot --path . -s res://tools/qa_compass_widget_probe.gd -- --shots <输出目录>
## 末行 QA_COMPASS_WIDGET PASS|FAIL cases=N fails=M；fails>0 时退 1；本进程 SCRIPT ERROR 也判红。
## -s 下勿写 autoload 标识符，一律通过 root.get_node_or_null 读取。

const TAG := "QA_COMPASS_WIDGET"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const CompassWidgetScript := preload("res://scripts/ui/CompassWidget.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _shots_dir := ""
var _last_emitted_order := -999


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


func _on_order_emitted(order_val: int) -> void:
	_last_emitted_order = order_val


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var is_headless := (DisplayServer.get_name() == "headless")
	print("== A、CompassWidget 独立零 autoload 校验（headless=%s）" % str(is_headless))
	await _sec_standalone()

	if _shots_dir != "" and not is_headless:
		DirAccess.make_dir_recursive_absolute(_shots_dir)
		await _shot_matrix()

	print("== B、SeaChart.tscn 1280x720 集成与零重叠校验")
	await _sec_seachart()

	_report()


func _sec_standalone() -> void:
	# 1. 二十四山向针名
	var needle_cases := [
		[0.0, "子针"],
		[7.5, "子癸针"],
		[45.0, "艮针"],
		[112.5, "乙辰针"],
		[225.0, "坤针"],
		[359.0, "子针"],
	]
	var needle_bad: Array[String] = []
	for pair in needle_cases:
		var got := str(CompassWidgetScript.needle_name(float(pair[0])))
		if got != str(pair[1]):
			needle_bad.append("%.1f°→%s(应%s)" % [float(pair[0]), got, str(pair[1])])
	_check(needle_bad.is_empty(), "二十四山向正位与缝针读法正确（错：%s）" % ("无" if needle_bad.is_empty() else "、".join(needle_bad)))

	# 2. 季风来向角与顺/横/顶/无定风夹角关系
	var wf_ne := float(CompassWidgetScript.wind_from_bearing(225.0, "ne"))
	var wf_sw := float(CompassWidgetScript.wind_from_bearing(45.0, "sw"))
	var wf_calm := float(CompassWidgetScript.wind_from_bearing(-1.0, "calm"))
	_check(absf(wf_ne - 45.0) < 0.01 and absf(wf_sw - 225.0) < 0.01 and wf_calm < 0.0,
		"季风来向换算正确（NE=%.1f° SW=%.1f° calm=%.1f°）" % [wf_ne, wf_sw, wf_calm])

	var r_ne_fair: Dictionary = CompassWidgetScript.wind_relation(225.0, 225.0, "ne")
	var r_ne_beam: Dictionary = CompassWidgetScript.wind_relation(135.0, 225.0, "ne")
	var r_ne_foul: Dictionary = CompassWidgetScript.wind_relation(45.0, 225.0, "ne")
	var r_sw_fair: Dictionary = CompassWidgetScript.wind_relation(45.0, 45.0, "sw")
	var r_sw_beam: Dictionary = CompassWidgetScript.wind_relation(315.0, 45.0, "sw")
	var r_sw_foul: Dictionary = CompassWidgetScript.wind_relation(225.0, 45.0, "sw")
	var r_calm: Dictionary = CompassWidgetScript.wind_relation(180.0, -1.0, "calm")
	_check(
		str(r_ne_fair["code"]) == "fair" and str(r_ne_beam["code"]) == "beam" and str(r_ne_foul["code"]) == "foul"
		and str(r_sw_fair["code"]) == "fair" and str(r_sw_beam["code"]) == "beam" and str(r_sw_foul["code"]) == "foul"
		and str(r_calm["code"]) == "calm",
		"顺/横/顶/无定风判定正确（NE:%s/%s/%s SW:%s/%s/%s calm:%s）" % [
			str(r_ne_fair["label"]), str(r_ne_beam["label"]), str(r_ne_foul["label"]),
			str(r_sw_fair["label"]), str(r_sw_beam["label"]), str(r_sw_foul["label"]),
			str(r_calm["label"]),
		]
	)

	var c_fair: Color = r_ne_fair["color"]
	var c_beam: Color = r_ne_beam["color"]
	var c_foul: Color = r_ne_foul["color"]
	var c_calm: Color = r_calm["color"]
	var colors_distinct := (c_fair != c_beam and c_beam != c_foul and c_fair != c_foul and c_calm != c_fair)
	var calm_sat := (c_fair.s < 0.75 and c_beam.s < 0.75 and c_foul.s < 0.75 and c_calm.s < 0.75)
	_check(colors_distinct and calm_sat,
		"顺/横/顶/无定风采用克制宋画色阶（区分=%s，饱和度 %.2f/%.2f/%.2f/%.2f < 0.75）" % [
			str(colors_distinct), c_fair.s, c_beam.s, c_foul.s, c_calm.s,
		])

	# 3. 实例化与拨签信号校验
	var cw: Control = CompassWidgetScript.new()
	root.add_child(cw)
	await _frames(2)
	cw.connect("course_order_selected", _on_order_emitted)
	var btns: Array = cw.call("get_order_buttons")
	var btn_texts: PackedStringArray = PackedStringArray()
	for b in btns:
		btn_texts.append((b as Button).text)
	_check(btns.size() == 3 and btn_texts == PackedStringArray(["傍岸", "针路", "外洋"]),
		"三策拨签恰好 3 颗且序为傍岸/针路/外洋（现 %s）" % str(btn_texts))

	var emit_seq: Array[int] = []
	var order_seq: Array[int] = []
	for i in range(btns.size()):
		_last_emitted_order = -999
		(btns[i] as Button).emit_signal("pressed")
		emit_seq.append(_last_emitted_order)
		order_seq.append(int(cw.call("get_course_order")))
	_check(emit_seq == [2, 0, 1] and order_seq == [2, 0, 1],
		"拨签点击发出 course_order_selected=[2,0,1] 并同步选中态（emit=%s state=%s）" % [str(emit_seq), str(order_seq)])

	cw.call("set_orders_disabled", true)
	var all_disabled := true
	for b in btns:
		all_disabled = all_disabled and (b as Button).disabled
	_check(all_disabled, "set_orders_disabled(true) 锁定全部 3 颗拨签")
	cw.call("set_orders_disabled", false)

	# 4. 浮针动态行为（headless 默认关闭微颤；显式开启验证阻尼微颤）
	cw.call("set_monsoon", "ne", 225.0, 1.0)
	cw.call("set_sailing", true)
	if DisplayServer.get_name() == "headless":
		cw.call("set_force_wobble", false)
		cw.call("set_course", 123.5, true)
		cw.call("step_motion", 0.25)
		var d_hl := absf(rad_to_deg(angle_difference(deg_to_rad(float(cw.call("get_display_bearing"))), deg_to_rad(123.5))))
		_check(d_hl < 0.001, "headless 默认零微颤瞬时对齐目标角（偏差 %.4f°）" % d_hl)
	else:
		_check(true, "有窗口模式下跳过 headless 零微颤默认分支（已由无头运行覆盖）")

	# 先立即对齐到 225°，再测行船微颤幅度（有窗口模式下 DisplayServer != headless，需调用 snap_to_target）
	cw.call("set_course", 225.0, true)
	cw.call("snap_to_target")
	cw.call("set_force_wobble", true)
	var max_dev := 0.0
	for _k in range(24):
		cw.call("step_motion", 0.1)
		var dev := absf(rad_to_deg(angle_difference(deg_to_rad(float(cw.call("get_display_bearing"))), deg_to_rad(225.0))))
		if dev > max_dev:
			max_dev = dev
	_check(max_dev > 0.1 and max_dev < 4.0, "开启微颤时行船浮针呈轻微阻尼微颤（最大偏角 %.2f° ∈ (0.1, 4.0)）" % max_dev)

	# 已有航向切到另一航向（225° → 135°）在开启微颤下应平滑阻尼趋近目标角
	cw.call("set_sailing", false)
	cw.call("set_course", 225.0, true)
	cw.call("snap_to_target")
	cw.call("set_course", 135.0, true)
	cw.call("step_motion", 0.05)
	var mid_diff := absf(rad_to_deg(angle_difference(deg_to_rad(float(cw.call("get_display_bearing"))), deg_to_rad(135.0))))
	for _s2 in range(30):
		cw.call("step_motion", 0.05)
	var end_diff := absf(rad_to_deg(angle_difference(deg_to_rad(float(cw.call("get_display_bearing"))), deg_to_rad(135.0))))
	_check(mid_diff > 10.0 and mid_diff < 89.0 and end_diff < 0.5,
		"已有航向切换（225°→135°）呈平滑阻尼收敛（首步余 %.2f° → 末步余 %.2f°）" % [mid_diff, end_diff])

	root.remove_child(cw)
	cw.free()


func _shot_matrix() -> void:
	var board := ColorRect.new()
	board.color = Color(0.86, 0.80, 0.67, 1.0)
	board.size = Vector2(1280, 720)
	root.add_child(board)

	var body_font: Font = load("res://assets/fonts/LXGWWenKai-Medium.ttf") as Font
	if body_font == null:
		body_font = ThemeDB.fallback_font

	var title := Label.new()
	title.text = "S2 宋式二十四山向动态水罗盘 — 季风来向 / 顺横顶风 / 三策刻度带对比"
	title.position = Vector2(44, 24)
	title.add_theme_font_override("font", body_font)
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.16, 0.13, 0.10, 1.0))
	board.add_child(title)

	var specs := [
		["东北季风 · 顺风（傍岸）", "ne", 225.0, 1.0, 225.0, true, 2, false, false],
		["东北季风 · 横风（针路）", "ne", 225.0, 0.8, 135.0, true, 0, false, false],
		["东北季风 · 顶风（外洋）", "ne", 225.0, 1.0, 45.0, true, 1, false, false],
		["西南季风 · 顺风（外洋）", "sw", 45.0, 1.0, 45.0, true, 1, false, false],
		["无定风 · 转换期（针路）", "calm", -1.0, 0.3, 180.0, true, 0, false, false],
		["行船锁定态 · 顶风（针路）", "sw", 45.0, 1.0, 210.0, true, 0, true, true],
	]

	for idx in range(specs.size()):
		var sp: Array = specs[idx]
		var col := idx % 3
		var row := idx / 3
		var x := 76.0 + float(col) * 392.0
		var y := 82.0 + float(row) * 308.0

		var card := Panel.new()
		card.position = Vector2(x, y)
		card.size = Vector2(344, 282)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.92, 0.87, 0.75, 0.78)
		sb.border_color = Color(0.22, 0.18, 0.14, 0.45)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		card.add_theme_stylebox_override("panel", sb)
		board.add_child(card)

		var lbl := Label.new()
		lbl.text = str(sp[0])
		lbl.position = Vector2(x, y + 10)
		lbl.size = Vector2(344, 24)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", body_font)
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color(0.18, 0.15, 0.11, 1.0))
		board.add_child(lbl)

		var cw: Control = CompassWidgetScript.new()
		cw.position = Vector2(x + 82.0, y + 38.0)
		cw.call("set_fonts", body_font, body_font)
		cw.call("set_monsoon", str(sp[1]), float(sp[2]), float(sp[3]))
		cw.call("set_course", float(sp[4]), bool(sp[5]))
		cw.call("snap_to_target")
		cw.call("set_course_order", int(sp[6]))
		cw.call("set_sailing", bool(sp[7]))
		cw.call("set_orders_disabled", bool(sp[8]))
		board.add_child(cw)
		var d_mat := absf(rad_to_deg(angle_difference(deg_to_rad(float(cw.call("get_display_bearing"))), deg_to_rad(float(sp[4])))))
		_check(d_mat < 0.01, "矩阵展示罗盘「%s」红针与目标角对齐（偏差 %.4f°）" % [str(sp[0]), d_mat])

	await _frames(6)
	var out_path := _shots_dir.path_join("s2_compass_matrix.png")
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(out_path)
	_check(err == OK, "导出对比矩阵截图 %s（err=%d）" % [out_path, err])

	root.remove_child(board)
	board.free()
	await _frames(2)


func _sec_seachart() -> void:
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

	# 1. 仅存在 1 枚水罗盘且无重复航法栏
	var cw_list: Array = []
	for node in chart.find_children("*", "Control", true, false):
		if node.get_script() == CompassWidgetScript:
			cw_list.append(node)
	var cw: Control = chart.get("compass")
	var order_row: Node = chart.get("order_row")
	_check(cw_list.size() == 1 and cw != null and cw_list[0] == cw,
		"SeaChart 中仅保留 1 枚宋式水罗盘且无双罗盘叠放（计数=%d）" % cw_list.size())
	_check(cw != null and order_row == cw.call("get_order_row"),
		"SeaChart.order_row 复用罗盘下缘拨签容器（无重复航法栏）")

	# 2. 1280x720 越界与重叠校验
	var view := Rect2(Vector2.ZERO, Vector2(1280.0, 720.0))
	var cw_rect := cw.get_global_rect()
	var in_bounds := view.encloses(cw_rect)
	var btns: Array = cw.call("get_order_buttons")
	var btn_overlap := false
	for i in range(btns.size()):
		var bi := (btns[i] as Control).get_global_rect()
		if not view.encloses(bi):
			in_bounds = false
		for j in range(i + 1, btns.size()):
			var bj := (btns[j] as Control).get_global_rect()
			if bi.intersects(bj) and bi.intersection(bj).get_area() > 0.5:
				btn_overlap = true
	_check(in_bounds and not btn_overlap,
		"罗盘与三策拨签均在 1280x720 画面内且彼此不重叠（rect=%s）" % str(cw_rect))

	var cartouche: Control = chart.get("_cartouche")
	var scale_bar: Control = chart.get("scale_bar")
	var heading_row: Control = chart.get("heading_row")
	var hud_overlap := false
	for other in [cartouche, scale_bar, heading_row]:
		if other != null and (other as Control).is_visible_in_tree():
			var orect: Rect2 = (other as Control).get_global_rect()
			if cw_rect.intersects(orect) and cw_rect.intersection(orect).get_area() > 0.5:
				hud_overlap = true
	_check(not hud_overlap, "罗盘与题记框 / 比例尺 / 航向牌栏零重叠")

	# 3. 航向同步与拨签联动 SeaChart.course_order
	var hand: PackedStringArray = chart.get("_hand")
	var pick_port := _pick_southbound_port(chart, hand)
	if pick_port != "":
		chart.call("_select_heading", pick_port)
		await _frames(4)
		var want_deg := float(chart.call("_compass_bearing"))
		var target_deg := float(cw.call("get_target_bearing"))
		var target_diff := absf(rad_to_deg(angle_difference(deg_to_rad(want_deg), deg_to_rad(target_deg))))
		if DisplayServer.get_name() == "headless":
			var got_deg := float(cw.call("get_display_bearing"))
			var diff := absf(rad_to_deg(angle_difference(deg_to_rad(want_deg), deg_to_rad(got_deg))))
			_check(target_diff < 0.01 and diff < 0.01, "选中去向后罗盘浮针精确对齐 _compass_bearing（目标偏差 %.4f° 显示偏差 %.4f°）" % [target_diff, diff])
		else:
			for _s in range(20):
				cw.call("step_motion", 0.05)
			var got_deg_w := float(cw.call("get_display_bearing"))
			var diff_w := absf(rad_to_deg(angle_difference(deg_to_rad(want_deg), deg_to_rad(got_deg_w))))
			_check(target_diff < 0.01 and diff_w < 3.0, "选中去向后罗盘目标角精确对齐且浮针平滑收敛（目标偏差 %.4f° 阻尼后 %.2f°）" % [target_diff, diff_w])
	else:
		_check(false, "泉州手牌非空")

	var offshore_btn := btns[2] as Button
	offshore_btn.emit_signal("pressed")
	await _frames(4)
	_check(int(chart.get("course_order")) == 1 and int(cw.call("get_course_order")) == 1,
		"点击「外洋」拨签同步更新 SeaChart.course_order=1")

	# 4. 有窗口导出实景图（东北季风顺风·外洋 / 西南季风顶风·傍岸）
	if _shots_dir != "" and DisplayServer.get_name() != "headless":
		await _frames(8)
		var p_ne := _shots_dir.path_join("s2_seachart_ne_fair.png")
		await RenderingServer.frame_post_draw
		var img_ne := root.get_texture().get_image()
		var e1 := img_ne.save_png(p_ne)
		_check(e1 == OK, "导出实景截图 %s（err=%d）" % [p_ne, e1])

		cal.from_dict({"year": 1260, "month": 6, "day": 1})
		var coast_btn := btns[0] as Button
		coast_btn.emit_signal("pressed")
		if pick_port != "":
			chart.call("_select_heading", pick_port)
		chart.call("_refresh_status")
		await _frames(10)
		var p_sw := _shots_dir.path_join("s2_seachart_sw_foul.png")
		await RenderingServer.frame_post_draw
		var img_sw := root.get_texture().get_image()
		var e2 := img_sw.save_png(p_sw)
		_check(e2 == OK, "导出实景截图 %s（err=%d）" % [p_sw, e2])

	root.remove_child(chart)
	chart.free()
	root.remove_child(main)
	main.free()


func _pick_southbound_port(chart: Node, hand: PackedStringArray) -> String:
	var voy: Node = root.get_node_or_null("Voyage")
	if hand.is_empty():
		return ""
	var origin := str(chart.get("origin_port"))
	var best_pid := str(hand[0])
	var best_diff := 999.0
	for pid in hand:
		var brg := float(voy.overall_bearing(origin, str(pid))) if voy != null else 180.0
		var d := absf(rad_to_deg(angle_difference(deg_to_rad(brg), deg_to_rad(225.0))))
		if d < best_diff:
			best_diff = d
			best_pid = str(pid)
	return best_pid


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
