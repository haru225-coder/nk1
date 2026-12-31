extends SceneTree
## Milestone 3D-4（C2 线：3D 开放海疆日夜/季风动态、远海帆影生态实体与原地无缝遇敌转 B 战全闭环）双模验收探针。
## 无头校验：帆影深海生成、连续日夜插值、跨日推进水粮/日历/季风、原地无缝遇敌→B线3D海战→原地续航与开关还原。
## 有窗口截图（-- --shots <dir>）：导出 4 张 1280x720 生态与月夜/遇敌实景截图。

const TAG := "QA_SEA3D_M4"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const Switches := preload("res://scripts/combat/CombatSwitches.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _shots_dir := ""
var _enc_fired := false
var _resolved_outcome := ""
var _resolved_cid := ""
var _days_fired := 0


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

	var cal := root.get_node_or_null("Calendar")
	var fl := root.get_node_or_null("Fleet")
	if fl != null:
		fl.set("ships", [{"type": "fu_ship_medium", "name": "福船", "crew": 40,
			"sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 240, "max_durability": 240}])
		fl.set("water", 400)
		fl.set("food", 400)
		fl.set("morale", 72)

	seed(1260)
	var want_rng := randi()
	seed(1260)

	var scene := load("res://scenes/OpenSea3D.tscn") as PackedScene
	_check(scene != null, "加载 res://scenes/OpenSea3D.tscn")
	if scene == null:
		_report()
		return

	var os_world: Node3D = scene.instantiate()
	os_world.connect("encounter_triggered", func(_info: Dictionary) -> void: _enc_fired = true)
	os_world.connect("encounter_resolved", func(out: String, cid: String) -> void:
		_resolved_outcome = out
		_resolved_cid = cid
	)
	os_world.connect("day_advanced", func(n: int) -> void: _days_fired += n)
	root.add_child(os_world)
	await _frames(6)

	var ship: Node3D = os_world.get("ship")
	var traffic: Node3D = os_world.get("traffic")
	var streamer: Node3D = os_world.get("streamer")
	ship.set("manual_control", false)
	var rg = streamer.get("rolling_geo")

	# 1. 远海帆影生态生成校验
	var d0: Dictionary = os_world.call("get_diagnostics")
	var contacts: Array = d0["contacts"]
	var all_sea := true
	var has_hostile := false
	var has_merch := false
	for c in contacts:
		var xz: Vector2 = c["pos_xz"]
		var ti: Dictionary = rg.call("sample_terrain", xz.x, xz.y)
		if float(ti["sdf_m"]) >= -40.0:
			all_sea = false
		if bool(c["hostile"]):
			has_hostile = true
		else:
			has_merch = true
	_check(contacts.size() >= 4 and all_sea and has_hostile and has_merch,
		"远海帆影生态全在深海生成且敌商共存（n=%d in_sea=%s）" % [contacts.size(), str(all_sea)])
	_check(bool(d0.get("compass_mounted", false)), "OpenSea3D 右上角已挂载宋式水罗盘 CompassWidget")

	# 商船海讯（真实行情查询，零全局随机流消耗）
	os_world.set("nearby_merchant", {"id": "merchant_01", "name": "福商船"})
	os_world.call("_hail_merchant")
	var nlbl: Label = os_world.get("_notice_lbl") as Label
	_check(nlbl != null and nlbl.text.contains("传讯") and nlbl.text.length() > 10, "商船传讯输出有效海讯：%s" % (nlbl.text if nlbl != null else ""))
	os_world.set("nearby_merchant", {})

	# 导出图 1：晴空远海帆影（把一艘商船和一艘海寇放在前方视野开阔处以便一眼核验敌红商白）
	if not is_headless:
		var fwd: Vector2 = ship.call("get_forward_xz")
		var right := Vector2(-fwd.y, fwd.x)
		var pxz := Vector2(ship.global_position.x, ship.global_position.z)
		traffic.call("place_contact_near", "merchant_01", pxz + fwd * 85.0 - right * 28.0, float(ship.get("heading_rad")) + 0.35)
		traffic.call("place_contact_near", "pirate_02", pxz + fwd * 185.0 + right * 42.0, float(ship.get("heading_rad")) - 2.4)
		traffic.call("set_contact_cooldown", "pirate_02", 20.0)
		os_world.call("set_day_hour", 11.2)
		os_world.call("set_camera_orbit", 12.0, -10.5, 34.0, true)
		await _save_shot("eco3d_01_traffic_sails.png")

	# 2. 连续日夜平滑插值校验
	var p_dawn: Dictionary = os_world.call("set_day_hour", 6.0)
	var p_noon: Dictionary = os_world.call("set_day_hour", 12.0)
	var p_dusk: Dictionary = os_world.call("set_day_hour", 17.8)
	var p_night: Dictionary = os_world.call("set_day_hour", 22.5)
	_check(
		float(p_noon["sun_energy"]) > float(p_dusk["sun_energy"])
		and float(p_night["sun_energy"]) < 0.70
		and str(p_night["label"]) != str(p_noon["label"]),
		"连续日夜 4 时辰光照差异鲜明（dawn=%.2f noon=%.2f dusk=%.2f night=%.2f）" % [
			float(p_dawn["sun_energy"]), float(p_noon["sun_energy"]), float(p_dusk["sun_energy"]), float(p_night["sun_energy"]),
		]
	)
	if not is_headless:
		os_world.call("set_day_hour", 22.5)
		os_world.call("set_camera_orbit", 0.0, -9.5, 32.0, true)
		await _save_shot("eco3d_02_night_lantern_sea.png")

	# 2.5 事端期间：顶部通知不重复长文案、时钟照走、风涛标签贴合天色
	var dir: Node = os_world.get("event_director")
	os_world.call("set_day_hour", 12.0)
	os_world.set("auto_day_cycle", true)
	var h_ev0 := float(os_world.get("day_hour"))
	dir.call("start_event", 3, {"title": "风涛", "severity": 0.85}, {"force": true})
	var ev_body_lbl: Label = os_world.get("_enc_body") as Label
	var ev_panel: PanelContainer = os_world.get("_enc_panel") as PanelContainer
	var nbar: PanelContainer = os_world.get("_notice_bar") as PanelContainer
	var notice_txt := nlbl.text if nlbl != null else ""
	var body_txt := ev_body_lbl.text if ev_body_lbl != null else ""
	_check(
		ev_panel != null and ev_panel.visible and body_txt != ""
		and nbar != null and nbar.visible and notice_txt != ""
		and notice_txt != body_txt and not notice_txt.contains(body_txt)
		and notice_txt.contains("海途事端") and notice_txt.length() <= 16,
		"事端面板显示正文时顶部通知仅显示短标题（notice=「%s」body_len=%d）" % [notice_txt, body_txt.length()]
	)
	var sky_node: Node = os_world.get("sky")
	var sd0: Dictionary = sky_node.call("get_preset_data")
	var storm_lbl0 := str(sd0.get("label", ""))
	var env_lbl: Label = os_world.get("_hud_env") as Label
	var env_txt0 := env_lbl.text if env_lbl != null else ""
	_check(
		storm_lbl0 in ["起风", "风涛", "狂涛"] and not env_txt0.contains("晴日") and env_txt0.contains(storm_lbl0),
		"风涛事端天色标签非晴日且与天色同调（sky=「%s」hud=「%s」）" % [storm_lbl0, env_txt0]
	)
	await create_timer(0.9).timeout
	var h_ev1 := float(os_world.get("day_hour"))
	_check(h_ev1 > h_ev0 + 0.03, "事端面板停留期间日夜时钟仍推进（%.4f → %.4f）" % [h_ev0, h_ev1])
	os_world.call("resolve_event_choice", "correct")
	await _frames(2)
	var sd1: Dictionary = sky_node.call("get_preset_data")
	var env_txt1 := env_lbl.text if env_lbl != null else ""
	_check(
		str(os_world.get("_weather_host_mode")) == "" and int(sky_node.call("get_storm_tier")) == 0
		and not (str(sd1.get("label", "")) in ["起风", "风涛", "狂涛"])
		and env_txt1.contains("晴日"),
		"事端收尾回到当前时刻正常清朗天色（sky=「%s」hud=「%s」）" % [str(sd1.get("label", "")), env_txt1]
	)

	# 3. 跨日推进日历、水粮消耗与季风同步
	var day_before := int(cal.get("day")) if cal != null else 0
	var water_before := int(fl.get("water")) if fl != null else 0
	var days_adv: int = os_world.call("step_day_advance", 25.0)
	var day_after := int(cal.get("day")) if cal != null else 0
	var water_after := int(fl.get("water")) if fl != null else 0
	_check(
		days_adv == 1 and _days_fired == 1 and (cal == null or day_after != day_before) and (fl == null or water_after < water_before),
		"航行跨日同步日历与水粮扣除（days=%d water %d→%d）" % [days_adv, water_before, water_after]
	)

	# 4. 原地无缝遇敌之前核验 OpenSea3D 生态全程零消耗全局随机流
	if is_headless:
		var got_rng := randi()
		_check(got_rng == want_rng, "开放海疆生态/日夜/跨日全程零消耗全局随机流（%d == %d）" % [got_rng, want_rng])

	# 5. 原地无缝遇敌 → B 线 3D 海战 → 原地续航闭环
	os_world.call("set_day_hour", 10.5)
	var enc: Dictionary = os_world.call("trigger_test_encounter_near_player", "pirate_01")
	_check(_enc_fired and str(enc.get("id", "")) == "pirate_01", "抵近敌帆触发 encounter_triggered 对峙卡")
	if not is_headless:
		os_world.call("set_camera_orbit", 16.0, -11.5, 32.0, true)
		await _save_shot("eco3d_03_encounter_prompt.png")

	var orig_sw := Switches.on("combat_3d_stage")
	var ok_eng: bool = os_world.call("engage_encounter")
	await _frames(10)
	var battle: Node = os_world.call("get_active_battle")
	var st3d: Node = battle.get_node_or_null("CombatStage3D") if battle != null else null
	_check(ok_eng and battle != null and st3d != null and bool(st3d.call("is_enabled")),
		"原地无缝切入 B 线真 3D 物理海战（stage_enabled=%s）" % str(st3d.call("is_enabled") if st3d != null else false))
	if not is_headless:
		if st3d != null:
			st3d.call("set_camera_orbit", 16.0, -16.0, 42.0, true)
		await _save_shot("eco3d_04_seamless_battle3d.png")

	# 结算胜利并验证战后恢复开放海疆
	if battle != null and battle.has_method("_battle_exit"):
		battle.call("_battle_exit", "win", {})
	await _frames(6)
	var d_after: Dictionary = os_world.call("get_diagnostics")
	var still_has_p1 := false
	for c in d_after["contacts"]:
		if str(c["id"]) == "pirate_01":
			still_has_p1 = true
	_check(
		_resolved_outcome == "win" and _resolved_cid == "pirate_01"
		and (not bool(d_after["in_battle"])) and (not still_has_p1)
		and Switches.on("combat_3d_stage") == orig_sw,
		"战毕原地续航、移除击溃敌艘并精准还原 combat_3d_stage 开关"
	)

	root.remove_child(os_world)
	os_world.free()
	Switches.reset()
	_report()


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
