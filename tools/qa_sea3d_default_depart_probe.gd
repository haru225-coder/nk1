extends SceneTree
## WP-S6 默认出航进 3D 开放海疆探针（headless，经门锁跑）：
##   godot --headless --path . -s res://tools/qa_sea3d_default_depart_probe.gd
## 验证：
##   一、岸带「看风」默认直入 OpenSea3D：验引、扣钱/留意照旧，验引那句与起锚句在 3D 札记与顶匾，depart_note 读完即清。
##   二、坊市「出城/出港」默认也直入 OpenSea3D。
##   三、3D 舆图「切往旧海图快航」仍能进 SeaChart，验引那句随快航转交海图。
##   四、门槛与验引不放行时留在港页，不误进 3D。
## 判词：末行 QA_SEA3D_DEFAULT_DEPART PASS|FAIL cases=N fails=K；有失败退 1；本进程 SCRIPT ERROR 也判红。

const TAG := "QA_SEA3D_DEFAULT_DEPART"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const MAIN_PATH := "res://scenes/Main.tscn"
const SEA3D_PATH := "res://scenes/OpenSea3D.tscn"
const CHART_PATH := "res://scenes/SeaChart.tscn"
const BRIBE := "塞了 50 钱给小吏，强行出港"
const TURNED_BACK := "小吏毫不客气地把你轰回港内"

var _gs: Node = null
var _gm: Node = null
var _fleet: Node = null
var _cal: Node = null
var _cases := 0
var _fails := 0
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
		print("  ✗ " + msg)


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	await process_frame
	var cine: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	cine.set("auto_opening", false)
	cine.set("opening_seen", true)
	_gs = root.get_node("GameState")
	_gm = root.get_node("GameManager")
	_fleet = root.get_node("Fleet")
	_cal = root.get_node("Calendar")
	print("== 一、岸带「看风」默认进 OpenSea3D")
	await _sec_shore_default()
	print("== 二、坊市「出城/出港」默认进 OpenSea3D")
	await _sec_town_default()
	print("== 三、3D 舆图可切往旧海图快航")
	await _sec_fast_chart()
	print("== 四、不放行时留在港页")
	await _sec_failed_stay()
	_report()


func _opening(money: int) -> void:
	_gs.call("from_dict", {})
	_gs.set("chapter", 1)
	_gs.set("money", money)
	_gs.set("last_port", "quanzhou")
	_gs.set("visited_ports", ["quanzhou"])
	_gs.set("has_customs_permit", false)
	_gs.set("pu_attention", 0)
	_gs.set("loaded_with_beats", true)
	for b in _gm.get("port_beats_data").get("beats", []):
		_gs.call("beat_mark", str((b as Dictionary).get("entry", "")))
	_cal.call("from_dict", {"year": 1255, "month": 3, "day": 1})
	_fleet.call("from_dict", {"ships": [{"type": "sampan", "name": "无名小艍", "durability": 120.0, "max_durability": 120.0,
		"crew": 6, "sail_level": 1, "armor_level": 1, "cargo": {}}], "water": 80, "food": 80, "morale": 70})
	_fleet.set("at_sea", false)
	_gm.set("depart_note", "")
	_gm.set("depart_permit", false)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _new_main() -> Node:
	var main: Node = (load(MAIN_PATH) as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(3)
	main.call("load_scene", "quanzhou")
	await _frames(2)
	return main


func _await_scene(path: String) -> Node:
	for _i in 140:
		await process_frame
		var cs := current_scene
		if cs != null and is_instance_valid(cs) and cs.scene_file_path == path and cs.is_node_ready():
			await _frames(2)
			return cs
	return null


func _drop(n: Node) -> void:
	if n != null and is_instance_valid(n):
		if current_scene == n:
			current_scene = null
		n.queue_free()
	await _frames(2)


func _find_button_by_text(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and (node as Button).text == text and not node.is_queued_for_deletion():
		return node as Button
	for c in node.get_children():
		var hit := _find_button_by_text(c, text)
		if hit != null:
			return hit
	return null


func _index_of(lines: PackedStringArray, needle: String) -> int:
	for i in lines.size():
		if lines[i].contains(needle):
			return i
	return -1


func _check_sea_note(sea: Node, label: String) -> void:
	var lines: PackedStringArray = sea.get("_log_lines")
	var i_note := _index_of(lines, BRIBE)
	var i_anchor := _index_of(lines, "自 泉州 起锚")
	_check(i_note >= 0, "%s：3D 札记里有验引那句（%s）" % [label, lines])
	_check(i_anchor >= 0 and i_anchor < i_note, "%s：起锚句在验引句上面（新的在上：起锚 %d、验引 %d）" % [label, i_anchor, i_note])
	_check(str(sea.get("_latest_note")).contains(BRIBE), "%s：3D 顶匾第二行报验引那句（「%s」）" % [label, str(sea.get("_latest_note"))])
	_check(str(sea.get("_notice_lbl").text).contains(BRIBE) and bool(sea.get("_notice_bar").visible),
		"%s：3D 顶部注条亮出验引那句（「%s」）" % [label, str(sea.get("_notice_lbl").text)])
	_check(str(_gm.get("depart_note")) == "", "%s：depart_note 读完即清" % label)


func _sec_shore_default() -> void:
	_opening(940)
	var main := await _new_main()
	main.call("_on_set_sail")
	var sea := await _await_scene(SEA3D_PATH)
	_check(sea != null, "岸带「看风」默认换到 OpenSea3D.tscn")
	if sea == null:
		await _drop(current_scene)
		return
	_check(current_scene.scene_file_path == SEA3D_PATH and current_scene.scene_file_path != CHART_PATH, "只在 3D 开放海疆，不落旧海图")
	_check(int(_gs.get("money")) == 890 and int(_gs.get("pu_attention")) == 20,
		"验引账照旧：钱 940 → %d、蒲家留意 0 → %d" % [int(_gs.get("money")), int(_gs.get("pu_attention"))])
	_check(bool(_fleet.get("at_sea")), "放行后 Fleet.at_sea 置真")
	_check_sea_note(sea, "看风")
	await _drop(sea)


func _sec_town_default() -> void:
	_opening(940)
	var main := await _new_main()
	main.call("_on_town_leave_port")
	var sea := await _await_scene(SEA3D_PATH)
	_check(sea != null, "坊市「出城/出港」默认换到 OpenSea3D.tscn")
	if sea == null:
		await _drop(current_scene)
		return
	_check(str(_gm.get("depart_note")) == "" and bool(_fleet.get("at_sea")), "坊市出城也走验引放行并读完即清")
	_check_sea_note(sea, "出城")
	await _drop(sea)


func _sec_fast_chart() -> void:
	_opening(940)
	var main := await _new_main()
	main.call("_on_set_sail")
	var sea := await _await_scene(SEA3D_PATH)
	_check(sea != null, "先默认进 3D")
	if sea == null:
		await _drop(current_scene)
		return
	var overlay = sea.get("_map_overlay")
	var fast_btn := _find_button_by_text(overlay, "切往旧海图快航")
	_check(overlay != null and fast_btn != null, "3D 舆图保留「切往旧海图快航」入口")
	if overlay != null:
		overlay.emit_signal("classic_chart_requested")
	var chart := await _await_scene(CHART_PATH)
	_check(chart != null, "从 3D 舆图切到旧海图快航 SeaChart.tscn")
	if chart == null:
		await _drop(current_scene)
		return
	var lines: PackedStringArray = chart.get("_log_lines")
	_check(_index_of(lines, BRIBE) >= 0, "快航海图札记接住验引那句（%s）" % lines)
	_check(str(chart.get("_latest_note")).contains(BRIBE), "快航海图顶匾接住验引那句（「%s」）" % str(chart.get("_latest_note")))
	_check(str(_gm.get("depart_note")) == "", "快航海图读完即清")
	await _drop(chart)


func _sec_failed_stay() -> void:
	_opening(30)
	var main := await _new_main()
	main.call("_on_set_sail")
	await _frames(6)
	_check(current_scene == main and is_instance_valid(main), "验引不放行（30 钱不够塞）：不换 3D、留在港页")
	var logs: PackedStringArray = main.get("_log_lines")
	_check(_index_of(logs, TURNED_BACK) >= 0, "港页记事栏写遣返那句（%s）" % logs)
	_check(str(_gm.get("depart_note")) == "" and not bool(_fleet.get("at_sea")), "不放行不留验引句、不置 at_sea")
	await _drop(main)

	_opening(940)
	_fleet.set("water", 0)
	_fleet.set("food", 0)
	main = await _new_main()
	main.call("_on_set_sail")
	await _frames(6)
	_check(current_scene == main and is_instance_valid(main), "水粮不足门槛拦截：不换 3D、留在港页")
	await _drop(main)
