extends SceneTree
## lane-sea3d-battle-bridge 共享海战桥专项探针（海战方案 §2）：
##   一、动态战力公式：海寇 [180,560]，元哨 / 封锁 [320,760]；年代 / 海域风险 / 名声 / 船队战力单调增减；规格样例逐项对上。
##   二、入战规格：enemy_count 编组（海寇 2/3 艘、元哨 3 海东青、封锁 1 海东青 + 2 海寇船）、同屏上限 8、V0928-8 / V0928-10 标记。
##   三、V0928-10 夺船命名：敌船名入册、单艘不编号、同名两艘由 Fleet.display_name 上甲 / 乙。
##   四、胜局回流：不是写死 +180，赏钱走分账，接 AfterAction（救人 / 收编）与 LandingRaid（登岸剿寨），同位置续战。
##   五、败局护航接任旗舰；无护航送计算出的最近可达友港（不是写死泉州），全灭清舱并留两成半船体。
## 用法：godot --headless --path . -s res://tools/qa_sea3d_battle_bridge_probe.gd
## 判词：QA_SEA3D_BATTLE_BRIDGE cases=N fails=M；fails>0 退 1。

const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const BR := preload("res://scripts/combat/SeaBattleBridge.gd")
const CS := preload("res://scripts/combat/CombatSwitches.gd")

const TAG := "QA_SEA3D_BATTLE_BRIDGE"

var fails := 0
var cases := 0
var _tally: ScriptErrTally
var _reported := false


func _expect(ok: bool, msg: String) -> void:
	cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		print("  ✗ " + msg)
		fails += 1


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_expect(false, "主流程跑到收尾（%s）" % _tally.abort_note())
		_report()


func _report() -> void:
	if _reported:
		return
	_reported = true
	await process_frame
	OS.remove_logger(_tally)
	_expect(_tally.lines.is_empty(), "本进程无 SCRIPT ERROR（%s）" % [
		"0 行" if _tally.lines.is_empty() else "%d 行：%s" % [_tally.lines.size(), str(_tally.lines[0])]])
	if fails == 0:
		print("%s cases=%d fails=0" % [TAG, cases])
		quit(0)
		return
	print("%s cases=%d fails=%d" % [TAG, cases, fails])
	quit(1)


func _run() -> void:
	await process_frame
	var fleet: Node = root.get_node("Fleet")
	var gs: Node = root.get_node("GameState")
	var cal: Node = root.get_node("Calendar")
	var econ: Node = root.get_node("Economy")
	var saved := {
		"ships": (fleet.get("ships") as Array).duplicate(true),
		"morale": fleet.get("morale"),
		"water": fleet.get("water"),
		"food": fleet.get("food"),
		"money": gs.get("money"),
		"fame": gs.get("fame"),
		"martial": gs.get("martial"),
		"berth_index": gs.get("berth_index"),
		"last_port": gs.get("last_port"),
		"sea_here": econ.get("sea_here"),
		"year": cal.get("year"),
	}

	print("== 一、动态战力公式与区间")
	_sec_formula()
	print("== 二、入战规格与编组 / 同屏上限 / 守卫标记")
	_sec_spec(fleet, gs, cal)
	print("== 三、V0928-10 夺船命名")
	_sec_naming(fleet)
	print("== 四、胜局回流（分账 / AfterAction / LandingRaid / 原位续战）")
	_sec_victory(fleet, gs)
	print("== 五、败局回流（护航接任 / 最近友港 / 全灭保底）")
	_sec_defeat(fleet, gs)

	fleet.set("ships", saved["ships"])
	fleet.set("morale", saved["morale"])
	fleet.set("water", saved["water"])
	fleet.set("food", saved["food"])
	gs.set("money", saved["money"])
	gs.set("fame", saved["fame"])
	gs.set("martial", saved["martial"])
	gs.set("berth_index", saved["berth_index"])
	gs.set("last_port", saved["last_port"])
	econ.set("sea_here", saved["sea_here"])
	cal.set("year", saved["year"])
	CS.reset()
	_report()


# ── 一、公式 ──────────────────────────────────────────

func _spec_power(kind: String, sea: String, year: int, fame: int, pp: float) -> float:
	var s: Dictionary = BR.build_encounter_spec(kind, {
		"sea_here": sea, "year": year, "fame": fame, "player_power": pp,
	})
	return float(s.get("enemy_power", 0.0))


func _sec_formula() -> void:
	# 规格样例五条（round 后逐位对上）
	var samples := [
		["pirate", "quanzhou", 1258, 0, 160.0, 180],
		["pirate", "penghu", 1265, 30, 420.0, 312],
		["pirate", "hakata", 1274, 60, 680.0, 526],
		["yuan_patrol", "mingzhou", 1276, 50, 500.0, 627],
		["yuan_patrol", "champa", 1279, 100, 960.0, 760],
	]
	for s in samples:
		var got := _spec_power(str(s[0]), str(s[1]), int(s[2]), int(s[3]), float(s[4]))
		_expect(int(round(got)) == int(s[5]), "%s %s %d 名声%d 战力%d → %d（得 %d）" % [
			str(s[0]), str(s[1]), int(s[2]), int(s[3]), int(s[4]), int(s[5]), int(round(got))])

	# 区间与上下限
	var ranges_ok := true
	for kind in ["pirate", "yuan_patrol", "blockade"]:
		var lo := 180.0 if kind == "pirate" else 320.0
		var hi := 560.0 if kind == "pirate" else 760.0
		for year in [1240, 1258, 1273, 1274, 1276, 1279, 1290]:
			for sea in ["quanzhou", "penghu", "hakata", "champa", "unknown"]:
				for pp in [0.0, 150.0, 420.0, 900.0, 3000.0]:
					for fame in [0, 20, 80, 300]:
						var v := _spec_power(kind, sea, year, fame, pp)
						if v < lo - 0.001 or v > hi + 0.001:
							ranges_ok = false
	_expect(ranges_ok, "海寇落在 [180,560]，元哨 / 封锁落在 [320,760]（全组合扫）")

	# 年代：同海 / 同名 / 同战力，年份越晚敌势不降
	var yr_vals: Array = []
	for y in [1258, 1265, 1274, 1276, 1279]:
		yr_vals.append(_spec_power("pirate", "penghu", y, 20, 300.0))
	_expect(yr_vals[0] < yr_vals[2] and yr_vals[2] < yr_vals[3] and yr_vals[3] < yr_vals[4],
		"年代越晚敌势越盛（%s）" % str(yr_vals))

	# 海域：近 < 中 < 远
	var near := _spec_power("pirate", "quanzhou", 1265, 20, 300.0)
	var mid := _spec_power("pirate", "penghu", 1265, 20, 300.0)
	var far := _spec_power("pirate", "hakata", 1265, 20, 300.0)
	_expect(near < mid and mid < far, "近海 %.1f < 中海 %.1f < 远海 %.1f" % [near, mid, far])

	# 船队战力：我强敌亦强（适配系数不降）
	var p_vals: Array = []
	for pp in [160.0, 420.0, 700.0, 1000.0]:
		p_vals.append(_spec_power("pirate", "penghu", 1265, 20, pp))
	_expect(p_vals[0] < p_vals[1] and p_vals[1] < p_vals[2] and p_vals[2] < p_vals[3],
		"船队战力越高敌势随之上抬（%s）" % str(p_vals))

	# 名声：名气越大，来敌越强
	var f0 := _spec_power("pirate", "penghu", 1265, 0, 420.0)
	var f50 := _spec_power("pirate", "penghu", 1265, 50, 420.0)
	_expect(f50 > f0, "名声抬高敌势（%.1f → %.1f）" % [f0, f50])


# ── 二、入战规格 ──────────────────────────────────────

func _sec_spec(fleet: Node, gs: Node, cal: Node) -> void:
	fleet.get("ships").clear()
	fleet.call("add_ship", "sampan", "小艍")
	gs.set("fame", 0)
	cal.set("year", 1258)
	var low: Dictionary = BR.build_encounter_spec("pirate", {"sea_here": "quanzhou"})
	_expect(int(low.get("enemy_count", 0)) == 2, "海寇战力 180（<300）编 2 艘（得 %d）" % int(low.get("enemy_count", 0)))
	_expect(low.get("enemy_entries", []) is Array and (low.get("enemy_entries", []) as Array).size() == 1
		and str(((low.get("enemy_entries", []) as Array)[0] as Dictionary).get("type", "")) == "pirate_boat",
		"低档海寇仍是 1 条 pirate_boat × 2")
	var high: Dictionary = BR.build_encounter_spec("pirate", {"sea_here": "hakata", "year": 1274, "fame": 60, "player_power": 680.0})
	_expect(int(high.get("enemy_count", 0)) == 3 and int(round(float(high.get("enemy_power", 0.0)))) == 526,
		"海寇战力 526（>=300）编 3 艘")
	var patrol: Dictionary = BR.build_encounter_spec("yuan_patrol", {"sea_here": "mingzhou", "year": 1276, "fame": 50, "player_power": 500.0})
	var pe: Array = patrol.get("enemy_entries", [])
	_expect(int(patrol.get("enemy_count", 0)) == 3 and pe.size() == 1
		and str((pe[0] as Dictionary).get("type", "")) == "sea_falcon"
		and str((pe[0] as Dictionary).get("sprite", "")) == "yuan_patrol",
		"元哨 3 艘 sea_falcon，sprite=yuan_patrol")
	var blockade: Dictionary = BR.build_encounter_spec("blockade", {"sea_here": "quanzhou"})
	var be: Array = blockade.get("enemy_entries", [])
	var bn := 0
	var has_falcon := false
	var has_boat := false
	for row in be:
		if row is Dictionary:
			bn += int((row as Dictionary).get("count", 0))
			if str((row as Dictionary).get("type", "")) == "sea_falcon":
				has_falcon = true
			if str((row as Dictionary).get("type", "")) == "pirate_boat":
				has_boat = true
	_expect(int(blockade.get("enemy_count", 0)) == 3 and bn == 3 and has_falcon and has_boat,
		"封锁 1 海东青 + 2 海寇船（共 3 艘，得 %d）" % bn)
	_expect(str((blockade.get("source", {}) as Dictionary).get("event", "")) == "blockade",
		"source.event 照实写 blockade")
	_expect(str((low.get("source", {}) as Dictionary).get("event", "")) == "pirate",
		"source.event 照实写 pirate")
	_expect(int(low.get("escort_max_on_field", 0)) == 8 and int(low.get("max_on_field", 0)) == 8,
		"同屏上限写 8（得 %d）" % int(low.get("escort_max_on_field", 0)))
	var ew_sc = load("res://scripts/combat/EscortWing.gd")
	var ew_const = {}
	if ew_sc != null and ew_sc.has_method("get_script_constant_map"):
		ew_const = ew_sc.call("get_script_constant_map")
	_expect(ew_const is Dictionary and int((ew_const as Dictionary).get("MAX_ON_FIELD", -1)) == 8
		and BR.max_on_field() == 8,
		"EscortWing.MAX_ON_FIELD = 8（常量表 %s）" % str((ew_const as Dictionary).get("MAX_ON_FIELD", "无")))
	_expect(bool(low.get("first_round_zero_sink", false)) and bool(low.get("v0928_8", false))
		and bool(low.get("v0928_8_first_round_zero_sink", false)) and bool(low.get("first_round_guard", false)),
		"V0928-8 首轮 0 沉保护标记齐")
	var floats_ok := true
	for n in [0, 1, 2, 3, 4, 5, 6, 7]:
		var ships: Array = fleet.get("ships")
		ships.clear()
		for i in n:
			fleet.call("add_ship", "sampan", "陪船%d" % i)
		var sp: Dictionary = BR.build_encounter_spec("blockade", {"sea_here": "quanzhou"})
		if int(sp.get("field_total", 99)) > 8:
			floats_ok = false
	_expect(floats_ok, "旗舰 + 护航 + 敌船同屏始终 <= 8")
	_expect(bool(low.get("v0928_10", false)) and str(low.get("v0928_10_prize_naming", "")) != "",
		"V0928-10 夺船命名口径标记在")
	var pb: Dictionary = BR.build_pending_battle({"kind": "pirate", "id": "c_1"}, "quanzhou", "泉州外海", 180.0, 5)
	_expect(bool(pb.get("battle", false)) and int(pb.get("serial", 0)) == 5
		and str(pb.get("sea_name", "")) == "泉州外海" and float(pb.get("enemy_power", 0.0)) >= 180.0,
		"build_pending_battle 别名能直接喂进海战")


# ── 三、夺船命名 ──────────────────────────────────────

func _sec_naming(fleet: Node) -> void:
	fleet.get("ships").clear()
	fleet.call("add_ship", "sampan", "小艍")
	var r1: Dictionary = BR.register_prize_ship("pirate_boat", "快船", 0.5)
	_expect(bool(r1.get("ok", false)) and str(r1.get("storage_name", "")) == "快船"
		and str(r1.get("display_name", "")) == "快船",
		"第一艘快船存名「快船」，不编号（得「%s」）" % str(r1.get("display_name", "")))
	var r2: Dictionary = BR.register_prize_ship("pirate_boat", "", 0.5)
	_expect(bool(r2.get("ok", false)) and str(r2.get("storage_name", "")) == "快船"
		and str(r2.get("display_name", "")) == "快船・乙",
		"第二艘同名上屏加「・乙」（得「%s」）" % str(r2.get("display_name", "")))
	var ships: Array = fleet.get("ships")
	var prize: Dictionary = ships[ships.size() - 1]
	_expect(absf(float(prize.get("durability", 0.0)) - 130.0) <= 1.0 and int(prize.get("crew", 0)) == 15,
		"夺船按船体半损折算耐久 130、水手 15（得 %.0f / %d）" % [float(prize.get("durability", 0.0)), int(prize.get("crew", 0))])


# ── 四、胜局回流 ──────────────────────────────────────

func _fresh_sampan(fleet: Node, gs: Node, money: int = 1000, fame: int = 0) -> void:
	var ships: Array = fleet.get("ships")
	ships.clear()
	fleet.call("add_ship", "sampan", "小艍")
	fleet.set("morale", 70)
	gs.set("money", money)
	gs.set("fame", fame)


func _sec_victory(fleet: Node, gs: Node) -> void:
	var spoils := {}
	var all_ok := true
	for seed_v in [7, 11, 99]:
		_fresh_sampan(fleet, gs)
		seed(seed_v)
		var data := {
			"fates": [
				{"type": "pirate_boat", "fate": "struck", "count": 1},
				{"type": "pirate_boat", "fate": "sunk", "count": 1},
			],
			"player_damage": 60,
			"enemy_count": 2,
			"morale_verdict": "enemy_struck",
		}
		var res: Dictionary = BR.resolve_victory(data, {"sea_here": "quanzhou", "source": {"event": "pirate"}})
		var spoil := int(res.get("spoil", 0))
		spoils[seed_v] = spoil
		if int(res.get("money_gained", 0)) != spoil:
			all_ok = false
		if not bool(res.get("choices_applied", false)):
			all_ok = false
		if not bool(res.get("resume", {}).get("position_kept", false)):
			all_ok = false
		if str(res.get("resume_mode", "")) != "in_place" or bool(res.get("need_teleport", true)):
			all_ok = false
		var keys := {}
		for row in res.get("choices", []):
			if row is Dictionary:
				keys[str((row as Dictionary).get("key", ""))] = true
		if not (keys.has("prize") and keys.has("rescue") and keys.has("captives") and keys.has("landing")):
			all_ok = false
		var notes := str(res.get("after_action", {}).get("note", ""))
		if not notes.contains("救起水手") or not notes.contains("收编俘虏"):
			all_ok = false
		if int(res.get("fame_gained", 0)) < 5:
			all_ok = false
		if int(res.get("morale_delta", 0)) != 5:
			all_ok = false
		if not str(res.get("log", "")).contains("名声加"):
			all_ok = false
	_expect(all_ok, "胜局接 AfterAction（救人+2 名声 / 收编俘虏）、默认落账、原位续战")
	_expect(spoils[7] != spoils[11] or spoils[11] != spoils[99],
		"赏钱随分账掷出，不是写死 +180（%s）" % str(spoils))
	var any_non_180 := false
	for k in spoils.keys():
		if int(spoils[k]) != 180:
			any_non_180 = true
	_expect(any_non_180 and int(spoils[7]) >= 150 and int(spoils[7]) <= 600,
		"胜局赏钱落在 150–600 分账区间（%s）" % str(spoils))

	# LandingRaid 那一行真落地：选登岸剿寨，layout / settle 被走了一遍
	_fresh_sampan(fleet, gs)
	seed(2026)
	var d2 := {"fates": [{"type": "pirate_boat", "fate": "sunk", "count": 1}], "player_damage": 30, "enemy_count": 1}
	var deferred: Dictionary = BR.resolve_victory(d2, {"sea_here": "quanzhou", "source": {"event": "pirate"}, "defer_choices": true})
	_expect(str(deferred.get("resume_mode", "")) == "in_place" and not bool(deferred.get("choices_applied", true))
		and (deferred.get("choices", []) as Array).size() >= 1,
		"defer_choices 时只退 choices，不替玩家落账")
	var deferred_choices: Array = deferred.get("choices", [])
	var landing_row := {}
	for row in deferred_choices:
		if row is Dictionary and str((row as Dictionary).get("key", "")) == "landing":
			landing_row = row
	_expect(not landing_row.is_empty(), "海寇胜局 + 宋土岸外挂出 landing 行")
	var after: Dictionary = BR.apply_after_action({"landing": "raid"}, deferred_choices, d2)
	_expect(bool(after.get("landing", {}).get("ok", false)),
		"landing 行 layout ok")
	_expect(str(after.get("landing", {}).get("note", "")) != "",
		"landing 行带 note（%s）" % str(after.get("landing", {}).get("note", "")))
	_expect(str(after.get("note", "")).contains("寨"),
		"landing 札记接进总 note（%s）" % str(after.get("note", "")))

	# 护航收战札记
	_fresh_sampan(fleet, gs)
	var d3 := {
		"fates": [{"type": "pirate_boat", "fate": "sunk", "count": 1}],
		"player_damage": 10,
		"enemy_count": 1,
		"escort": {"sunk": [{"name": "护航船", "cargo": {"grain": 2}}]},
	}
	var res3: Dictionary = BR.resolve_victory(d3, {"sea_here": "quanzhou", "source": {"event": "pirate"}})
	_expect(str(res3.get("escort_note", "")).contains("护航") and str(res3.get("log", "")).contains("护航"),
		"胜局把护航战损札记接进 log（%s）" % str(res3.get("escort_note", "")))


# ── 五、败局回流 ──────────────────────────────────────

func _sec_defeat(fleet: Node, gs: Node) -> void:
	# 有护航：旗舰沉，护航接任，原位续战
	var ships: Array = fleet.get("ships")
	ships.clear()
	fleet.call("add_ship", "sampan", "旗舰")
	fleet.call("add_ship", "keel_boat", "护航船")
	gs.set("berth_index", 1)
	var f0: Dictionary = ships[0]
	f0["durability"] = 0.0
	fleet.call("add_cargo", "grain", 3, 8.0, 0)
	fleet.call("add_cargo", "sea_salt", 2, 10.0, 1)
	var res: Dictionary = BR.resolve_defeat({"sunk": true, "player_damage": 140}, {"sea_here": "quanzhou"})
	_expect(bool(res.get("flagship_replaced", false)) and int(res.get("ships_after", 0)) == 1,
		"旗舰沉、护航在：护航接任旗舰（剩 %d 艘）" % int(res.get("ships_after", 0)))
	_expect(str(res.get("flagship", "")) == "护航船" and (fleet.get("ships") as Array).size() == 1
		and str(((fleet.get("ships") as Array)[0] as Dictionary).get("name", "")) == "护航船",
		"新旗舰就是原护航船")
	_expect(str(res.get("resume_mode", "")) == "in_place" and not bool(res.get("need_teleport", true))
		and str(res.get("log", "")).contains("接任旗舰"),
		"护航接任不停在港，原位续战（札记有接任句）")
	var remain: Dictionary = (fleet.get("ships") as Array)[0]
	var remain_cargo: Dictionary = remain.get("cargo", {})
	_expect(not remain_cargo.is_empty(), "旗舰舱货随沉船，护航舱货留在新旗舰")
	_expect(int(gs.get("berth_index")) == 0, "坞位随旗舰移出下拨")

	# 无护航：全灭，计算最近可达友港（广州，不是写死的泉州）
	ships.clear()
	fleet.call("add_ship", "sampan", "孤舟")
	var solo: Dictionary = ships[0]
	solo["durability"] = 0.0
	fleet.call("add_cargo", "grain", 4, 8.0, 0)
	gs.set("last_port", "quanzhou")
	var res2: Dictionary = BR.resolve_defeat({"sunk": true, "player_damage": 170}, {"sea_here": "guangzhou"})
	_expect(str(res2.get("nearest_port", "")) == "guangzhou",
		"广州外海全灭 → 最近友港是广州（得「%s」）" % str(res2.get("nearest_port", "")))
	_expect(str(res2.get("nearest_port", "")) != "quanzhou" and str(res2.get("port", "")) == "guangzhou"
		and str(res2.get("resume_mode", "")) == "nearest_port" and bool(res2.get("need_teleport", false)),
		"没有写死退回泉州：resume 指广州且要求送港")
	var solo2: Dictionary = (fleet.get("ships") as Array)[0]
	_expect((solo2.get("cargo", {}) as Dictionary).is_empty(), "全灭后货舱清空")
	var mx := float(solo2.get("max_durability", 120.0))
	_expect(absf(float(solo2.get("durability", 0.0)) - maxf(1.0, mx * 0.25)) <= 0.01 and float(solo2.get("durability", 0.0)) > 0.0,
		"全灭后留两成半船体（%.1f / %.1f）" % [float(solo2.get("durability", 0.0)), mx])

	# 最近友港按坐标算：泉州 / 广州 / 占城 / 博多都认自己的位置，不一律泉州
	_expect(BR.find_nearest_friendly_port("guangzhou") == "guangzhou", "in: guangzhou → guangzhou")
	_expect(BR.find_nearest_friendly_port("xinghua") == "xinghua" or BR.find_nearest_friendly_port("xinghua") == "xinghua_harbor",
		"in: xinghua → xinghua / xinghua_harbor（得 %s）" % BR.find_nearest_friendly_port("xinghua"))
	_expect(BR.find_nearest_friendly_port("champa") == "champa",
		"in: champa → champa（得 %s）" % BR.find_nearest_friendly_port("champa"))
	_expect(BR.find_nearest_friendly_port(Vector2(113.26, 23.13)) == "guangzhou",
		"坐标 (113.26,23.13) → guangzhou（得 %s）" % BR.find_nearest_friendly_port(Vector2(113.26, 23.13)))
	_expect(BR.find_nearest_friendly_port("hakata") == "hakata",
		"in: hakata → hakata（得 %s）" % BR.find_nearest_friendly_port("hakata"))

	# 不是沉船（接舷败）：只损 25% 舱货，原位续战
	ships.clear()
	fleet.call("add_ship", "sampan", "小艍")
	fleet.call("add_cargo", "grain", 8, 8.0, 0)
	var res3: Dictionary = BR.resolve_defeat({"sunk": false, "player_damage": 50, "fates": [{"type": "pirate_boat", "fate": "fled"}]}, {"sea_here": "quanzhou"})
	_expect(str(res3.get("resume_mode", "")) == "in_place" and not bool(res3.get("need_teleport", true))
		and int(res3.get("ships_after", 0)) == 1,
		"非沉船败局原位续战，不送港")
	_expect(not (res3.get("cargo_lost", {}) as Dictionary).is_empty(), "非沉船败局扣去一成半到两成半舱货（实际 25%）")

	# settle_outcome 别名
	ships.clear()
	fleet.call("add_ship", "sampan", "小艍")
	var res4: Dictionary = BR.settle_outcome("win", {"fates": [{"type": "pirate_boat", "fate": "sunk", "count": 1}], "enemy_count": 1}, {"event": "pirate"}, "quanzhou")
	_expect(str(res4.get("outcome", "")) == "win" and str(res4.get("resume_mode", "")) == "in_place",
		"settle_outcome 别名按 win 分派到胜局回流")
