extends SceneTree
## M6 十四城活城深度扩展双模验收探针：
## S1: 全 14 城 70 位常驻 NPC 晨/午/暮三时段真实迁徙与 time_slot="any" 兼容
## S2: 9 扩城 108/108 地标市井事务全覆盖、5 活城区零干扰、Districts 零暴露 pending id
## S3: Main.tscn 实机 favour/rumor/buy/choice/sell 全类型闭环、兜底事务、耗筹时辰推进与满城 NPC 实时迁徙

const TAG := "QA_TOWN_LIVING_WORLD"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownFlavorScript := preload("res://scripts/town/TownFlavor.gd")

const ALL_14_PORTS := [
	"quanzhou", "xinghua", "guangzhou", "wenzhou", "hakata",
	"mingzhou", "fuzhou", "zhangzhou", "xinghua_harbor",
	"penghu", "ryukyu", "jeju", "kagoshima", "champa",
]
const LIVE_5_PORTS := ["quanzhou", "xinghua", "guangzhou", "wenzhou", "hakata"]
const EXPAND_9_PORTS := [
	"mingzhou", "fuzhou", "zhangzhou", "xinghua_harbor",
	"penghu", "ryukyu", "jeju", "kagoshima", "champa",
]

var _cases := 0
var _fails := 0
var _suites := PackedStringArray()
var _tally: ScriptErrTally = null
var _shot_dir := ""
var _town_rt: GDScript = null
var _districts_book: GDScript = null


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--shots" and i + 1 < args.size():
			_shot_dir = args[i + 1]
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _cases, _fails])
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		_fails += 1
		printerr("  ✗ " + msg)


func _frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(name: String) -> void:
	if _shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	await _frames(5)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var err := img.save_png(_shot_dir.path_join(name))
		_check(err == OK, "保存截图 %s" % name)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return p if p is Dictionary else {}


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


func _snapshot_residents(resolved: Dictionary) -> Dictionary:
	var snap: Dictionary = {}
	for lm_id in resolved.keys():
		var arr: Variant = resolved[lm_id]
		if arr is Array:
			for rec in arr:
				if rec is Dictionary and str(rec.get("layer", "")) == "resident":
					snap[str(rec.get("npc_id", ""))] = str(lm_id)
	return snap


func _count_diff(a: Dictionary, b: Dictionary) -> int:
	var n := 0
	for k in a.keys():
		if b.has(k) and str(a[k]) != str(b[k]):
			n += 1
	return n


func _run() -> void:
	root.size = VIEW
	_town_rt = load("res://scripts/town/TownRuntime.gd") as GDScript
	_districts_book = load("res://scripts/core/Districts.gd") as GDScript
	var cine_src: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)

	await _suite_1_three_slot_migration()
	await _suite_2_errand_coverage()
	await _suite_3_main_live_loop()


func _suite_1_three_slot_migration() -> void:
	print("== S1 14 城 70 位常驻 NPC 晨/午/暮三时段动态迁徙")
	var total_moved_all := 0
	var bad_cities := 0
	for pid in ALL_14_PORTS:
		var snaps: Array[Dictionary] = []
		var dup_bad := 0
		for slot in ["morning", "noon", "dusk"]:
			var ctx := {
				"year": 1266, "month": 3, "day": 4,
				"monsoon": "calm", "war_status": "peace", "time_slot": slot,
			}
			var res := TownNpcSchedulerScript.resolve_all(pid, ctx)
			if not TownNpcSchedulerScript.find_duplicates(res).is_empty():
				dup_bad += 1
			snaps.append(_snapshot_residents(res))
		var movers := 0
		var m_keys := snaps[0].keys()
		for nid in m_keys:
			var seen := {}
			for s in snaps:
				if s.has(nid):
					seen[str(s[nid])] = true
			if seen.size() >= 2:
				movers += 1
		total_moved_all += movers
		if dup_bad > 0 or m_keys.size() != 5 or movers < 5:
			bad_cities += 1
			printerr("  BAD_CITY %s dup=%d residents=%d movers=%d" % [pid, dup_bad, m_keys.size(), movers])
		_check(dup_bad == 0 and m_keys.size() == 5 and movers == 5,
			"%s 三时段调度零重复且 5/5 常驻 NPC 真实迁徙（movers=%d）" % [pid, movers])
	_check(bad_cities == 0 and total_moved_all == 70, "全图 14/14 城合计 70/70 位常驻 NPC 覆盖三时段迁徙")

	# 兼容断言：time_slot="any" 或缺省回落原默认规则，不被 morning/noon/dusk 污染
	var r_any := TownNpcSchedulerScript.resolve_all("quanzhou", {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace", "time_slot": "any"})
	var snap_any := _snapshot_residents(r_any)
	_check(str(snap_any.get("pu_shougeng", "")) == "shibo_office" and str(snap_any.get("merchant_lin", "")) == "jubao_market",
		"time_slot=any 回落原默认位（蒲寿庚=市舶司，林阿舶=聚宝街）")
	_suites.append("S1")


func _suite_2_errand_coverage() -> void:
	print("== S2 9 扩城 108/108 地标市井事务全覆盖与 5 活城区零干扰")
	var total_lms := 0
	var covered_lms := 0
	var total_errands := 0
	for pid in EXPAND_9_PORTS:
		var md := _read_json("res://data/town_maps/%s.json" % pid)
		var lms: Array = md.get("landmarks", [])
		var p_cov := 0
		for lm in lms:
			if not (lm is Dictionary):
				continue
			total_lms += 1
			var errs: Array = TownFlavorScript.landmark_errands(pid, lm)
			if not errs.is_empty():
				covered_lms += 1
				p_cov += 1
				total_errands += errs.size()
			else:
				printerr("  NO_ERRAND %s.%s" % [pid, str(lm.get("id", ""))])
		_check(p_cov == 12, "%s 12/12 地标均具可玩坊间事务（实测 %d）" % [pid, p_cov])
	_check(total_lms == 108 and covered_lms == 108 and total_errands >= 260,
		"9 扩城共 %d/%d 地标全覆盖，复用+兜底共 %d 条事务" % [covered_lms, total_lms, total_errands])

	var live_leak := 0
	for pid in LIVE_5_PORTS:
		var md := _read_json("res://data/town_maps/%s.json" % pid)
		for lm in md.get("landmarks", []):
			if lm is Dictionary and not TownFlavorScript.landmark_errands(pid, lm).is_empty():
				live_leak += 1
	_check(live_leak == 0, "5 座活城区港返回空坊间事务（0 干扰既有油画热区）")
	_check(_districts_book.rows().size() == 71, "Districts.book() 严格保持 71 处（零暴露 pending id）")
	_suites.append("S2")


func _reset_port(gs: Node, gm: Node, cal: Node, fleet: Node, crew: Node, eco: Node, port_id: String, day: int = 4) -> void:
	gs.from_dict({})
	gs.chapter = 4
	gs.money = 12000
	gs.visited_ports = ["xinghua", "quanzhou", port_id]
	gs.loaded_with_beats = true
	for b in gm.port_beats_data.get("beats", []):
		gs.beat_mark(str((b as Dictionary).get("entry", "")))
	gs.last_port = port_id
	cal.from_dict({"year": 1266, "month": 3, "day": day})
	crew.from_dict({})
	eco.from_dict({})
	eco.set("_initialized", false)
	eco.call("initialize")
	fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	fleet.add_ship("keel_boat", "试航福船")
	fleet.ships[0]["crew"] = 20
	_districts_book.wipe()


func _suite_3_main_live_loop() -> void:
	print("== S3 Main.tscn 实机全类型市井事务 + 耗筹推动时辰与满城 NPC 迁徙")
	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	var crew := root.get_node("Crew")
	var eco := root.get_node("Economy")

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(6)

	_reset_port(gs, gm, cal, fleet, crew, eco, "mingzhou", 4)
	main.load_scene("mingzhou")
	await _frames(4)
	var tmv: Control = main.get("_town_map_view")
	_check(tmv != null and tmv.visible, "明州寻常港页打开 TownMapView")

	# 1. 晨（3 筹）快照 + 展开天童寺简签核对 UI 按钮
	var snap_morn := _snapshot_residents(main.get("_town_last_resolved"))
	tmv.call("select_landmark", "mz_tiantong", true)
	await _frames(3)
	var btn_incense := _find_button_by_name(tmv, "Errand_mz_tiantong_incense")
	var btn_monk := _find_button_by_name(tmv, "Errand_mz_tiantong_monk_carry")
	_check(btn_incense != null and btn_monk != null, "天童寺简签渲染出 favour(上香) 与 choice(许他搭船) 事务按钮")
	var brief_r: Rect2 = tmv.call("get_brief_rect")
	var screen_r := Rect2(Vector2.ZERO, Vector2(1280, 720))
	_check(screen_r.encloses(brief_r), "含坊间事务简签整块在 1280×720 内（%s）" % str(brief_r))
	await _save_shot("living_01_mz_morn_brief.png")

	# 2. 执行 favour 事务（上香）：扣 10 钱、名声/人情 +1、3→2 筹、切午时且 NPC 迁徙
	var m0 := int(gs.money)
	var f0 := int(gs.fame)
	var fav0 := int(_districts_book.favour_of("mingzhou"))
	btn_incense.pressed.emit()
	await _frames(3)
	var snap_noon := _snapshot_residents(main.get("_town_last_resolved"))
	var moved_m2n := _count_diff(snap_morn, snap_noon)
	_check(int(gs.money) == m0 - 10 and int(gs.fame) == f0 + 1 and int(_districts_book.favour_of("mingzhou")) == fav0 + 1,
		"明州上香 favour 结算正确（钱 -10，名声 +1，人情 +1）")
	_check(int(gs.town_get_ap()) == 2 and str(tmv.get("_ctx").get("time_slot", "")) == "noon" and moved_m2n >= 3,
		"耗筹 3→2 推进至午时且满城 NPC 实时迁徙（moved=%d）" % moved_m2n)

	tmv.call("set_overview_open", true)
	await _frames(3)
	await _save_shot("living_02_mz_noon_overview.png")
	tmv.call("set_overview_open", false)

	# 3. 执行 rumor 事务（问梢工）：博多硫黄涨价、2→1 筹、切暮时且 NPC 再迁徙
	var sulfur0 := float(eco.rates.get("hakata", {}).get("sulfur", 1.0))
	main.call("_on_town_errand_requested", "mz_sanjiang_dock", "mz_sanjiang_rumor", "")
	await _frames(3)
	var sulfur1 := float(eco.rates.get("hakata", {}).get("sulfur", 1.0))
	var snap_dusk := _snapshot_residents(main.get("_town_last_resolved"))
	var moved_n2d := _count_diff(snap_noon, snap_dusk)
	_check(sulfur1 > sulfur0, "明州问梢工 rumor 真实推高博多硫黄行情（%.3f → %.3f）" % [sulfur0, sulfur1])
	_check(int(gs.town_get_ap()) == 1 and str(tmv.get("_ctx").get("time_slot", "")) == "dusk" and moved_n2d >= 3,
		"耗筹 2→1 推进至暮时且满城 NPC 再次迁徙（moved=%d）" % moved_n2d)

	# 4. 执行 buy 事务（收倭铜）：1→0 筹，验证入舱与 0 筹自动置灰不阻断
	var copper0 := int(fleet.cargo_qty("japanese_copper"))
	main.call("_on_town_errand_requested", "mz_sanjiang_dock", "mz_sanjiang_copper", "")
	await _frames(3)
	_check(int(fleet.cargo_qty("japanese_copper")) == copper0 + 2 and int(gs.town_get_ap()) == 0,
		"明州收倭铜 buy 事务入舱 2 件并耗至 0 筹")
	tmv.call("select_landmark", "mz_tiantong", true)
	await _frames(2)
	var btn_inc_after := _find_button_by_name(tmv, "Errand_mz_tiantong_incense")
	var btn_monk_after := _find_button_by_name(tmv, "Errand_mz_tiantong_monk_carry")
	_check(btn_inc_after != null and btn_inc_after.disabled and btn_monk_after != null and btn_monk_after.disabled,
		"0 筹后今日已办与其余坊间事务自动置灰不阻断")
	await _save_shot("living_03_mz_dusk_after_errand.png")

	# 5. 次日补筹：验证 choice(载僧) 与 sell(出手绢帛)
	gs.town_ap_left = 3
	gs.town_daily_done.clear()
	fleet.add_cargo("silk_fabric", 3, 100.0)
	var silk0 := int(fleet.cargo_qty("silk_fabric"))
	var m_before_sell := int(gs.money)
	main.call("_on_town_errand_requested", "mz_tiantong", "mz_tiantong_monk", "carry")
	await _frames(2)
	main.call("_on_town_errand_requested", "mz_sanjiang_dock", "mz_sanjiang_silk", "")
	await _frames(2)
	_check(int(fleet.cargo_qty("silk_fabric")) == silk0 - 3 and int(gs.money) > m_before_sell,
		"明州载僧 choice 与出手绢帛 sell 事务结算正常")

	# 6. 验证 2 处内置兜底事务（澎湖避风澳船坞 & 耽罗高原牧马场）
	_reset_port(gs, gm, cal, fleet, crew, eco, "penghu", 4)
	main.load_scene("penghu")
	await _frames(3)
	var ph_fav0 := int(_districts_book.favour_of("penghu"))
	main.call("_on_town_errand_requested", "ph_chuanwu", "ph_chuanwu_hull_check", "")
	await _frames(2)
	_check(int(_districts_book.favour_of("penghu")) == ph_fav0 + 1, "澎湖避风澳船坞兜底事务结算正常")

	_reset_port(gs, gm, cal, fleet, crew, eco, "jeju", 4)
	main.load_scene("jeju")
	await _frames(3)
	var jj_fav0 := int(_districts_book.favour_of("jeju"))
	main.call("_on_town_errand_requested", "jj_horse", "jj_horse_pasture_watch", "")
	await _frames(2)
	_check(int(_districts_book.favour_of("jeju")) == jj_fav0 + 1, "耽罗高原牧马场兜底事务结算正常")

	_suites.append("S3")
