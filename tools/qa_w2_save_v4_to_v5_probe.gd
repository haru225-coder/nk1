extends SceneTree
## lane w2a-qa-gates：v4 → v5 存档迁移专项探针（SaveMigrationV5 纯变换 + SaveLoad 文件级读回写）。
##   一、纯迁移：v4 满档经 SaveMigrationV5.migrate_v4_to_v5 后 version/save_schema 到 5，
##       state / flags / ships / cargo / contract 等 v4 原字段深等保留，传入原件不被改。
##   二、companions_v5：六键齐备——active_ids、assigned_posts（Crew 六职事位全在、空缺为 ""）、
##       bond_flags、unpaid_months == 0、exempt_skip_years == true、fate_locks；二次迁移逐项相等（幂等）。
##   三、随船名额：companion_cap_for_title_rank(0..3) == 2, 3, 4, 5。
##   四、文件级往返：v4 档落盘到临时档位 99 → SaveLoad.load_game 迁到 v5 并回写正本、原件另存 .v4 →
##       回写正本 version/save_schema 皆 5、companions_v5 六键齐、v4 原字段零丢失、内存五分区与旧档一致 →
##       save_game 再存一卷仍为 v5、companions_v5 续存、五分区零丢失。只动临时档位 99，收尾清干净。
##   五、system script_err_tally：本进程 SCRIPT ERROR 即红。
## 用法：godot --headless --path . -s res://tools/qa_w2_save_v4_to_v5_probe.gd
## 末行 QA_W2_SAVE_V4_TO_V5 PASS|FAIL cases=N fails=M；fails>0 退 1。

const TAG := "QA_W2_SAVE_V4_TO_V5"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const _MIG := preload("res://scripts/core/SaveMigrationV5.gd")
const SLOT := 99
const CREW_ROLES := ["huozhang", "duogong", "zongguan", "zashi", "tongshi", "yiren"]
const PARTITIONS := ["calendar", "economy", "fleet", "crew", "state"]

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _sl: Node = null
var _gs: Node = null
var _cal: Node = null
var _eco: Node = null
var _fleet: Node = null
var _crew: Node = null


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_expect(false, "主流程跑到收尾（%s）" % _tally.abort_note())
		_report()


func _expect(ok: bool, what: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + what)
	else:
		_fails += 1
		print("  ✗ " + what)


func _report() -> void:
	_reported = true
	_cleanup()
	for v in _tally.verdicts():
		_expect(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	await process_frame
	_sl = root.get_node_or_null("SaveLoad")
	_gs = root.get_node_or_null("GameState")
	_cal = root.get_node_or_null("Calendar")
	_eco = root.get_node_or_null("Economy")
	_fleet = root.get_node_or_null("Fleet")
	_crew = root.get_node_or_null("Crew")
	_cleanup()

	print("== 一、纯迁移：版本号升级、v4 字段无损、原件不被改")
	var v4 := _make_v4()
	var backup := v4.duplicate(true)
	var migrated: Dictionary = _MIG.migrate_v4_to_v5(v4)
	_expect(int(_MIG.SAVE_VERSION_V5) == 5 and int(_MIG.SAVE_SCHEMA_V5) == 5,
		"SaveMigrationV5 常量版本/结构号均为 5")
	_expect(int(migrated.get("version", -1)) == 5, "迁移后 version == 5")
	_expect(int(migrated.get("save_schema", -1)) == 5, "迁移后 save_schema == 5")
	_expect(_deep_equal(v4, backup), "迁移不修改传入的 v4 原件（深拷贝）")
	var changed: Array = []
	for key in backup.keys():
		if key == "version" or key == "save_schema":
			continue
		if not migrated.has(key):
			changed.append("%s（缺键）" % str(key))
		elif not _deep_equal(migrated[key], backup[key]):
			changed.append(str(key))
	_expect(changed.is_empty(), "v4 顶层字段逐个保留（改动/丢失：%s）" % str(changed))
	var st: Dictionary = backup["state"]
	var fl: Dictionary = backup["fleet"]
	var ships: Array = fl["ships"]
	var first_cargo: Dictionary = (ships[0] as Dictionary)["cargo"]
	var got_state: Dictionary = migrated.get("state", {})
	var got_fleet: Dictionary = migrated.get("fleet", {})
	_expect(_deep_equal(got_state, st), "state 全字段深等保留")
	_expect(_deep_equal(got_state.get("flags"), st.get("flags")), "state.flags 深等保留")
	_expect(_deep_equal(got_fleet.get("ships"), ships), "fleet.ships 深等保留（含每船货舱）")
	_expect(_deep_equal(((got_fleet.get("ships", []) as Array)[0] as Dictionary).get("cargo"), first_cargo),
		"首船 cargo 深等保留")
	_expect(_deep_equal(got_state.get("contract"), st.get("contract")), "state.contract 深等保留")
	_expect(_deep_equal(got_state.get("contract_ban"), st.get("contract_ban")), "state.contract_ban 深等保留")
	_expect(_deep_equal(migrated.get("crew"), backup["crew"]), "crew 分区深等保留")
	_expect(_deep_equal(migrated.get("calendar"), backup["calendar"]), "calendar 分区深等保留")
	_expect(_deep_equal(migrated.get("economy"), backup["economy"]), "economy 分区深等保留")

	print("== 二、companions_v5 六键与幂等")
	var block: Dictionary = _companions_block(migrated)
	_expect(str(_MIG.COMPANIONS_KEY) == "companions_v5" and migrated.has("companions_v5"),
		"顶层存在 companions_v5（键名 %s）" % str(_MIG.COMPANIONS_KEY))
	_expect(not block.is_empty() and block.size() == 6, "companions_v5 为六键对象")
	_expect(typeof(block.get("active_ids")) == TYPE_ARRAY and (block.get("active_ids") as Array).is_empty(),
		"active_ids 缺省为空数组")
	_expect(_assigned_posts_ok(block.get("assigned_posts")),
		"assigned_posts 六职事位齐、缺省皆空串（%s）" % str(CREW_ROLES))
	_expect(typeof(block.get("bond_flags")) == TYPE_DICTIONARY and (block.get("bond_flags") as Dictionary).is_empty(),
		"bond_flags 缺省为空对象")
	_expect(typeof(block.get("unpaid_months")) == TYPE_INT and int(block.get("unpaid_months")) == 0,
		"unpaid_months == 0")
	_expect(typeof(block.get("exempt_skip_years")) == TYPE_BOOL and bool(block.get("exempt_skip_years")),
		"exempt_skip_years == true")
	_expect(typeof(block.get("fate_locks")) == TYPE_DICTIONARY and (block.get("fate_locks") as Dictionary).is_empty(),
		"fate_locks 缺省为空对象")
	var again: Dictionary = _MIG.migrate_v4_to_v5(migrated)
	_expect(_deep_equal(again, migrated), "第二次迁移结果与第一次逐项相等（幂等）")
	var fresh: Dictionary = _MIG.migrate_v4_to_v5(v4)
	_expect(_deep_equal(fresh, migrated), "同一 v4 重复迁移结果一致")
	_expect(_deep_equal(v4, backup), "重复迁移后 v4 原件仍未被改")

	print("== 三、随船名额按职衔放开")
	var caps: Array = []
	for rank in [0, 1, 2, 3]:
		caps.append(int(_MIG.companion_cap_for_title_rank(rank)))
	_expect(caps == [2, 3, 4, 5], "companion_cap_for_title_rank(0..3) == [2, 3, 4, 5]（实得 %s）" % str(caps))

	print("== 四、SaveLoad 文件级 v4 → v5 读入 / 回写 / 再存")
	_expect(_sl != null and _gs != null and _cal != null and _eco != null and _fleet != null and _crew != null,
		"存档与五分区 autoload 皆在")
	if _sl != null and _gs != null and _cal != null and _eco != null and _fleet != null and _crew != null:
		_expect(int(_sl.get("VERSION")) == 5 and int(_sl.get("SAVE_SCHEMA")) == 5,
			"SaveLoad.VERSION == 5 且 SAVE_SCHEMA == 5")
		var path := _slot_path(SLOT)
		DirAccess.make_dir_recursive_absolute(str(_sl.get("SAVE_DIR")))
		_write(path, JSON.stringify(v4, "\t", false))
		_expect(FileAccess.file_exists(path), "v4 测试档写入临时 slot %d" % SLOT)

		_expect(_sl.load_game(SLOT), "load_game(%d) 读得进 v4 档" % SLOT)
		var back := _read(path)
		_expect(int(back.get("version", 0)) == 5, "回写正本 version == 5")
		_expect(int(back.get("save_schema", 0)) == 5, "回写正本 save_schema == 5")
		_expect(_companions_shape_ok(back.get("companions_v5")), "回写正本 companions_v5 六键齐备且规范")
		var lost_back := _changed_fields(backup, back)
		_expect(lost_back.is_empty(), "回写正本 v4 原字段零丢失（改动/丢失：%s）" % str(lost_back))
		var keep := path + ".v4"
		_expect(FileAccess.file_exists(keep) and _read(keep).get("version") == 4,
			"旧原件另存 save_%d.json.v4 且仍是 v4" % SLOT)

		_expect(_deep_equal(_parts(), {"calendar": backup["calendar"], "economy": backup["economy"],
			"fleet": backup["fleet"], "crew": backup["crew"], "state": backup["state"]}),
			"读档后内存五分区与 v4 原档逐项一致")

		_expect(_sl.save_game(SLOT, "fuzhou"), "迁移后 save_game(%d, \"fuzhou\") 再存成功" % SLOT)
		var saved := _read(path)
		_expect(int(saved.get("version", 0)) == 5 and int(saved.get("save_schema", 0)) == 5,
			"再存档头 version / save_schema 仍为 5")
		_expect(_companions_shape_ok(saved.get("companions_v5")), "再存档 companions_v5 六键齐备")
		_expect(str(saved.get("scene", "")) == "fuzhou", "再存档 scene 落盘为 fuzhou")
		var lost_saved := _changed_fields(backup, saved)
		_expect(lost_saved.is_empty(), "再存档 v4 原字段零丢失（改动/丢失：%s）" % str(lost_saved))
		for part in PARTITIONS:
			_expect(_deep_equal(saved.get(part), backup[part]), "再存档 %s 分区零丢失" % part)

	_report()


# ── v4 满档 ─────────────────────────────────────────────

func _make_v4() -> Dictionary:
	var state := {
		"money": 3250, "debt": 480, "fame": 37, "martial": 58, "chapter": 3, "pu_attention": 12,
		"has_customs_permit": true, "permit_base": 1680, "last_port": "quanzhou",
		"flags": {"exam_sat": true, "exam_sat_ch3": true, "guild_fuzhou": true, "chen_zan_stake": true},
		"network": 3, "merchant_credit": 4, "broker_credit": [],
		"sea_tendency": 2, "scholar_tendency": 1,
		"ledger_notes": ["背了林阿舶的货约", "风暴弃货照实入账"],
		"ending_id": "",
		"discoveries_found": ["whale_route"], "discoveries_reported": ["beacon_ruin"],
		"treasures_owned": [], "treasures_appraised": [], "treasures_donated": [], "treasure_leads": [],
		"visited_ports": ["quanzhou", "fuzhou", "mingzhou"],
		"peak_money": 6789, "draft_salt": 7, "shore_salt": 11, "broker_salt": 13, "berth_index": 1,
		"contract": {"good_id": "tea", "qty": 12, "remaining": 9, "dest": "mingzhou", "from": "fuzhou",
			"purse": 860, "unit_purse": 71.5, "paid": 215, "due_day": 99999, "deadline_days": 14,
			"voyage_days": 9, "offer_month": 1262 * 12 + 6},
		"contract_ban": {"wenzhou": 1262 * 12 + 6},
		"rumors": {"mingzhou": {"tea": {"rate": 1.45, "day": 2600}}},
		"player_name": "林迁徙", "hometown_tendency": 3, "identity": "undecided",
		"news_seen": ["n_1256_03_taixue", "n_1256_05_wentianxiang"],
		"era_trips": 4, "era_routes": {"泉州→博多唐房": 3, "泉州→福州": 2}, "era_profit": 999,
		"crew_history": ["wu_zhen", "chen_laodao", "lin_hua"],
		"met_ids": ["lin_hua", "wu_zhen"],
		"port_bans": {"quanzhou": "1262-08"},
		"siege": {"troops": 300, "grain": 120, "wall": 60, "morale": 55, "round": 0, "shishou": "",
			"envoy_wang": false, "envoy_kin": false, "lin_hua_sent": false},
		"ended": "", "ended_at": "", "ended_text": "", "ended_head": "",
		"beats_seen": ["start", "monk"], "loaded_with_beats": true,
		"districts": {"once": {}, "year": {}, "month": {}, "cool": {},
			"invest": {}, "hire": {}, "licence": {}, "favour": {}},
	}
	var crew_part := {
		"hired": {"huozhang": "wu_zhen", "duogong": "chen_laodao", "zongguan": "shi_naowei"},
		"unpaid_months": 1,
		"departed": {"lin_hua": {"role": "duogong", "name": "林华", "when": "景炎元年十月"}},
	}
	var fleet_part := {
		"ships": [
			{"type": "fu_ship_medium", "name": "福州福船", "durability": 231.0, "max_durability": 300.0,
				"crew": 42, "sail_level": 1, "armor_level": 1, "seam_level": 1,
				"cargo": {"tea": {"qty": 12, "avg_cost": 31.5}, "sulfur": {"qty": 7, "avg_cost": 60.25}}},
			{"type": "keel_boat", "name": "通济", "durability": 120.0, "max_durability": 160.0,
				"crew": 17, "sail_level": 1, "armor_level": 2, "seam_level": 1,
				"cargo": {"grain": {"qty": 30, "avg_cost": 6.0}}},
		],
		"water": 85, "food": 92, "morale": 74, "mutiny_cooldown": 0,
	}
	return {
		"version": 4,
		"save_schema": 4,
		"calendar": {"year": 1262, "month": 6, "day": 14},
		"economy": {"rates": {"fuzhou": {"tea": 0.73, "grain": 1.21},
			"quanzhou": {"pepper": 1.3, "tea": 1.0}},
			"tariff": 0.1, "broker": 0.05, "investments": {"fuzhou": 2, "quanzhou": 1}},
		"fleet": fleet_part,
		"crew": crew_part,
		"state": state,
		"scene": "fuzhou",
		"label": "景定三年　六月十四　泉州　3250 钱",
	}


# ── 断言小件 ─────────────────────────────────────────────

func _companions_block(d: Dictionary) -> Dictionary:
	var raw = d.get("companions_v5", null)
	return raw if typeof(raw) == TYPE_DICTIONARY else {}


func _assigned_posts_ok(raw) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var posts: Dictionary = raw
	if posts.size() != CREW_ROLES.size():
		return false
	for role in CREW_ROLES:
		if not posts.has(role):
			return false
		if typeof(posts[role]) != TYPE_STRING or str(posts[role]) != "":
			return false
	return true


func _companions_shape_ok(raw) -> bool:
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	var block: Dictionary = raw
	for key in ["active_ids", "assigned_posts", "bond_flags", "unpaid_months", "exempt_skip_years", "fate_locks"]:
		if not block.has(key):
			return false
	if block.size() != 6:
		return false
	if typeof(block.get("active_ids")) != TYPE_ARRAY:
		return false
	if not _assigned_posts_ok(block.get("assigned_posts")):
		return false
	if typeof(block.get("bond_flags")) != TYPE_DICTIONARY:
		return false
	var unpaid = block.get("unpaid_months")
	if not (typeof(unpaid) == TYPE_INT or typeof(unpaid) == TYPE_FLOAT) or float(unpaid) != 0.0:
		return false
	if typeof(block.get("exempt_skip_years")) != TYPE_BOOL or not bool(block.get("exempt_skip_years")):
		return false
	if typeof(block.get("fate_locks")) != TYPE_DICTIONARY:
		return false
	return true


## 原档每个顶层键（版本两键除外）在新卷里须在且深等
func _changed_fields(orig: Dictionary, newer: Dictionary) -> Array:
	var bad: Array = []
	for key in orig.keys():
		if key == "version" or key == "save_schema":
			continue
		if not newer.has(key):
			bad.append("%s（缺键）" % str(key))
		elif not _deep_equal(newer[key], orig[key]):
			bad.append(str(key))
	return bad


func _parts() -> Dictionary:
	return {"calendar": _cal.to_dict(), "economy": _eco.to_dict(), "fleet": _fleet.to_dict(),
		"crew": _crew.to_dict(), "state": _gs.to_dict()}


## 深等：int/float 同值算同；字典比键集与每键值（不计键序）；数组按序
func _deep_equal(a, b) -> bool:
	var ta := typeof(a)
	var tb := typeof(b)
	if (ta == TYPE_INT or ta == TYPE_FLOAT) and (tb == TYPE_INT or tb == TYPE_FLOAT):
		return is_equal_approx(float(a), float(b))
	if ta != tb:
		return false
	if ta == TYPE_DICTIONARY:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da.keys():
			if not db.has(k) or not _deep_equal(da[k], db[k]):
				return false
		return true
	if ta == TYPE_ARRAY:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _deep_equal(aa[i], ab[i]):
				return false
		return true
	return a == b


# ── 文件小件 ─────────────────────────────────────────────

func _slot_path(slot: int) -> String:
	return str(_sl.get("SAVE_DIR")) + "save_%d.json" % slot


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _cleanup() -> void:
	if _sl == null:
		return
	for suffix in ["", ".tmp", ".bak", ".v4", ".v5"]:
		var p: String = _slot_path(SLOT) + str(suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_sl.set("_companions_v5_cache", {})
