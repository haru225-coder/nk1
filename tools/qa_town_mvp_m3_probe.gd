extends SceneTree
## M3 泉州鸟瞰坊市双轨薄接入、3 筹/日、酒馆置酒打听日限与旧档稀疏兼容探针。
## 覆盖：M3-1 双轨默认开关与 1280×720 入口、M3-2 三类子页跳转原地标回流与 EventNet 感知、
##       M3-3 3 筹/日、绝不扣筹白名单与 0 筹温和体验、M3-4 酒馆置酒打听、M3-5 旧档兼容与往返。

const TAG := "QA_TOWN_MVP_M3"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")

var TownRuntime: GDScript = null
var DistrictsBook: GDScript = null
var EventNetScript: GDScript = null

var _main: Node = null
var _gs: Node = null
var _gm: Node = null
var _cal: Node = null
var _fleet: Node = null
var _crew: Node = null
var _eco: Node = null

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
	ProjectSettings.set_setting(TownRuntime.DEFAULT_SETTING_KEY, true)
	if _gs != null and _gs.has_meta("town_story_pins"):
		_gs.remove_meta("town_story_pins")
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _cases, _fails])
	quit(1 if _fails > 0 else 0)


func _settle(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _find_button(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and (node as Button).text == text and not node.is_queued_for_deletion():
		return node as Button
	for c in node.get_children():
		var hit := _find_button(c, text)
		if hit != null:
			return hit
	return null


func _find_button_by_name(node: Node, target: String) -> Button:
	if node == null:
		return null
	if node is Button and node.name == target and not node.is_queued_for_deletion():
		return node as Button
	for c in node.get_children():
		var hit := _find_button_by_name(c, target)
		if hit != null:
			return hit
	return null


func _find_label_contains(node: Node, needle: String) -> Label:
	if node == null:
		return null
	if node is Label and str((node as Label).text).contains(needle) and not node.is_queued_for_deletion():
		return node as Label
	for c in node.get_children():
		var hit := _find_label_contains(c, needle)
		if hit != null:
			return hit
	return null


func _reset_quanzhou(year: int = 1266, month: int = 3, day: int = 15) -> void:
	ProjectSettings.set_setting(TownRuntime.DEFAULT_SETTING_KEY, false)
	if _gs.has_meta("town_story_pins"):
		_gs.remove_meta("town_story_pins")
	_gs.from_dict({})
	_gs.chapter = 2
	_gs.money = 10000
	_gs.visited_ports = ["xinghua", "quanzhou"]
	_gs.loaded_with_beats = true
	for b in _gm.port_beats_data.get("beats", []):
		_gs.beat_mark(str((b as Dictionary).get("entry", "")))
	_gs.last_port = "quanzhou"
	_cal.from_dict({"year": year, "month": month, "day": day})
	_crew.from_dict({})
	_eco.from_dict({})
	_fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	_fleet.add_ship("keel_boat", "试航")
	_fleet.ships[0]["crew"] = 20
	DistrictsBook.wipe()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var cine_src: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)
	_gs = root.get_node("GameState")
	_gm = root.get_node("GameManager")
	_cal = root.get_node("Calendar")
	_fleet = root.get_node("Fleet")
	_crew = root.get_node("Crew")
	_eco = root.get_node("Economy")
	TownRuntime = load("res://scripts/town/TownRuntime.gd") as GDScript
	DistrictsBook = load("res://scripts/core/Districts.gd") as GDScript
	EventNetScript = load("res://scripts/core/EventNet.gd") as GDScript

	_main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _settle(6)

	await _test_m3_1_dual_track()
	await _test_m3_2_roundtrip_and_eventnet()
	await _test_m3_3_ap_whitelist_and_zero()
	await _test_m3_4_tavern_toast()
	_test_m3_5_save_compat()

	_check(_suites.size() == 5, "全部 5 组 M3 测试套件均已执行完成")
	_report()


func _test_m3_1_dual_track() -> void:
	print("== M3-1 默认坊市开关、全局导航与切页防残影")
	_reset_quanzhou(1266, 3, 15)
	ProjectSettings.set_setting(TownRuntime.DEFAULT_SETTING_KEY, true)
	_check(TownRuntime.is_default_enabled(), "nk1/town_map_default 默认为 true")
	_main.load_scene("quanzhou")
	await _settle(4)
	var tmv: Control = _main.get("_town_map_view")
	_check(tmv != null and tmv.visible, "默认开关开启时进泉州自动打开 TownMapView")

	# 核验顶栏钱/水粮 + 4 枚全局快捷钮 1280×720 零越界零重叠 + 底栏「回岸带」可见
	var top_bar: Control = tmv.find_child("TopBar", true, false) as Control if tmv != null else null
	var ctx_lbl: Label = null
	if top_bar != null:
		ctx_lbl = _find_label_contains(top_bar, "钱 ")
	_check(ctx_lbl != null and ctx_lbl.text.contains("水粮 "), "顶栏显示钱与水粮摘要")
	var nav_names := ["BtnLedger", "BtnCompanions", "BtnSave", "BtnCodex"]
	var nav_ok := true
	var nav_rects: Array[Rect2] = []
	for nm in nav_names:
		var nb := _find_button_by_name(tmv, nm)
		if nb == null or not nb.visible:
			nav_ok = false
			continue
		var r := nb.get_global_rect()
		if r.position.x < -0.5 or r.end.x > 1280.5 or r.position.y < -0.5 or r.end.y > 720.5:
			nav_ok = false
		for pr in nav_rects:
			if r.intersects(pr):
				nav_ok = false
		nav_rects.append(r)
	_check(nav_ok, "顶栏 4 枚全局钮（船籍/伙伴/日志/人物）在 1280×720 内零越界零重叠")

	var btn_back_shore := _find_button_by_name(tmv, "BtnReturnShore")
	_check(btn_back_shore != null and btn_back_shore.visible, "默认开启态底栏「回岸带」可见")

	# 点「船籍」浮层盖在 TownMapView 之上
	var btn_ledger := _find_button_by_name(tmv, "BtnLedger")
	if btn_ledger != null:
		btn_ledger.pressed.emit()
	await _settle(2)
	var ledger: Control = _main.get("_ledger_layer")
	_check(ledger != null and ledger.visible and ledger.get_index() > tmv.get_index(), "点击顶栏「船籍」打开船籍簿并置于坊市之上")
	_main.call("_close_ledger")
	await _settle(2)

	# 切去设施页时 SceneRunner 自动隐藏 TownMapView 防残影
	_main.load_scene("quanzhou_market")
	await _settle(3)
	_check(not tmv.visible, "直接 load_scene('quanzhou_market') 自动收起 TownMapView 不留残影")

	# 点「回岸带」切回传统岸带
	_main.load_scene("quanzhou")
	await _settle(3)
	if btn_back_shore != null and btn_back_shore.visible:
		btn_back_shore.pressed.emit()
	await _settle(2)
	_check(not tmv.visible and _main.port_mode.visible, "点击「回岸带」切换回传统岸带")

	# 显式关闭开关时进泉州保留传统岸带
	ProjectSettings.set_setting(TownRuntime.DEFAULT_SETTING_KEY, false)
	_main.load_scene("quanzhou")
	await _settle(4)
	_check(not tmv.visible, "显式设为 false 时进泉州不自动打开 TownMapView")
	var btn_map := _find_button(_main, "坊市全图")
	var btn_dist := _find_button(_main, "城中各处")
	_check(btn_map != null and btn_dist != null, "传统岸带同时挂有「坊市全图」与「城中各处」")
	var actions: Node = _main.port_mode.find_child("ShoreActions", true, false)
	var stray := 0
	if actions != null:
		for c in actions.get_children():
			if c is Button and (c as Control).visible:
				var r := (c as Control).get_global_rect()
				if r.position.x < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
					stray += 1
	_check(stray == 0, "1280×720 泉州 ShoreActions 按钮零越界（越界 %d）" % stray)

	# 默认 true 下守城与终局态仍不自动打开
	ProjectSettings.set_setting(TownRuntime.DEFAULT_SETTING_KEY, true)
	_gs.siege_begin()
	_main.load_scene("quanzhou")
	await _settle(4)
	_check(not _main.call("_should_auto_open_town_map", "quanzhou"), "默认开启下守城态仍不自动打开 TownMapView")
	_gs.siege = {}
	_gs.finish("测试终局", "")
	_check(not _main.call("_should_auto_open_town_map", "quanzhou"), "默认开启下终局态仍不自动打开 TownMapView")
	ProjectSettings.set_setting(TownRuntime.DEFAULT_SETTING_KEY, false)
	_suites.append("M3-1")


func _test_m3_2_roundtrip_and_eventnet() -> void:
	print("== M3-2 三类子页跳转原地标回流与 EventNet 感知")
	_reset_quanzhou(1266, 3, 15)
	_main.load_scene("quanzhou")
	await _settle(4)
	var btn_map := _find_button(_main, "坊市全图")
	btn_map.pressed.emit()
	await _settle(3)
	var tmv: Control = _main.get("_town_map_view")
	_check(tmv != null and tmv.visible, "点击「坊市全图」打开 TownMapView")
	_check(bool(EventNetScript._event_net_overlay_active(_main)), "TownMapView 可见时 EventNet 判定浮层遮挡")

	# 1) 设施页回流（直进市舶司，绕过硬三门）
	_main.call("_on_town_facility_requested", "city_yamen", "shibo_office")
	await _settle(3)
	_check(str(_main.current_scene_id) == "quanzhou_yamen" and not tmv.visible, "从坊市直进市舶司（绕过硬三门）")
	var leave_fac := _find_button(_main, "离开")
	_check(leave_fac != null, "市舶司页有「离开」钮")
	if leave_fac != null:
		leave_fac.pressed.emit()
	await _settle(4)
	_check(tmv.visible and str(_gs.town_landmark) == "shibo_office", "离开设施直接回到 TownMapView 原地标 shibo_office")

	# 2) 油画热区回流（qz_houzhu）
	_main.call("_on_town_district_requested", "qz_houzhu", "houzhu_dock")
	await _settle(3)
	_check(_main.find_child("DistrictHotspotView", true, false) != null and not tmv.visible, "从坊市进入后渚油画热区")
	var leave_dist := _find_button(_main, "离开")
	if leave_dist != null:
		leave_dist.pressed.emit()
	await _settle(4)
	_check(tmv.visible and str(_gs.town_landmark) == "houzhu_dock", "离开热区直接回到 TownMapView 原地标 houzhu_dock")

	# 3) NPC 页面回流
	_main.call("_on_town_npc_requested", "pu_shougeng", "fanfang_quarter")
	await _settle(3)
	_check(_main.npc_mode.visible and not tmv.visible, "从坊市进入蒲寿庚 NpcPage")
	_main.call("_on_npc_leave")
	await _settle(4)
	_check(tmv.visible and str(_gs.town_landmark) == "fanfang_quarter", "离开 NpcPage 直接回到 TownMapView 原地标 fanfang_quarter")
	_main.call("_close_town_map", true)
	_check(not bool(EventNetScript._event_net_overlay_active(_main)), "关闭 TownMapView 后 EventNet 恢复放行")
	_suites.append("M3-2")


func _test_m3_3_ap_whitelist_and_zero() -> void:
	print("== M3-3 3 筹/日、绝不扣筹白名单与 0 筹温和体验")
	_reset_quanzhou(1266, 3, 15) # 初十五庙市开放
	_gs.set_meta("town_story_pins", [{"npc_id": "lin_hua", "landmark": "kaiyuan_temple", "status": "主线密谈", "badge": "主线"}])
	_main.load_scene("quanzhou")
	await _settle(3)
	_main.call("_open_town_map", "houzhu_dock")
	await _settle(3)
	var tmv: Control = _main.get("_town_map_view")

	# 白名单 1：移动与看简签不扣筹
	tmv.call("select_landmark", "kaiyuan_temple", true)
	await _settle(2)
	_check(int(_gs.town_get_ap()) == 3, "城内移动与开简签不扣筹（余 %d）" % int(_gs.town_get_ap()))

	# 白名单 2：P1 剧情钉位 NPC 深谈不扣筹
	_main.call("_on_town_npc_requested", "lin_hua", "kaiyuan_temple")
	await _settle(2)
	var deep_p1 := _find_button(_main, "深谈")
	_check(deep_p1 != null and not deep_p1.disabled, "P1 剧情钉位 NPC 深谈可点")
	if deep_p1 != null:
		deep_p1.pressed.emit()
	await _settle(2)
	_check(int(_gs.town_get_ap()) == 3, "P1 剧情钉位深谈不扣筹（余 %d）" % int(_gs.town_get_ap()))
	_main.call("_on_npc_leave")
	await _settle(2)

	# 白名单 3：热区 look 交互不扣筹
	_main.call("_on_town_district_requested", "qz_shibo", "shibo_office")
	await _settle(2)
	var dp: GDScript = load("res://scripts/ui/DistrictPage.gd") as GDScript
	dp.call("_press", _main, "quanzhou", "qz_shibo", "qz_shibo_boxes", "")
	await _settle(2)
	_check(int(_gs.town_get_ap()) == 3, "热区 look 浏览风物不扣筹（余 %d）" % int(_gs.town_get_ap()))
	dp.call("_back", _main, "quanzhou")
	await _settle(2)

	# 扣筹 1：开元寺初十五庙市专市（3 → 2）
	_main.call("_on_town_special_event_requested", "kaiyuan_temple")
	await _settle(2)
	_check(int(_gs.town_get_ap()) == 2 and bool(_gs.town_is_done("special_open:kaiyuan_temple")), "赴开元寺庙市扣 1 筹（3→2）")

	# 扣筹 2：普通 NPC 深谈（2 → 1，且同人每日限 1 次）
	_main.call("_on_town_npc_requested", "pu_shougeng", "fanfang_quarter")
	await _settle(2)
	var deep_btn := _find_button(_main, "深谈")
	if deep_btn != null:
		deep_btn.pressed.emit()
	await _settle(2)
	_check(int(_gs.town_get_ap()) == 1 and bool(_gs.town_is_done("npc_deep:pu_shougeng")), "普通 NPC 深谈扣 1 筹（2→1）")
	var deep_after := _find_button(_main, "深谈")
	_check(deep_after != null and deep_after.disabled, "同 NPC 深谈当日再次置灰")
	_main.call("_on_npc_leave")
	await _settle(2)

	# 扣筹 3：热区深度收益交互 qz_houzhu_salt（1 → 0）
	_main.call("_on_town_district_requested", "qz_houzhu", "houzhu_dock")
	await _settle(2)
	dp.call("_press", _main, "quanzhou", "qz_houzhu", "qz_houzhu_salt", "")
	await _settle(2)
	_check(int(_gs.town_get_ap()) == 0 and bool(_gs.town_is_done("dist_ix:qz_houzhu_salt")), "热区深度收益交互扣 1 筹（1→0）")
	dp.call("_back", _main, "quanzhou")
	await _settle(3)

	# 0 筹温和提示与白名单畅通
	var zero_lbl := _find_label_contains(tmv, "日暮筹尽")
	_check(zero_lbl != null, "0 筹顶栏温和提示「日暮筹尽」")
	tmv.call("select_landmark", "shunji_shrine", true)
	await _settle(2)
	var sp_btn := _find_button_by_name(tmv, "Special_shunji_shrine")
	_check(sp_btn != null and sp_btn.disabled, "0 筹时轮开专市按钮置灰不弹窗")

	# 0 筹仍可进牙行常规买卖、P1 剧情与验引检查
	_main.call("_on_town_facility_requested", "city_market", "jubao_market")
	await _settle(3)
	_check(str(_main.current_scene_id) == "quanzhou_market", "0 筹仍可进入牙行常规买卖")
	var leave_m := _find_button(_main, "离开")
	if leave_m != null:
		leave_m.pressed.emit()
	await _settle(3)
	_main.call("_on_town_npc_requested", "lin_hua", "kaiyuan_temple")
	await _settle(2)
	var p1_zero := _find_button(_main, "深谈")
	_check(p1_zero != null and not p1_zero.disabled, "0 筹仍可触发 P1 剧情钉位深谈")
	_main.call("_on_npc_leave")
	await _settle(2)

	# 点「再候一日」跨日回满 3 筹、清空每日防重并自动回到 TownMapView
	var day0: int = _cal.absolute_day()
	_main.call("_on_town_wait_day")
	await _settle(4)
	_check(_cal.absolute_day() == day0 + 1, "再候一日推进 1 日")
	_check(int(_gs.town_get_ap()) == 3 and _gs.town_daily_done.is_empty(), "跨日筹码回满 3 且 daily_done 清空")
	_check(tmv.visible, "候一日后自动回到 TownMapView")
	_main.call("_close_town_map", true)
	_suites.append("M3-3")


func _test_m3_4_tavern_toast() -> void:
	print("== M3-4 酒馆置酒打听（日限 1 次 + 无风闻置灰不扣）")
	_reset_quanzhou(1266, 3, 15)
	_main.load_scene("quanzhou_tavern")
	await _settle(3)
	var m0: int = _gs.money
	var btn := _find_button(_main, "置酒打听")
	_check(btn != null and not btn.disabled, "有价差时酒馆「置酒打听」可点")
	if btn != null:
		btn.pressed.emit()
	await _settle(3)
	_check(_gs.money == m0 - 20 and int(_gs.town_get_ap()) == 2 and bool(_gs.town_is_done("tavern_intel:quanzhou")),
		"置酒打听扣 20 钱与 1 筹并记当日已探")
	var btn2 := _find_button(_main, "置酒打听")
	_check(btn2 != null and btn2.disabled, "同港同日置酒打听置灰")

	# 跨日清空各港 market -> 当日无新风闻，必须置灰且强调不扣筹不扣钱
	_gm.advance_days(1)
	var kept: Array = []
	var ports_entries: Array = _gm.ports_data.get("ports", [])
	for x in ports_entries:
		kept.append((x.get("market", {}) as Dictionary).duplicate())
		x["market"] = {}
	var m1: int = _gs.money
	_main.load_scene("quanzhou_tavern")
	await _settle(3)
	var btn_none := _find_button(_main, "置酒打听")
	_check(btn_none != null and btn_none.disabled, "无新风闻时置酒打听直接置灰")
	_main.call("_on_tavern_toast_intel", "quanzhou")
	await _settle(2)
	_check(_gs.money == m1 and int(_gs.town_get_ap()) == 3, "无新风闻强触发不扣筹不扣钱")
	for i in ports_entries.size():
		ports_entries[i]["market"] = kept[i]
	_suites.append("M3-4")


func _test_m3_5_save_compat() -> void:
	print("== M3-5 旧档稀疏兼容与新档往返")
	_gs.from_dict({})
	var d_clean: Dictionary = _gs.to_dict()
	_check(int(_gs.town_ap_left) == 3 and int(_gs.town_ap_day) == -1 and _gs.town_daily_done.is_empty() and str(_gs.town_landmark) == "",
		"空旧档 from_dict 安全回落默认筹码字段")
	_check(not d_clean.has("town_ap_left") and not d_clean.has("town_ap_day") and not d_clean.has("town_daily_done") and not d_clean.has("town_landmark"),
		"默认未启用坊市态 to_dict 不额外写出 town_* 键")

	_cal.from_dict({"year": 1266, "month": 4, "day": 10})
	_gs.town_spend_ap(2)
	_gs.town_mark_done("npc_deep:pu_shougeng")
	_gs.town_landmark = "kaiyuan_temple"
	var snap: Dictionary = _gs.to_dict().duplicate(true)
	_check(snap.has("town_ap_left") and int(snap["town_ap_left"]) == 1, "使用后 to_dict 写出 town_ap_left=1")
	_gs.from_dict({})
	_gs.from_dict(snap)
	_check(int(_gs.town_ap_left) == 1 and bool(_gs.town_daily_done.get("npc_deep:pu_shougeng", false)) and str(_gs.town_landmark) == "kaiyuan_temple",
		"新档往返 town_ap_left / town_daily_done / town_landmark 完整还原")
	_suites.append("M3-5")
