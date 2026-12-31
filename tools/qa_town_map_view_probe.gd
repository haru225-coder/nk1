extends SceneTree

var _run_done := false
## M2 泉州鸟瞰坊市独立灰盒视图验证探针。
## 覆盖：V1 16:9 画布换算、V2 1280×720 零越界与零重叠、V3 NPC 气泡与 +N 截断、
##       V4 BFS 折线滑移不穿墙、V5 简签左右避让与 6 类信号、V6 F9 校准与导出 JSON。

const TownMapViewScript := preload("res://scripts/ui/TownMapView.gd")
const TownRoadGraphScript := preload("res://scripts/town/TownRoadGraph.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")

var _passes := 0
var _fails := 0
var _ran_suites := PackedStringArray()


func _init() -> void:
	call_deferred("_run_guarded")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		printerr("FAIL: " + label)


func _read_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(txt)
	return data if data is Dictionary else {}


func _build_meta_labels(port_id: String) -> Dictionary:
	var fac_labels: Dictionary = {}
	var sc_root := _read_json("res://data/scenes.json")
	for sc in sc_root.get("scenes", []):
		if sc is Dictionary and str(sc.get("id", "")) == port_id:
			for fac in sc.get("facilities", []):
				if fac is Dictionary and fac.has("id"):
					fac_labels[str(fac["id"])] = {
						"title": str(fac.get("title", fac["id"])),
						"subtitle": str(fac.get("subtitle", "")),
					}
			break

	var dist_labels: Dictionary = {}
	var ds_root := _read_json("res://data/districts.json")
	for d in ds_root.get("districts", []):
		if d is Dictionary and str(d.get("port", "")) == port_id and d.has("id"):
			dist_labels[str(d["id"])] = {
				"name": str(d.get("name", d["id"])),
			}

	return {
		"facilities": fac_labels,
		"districts": dist_labels,
	}


func _point_to_segment_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 <= 0.0000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _point_to_polyline_dist(p: Vector2, poly: PackedVector2Array) -> float:
	if poly.is_empty():
		return 999.0
	if poly.size() == 1:
		return p.distance_to(poly[0])
	var best := 999.0
	for i in range(poly.size() - 1):
		var d := _point_to_segment_dist(p, poly[i], poly[i + 1])
		if d < best:
			best = d
	return best


func _find_button_by_name(node: Node, target_name: String) -> Button:
	if node is Button and node.name == target_name:
		return node as Button
	for c in node.get_children():
		var hit := _find_button_by_name(c, target_name)
		if hit != null:
			return hit
	return null


func _settle(frames: int = 3) -> void:
	for _i in range(frames):
		await process_frame


func _save_shot_if_requested(shot_dir: String, filename: String) -> void:
	if shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await _settle(3)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var out_path := shot_dir.path_join(filename)
		var err := img.save_png(out_path)
		_check(err == OK, "保存截图 %s" % filename)


func _run_guarded() -> void:
	await _run()
	if not _run_done:
		quit(1)


func _run() -> void:
	var map_data := _read_json("res://data/town_maps/quanzhou.json")
	var meta_labels := _build_meta_labels("quanzhou")
	var ctx := {
		"year": 1266,
		"month": 3,
		"day": 15,
		"monsoon": "calm",
		"war_status": "peace",
		"time_slot": "any",
		"tokens": 3,
		"tokens_max": 3,
		"active_companion_ids": ["lin_hua", "pu_shougeng"],
		"current_landmark": "houzhu_dock",
	}
	var resolved: Dictionary = TownNpcSchedulerScript.resolve_all("quanzhou", ctx)
	# 为 V3 在 houzhu_dock 确保至少 4 位在场 NPC（保留既有在船/过客，补至 4 人）。
	var dock_npcs: Array = resolved.get("houzhu_dock", [])
	var extras := [
		{"npc_id": "merchant_lin", "name": "林阿舶", "landmark": "houzhu_dock", "status": "盯船舱点货", "layer": "resident", "pinned": false, "badge": ""},
		{"npc_id": "monk_jinghai", "name": "净海", "landmark": "houzhu_dock", "status": "候潮渡江拓碑", "layer": "resident", "pinned": false, "badge": ""},
		{"npc_id": "maruding", "name": "马鲁丁", "landmark": "houzhu_dock", "status": "查验乳香货包", "layer": "visitor", "pinned": false, "badge": "过客"},
	]
	for ex in extras:
		if dock_npcs.size() >= 4:
			break
		var exists := false
		for cur in dock_npcs:
			if str(cur.get("npc_id", "")) == str(ex["npc_id"]):
				exists = true
				break
		if not exists:
			dock_npcs.append(ex)
	resolved["houzhu_dock"] = dock_npcs

	var shot_dir := OS.get_environment("NK1_TOWN_SHOT_DIR").strip_edges()
	if not shot_dir.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(shot_dir)

	var view: Control = TownMapViewScript.new()
	view.position = Vector2.ZERO
	view.size = Vector2(1280, 720)
	root.add_child(view)
	view.setup(map_data, resolved, ctx, meta_labels)
	await _settle(3)

	# --- V1: 16:9 画布等比换算 ---
	var r720: Rect2 = view.get_map_rect()
	_check(absf(r720.size.x - 1280.0) < 0.5 and absf(r720.size.y - 720.0) < 0.5, "V1 1280×720 map_rect 铺满画布")
	var sample_norm := Vector2(0.3825, 0.6841)
	var back_norm: Vector2 = view.map_to_norm(view.norm_to_map(sample_norm))
	_check(back_norm.distance_to(sample_norm) < 0.0005, "V1 720p norm_to_map/map_to_norm 往返误差 < 0.0005")

	view.size = Vector2(1440, 900)
	await _settle(2)
	var r900: Rect2 = view.get_map_rect()
	_check(absf((r900.size.x / r900.size.y) - (16.0 / 9.0)) < 0.005, "V1 1440×900 map_rect 保持 16:9")
	_check(r900.position.y > 1.0, "V1 1440×900 垂直居中留边")
	var back900: Vector2 = view.map_to_norm(view.norm_to_map(sample_norm))
	_check(back900.distance_to(sample_norm) < 0.0005, "V1 1440×900 往返误差 < 0.0005")

	view.size = Vector2(1280, 720)
	await _settle(2)
	_ran_suites.append("V1")

	# --- V2: 1280×720 零越界与零重叠 ---
	var screen_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var top_rect: Rect2 = view.get_top_bar_rect()
	var bot_rect: Rect2 = view.get_bottom_bar_rect()
	_check(screen_rect.encloses(top_rect) and screen_rect.encloses(bot_rect), "V2 顶底栏在 1280×720 内")

	var lm_rects: Dictionary = view.get_all_landmark_rects()
	var lm_ids: Array = lm_rects.keys()
	_check(lm_ids.size() == 12, "V2 地标包围盒共 12 个")
	for i in range(lm_ids.size()):
		var id_a := str(lm_ids[i])
		var ra: Rect2 = lm_rects[id_a]
		_check(screen_rect.encloses(ra), "V2 地标 %s 未越界" % id_a)
		_check(not ra.intersects(top_rect), "V2 地标 %s 不压顶栏" % id_a)
		_check(not ra.intersects(bot_rect), "V2 地标 %s 不压底栏" % id_a)
		for j in range(i + 1, lm_ids.size()):
			var id_b := str(lm_ids[j])
			var rb: Rect2 = lm_rects[id_b]
			_check(not ra.intersects(rb), "V2 地标 %s 与 %s 无重叠" % [id_a, id_b])

	var bubbles: Array = view.get_npc_bubble_rects()
	for b in bubbles:
		var br: Rect2 = b["rect"]
		var host := str(b["landmark_id"])
		_check(screen_rect.encloses(br), "V2 气泡(%s)未越界" % host)
		_check(not br.intersects(top_rect) and not br.intersects(bot_rect), "V2 气泡(%s)不压顶底栏" % host)
		for id_other in lm_ids:
			if str(id_other) == host:
				continue
			_check(not br.intersects(lm_rects[id_other] as Rect2), "V2 气泡(%s)不压其他地标 %s" % [host, id_other])
	_ran_suites.append("V2")

	await _save_shot_if_requested(shot_dir, "01_overview.png")

	# --- V3: NPC 气泡与 +N 截断 ---
	var dock_vis := 0
	var dock_ov := 0
	for b in bubbles:
		if str(b["landmark_id"]) == "houzhu_dock":
			if bool(b["is_overflow"]):
				dock_ov = int(b["overflow_count"])
			else:
				dock_vis += 1
	_check(dock_vis == 2 and dock_ov == dock_npcs.size() - 2, "V3 houzhu_dock 显示 2 枚气泡与 +%d 徽章" % (dock_npcs.size() - 2))
	view.select_landmark("houzhu_dock", true)
	await _settle(2)
	var brief_node: Control = view.get_brief_panel_node()
	var npc_btn_count := 0
	var all_have_tip := true
	for rec in dock_npcs:
		var nb := _find_button_by_name(brief_node, "Npc_%s" % str(rec["npc_id"]))
		if nb != null:
			npc_btn_count += 1
			if nb.tooltip_text.strip_edges().is_empty():
				all_have_tip = false
	_check(npc_btn_count == dock_npcs.size(), "V3 简签完整平铺全部 %d 位在场人物" % dock_npcs.size())
	_check(all_have_tip, "V3 简签全部人物按钮带悬停短态 tooltip")
	view.close_brief()
	await _settle(1)
	_ran_suites.append("V3")

	# --- V4: BFS 折线滑移不穿墙 ---
	var arrived_ids: Array[String] = []
	view.landmark_arrived.connect(func(lid: String) -> void: arrived_ids.append(lid))
	var g = TownRoadGraphScript.build(map_data)
	var expected_poly: PackedVector2Array = g.find_polyline("houzhu_dock", "cizao_kiln")
	var start_pos := expected_poly[0]
	var end_pos := expected_poly[expected_poly.size() - 1]
	view.set_force_animate(true)
	view.select_landmark("cizao_kiln", false)
	var samples: Array[Vector2] = []
	var max_dev_from_line := 0.0
	var max_dist_from_poly := 0.0
	for _f in range(240):
		await process_frame
		var cur: Vector2 = view.get_player_norm_pos()
		samples.append(cur)
		var d_poly := _point_to_polyline_dist(cur, expected_poly)
		if d_poly > max_dist_from_poly:
			max_dist_from_poly = d_poly
		var d_line := _point_to_segment_dist(cur, start_pos, end_pos)
		if d_line > max_dev_from_line:
			max_dev_from_line = d_line
		if not view.is_moving():
			break
	_check(not view.is_moving(), "V4 BFS 滑移按期抵达目标")
	_check(arrived_ids.has("cizao_kiln"), "V4 触发 landmark_arrived('cizao_kiln')")
	_check(max_dist_from_poly < 0.015, "V4 采样轨迹贴合 BFS 折线 (max_dist=%.4f)" % max_dist_from_poly)
	_check(max_dev_from_line > 0.03, "V4 采样轨迹偏离直线连线未穿墙 (max_dev=%.4f)" % max_dev_from_line)

	# 中途打断改点测试
	arrived_ids.clear()
	view.select_landmark("luoyang_jiuri", false)
	await _settle(2)
	view.select_landmark("kaiyuan_temple", false)
	for _f in range(240):
		await process_frame
		if not view.is_moving():
			break
	_check(not view.is_moving() and arrived_ids.has("kaiyuan_temple"), "V4 中途打断改点后抵达 kaiyuan_temple")
	_ran_suites.append("V4")

	# --- V5: 简签左右避让、关闭与 6 类信号 ---
	var sig_log := {"fac": [], "dist": [], "npc": [], "leave": 0, "leave_3d": 0, "wait": 0, "dir": 0, "closed": 0}
	view.facility_requested.connect(func(fid: String, lid: String) -> void: sig_log["fac"].append([fid, lid]))
	view.district_requested.connect(func(did: String, lid: String) -> void: sig_log["dist"].append([did, lid]))
	view.npc_requested.connect(func(nid: String, lid: String) -> void: sig_log["npc"].append([nid, lid]))
	view.leave_port_requested.connect(func() -> void: sig_log["leave"] += 1)
	view.leave_port_3d_requested.connect(func() -> void: sig_log["leave_3d"] += 1)
	view.wait_day_requested.connect(func() -> void: sig_log["wait"] += 1)
	view.directory_requested.connect(func() -> void: sig_log["dir"] += 1)
	view.brief_closed.connect(func() -> void: sig_log["closed"] += 1)

	# 左半屏 kaiyuan_temple (0.34) -> 简签在右半屏
	view.select_landmark("kaiyuan_temple", true)
	await _settle(2)
	var br_right: Rect2 = view.get_brief_rect()
	_check(view.is_brief_open() and br_right.position.x > 640.0, "V5 左半屏地标简签避让至右半屏")
	_check(screen_rect.encloses(br_right) and not br_right.intersects(top_rect) and not br_right.intersects(bot_rect), "V5 右侧简签未越界且不压顶底栏")
	await _save_shot_if_requested(shot_dir, "02_brief_right.png")

	# 右半屏 shibo_office (0.58) -> 简签在左半屏
	view.select_landmark("shibo_office", true)
	await _settle(2)
	var br_left: Rect2 = view.get_brief_rect()
	_check(view.is_brief_open() and br_left.end.x < 640.0, "V5 右半屏地标简签避让至左半屏")
	_check(screen_rect.encloses(br_left) and not br_left.intersects(top_rect) and not br_left.intersects(bot_rect), "V5 左侧简签未越界且不压顶底栏")
	await _save_shot_if_requested(shot_dir, "03_brief_left.png")

	# 触发 6 类信号
	var fac_btn := _find_button_by_name(brief_node, "Fac_city_yamen")
	var dist_btn := _find_button_by_name(brief_node, "Dist_qz_shibo")
	var npc_btn: Button = null
	for rec in resolved.get("shibo_office", []):
		npc_btn = _find_button_by_name(brief_node, "Npc_%s" % str(rec["npc_id"]))
		if npc_btn != null:
			break
	_check(fac_btn != null and dist_btn != null, "V5 shibo_office 含设施与城区按钮")
	if fac_btn != null:
		fac_btn.emit_signal("pressed")
	if dist_btn != null:
		dist_btn.emit_signal("pressed")
	if npc_btn != null:
		npc_btn.emit_signal("pressed")
	else:
		# 兜底：若该日 shibo_office 无常驻，切至 houzhu_dock 点 NPC 按钮验证
		view.select_landmark("houzhu_dock", true)
		await _settle(1)
		var dock_npc_btn := _find_button_by_name(brief_node, "Npc_%s" % str(dock_npcs[0]["npc_id"]))
		if dock_npc_btn != null:
			dock_npc_btn.emit_signal("pressed")

	var btn_dir := _find_button_by_name(view, "BtnDirectory")
	var btn_wait := _find_button_by_name(view, "BtnWaitDay")
	var btn_leave_3d := _find_button_by_name(view, "BtnLeavePort3D")
	var btn_leave := _find_button_by_name(view, "BtnLeavePort")
	if btn_dir != null:
		btn_dir.emit_signal("pressed")
	if btn_wait != null:
		btn_wait.emit_signal("pressed")
	if btn_leave_3d != null:
		btn_leave_3d.emit_signal("pressed")
	if btn_leave != null:
		btn_leave.emit_signal("pressed")

	_check((sig_log["fac"] as Array).size() == 1 and sig_log["fac"][0][0] == "city_yamen", "V5 facility_requested 精准触发")
	_check((sig_log["dist"] as Array).size() == 1 and sig_log["dist"][0][0] == "qz_shibo", "V5 district_requested 精准触发")
	_check((sig_log["npc"] as Array).size() == 1, "V5 npc_requested 精准触发")
	_check(int(sig_log["dir"]) == 1 and int(sig_log["wait"]) == 1 and int(sig_log["leave"]) == 1 and int(sig_log["leave_3d"]) == 1, "V5 底栏四按钮信号均精准触发")

	# 点击空白关闭简签
	view.click_blank_at(Vector2(160, 140))
	await _settle(1)
	_check(not view.is_brief_open() and int(sig_log["closed"]) >= 1, "V5 点击空白处关闭简签")

	# ESC 关闭简签
	var prev_closed := int(sig_log["closed"])
	view.select_landmark("kaiyuan_temple", true)
	await _settle(1)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	view._gui_input(esc)
	await _settle(1)
	_check(not view.is_brief_open() and int(sig_log["closed"]) == prev_closed + 1, "V5 ESC 关闭简签并派发 brief_closed")
	_ran_suites.append("V5")

	# --- V6: F9 校准、拖拽与导出 JSON ---
	var exported: Array[String] = []
	view.calibration_exported.connect(func(txt: String) -> void: exported.append(txt))
	view.set_debug_calibration_enabled(true)
	await _settle(2)
	_check(view.is_debug_calibration_enabled(), "V6 F9 校准模式已开启")

	var target_px := Vector2(780.0, 390.0)
	var expected_norm: Vector2 = view.map_to_norm(target_px)
	view.drag_landmark_to_map_pos("shibo_office", target_px)
	await _settle(1)
	var updated_norm: Vector2 = view.get_landmark_norm_pos("shibo_office")
	_check(updated_norm.distance_to(expected_norm) < 0.0005, "V6 拖拽实时更新 shibo_office 归一化坐标")

	var json_txt: String = view.export_calibration_json()
	var parsed: Variant = JSON.parse_string(json_txt)
	_check(exported.size() == 1 and parsed is Dictionary, "V6 export_calibration_json 合法并触发信号")
	if parsed is Dictionary:
		var pd: Dictionary = parsed
		_check((pd.get("canvas_size", []) as Array) == [1920.0, 1080.0], "V6 导出 JSON 含 canvas_size=[1920,1080]")
		var lms: Array = pd.get("landmarks", [])
		_check(lms.size() == 12, "V6 导出 JSON 含 12 个地标")
		var shibo_ok := false
		for entry in lms:
			if entry is Dictionary and str(entry.get("id", "")) == "shibo_office":
				var ep: Array = entry.get("pos", [0.0, 0.0])
				shibo_ok = Vector2(float(ep[0]), float(ep[1])).distance_to(expected_norm) < 0.0005
		_check(shibo_ok, "V6 导出 JSON 中 shibo_office.pos 与拖拽一致")
	await _save_shot_if_requested(shot_dir, "04_f9_calibration.png")
	view.set_debug_calibration_enabled(false)
	_ran_suites.append("V6")

	# --- V7: M4 正式界画贴图与早/午/暮/烟雨四态氛围 ---
	var expect_bg := not str(map_data.get("bg", "")).strip_edges().is_empty()
	if expect_bg:
		_check(bool(view.has_bg_texture()), "V7 M4 正式界画底图已加载（非灰盒）")
	else:
		_check(not bool(view.has_bg_texture()), "V7 灰盒模式无底图贴图")
	var presets := [
		["dawn", "05_m4_dawn.png"],
		["afternoon", "06_m4_afternoon.png"],
		["dusk", "07_m4_dusk.png"],
		["mist_rain", "08_m4_mist_rain.png"],
	]
	for p in presets:
		view.set_ambient_preset(str(p[0]))
		_check(str(view.get_ambient_preset()) == str(p[0]), "V7 氛围预设切换为 %s" % str(p[0]))
		await _save_shot_if_requested(shot_dir, str(p[1]))
	_ran_suites.append("V7")

	_check(_ran_suites.size() == 7, "全部 7 组视图测试套件均已执行完成")
	print("qa_town_map_view_probe: %s suites=%d passes=%d fails=%d" % ["PASS" if _fails == 0 else "FAIL", _ran_suites.size(), _passes, _fails])
	_run_done = true
	quit(0 if _fails == 0 else 1)
