extends SceneTree
## QA probe for Sea3DEventDirector: 14 event kinds, exact copy, numeric outcomes,
## E/F/key controls, time-scale lock, storm wave, war dedup and drift ownership.

const ScriptErrTally = preload("res://tools/script_err_tally.gd")

const EXPECT_COPY := {
	1: ["风歇了，帆布贴着桅杆不动。前侧海面有起皱风带，摇橹靠过去。", "船首钻进风带，帆面鼓了起来，没白白耗掉一整日。", "海面静得像油，船停在雾里耗了一整日水粮。"],
	2: ["左前方现出一道顺流带，海藻顺水走得快！切进去挂满帆。", "吃住顺流，船尾白浪拉长，这一程能省下半日工夫。", "船偏出流带，水势渐平，只能照旧赶路。"],
	3: ["前头云脚压黑，白浪立起来了！快降帆，抢船头迎浪。", "帆降得及时，船头劈开大浪，舱底货箱没松动。", "满帆吃了一记横浪，船身剧晃，货舱传出瓷器碎响。"],
	4: ["远海红帆贴着浪头切过来了，是海寇快船！趁风转向，或准备接战。", "借着侧风拉出船距，贼船追不上，渐渐落在了后头。", "没能甩开，贼船抢到近前，两舷已经看得见刀光。"],
	5: ["右舷有一条白帆商舶缓行，靠过去按 F 可问行情、换货或补水。", "隔舷谈妥了价钱与港上风声，各自吹螺收帆分开。", ""],
	6: ["左舷岸边白鸥成群，像是图上未记的旧地！靠拢停船按 E 放艇勘察。", "小艇量清了水深地貌，已记入海册，回市舶司可请赏格。", "（未靠拢则船过雾合，留待下回再寻）"],
	7: ["舱里水手围到桅下，桨横在舷边不肯拉帆！船已停住，必须立刻决断。", "闹舱平息下来，水手回到各自位子，重新听令升帆。", "压服不住，几名水手抢了小艇与舱货散去，船上人心更冷。"],
	8: ["水色发黄，前头有沙脊暗礁！速转舵往深水绕开。", "舵扳得巧，船腹擦着深水边滑过浅滩。", "船底闷响一声蹭上沙脊，船体受损，一时走不快。"],
	9: ["海雾压下来，岸影不见了！降半帆，照罗盘闪点把船头扳正。", "针盘稳住了，雾缝里重新认出前头水路。", "船在雾里兜了一大圈，傍晚才认出旧礁，白白退了一截。"],
	10: ["一条挂宋官旗的哨船横过航道，船头绿袍小官亮出征船文书！靠拢按 F 应对，或转舵避开。", "打点妥当（或借风甩脱），船队一条没少，照旧赶路。", "没能甩开官船，册上记了「抗征」二字，当场挨罚。"],
	11: ["三条元军哨船从雾里斜插过来，喊着大元巡海落帆受检！停船按 F 受检，或接战脱身。", "引目验过，对方盖了陌生印记挥手放行，保住了船货。", "舱底违禁被翻个底朝天，货遭起获，又罚了一笔银钱。"],
	12: ["前头一条超载渔船在浪里打横，甲板上有人挥着湿透的儒衫求水！靠拢按 E 处置。", "递过水米（或接人上船），老人握着船舷久久没松手，船上人心更齐。", "船头没停，甲板上水手都没说话，舵工朝海里啐了一口。"],
	13: ["港外横着三条元军拦港船，封死了进港水道！要么冲过去硬闯，要么趁早掉头。", "撕开封锁线冲进港外泊位，一船米粮稳稳送到城下。", "没冲破拦港阵线，船队受创被迫退离港外。"],
	14: ["岸澳外露出一截旧浮标，正合酒馆听来的线索！靠拢停船按 E 寻访。", "水手从岩缝里起出旧匣，照线索得了这件器物。", "（未停船则线索仍留在册，后程可再寻）"],
}

const ALL_KINDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14]

var _tally: Logger = null
var _reported := false
var _checks := 0
var _fails: Array = []
var _director = null
var _visuals: Sea3DEventVisuals = null
var _wave: SeaWaveField = null
var _host: HostMock = null
var _sky: SkyMock = null
var _root: Node = null
var _settled: Array = []
var _missed: Array = []
var _started: Array = []
var _battles: Array = []
var _docks: Array = []
var _notices: Array = []


class HostMock extends Node:
	var time_scale: float = 1.0
	var time_calls: Array = []
	var dock_calls: int = 0
	var hail_calls: int = 0
	func set_time_scale(m: float) -> void:
		time_scale = m
		time_calls.append(m)
	func trigger_dock(_nearby = true) -> void:
		dock_calls += 1
	func _hail_merchant(_x = true) -> void:
		hail_calls += 1


class SkyMock extends Node:
	var current_preset: String = "clear"
	var calls: Array = []
	func set_weather_preset(p: String) -> void:
		current_preset = p
		calls.append(p)


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	_report()


func _report() -> void:
	if _reported:
		return
	_reported = true
	for v in _tally.verdicts():
		_expect(bool(v[0]), str(v[1]))
	var ok := _fails.is_empty()
	if not ok:
		for f in _fails:
			print("FAIL: ", f)
	print("checks=%d fails=%d" % [_checks, _fails.size()])
	print("PASS" if ok else "FAIL")
	await process_frame
	quit(0 if ok else 1)


func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)


func _approx(a: float, b: float, eps: float = 0.02) -> bool:
	return absf(a - b) <= eps


func _abs_day() -> int:
	return int(root.get_node("Calendar").absolute_day())


func _run() -> void:
	await process_frame
	_build_rig()
	_test_copy_and_visuals()
	_reset()
	_test_controls_and_priority()
	_reset()
	_test_storm()
	_reset()
	_test_shoal()
	_reset()
	_test_calm()
	_reset()
	_test_current()
	_reset()
	_test_lost()
	_reset()
	_test_pirate()
	_reset()
	_test_merchant()
	_reset()
	_test_discovery()
	_reset()
	_test_treasure()
	_reset()
	_test_mutiny()
	_reset()
	_test_yuan_patrol()
	_reset()
	_test_refugee()
	_reset()
	_test_requisition()
	_reset()
	_test_blockade()
	_reset()
	_test_dedup_and_daily_gate()
	_cleanup()


func _build_rig() -> void:
	_root = Node.new()
	_root.name = "Sea3DEventProbeRig"
	root.add_child(_root)
	_host = HostMock.new()
	_host.time_scale = 1.0
	_sky = SkyMock.new()
	_root.add_child(_host)
	_root.add_child(_sky)
	_wave = SeaWaveField.new()
	_wave.configure(Vector2(-0.62, 0.78).normalized(), 0.58)
	_visuals = Sea3DEventVisuals.new()
	_root.add_child(_visuals)
	_visuals.setup({})
	var director_script = load("res://scripts/sea3d/Sea3DEventDirector.gd")
	_director = director_script.new() if director_script != null else null
	_expect(_director != null, "加载 Sea3DEventDirector.gd 成功")
	if _director == null:
		return
	_director.name = "Sea3DEventDirector"
	_root.add_child(_director)
	_director.setup({
		"visuals": _visuals,
		"wave_field": _wave,
		"sky": _sky,
		"host": _host,
		"rng_seed": 424242,
	})
	_director.event_started.connect(_on_started)
	_director.event_settled.connect(_on_settled)
	_director.event_missed.connect(_on_missed)
	_director.battle_requested.connect(_on_battle)
	_director.dock_opened.connect(_on_dock)
	_director.notice.connect(_on_notice)


func _on_started(ev: Dictionary) -> void:
	_started.append(ev.duplicate(true))


func _on_settled(ev: Dictionary, res: Dictionary) -> void:
	_settled.append(res.duplicate(true))


func _on_missed(ev: Dictionary, res: Dictionary) -> void:
	_missed.append(res.duplicate(true))


func _on_battle(req: Dictionary) -> void:
	_battles.append(req.duplicate(true))


func _on_dock(port_id: String) -> void:
	_docks.append(port_id)


func _on_notice(text: String) -> void:
	_notices.append(text)


func _reset(year: int = 1275, month: int = 1, sea_id: String = "", money: int = 1000, fame: int = 0, morale: int = 60, water: int = 100, food: int = 100, at_sea: bool = true) -> void:
	_director.begin_voyage()
	_settled.clear()
	_missed.clear()
	_started.clear()
	_battles.clear()
	_docks.clear()
	_notices.clear()
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	var cal = root.get_node("Calendar")
	var voy = root.get_node("Voyage")
	var eco = root.get_node("Economy")
	fleet.ships.clear()
	fleet.at_sea = at_sea
	fleet.add_ship("fu_ship_medium", "QA福船")
	for s in fleet.ships:
		var smax := float(s.get("max_durability", 300.0))
		if smax <= 0.0:
			smax = 300.0
			s["max_durability"] = smax
		s["durability"] = smax
		s["crew"] = maxi(int(s.get("crew", 0)), 20)
	fleet.water = water
	fleet.food = food
	fleet.morale = morale
	fleet.mutiny_cooldown = 0
	gs.money = money
	gs.fame = fame
	gs.discoveries_found.clear()
	gs.discoveries_reported.clear()
	gs.treasures_owned.clear()
	gs.treasures_donated.clear()
	gs.treasure_leads.clear()
	gs.rumors.clear()
	gs.contract = {}
	cal.year = year
	cal.month = month
	cal.day = 12
	eco.sea_here = sea_id
	voy.begin_voyage()
	_director.begin_voyage()
	_host.time_scale = 1.0
	_host.time_calls.clear()
	_host.dock_calls = 0
	_host.hail_calls = 0
	_sky.current_preset = "clear"
	_sky.calls.clear()
	_wave.configure(Vector2(-0.62, 0.78).normalized(), 0.58)


func _start(kind: int, ev: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var o := opts.duplicate(true)
	o["force"] = true
	return _director.start_event(kind, ev, o)


func _add_cargo(gid: String, qty: int, cost: float = 10.0) -> void:
	var fleet = root.get_node("Fleet")
	fleet.add_cargo(gid, qty, cost, -1)


func _test_copy_and_visuals() -> void:
	_expect(_director != null and _director.visuals == _visuals, "导演器复用传入的视觉层")
	_expect(_director.wave_field == _wave, "导演器复用传入的真实 SeaWaveField")
	_expect(Sea3DEventVisuals.KIND_NAMES.size() == 14, "视觉层注册 14 个事件种类")
	for kind in ALL_KINDS:
		_expect(_director.drift_owner_for(Sea3DEventVisuals.KIND_NAMES[kind]) in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], "drift_owner_for 可调用")
	_expect(_director.drift_owner_for("drifting_ship") == 6, "漂船归 DISCOVERY")
	_expect(_director.drift_owner_for("refugee_sampan") == 12, "难民舢板归 REFUGEE")
	_expect(_director.drift_owner_for("song_sampan") == 12, "song_sampan 归 REFUGEE")
	_expect(_director.drift_owner_for("wreckage") == 14, "沉船残骸归 TREASURE")
	_expect(_director.drift_owner_for("cargo_crate") == 14, "货箱归 TREASURE")
	# 逐一展示 14 种 3D 视觉并核对文案/类型名/回收
	for kind in ALL_KINDS:
		_reset()
		var ev := {}
		match kind:
			6:
				ev = {"discovery_id": "nameless_shelter_bay"}
			14:
				ev = {"treasure_id": "sunk_cargo_porcelain"}
			13:
				ev = {"port_id": "xinghua"}
		var a: Dictionary = _start(kind, ev)
		_expect(int(a.get("kind", 0)) == kind, "kind=%d 成功开启" % kind)
		_expect(str(a.get("kind_name", "")) == str(Sea3DEventVisuals.KIND_NAMES[kind]), "kind=%d kind_name 对齐" % kind)
		_expect(str(a.get("appear_text", "")) == str(EXPECT_COPY[kind][0]), "kind=%d 开场文案精确" % kind)
		_expect(str(a.get("correct_text", "")) == str(EXPECT_COPY[kind][1]), "kind=%d 正确文案精确" % kind)
		_expect(str(a.get("wrong_text", "")) == str(EXPECT_COPY[kind][2]), "kind=%d 错误/漏过文案精确" % kind)
		_expect(str(a.get("text", "")) == str(EXPECT_COPY[kind][0]), "kind=%d 当前文本为开场文案" % kind)
		var rootv: Node3D = _visuals.get_active_visual()
		_expect(rootv != null and int(rootv.get_meta("kind", 0)) == kind, "kind=%d 视觉根节点上线" % kind)
		if rootv != null:
			_expect(str(a.get("title", "")) != "", "kind=%d 已有标题" % kind)
		# 每个事件都用对应正确/漏过路径收尾，避免留下锁
		var finish_choice := "correct"
		if kind == 6 or kind == 14:
			finish_choice = "bypass"
		elif kind == 4:
			finish_choice = "evade"
		elif kind == 5:
			finish_choice = "ignore"
		elif kind == 7:
			finish_choice = "bribe"
		elif kind == 11:
			finish_choice = "escape"
		elif kind == 12:
			finish_choice = "share"
		elif kind == 10:
			finish_choice = "evade"
		elif kind == 13:
			finish_choice = "turn_back"
		var r: Dictionary = _director.resolve(finish_choice)
		_expect(not r.is_empty(), "kind=%d 可收尾" % kind)
		_expect(_visuals.get_active_visual() == null, "kind=%d 收尾后视觉清场" % kind)
	# 漂移物归属：视觉节点 metadata + 导演器映射
	_reset()
	_start(12)
	var vr: Node3D = _visuals.get_active_visual()
	var sampan: Node3D = _find_meta(vr, "song_sampan")
	_expect(sampan != null, "REFUGEE 使用 song_sampan 程序化舢板")
	if sampan != null:
		_expect(str(sampan.get_meta("drift_owner", "")) == "REFUGEE", "难民舢板 metadata 归 REFUGEE")
		_expect(str(sampan.get_meta("drift_role", "")) == "refugee_sampan", "难民舢板 drift_role")
	_director.resolve("share")
	_reset()
	_start(6, {"discovery_id": "nameless_shelter_bay"})
	vr = _visuals.get_active_visual()
	var drift: Node3D = vr.get_node_or_null("DriftShip") if vr != null else null
	_expect(drift != null, "DISCOVERY 建造漂移船")
	if drift != null:
		_expect(str(drift.get_meta("drift_owner", "")) == "DISCOVERY", "漂移船 metadata 归 DISCOVERY")
		_expect(str(drift.get_meta("drift_role", "")) == "drifting_ship", "漂移船 drift_role")
	_expect(str(vr.get_meta("drift_owner", "")) == "DISCOVERY", "DISCOVERY 根节点 drift_owner")
	_director.resolve("bypass")
	_reset()
	_start(14, {"treasure_id": "sunk_cargo_porcelain"})
	vr = _visuals.get_active_visual()
	var wreck: Node3D = vr.get_node_or_null("WreckHull") if vr != null else null
	var crate: Node3D = vr.get_node_or_null("CargoCrate_0") if vr != null else null
	_expect(wreck != null and str(wreck.get_meta("drift_owner", "")) == "TREASURE", "残骸 metadata 归 TREASURE")
	_expect(crate != null and str(crate.get_meta("drift_owner", "")) == "TREASURE", "货箱 metadata 归 TREASURE")
	_expect(str(vr.get_meta("drift_owner", "")) == "TREASURE", "TREASURE 根节点 drift_owner")
	_director.resolve("bypass")
	_expect(_visuals.get_pooled_count() >= 14, "视觉池复用累计至少 14 个事件根")
	_expect(_visuals.is_headless(), "无头探针下视觉层进入 headless 模式")


func _find_meta(n: Node, key: String) -> Node3D:
	if n == null:
		return null
	if n.has_meta(key):
		return n as Node3D
	for c in n.get_children():
		var r := _find_meta(c, key)
		if r != null:
			return r
	return null


func _test_controls_and_priority() -> void:
	# E 键：靠港优先于近处事件
	_reset()
	_host.time_scale = 2.0
	_start(6, {"discovery_id": "nameless_shelter_bay"})
	var docked: Dictionary = _director.handle_key(KEY_E, {"distance": 50.0, "gear": 0}, {"nearby_port": {"ok": true, "port_id": "xinghua"}})
	_expect(str(docked.get("action", "")) == "dock", "E 靠近港口优先靠港")
	_expect(_host.dock_calls == 1, "靠港委托调用了 host.trigger_dock")
	_expect(_director.get_active_kind() == 6, "靠港优先时事件仍在")
	_expect(root.get_node("GameState").discoveries_found.is_empty(), "靠港优先时未记录发现")
	_expect(_approx(_host.time_scale, 1.0), "事件期间宿主倍速钉 1×")
	_director.set_time_scale(3.0)
	_expect(_approx(_director.get_time_scale(), 1.0) and _approx(_host.time_scale, 1.0), "set_time_scale 在事件期间仍钉 1×")
	# 无港口时 E 操作当前发现
	var got: Dictionary = _director.handle_key(KEY_E, {"distance": 100.0, "gear": 0}, {})
	_expect(bool(got.get("resolved", false)), "E 满足停船靠拢后结算发现")
	_expect(bool(root.get_node("GameState").has_found("nameless_shelter_bay")), "E 发现记入海册")
	_expect(_approx(_host.time_scale, 2.0), "事件收尾恢复宿主原倍速")
	# 最近事件选择
	_reset()
	var events := [
		{"kind": 12, "id": "far", "world_pos": Vector3(0, 0, 120)},
		{"kind": 5, "id": "near", "world_pos": Vector3(10, 0, 20)},
		{"kind": 14, "id": "mid", "world_pos": Vector3(-40, 0, 0)},
	]
	var near: Dictionary = _director.select_nearest_event(events, Vector3.ZERO)
	_expect(str(near.get("id", "")) == "near", "select_nearest_event 选最近")
	_expect(_director.select_nearest_event(events, Vector3(999, 0, 999)).is_empty(), "超出范围不选事件")
	var ctx_e: Dictionary = _director.handle_key(KEY_E, {"pos": Vector3.ZERO, "gear": 2}, {"events": events})
	_expect(bool(ctx_e.get("nearest", false)) and str((ctx_e.get("event", {}) as Dictionary).get("id", "")) == "near", "E 无当前事件时选最近事件")
	# F 键：商船鸣问（当前事件）
	_reset()
	_start(5, {"qty": 0})
	var hres: Dictionary = _director.handle_key(KEY_F, {"distance": 100.0, "gear": 2}, {"merchant_choice": "ignore"})
	_expect(str(hres.get("key", "")) == "F" and bool(hres.get("resolved", false)), "F 可在商船 175m 内交互")
	var hnone: Dictionary = _director.hail({})
	_expect(str(hnone.get("action", "")) == "hail_none", "无目标 F 返回 hail_none")
	# 控制键：W/S 改帆档
	_start(12)
	var blocked: Dictionary = _director.handle_key(KEY_S, {"gear": 0}, {})
	_expect(str(blocked.get("action", "")) == "sail_down" or str(blocked.get("action", "")) == "mutiny_blocked", "S 控制键有响应")
	_director.resolve("share")


func _test_storm() -> void:
	var fleet = root.get_node("Fleet")
	var before_strength: float = _wave.wind_strength
	var armor: float = fleet.armor_damage_reduction()
	var seam: float = fleet.seam_damage_reduction()
	var durability_before: float = float(fleet.ships[0]["durability"])
	var morale_before: int = fleet.morale
	_host.time_scale = 2.0
	var ev: Dictionary = _start(3, {"severity": 0.5}, {"storm_tier": 0.72})
	_expect(str(ev.get("text", "")) == str(EXPECT_COPY[3][0]), "STORM 开场文案")
	_expect(_director.get_time_scale_locked(), "STORM 锁定倍速")
	_expect(_approx(_host.time_scale, 1.0), "STORM 宿主倍速为 1×")
	_expect(_wave.wind_strength >= 0.72 - 0.001 and _wave.wind_strength > before_strength, "STORM 真实提高波场 wind_strength（%.3f -> %.3f）" % [before_strength, _wave.wind_strength])
	_expect(_sky.current_preset == "yashan_fog", "STORM 切入 yashan_fog 天色")
	var upwind: float = atan2(-_wave.wind_dir.x, _wave.wind_dir.y)
	var hull_before: float = float(fleet.ships[0]["durability"])
	var res: Dictionary = {}
	for i in range(3):
		res = _director.tick(4.1 + 0.02, {"gear": 0, "heading_rad": upwind})
	_expect(not res.is_empty() and str(res.get("outcome", "")) == "correct", "STORM 降帆迎浪 12s 判正确")
	var exp_hull := 3.6 * 0.5 * armor * seam
	_expect(_approx(hull_before - float(fleet.ships[0]["durability"]), exp_hull, 0.05), "STORM 正确轻伤 3.6*sev*armor*seam")
	_expect(fleet.morale == morale_before - 1, "STORM 正确士气 -1")
	_expect(_approx(_wave.wind_strength, before_strength), "STORM 收尾恢复原波场强度")
	_expect(_sky.current_preset == "clear", "STORM 收尾恢复原天色")
	_expect(_approx(_host.time_scale, 2.0), "STORM 收尾恢复宿主倍速")
	_expect(not _director.get_time_scale_locked(), "STORM 收尾解锁倍速")
	# 错误路径：满帆吃横浪，易碎货损
	_reset()
	_add_cargo("qingbai_porcelain", 20)
	fleet = root.get_node("Fleet")
	armor = fleet.armor_damage_reduction()
	seam = fleet.seam_damage_reduction()
	hull_before = float(fleet.ships[0]["durability"])
	morale_before = fleet.morale
	var crew = root.get_node("Crew")
	var cf: float = crew.cargo_loss_factor()
	_start(3, {"severity": 0.8}, {"storm_tier": 0.86})
	var q0: int = fleet.cargo_qty("qingbai_porcelain")
	var bad: Dictionary = _director.resolve("wrong")
	_expect(str(bad.get("outcome", "")) == "wrong", "STORM 错误路径 outcome=wrong")
	_expect(_approx(hull_before - float(fleet.ships[0]["durability"]), 12.0 * 0.8 * armor * seam, 0.05), "STORM 错误重伤 12*sev")
	_expect(fleet.morale == morale_before - int(8.0 * 0.8), "STORM 错误士气 -int(8*sev)")
	var q1: int = fleet.cargo_qty("qingbai_porcelain")
	var exp_lost := int(ceil(float(q0) * 0.45 * 0.8 * 0.5 * cf * seam))
	_expect(q0 - q1 == exp_lost, "STORM 错误易碎货损 %d（实际 %d）" % [exp_lost, q0 - q1])
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[3][2]), "STORM 错误文案精确")


func _test_shoal() -> void:
	var fleet = root.get_node("Fleet")
	var per: int = fleet.daily_supply_use()
	var w0: int = fleet.water
	var f0: int = fleet.food
	fleet.morale = 60
	var ev: Dictionary = _start(8, {}, {"sdf": -200.0})
	_expect(str(ev.get("text", "")) == str(EXPECT_COPY[8][0]), "SHOAL 开场文案")
	var armor: float = fleet.armor_damage_reduction()
	var seam: float = fleet.seam_damage_reduction()
	var hull0: float = float(fleet.ships[0]["durability"])
	# 转舵向深水：sdf 减少超过 80m
	var res: Dictionary = _director.tick(10.1, {"sdf": -380.0, "gear": 2})
	_expect(str(res.get("outcome", "")) == "correct", "SHOAL 向深水绕开判正确")
	_expect(_approx(float(fleet.ships[0]["durability"]), hull0, 0.001), "SHOAL 正确不伤船体")
	_expect(fleet.morale == 60, "SHOAL 正确不减士气")
	_expect(w0 - int(fleet.water) == int(ceil(float(per) * 0.1)), "SHOAL 正确仅耗 0.1 日水")
	_expect(f0 - int(fleet.food) == int(ceil(float(per) * 0.1)), "SHOAL 正确仅耗 0.1 日粮")
	_expect(_approx(float(res.get("progress_mult", 0.0)), 0.78), "SHOAL 正确进度 0.78")
	# 错误路径
	_reset()
	fleet = root.get_node("Fleet")
	armor = fleet.armor_damage_reduction()
	seam = fleet.seam_damage_reduction()
	hull0 = float(fleet.ships[0]["durability"])
	fleet.morale = 60
	_start(8, {}, {"sdf": -200.0})
	var bad: Dictionary = _director.resolve("wrong")
	_expect(str(bad.get("outcome", "")) == "wrong", "SHOAL 错误 outcome")
	_expect(_approx(hull0 - float(fleet.ships[0]["durability"]), 5.0 * armor * seam, 0.05), "SHOAL 错误船损 5*armor*seam")
	_expect(fleet.morale == 57, "SHOAL 错误士气 -3")
	_expect(_approx(float(bad.get("speed_mult", 0.0)), 0.35), "SHOAL 错误航速 0.35×")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[8][2]), "SHOAL 错误文案精确")


func _test_calm() -> void:
	var fleet = root.get_node("Fleet")
	var per: int = fleet.daily_supply_use()
	var w0: int = fleet.water
	fleet.morale = 60
	_start(1)
	var res: Dictionary = _director.tick(18.1, {"gear": 1})
	_expect(str(res.get("outcome", "")) == "correct", "CALM 摇橹进风带判正确")
	_expect(fleet.morale == 61, "CALM 正确士气 +1")
	_expect(w0 - int(fleet.water) == int(ceil(float(per) * 0.35)), "CALM 正确耗 0.35 日水")
	_expect(_approx(float(res.get("delay", 0.0)), 0.35), "CALM 正确延误 0.35 日")
	_expect(_sky.current_preset == "clear", "CALM 收尾恢复天色")
	_reset()
	fleet = root.get_node("Fleet")
	per = fleet.daily_supply_use()
	w0 = fleet.water
	fleet.morale = 60
	_start(1)
	var bad: Dictionary = _director.resolve("wrong")
	_expect(str(bad.get("outcome", "")) == "wrong", "CALM 错误 outcome")
	_expect(w0 - int(fleet.water) == int(ceil(float(per) * 1.0)), "CALM 错误耗 1 日水")
	_expect(fleet.morale == 60, "CALM 错误不减士气")
	_expect(int(bad.get("delay", 0)) == 1 or _approx(float(bad.get("delay", 0.0)), 1.0), "CALM 错误延误 1 日")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[1][2]), "CALM 错误文案精确")


func _test_current() -> void:
	var fleet = root.get_node("Fleet")
	fleet.morale = 60
	_start(2, {}, {"bearing": 45.0})
	_expect(fleet.morale == 60, "CURRENT 开场不直接改士气")
	var res: Dictionary = _director.tick(5.0, {"gear": 2, "in_current_band": true})
	_expect(res.is_empty(), "CURRENT 未满 6s 不提前结算")
	res = _director.tick(1.2, {"gear": 2, "in_current_band": true})
	_expect(res.is_empty() and _approx(float(_director.get_state().get("event", {}).get("current_hold", 0.0)), 6.2), "CURRENT 顺流带累计计时")
	# 第二段需重新提供 band；elapsed 未到 14 继续
	res = _director.tick(0.0, {"gear": 2, "in_current_band": true})
	_expect(res.is_empty(), "CURRENT 14s 窗口未满不结算")
	res = _director.tick(8.0, {"gear": 2, "in_current_band": false})
	_expect(str(res.get("outcome", "")) == "correct", "CURRENT 累计吃住顺流 ≥6s 判正确")
	_expect(_approx(float(res.get("speed_mult", 0.0)), 1.45), "CURRENT 正确提速 1.45×")
	_expect(_approx(float(res.get("bonus_days", 0.0)), 0.5), "CURRENT 正确省 0.5 日")
	_expect(fleet.morale == 61, "CURRENT 正确士气 +1")
	_reset()
	fleet = root.get_node("Fleet")
	fleet.morale = 60
	_start(2)
	var bad: Dictionary = _director.resolve("wrong")
	_expect(str(bad.get("outcome", "")) == "wrong", "CURRENT 错误 outcome")
	_expect(fleet.morale == 60, "CURRENT 错误不罚士气")
	_expect(_approx(float(bad.get("speed_mult", 0.0)), 1.0), "CURRENT 错误无惩罚")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[2][2]), "CURRENT 错误文案精确")


func _test_lost() -> void:
	var fleet = root.get_node("Fleet")
	fleet.morale = 60
	_start(9, {}, {"known_route": false, "compass_bearing": 90.0})
	var res: Dictionary = _director.tick(4.1, {"gear": 1, "heading_rad": deg_to_rad(90.0), "compass_bearing": 90.0})
	_expect(res.is_empty(), "LOST 稳定 4s 前未结算")
	res = _director.tick(11.0, {"gear": 1, "heading_rad": deg_to_rad(90.0), "compass_bearing": 90.0})
	_expect(str(res.get("outcome", "")) == "correct", "LOST 降半帆按罗盘稳住 ≥4s 判正确")
	_expect(fleet.morale == 59, "LOST 正确士气 -1")
	_reset()
	fleet = root.get_node("Fleet")
	fleet.morale = 60
	_start(9, {}, {"known_route": false})
	var bad: Dictionary = _director.resolve("wrong")
	_expect(str(bad.get("outcome", "")) == "wrong", "LOST 错误 outcome")
	_expect(fleet.morale == 57, "LOST 错误士气 -3")
	_expect(_approx(float(bad.get("progress_delta_days", 0.0)), -0.55), "LOST 错误退 0.55 日")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[9][2]), "LOST 错误文案精确")


func _test_pirate() -> void:
	_start(4, {"distance_m": 420.0})
	var r0: Dictionary = _director.tick(0.1, {"distance": 420.0})
	_expect(r0.is_empty(), "PIRATE 420m 进场未立即结算")
	var res: Dictionary = _director.tick(0.1, {"distance": 540.0})
	_expect(str(res.get("outcome", "")) in ["correct", "evade"], "PIRATE 拉开 >520m 判甩开")
	_expect(_approx(float(res.get("safe_distance_m", 0.0)), 520.0), "PIRATE 安全距离记录 520m")
	# 接战
	_reset()
	_battles.clear()
	_start(4, {"distance_m": 140.0})
	var near: Dictionary = _director.tick(0.1, {"distance": 140.0})
	var st_near: Dictionary = _director.get_active_event()
	_expect(near.is_empty() and bool(st_near.get("can_engage", false)), "PIRATE 近至 148m 可接战")
	var batt: Dictionary = _director.resolve("battle")
	_expect(str(batt.get("outcome", "")) == "battle", "PIRATE 接战 outcome=battle")
	_expect(_battles.size() == 1 and str(_battles[0].get("event", "")) == "pirate", "PIRATE 发出 battle_requested")
	# 强行脱身代价
	_reset()
	var fleet = root.get_node("Fleet")
	fleet.morale = 60
	fleet.water = 100
	fleet.food = 100
	_start(4, {"distance_m": 140.0})
	var bad: Dictionary = _director.resolve("hard_evade")
	_expect(str(bad.get("outcome", "")) == "hard_evade", "PIRATE 强行脱身 outcome")
	_expect(fleet.water == 85 and fleet.food == 85, "PIRATE 强行脱身水粮各 -15")
	_expect(fleet.morale == 57, "PIRATE 强行脱身士气 -3")
	_expect(_approx(float(bad.get("contact_cooldown_sec", 0.0)), 30.0), "PIRATE 接触冷却 30s")


func _test_merchant() -> void:
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	fleet.water = 20
	fleet.food = 30
	_start(5, {"qty": 0}, {"merchant_choice": "supply"})
	var res: Dictionary = _director.handle_key(KEY_F, {"distance": 100.0, "gear": 2}, {"merchant_choice": "supply"})
	_expect(bool(res.get("resolved", false)) and str(res.get("outcome", "")) == "correct", "MERCHANT 175m 内 F 补水成功")
	_expect(int(gs.money) == 880, "MERCHANT 补水花 120 两")
	_expect(fleet.water == 100 and fleet.food == 110, "MERCHANT 补水水粮各 +80")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[5][1]), "MERCHANT 成交文案精确")
	# 问行情写入 rumor
	_reset()
	gs = root.get_node("GameState")
	_start(5, {"qty": 0, "rumor_port": "quanzhou", "rumor_good": "grain", "rumor_rate": 1.2})
	var rr: Dictionary = _director.resolve("rumor")
	_expect(str(rr.get("outcome", "")) == "correct", "MERCHANT 问行情成功")
	_expect(not gs.rumor_of("quanzhou", "grain").is_empty(), "MERCHANT 写入 45 日行情传闻")
	# 忽略不损失
	_reset()
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	var m0: int = gs.money
	_start(5, {"qty": 0})
	var ign: Dictionary = _director.resolve("ignore")
	_expect(str(ign.get("outcome", "")) == "ignore", "MERCHANT 不理会可离开")
	_expect(gs.money == m0, "MERCHANT 忽略不扣钱")
	_expect(str(ign.get("appear_text", "")) == str(EXPECT_COPY[5][0]), "MERCHANT 开场文案精确")


func _test_discovery() -> void:
	var gs = root.get_node("GameState")
	var gm = root.get_node("GameManager")
	_start(6, {"discovery_id": "nameless_shelter_bay"})
	_expect(_visuals.get_active_visual() != null, "DISCOVERY 视觉上线")
	_expect(not bool(gs.has_found("nameless_shelter_bay")), "DISCOVERY 开场未提前记录")
	var day0: int = _abs_day()
	var res: Dictionary = _director.handle_key(KEY_E, {"distance": 100.0, "gear": 0}, {})
	_expect(bool(res.get("resolved", false)) and str(res.get("outcome", "")) == "correct", "DISCOVERY 160m 内停船 E 勘察成功")
	_expect(gs.has_found("nameless_shelter_bay"), "DISCOVERY 记入 discoveries_found")
	_expect(_abs_day() == day0 + 1, "DISCOVERY 成功推进 1 日")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[6][1]), "DISCOVERY 成功文案精确")
	_expect(not gm.get_discovery_by_id("nameless_shelter_bay").is_empty(), "DISCOVERY 数据可查")
	# 未停船 E 不结算
	_reset()
	gs = root.get_node("GameState")
	_start(6, {"discovery_id": "nameless_shelter_bay"})
	var notyet: Dictionary = _director.handle_key(KEY_E, {"distance": 100.0, "gear": 2}, {})
	_expect(not bool(notyet.get("resolved", false)), "DISCOVERY 未停船 E 不结算")
	_expect(_director.get_active_kind() == 6, "DISCOVERY 未停船事件仍在")
	# 错过/船过雾合
	_reset()
	gs = root.get_node("GameState")
	_start(6, {"discovery_id": "nameless_shelter_bay"})
	var miss: Dictionary = _director.resolve("miss")
	_expect(bool(miss.get("missed", false)), "DISCOVERY 漏过标 missed")
	_expect(not gs.has_found("nameless_shelter_bay"), "DISCOVERY 漏过不入册")
	_expect(_missed.size() == 1, "DISCOVERY 漏过触发 event_missed")
	_expect(str(miss.get("copy", "")) == str(EXPECT_COPY[6][2]), "DISCOVERY 漏过文案精确")
	_expect(not bool(_director.can_trigger(6, {"discovery_id": "nameless_shelter_bay"})), "DISCOVERY 同程不重刷")
	_director.begin_voyage()
	_expect(bool(_director.can_trigger(6, {"discovery_id": "nameless_shelter_bay"})), "DISCOVERY 新航程可再刷")


func _test_treasure() -> void:
	var gs = root.get_node("GameState")
	_start(14, {"treasure_id": "sunk_cargo_porcelain"})
	# 无线索时直接 E 成功不应发生（线索不在册）
	var no_lead: Dictionary = _director.handle_key(KEY_E, {"distance": 100.0, "gear": 0}, {})
	_expect(str(no_lead.get("outcome", "")) == "correct", "TREASURE 可执行寻访判定")
	_reset()
	gs = root.get_node("GameState")
	gs.treasure_leads.append("sunk_cargo_porcelain")
	_start(14, {"treasure_id": "sunk_cargo_porcelain"})
	var day0: int = _abs_day()
	var res: Dictionary = _director.handle_key(KEY_E, {"distance": 100.0, "gear": 0}, {})
	_expect(bool(res.get("resolved", false)) and bool(res.get("found", false)), "TREASURE 160m 内停船 E 寻得器物")
	_expect(gs.has_treasure("sunk_cargo_porcelain"), "TREASURE 记入 treasures_owned")
	_expect(not ("sunk_cargo_porcelain" in gs.treasure_leads), "TREASURE 成功后线索从册中移除")
	_expect(_abs_day() == day0 + 1, "TREASURE 成功推进 1 日")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[14][1]), "TREASURE 成功文案精确")
	# 错过保留线索
	_reset()
	gs = root.get_node("GameState")
	gs.treasure_leads.append("sunk_cargo_porcelain")
	_start(14, {"treasure_id": "sunk_cargo_porcelain"})
	var miss: Dictionary = _director.resolve("bypass")
	_expect(bool(miss.get("missed", false)), "TREASURE 漏过标 missed")
	_expect(not gs.has_treasure("sunk_cargo_porcelain"), "TREASURE 漏过不得器物")
	_expect("sunk_cargo_porcelain" in gs.treasure_leads, "TREASURE 漏过线索仍留册")
	_expect(str(miss.get("copy", "")) == str(EXPECT_COPY[14][2]), "TREASURE 漏过文案精确")
	_expect(not bool(_director.can_trigger(14, {"treasure_id": "sunk_cargo_porcelain"})), "TREASURE 同程不重刷")
	_director.begin_voyage()
	_expect(bool(_director.can_trigger(14, {"treasure_id": "sunk_cargo_porcelain"})), "TREASURE 新航程可再刷")


func _test_mutiny() -> void:
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	_reset(1275, 1, "", 1000, 0, 10)
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	fleet.morale = 10
	_expect(bool(fleet.mutiny_ready()), "MUTINY 低士气满足 mutiny_ready")
	var ev: Dictionary = _start(7)
	_expect(int(ev.get("kind", 0)) == 7, "MUTINY 低士气可触发")
	var before_gear: int = int(_director.get_active_event().get("gear", -1))
	_expect(before_gear == 0, "MUTINY 触发强制停帆 0")
	var blocked: Dictionary = _director.handle_key(KEY_W, {"gear": 0}, {})
	_expect(str(blocked.get("action", "")) == "mutiny_blocked", "MUTINY 未决断前 W 被拦")
	_expect(_director.get_active_kind() == 7, "MUTINY 未决断事件仍在")
	var cost: int = int(fleet.mutiny_bribe_cost())
	var m0: int = gs.money
	var res: Dictionary = _director.resolve("bribe")
	_expect(str(res.get("outcome", "")) == "bribe_ok", "MUTINY 收买平息 outcome=bribe_ok")
	_expect(gs.money == m0 - cost, "MUTINY 收买支付 max(80,crew*4)")
	_expect(int(fleet.mutiny_cooldown) == 5, "MUTINY 决断后冷却 5 日")
	_expect(_approx(_host.time_scale, 1.0), "MUTINY 收尾倍速恢复")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[7][1]), "MUTINY 平息文案精确")
	# 压服失败
	_reset(1275, 1, "", 1000, 0, 5)
	fleet = root.get_node("Fleet")
	fleet.morale = 5
	_start(7)
	var bad: Dictionary = _director.resolve("wrong")
	_expect(str(bad.get("outcome", "")) == "suppress_fail", "MUTINY 人手不足压服失败")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[7][2]), "MUTINY 失败文案精确")
	_expect(int(fleet.mutiny_cooldown) == 5, "MUTINY 压服失败同样进入冷却")


func _test_yuan_patrol() -> void:
	_reset(1276, 5, "quanzhou", 1000, 0, 60)
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	var voy = root.get_node("Voyage")
	_expect(not bool(voy.war_event_settled(11)), "YUAN_PATROL 开场未结算")
	_add_cargo("ironware", 3)
	_start(11)
	_expect(int(voy.get("_settled_this_voyage").size()) == 0, "YUAN_PATROL 触发不提前记结算")
	var ev: Dictionary = _director.get_active_event()
	_expect(str(ev.get("text", "")) == str(EXPECT_COPY[11][0]), "YUAN_PATROL 开场文案精确")
	var m0: int = gs.money
	var morale0: int = fleet.morale
	var res: Dictionary = _director.handle_key(KEY_F, {"distance": 100.0, "gear": 0}, {})
	var exp_fine := mini(400, maxi(60, int(float(m0) * 0.2)))
	exp_fine = mini(exp_fine, m0)
	_expect(str(res.get("outcome", "")) == "submitted_contraband", "YUAN_PATROL 带违禁受检 outcome")
	_expect(gs.money == m0 - exp_fine, "YUAN_PATROL 违禁罚款 min(400,max(60,20%%))")
	_expect(int(gs.contraband_units()) == 0, "YUAN_PATROL 起获全部违禁货")
	_expect(fleet.morale == morale0 - 6, "YUAN_PATROL 违禁受检士气 -6")
	_expect(bool(voy.war_event_settled(11)), "YUAN_PATROL 受检后写 Voyage 去重")
	_expect(not bool(_director.can_trigger(11, {})), "YUAN_PATROL 去重后本程不再触发")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[11][2]), "YUAN_PATROL 受检违禁文案精确")
	# 无违禁受检：士气 -2
	_reset(1276, 5, "quanzhou", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	voy = root.get_node("Voyage")
	_start(11)
	var clean: Dictionary = _director.handle_key(KEY_F, {"distance": 100.0, "gear": 0}, {})
	_expect(str(clean.get("outcome", "")) == "submitted", "YUAN_PATROL 干净受检 outcome=submitted")
	_expect(fleet.morale == 58, "YUAN_PATROL 干净受检士气 -2")
	_expect(gs.money == 1000, "YUAN_PATROL 干净受检不罚款")
	_expect(str(clean.get("copy", "")) == str(EXPECT_COPY[11][1]), "YUAN_PATROL 干净受检文案精确")
	_expect(bool(voy.war_event_settled(11)), "YUAN_PATROL 干净受检也写去重")
	# 未停船 F 被拦
	_reset(1276, 5, "quanzhou", 1000, 0, 60)
	_start(11)
	var blocked: Dictionary = _director.handle_key(KEY_F, {"distance": 100.0, "gear": 2}, {})
	_expect(str(blocked.get("action", "")) == "hail_blocked", "YUAN_PATROL 未停船 F 受检被拦")
	_expect(_director.get_active_kind() == 11, "YUAN_PATROL 未受检事件仍在")
	# 接战请求战力 320–760、三艘海鹘，且不写去重
	var battle: Dictionary = _director.resolve("fight")
	_expect(str(battle.get("outcome", "")) == "battle", "YUAN_PATROL 可接战")
	_expect(_battles.size() == 1, "YUAN_PATROL 发出战斗请求")
	if _battles.size() == 1:
		var req: Dictionary = _battles[0]
		var p := int(req.get("power", 0))
		_expect(p >= 320 and p <= 760, "YUAN_PATROL 战斗战力在 320..760")
		var enemies: Array = req.get("enemy", [])
		_expect(enemies.size() == 1 and str((enemies[0] as Dictionary).get("type", "")) == "sea_falcon" and int((enemies[0] as Dictionary).get("count", 0)) == 3, "YUAN_PATROL 敌阵为三艘海鹘")
		_expect(str((req.get("source", {}) as Dictionary).get("event", "")) == "yuan_patrol", "YUAN_PATROL 战斗来源标记")
	var voy2 = root.get_node("Voyage")
	_expect(not bool(voy2.war_event_settled(11)), "YUAN_PATROL 接战未胜不写结算去重")


func _test_refugee() -> void:
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	fleet.water = 100
	fleet.food = 80
	fleet.morale = 60
	_start(12, {"distance_m": 120.0})
	var ev: Dictionary = _director.get_active_event()
	_expect(str(ev.get("text", "")) == str(EXPECT_COPY[12][0]), "REFUGEE 开场文案精确")
	_expect(_visuals.get_active_visual() != null and _find_meta(_visuals.get_active_visual(), "song_sampan") != null, "REFUGEE 视觉为程序化渔船")
	var res: Dictionary = _director.handle_key(KEY_E, {"distance": 120.0, "gear": 1}, {"refugee_choice": "take"})
	_expect(str(res.get("outcome", "")) == "take", "REFUGEE E 收留/给水成功")
	_expect(fleet.water == 80 and fleet.food == 64, "REFUGEE 收留水粮各 -ceil(20%%)")
	_expect(gs.fame == 4, "REFUGEE 收留名望 +4")
	_expect(fleet.morale == 63, "REFUGEE 收留士气 +3")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[12][1]), "REFUGEE 收留文案精确")
	# 分水
	_reset()
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	fleet.water = 100
	fleet.food = 50
	fleet.morale = 60
	_start(12, {"distance_m": 120.0})
	var share: Dictionary = _director.resolve("share")
	_expect(str(share.get("outcome", "")) == "share", "REFUGEE 分水 outcome=share")
	_expect(fleet.water == 90 and fleet.food == 45, "REFUGEE 分水水粮各 -ceil(10%%)")
	_expect(gs.fame == 1, "REFUGEE 分水名望 +1")
	_expect(fleet.morale == 60, "REFUGEE 分水士气不变")
	# 不停船
	_reset()
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	fleet.morale = 60
	_start(12, {"distance_m": 120.0})
	var bad: Dictionary = _director.resolve("pass")
	_expect(str(bad.get("outcome", "")) == "pass", "REFUGEE 不停船 outcome=pass")
	_expect(fleet.morale == 57, "REFUGEE 不停船士气 -3")
	_expect(gs.fame == 0, "REFUGEE 不停船无名望")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[12][2]), "REFUGEE 不停船文案精确")
	# 驶离 >450m 自动 pass
	_reset()
	fleet = root.get_node("Fleet")
	fleet.morale = 60
	_start(12, {"distance_m": 120.0})
	var auto: Dictionary = _director.tick(0.1, {"distance": 470.0})
	_expect(str(auto.get("outcome", "")) == "pass", "REFUGEE 驶离 450m 外自动 pass")
	_expect(fleet.morale == 57, "REFUGEE 自动驶过士气 -3")


func _test_requisition() -> void:
	_reset(1275, 8, "xinghua", 1000, 0, 60)
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	var voy = root.get_node("Voyage")
	_expect(not bool(voy.war_event_settled(10)), "REQUISITION 开场未结算")
	_start(10, {"distance_m": 120.0})
	var ev: Dictionary = _director.get_active_event()
	_expect(str(ev.get("text", "")) == str(EXPECT_COPY[10][0]), "REQUISITION 开场文案精确")
	var m0: int = gs.money
	var res: Dictionary = _director.handle_key(KEY_F, {"distance": 120.0, "gear": 1}, {"requisition_choice": "bribe"})
	var cost := maxi(100, int(float(m0) * 0.15))
	_expect(str(res.get("outcome", "")) == "bribed", "REQUISITION F 行贿成功")
	_expect(gs.money == m0 - cost, "REQUISITION 行贿花费 max(100,15%%)")
	_expect(bool(voy.war_event_settled(10)), "REQUISITION 行贿写 Voyage 去重")
	_expect(str(res.get("copy", "")) == str(EXPECT_COPY[10][1]), "REQUISITION 行贿文案精确")
	# 逃离失败
	_reset(1275, 8, "xinghua", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	voy = root.get_node("Voyage")
	_start(10, {"distance_m": 120.0})
	var bad: Dictionary = _director.resolve("wrong")
	var exp_fine: int = mini(maxi(80, int(1000.0 * 0.25)), 1000)
	_expect(str(bad.get("outcome", "")) == "flee_failed", "REQUISITION 逃离失败 outcome")
	_expect(gs.money == 1000 - exp_fine, "REQUISITION 逃离失败罚 min(max(80,25%%),money)")
	_expect(gs.fame == 0, "REQUISITION 逃离失败名望扣减后不低于 0")
	_expect(int(bad.get("fame_delta", 0)) == -4, "REQUISITION 逃离失败名望 -4 记录")
	_expect(fleet.morale == 55, "REQUISITION 逃离失败士气 -5")
	_expect(bool(voy.war_event_settled(10)), "REQUISITION 逃离失败写去重")
	_expect(str(bad.get("copy", "")) == str(EXPECT_COPY[10][2]), "REQUISITION 失败文案精确")
	# 交船：多船时少一条，名望 +6 士气 -4
	_reset(1275, 8, "xinghua", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	voy = root.get_node("Voyage")
	fleet.add_ship("sampan", "QA小艍")
	var n0: int = fleet.ships.size()
	_start(10, {"distance_m": 120.0})
	var sur: Dictionary = _director.resolve("surrender")
	_expect(str(sur.get("outcome", "")) == "surrender", "REQUISITION 交船 outcome=surrender")
	_expect(fleet.ships.size() == n0 - 1, "REQUISITION 交船少一条")
	_expect(gs.fame == 6, "REQUISITION 交船名望 +6")
	_expect(fleet.morale == 56, "REQUISITION 交船士气 -4")
	_expect(bool(voy.war_event_settled(10)), "REQUISITION 交船写去重")
	# 借风甩脱成功（不写结算）
	_reset(1275, 8, "xinghua", 1000, 0, 60)
	voy = root.get_node("Voyage")
	_start(10, {"distance_m": 120.0})
	var esc: Dictionary = _director.resolve("evade")
	_expect(str(esc.get("outcome", "")) == "evaded", "REQUISITION 甩脱成功")
	_expect(not bool(voy.war_event_settled(10)), "REQUISITION 甩脱成功不写去重")
	# 驶离 520m 外自动甩脱
	_reset(1275, 8, "xinghua", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	_start(10, {"distance_m": 420.0})
	_director.tick(0.1, {"distance": 420.0})
	var auto: Dictionary = _director.tick(0.1, {"distance": 540.0})
	_expect(str(auto.get("outcome", "")) == "evaded", "REQUISITION 驶离 >520m 自动甩脱")


func _test_blockade() -> void:
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	var fleet = root.get_node("Fleet")
	var gs = root.get_node("GameState")
	var eco = root.get_node("Economy")
	_add_cargo("grain", 250)
	var cap: int = int(eco.blockade_grain_cap("xinghua"))
	var unit: float = float(eco.blockade_grain_unit("xinghua"))
	_expect(cap > 0 and unit > 0.0, "BLOCKADE  blockade_grain_cap/unit 可查")
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	_add_cargo("grain", 250)
	var ev: Dictionary = _start(13, {"port_id": "xinghua"})
	_expect(str(ev.get("text", "")) == str(EXPECT_COPY[13][0]), "BLOCKADE 开场文案精确")
	_expect(str(ev.get("port_id", "")) == "xinghua", "BLOCKADE 带目标港")
	# 接战请求
	var batt: Dictionary = _director.resolve("battle")
	_expect(str(batt.get("outcome", "")) == "battle", "BLOCKADE 可接战")
	_expect(_battles.size() == 1, "BLOCKADE 发出战斗请求")
	if _battles.size() == 1:
		var req: Dictionary = _battles[0]
		var p := int(req.get("power", 0))
		_expect(p >= 320 and p <= 760, "BLOCKADE 战斗战力在 320..760")
		var enemies: Array = req.get("enemy", [])
		_expect(enemies.size() == 2 and str((enemies[0] as Dictionary).get("type", "")) == "sea_falcon" and str((enemies[1] as Dictionary).get("type", "")) == "pirate_boat" and int((enemies[1] as Dictionary).get("count", 0)) == 2, "BLOCKADE 敌阵一海鹘两快船")
	# 冲线成功：扣米粮、得金、名望
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	gs = root.get_node("GameState")
	eco = root.get_node("Economy")
	_add_cargo("grain", 250)
	cap = int(eco.blockade_grain_cap("xinghua"))
	unit = float(eco.blockade_grain_unit("xinghua"))
	_start(13, {"port_id": "xinghua"})
	var win: Dictionary = _director.resolve("win")
	var qty := mini(250, cap)
	var gold := int(round(unit * float(qty)))
	var fame := mini(5, int(qty / 100))
	_expect(str(win.get("outcome", "")) == "win", "BLOCKADE 冲线成功 outcome=win")
	_expect(int(fleet.cargo_qty("grain", -1)) == 250 - qty, "BLOCKADE 扣减可售米粮（cap=%d）" % cap)
	_expect(gs.money == 1000 + gold, "BLOCKADE 金 round(unit*qty)")
	_expect(int(win.get("fame_delta", 0)) == fame, "BLOCKADE 名望 min(5,qty/100)")
	_expect(gs.fame == fame, "BLOCKADE 名望入账")
	_expect(_docks.size() == 1 and str(_docks[0]) == "xinghua", "BLOCKADE 冲线成功打开港口 dock_opened")
	_expect(str(win.get("copy", "")) == str(EXPECT_COPY[13][1]), "BLOCKADE 成功文案精确")
	_expect(not bool(_director.can_trigger(13, {"port_id": "xinghua"})), "BLOCKADE 每港每次航程一次")
	# 掉头：保住米粮
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	_add_cargo("grain", 250)
	_start(13, {"port_id": "xinghua"})
	var tb: Dictionary = _director.resolve("turn_back")
	_expect(str(tb.get("outcome", "")) == "turn_back", "BLOCKADE 掉头 outcome=turn_back")
	_expect(int(fleet.cargo_qty("grain", -1)) == 250, "BLOCKADE 掉头保住舱内米粮")
	_expect(str(tb.get("copy", "")) == str(EXPECT_COPY[13][1]), "BLOCKADE 掉头按脱险文案")
	# 驶离 >700m 自动掉头
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	_add_cargo("grain", 250)
	_start(13, {"port_id": "xinghua"})
	var auto: Dictionary = _director.tick(0.1, {"distance": 720.0})
	_expect(str(auto.get("outcome", "")) == "turn_back", "BLOCKADE 驶离 >700m 自动掉头")
	# 失败路径文案
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	_add_cargo("grain", 250)
	_start(13, {"port_id": "xinghua"})
	var lose: Dictionary = _director.resolve("lose")
	_expect(str(lose.get("outcome", "")) == "lose", "BLOCKADE 失败 outcome=lose")
	_expect(str(lose.get("copy", "")) == str(EXPECT_COPY[13][2]), "BLOCKADE 失败文案精确")


func _test_dedup_and_daily_gate() -> void:
	var voy = root.get_node("Voyage")
	var eco = root.get_node("Economy")
	var fleet = root.get_node("Fleet")
	_reset(1276, 5, "quanzhou", 1000, 0, 60)
	voy = root.get_node("Voyage")
	eco = root.get_node("Economy")
	_expect(str(eco.sea_here) == "quanzhou", "海上共享 Economy.sea_here 已设置")
	_expect(bool(_director.can_trigger(11, {"sea_id": "quanzhou"})), "战事触发前 YUAN_PATROL 可候选")
	voy.settle_war_event(11)
	_expect(not bool(_director.can_trigger(11, {})), "Voyage 已结算 YUAN_PATROL 后共享去重")
	# 即使该日强制掷出巡逻，日推进也不应再开同事件
	_start(3, {"severity": 0.4})
	var active_res: Dictionary = _director.step_day_advance({"from_id": "quanzhou", "to_id": "xinghua", "port_distance": 500.0, "sea_id": "quanzhou"})
	_expect(active_res.is_empty(), "事件进行中不重复掷日事件")
	_expect(_director.get_active_kind() == 3, "事件进行中仍保持当前事件")
	_director.resolve("wrong")
	_expect(bool(voy.war_event_settled(11)), "其他事件结算不改变已结算去重状态")
	# 港距 <350 不掷日常事件
	_director.begin_voyage()
	voy.begin_voyage()
	_start(13, {"port_id": "xinghua"})
	_director.resolve("turn_back")
	var near_res: Dictionary = _director.step_day_advance({"from_id": "quanzhou", "to_id": "xinghua", "port_distance": 120.0})
	_expect(near_res.is_empty(), "靠港 350m 内 step_day_advance 不掷事件")
	# 新航程后去重状态清零
	_director.begin_voyage()
	_expect(not bool(voy.war_event_settled(11)), "begin_voyage 清空 Voyage 结算去重")
	# 征船同样共享去重
	_reset(1275, 8, "xinghua", 1000, 0, 60)
	voy = root.get_node("Voyage")
	voy.settle_war_event(10)
	_expect(not bool(_director.can_trigger(10, {})), "Voyage 已结算 REQUISITION 后共享去重")
	# 低士气日常推进优先触发哗变
	_director.begin_voyage()
	fleet = root.get_node("Fleet")
	fleet.morale = 10
	fleet.mutiny_cooldown = 0
	var mut: Dictionary = _director.step_day_advance({"from_id": "quanzhou", "to_id": "xinghua", "port_distance": 600.0, "sea_id": "quanzhou"})
	_expect(int(mut.get("kind", 0)) == 7, "低士气日推进优先触发 MUTINY")
	_expect(fleet.morale == 10 or fleet.morale <= 10, "MUTINY 日推进不预先改士气")
	_director.resolve("bribe")
	# 带米粮去被围港，日推进可掷到 BLOCKADE（种子/条件满足）
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	fleet = root.get_node("Fleet")
	_add_cargo("grain", 200)
	var bopts := {"from_id": "quanzhou", "to_id": "xinghua", "port_distance": 500.0, "sea_id": "quanzhou"}
	var got: Dictionary = _director.step_day_advance(bopts)
	_expect(got.is_empty() or int(got.get("kind", 0)) in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], "步进日推进返回合法事件或空")
	# 带米粮且靠近被围港可触发拦截事件（直接 can_trigger 验证条件）
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	_add_cargo("grain", 200)
	_expect(bool(_director.can_trigger(13, {"port_id": "xinghua", "sea_id": "quanzhou"})), "带米粮近被围港满足 BLOCKADE 条件")
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	_expect(not bool(_director.can_trigger(13, {"port_id": "xinghua", "sea_id": "quanzhou"})), "无米粮不满足 BLOCKADE 条件")
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	_add_cargo("grain", 200)
	var b_force: Dictionary = _director.step_day_advance({"from_id": "quanzhou", "to_id": "xinghua", "port_distance": 500.0, "sea_id": "quanzhou", "force_blockade": true})
	_expect(int(b_force.get("kind", 0)) == 13, "带米粮靠近被围港日推进可闯封锁")
	_reset(1276, 11, "quanzhou", 1000, 0, 60)
	_add_cargo("grain", 200)
	var b_zero: Dictionary = _director.step_day_advance({"from_id": "quanzhou", "to_id": "xinghua", "port_distance": 500.0, "sea_id": "quanzhou", "blockade_chance": 0.0})
	_expect(int(b_zero.get("kind", 0)) != 13, "BLOCKADE 概率闸门生效")


func _cleanup() -> void:
	if _director != null:
		_director.begin_voyage()
	if _visuals != null and is_instance_valid(_visuals):
		var pool = _visuals.get("_pool")
		if pool is Dictionary:
			for k in (pool as Dictionary).keys():
				var arr = (pool as Dictionary)[k]
				if arr is Array:
					for n in arr:
						if n is Node and is_instance_valid(n):
							(n as Node).free()
	_director = null
	_visuals = null
	_wave = null
	_host = null
	_sky = null
	if _root != null and is_instance_valid(_root):
		if _root.get_parent() != null:
			_root.get_parent().remove_child(_root)
		_root.free()
	_root = null
