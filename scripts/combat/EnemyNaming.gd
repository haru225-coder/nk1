class_name EnemyNaming
extends RefCounted
## 敌舰命名池（lane w1-enemy-naming / w2b-combat-naming-ai）：按势力、海区、船级与角色（旗舰 / 接舷 / 游击）给海战里的敌船起名。
## 读 data/enemy_fleets.json；读不到或阵营不认识时退回本文件内置的兜底池，不会因为缺文件崩。
## 两路叫法：
##   generate_fleet_names / generate_fleet_for_count  无状态一次取一整队，同一次返回内保证不重名（旧口径，同种子结果固定）。
##   begin_encounter / draw_ship_name / generate_fleet_names_for_encounter  按 encounter_id 共享一份已用名集合，
##   同一场海战跨多次取名也不重名，整场封顶 MAX_SHIPS；上场船名另存，不改旧 ship_name。
## 纯静态、不建节点、不读 autoload，探针可直接调。

const DATA_PATH := "res://data/enemy_fleets.json"
## 同屏船数上限，与 V0928-8 / EscortWing.MAX_ON_FIELD 的 8 船口径一致
const MAX_SHIPS := 8
const ENCOUNTER_DEFAULT := "default"

const ROLE_FLAGSHIP := "flagship"
const ROLE_BOARDER := "boarder"
const ROLE_HARASSER := "harasser"
const ROLE_GENERIC := "generic"
const ROLE_ORDER := [ROLE_FLAGSHIP, ROLE_BOARDER, ROLE_HARASSER, ROLE_GENERIC]

## 内置兜底池：数据文件缺失、JSON 坏掉、阵营名未收录时用；每池至少 8 条，够一场满编
const FALLBACK_POOLS := {
	"flagship": ["敌阵大船", "敌将坐船", "黑帆楼船", "外洋巨舶"],
	"boarder": ["跳帮快船", "钩索快船", "敌阵哨船", "接舷快舟", "短桨哨艇", "黑帆哨船", "水手快船", "急桨快船"],
	"harasser": ["轻哨游艇", "探水小舟", "流星快艇", "巡洋快哨", "走舸", "双桨哨艇", "飞帆小舶", "轻舟哨艇"],
	"generic": ["敌船小哨", "敌阵辅船", "随队小舟", "后队粮船"],
}

static var _data_cache: Dictionary = {}
static var _cache_loaded := false
static var _encounters: Dictionary = {}


## 数据整表（只读一次，失败也缓存空表走兜底）
static func _data() -> Dictionary:
	if _cache_loaded:
		return _data_cache
	_cache_loaded = true
	_data_cache = {}
	if not FileAccess.file_exists(DATA_PATH):
		return _data_cache
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		return _data_cache
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_data_cache = parsed as Dictionary
	return _data_cache


## 清缓存（探针 / 热改数据后用）
static func reset_cache() -> void:
	_cache_loaded = false
	_data_cache = {}


## 清已用名簿（探针 / 新开一场用）；encounter_id 留空清全部
static func reset_encounters(encounter_id: String = "") -> void:
	if encounter_id.strip_edges() == "":
		_encounters = {}
	else:
		_encounters.erase(encounter_id.strip_edges())


## 开一场新 encounter：清掉这个 id 的旧簿；不调则首次取名时自动建簿
static func begin_encounter(encounter_id: String = ENCOUNTER_DEFAULT) -> void:
	_encounters[_encounter_key(encounter_id)] = {"used": {}, "count": 0}


## 收场，把这场已用名簿丢掉
static func end_encounter(encounter_id: String = ENCOUNTER_DEFAULT) -> void:
	_encounters.erase(_encounter_key(encounter_id))


## 这一场已用过的船名（按取名顺序）
static func encounter_names(encounter_id: String = ENCOUNTER_DEFAULT) -> Array[String]:
	var out: Array[String] = []
	var e := _encounter(encounter_id)
	var used: Dictionary = e.get("used", {})
	for k in used.keys():
		out.append(str(k))
	return out


## 这一场还剩几个名位（0..MAX_SHIPS）
static func encounter_remaining(encounter_id: String = ENCOUNTER_DEFAULT) -> int:
	var e := _encounter(encounter_id)
	var used: Dictionary = e.get("used", {})
	return maxi(0, MAX_SHIPS - used.size())


static func _encounter_key(encounter_id: String) -> String:
	var k := encounter_id.strip_edges()
	return k if k != "" else ENCOUNTER_DEFAULT


static func _encounter(encounter_id: String = ENCOUNTER_DEFAULT) -> Dictionary:
	var k := _encounter_key(encounter_id)
	if not _encounters.has(k) or not (_encounters[k] is Dictionary):
		_encounters[k] = {"used": {}, "count": 0}
	return _encounters[k] as Dictionary


## 把 JSON 里的数组收成只含非空字符串的数组
static func _str_list(v: Variant) -> Array:
	var out: Array = []
	if not (v is Array):
		return out
	for raw in v:
		var s := str(raw).strip_edges()
		if s != "" and not out.has(s):
			out.append(s)
	return out


## 角色名归一：认英文标准名、缩写、别称与中文叫法；空串与 generic 归通用，其余不认识也归通用
static func normalize_role(raw: String) -> String:
	var k := raw.strip_edges().to_lower()
	match k:
		"flagship", "flag", "commander", "captain", "旗舰":
			return ROLE_FLAGSHIP
		"harasser", "harass", "skirmisher", "skirmish", "skirm", "raider", "harry", "harrier", "游击", "游奕", "骚扰", "游骑":
			return ROLE_HARASSER
		"boarder", "board", "grapple", "boarding", "接舷", "跳帮":
			return ROLE_BOARDER
		_:
			return ROLE_GENERIC


## 角色上屏短名
static func role_label(raw: String) -> String:
	match normalize_role(raw):
		ROLE_FLAGSHIP:
			return "旗舰"
		ROLE_BOARDER:
			return "接舷"
		ROLE_HARASSER:
			return "游击"
		_:
			return "随队"


## 旧内部口子：不认识的 role 仍按接舷排（保持 w1 阵列口径）
static func _normalize_role(raw: String) -> String:
	var r := normalize_role(raw)
	return ROLE_BOARDER if r == ROLE_GENERIC else r


## 按 id 或别名找表项（factions / sea_regions / ship_classes 共用）；找不到返回空字典
static func _section_entry(section: String, key: String) -> Dictionary:
	var k := key.strip_edges()
	if k == "":
		return {}
	var table_any: Variant = _data().get(section, {})
	if not (table_any is Dictionary):
		return {}
	var table := table_any as Dictionary
	var low := k.to_lower()
	for tid in table.keys():
		var e: Variant = table[tid]
		if not (e is Dictionary):
			continue
		var d := e as Dictionary
		if str(tid).to_lower() == low or str(d.get("id", tid)).to_lower() == low:
			return d
		for a in _str_list(d.get("aliases", [])):
			if str(a).to_lower() == low:
				return d
	return {}


static func _faction_entry(faction: String) -> Dictionary:
	return _section_entry("factions", faction)


static func _region_entry(sea_region: String) -> Dictionary:
	return _section_entry("sea_regions", sea_region)


static func _class_entry(ship_class: String) -> Dictionary:
	return _section_entry("ship_classes", ship_class)


## 内置兜底池的一份拷贝
static func _fallback_role(role: String) -> Array:
	var out: Array = []
	for n in FALLBACK_POOLS.get(role, []):
		out.append(str(n))
	return out


## 某表项里的角色池；overlay 不补兜底，缺的池留空
static func _entry_role_pools(entry: Dictionary) -> Dictionary:
	var role_map: Variant = entry.get("roles", {})
	if not (role_map is Dictionary):
		role_map = {}
	var out := {}
	for role in ROLE_ORDER:
		out[role] = _str_list((role_map as Dictionary).get(role, []))
	return out


## 某阵营可用的各角色池；缺角色或整条找不到就逐项用兜底池补
static func _faction_pools(faction: String) -> Dictionary:
	var out := _entry_role_pools(_faction_entry(faction))
	for role in ROLE_ORDER:
		if (out[role] as Array).is_empty():
			out[role] = _fallback_role(role)
	return out


static func _all_names(pools: Dictionary) -> Array:
	var all_names: Array = []
	for role_key in ROLE_ORDER:
		for raw in pools.get(role_key, []):
			var nm := str(raw)
			if nm != "" and not all_names.has(nm):
				all_names.append(nm)
	return all_names


## 把势力 / 海区 / 船级三层池收成一份：海区、船级薄层在前，势力底池随后
static func _name_packs(faction: String, sea_region: String, ship_class: String) -> Dictionary:
	var fp := _faction_pools(faction)
	return {
		"faction": fp,
		"region": _entry_role_pools(_region_entry(sea_region)),
		"class": _entry_role_pools(_class_entry(ship_class)),
		"all": _all_names(fp),
	}


## 同层多池并成一份候选（船级 / 海区 / 势力），去重后按序保留
static func _merge_layers(layers: Array) -> Array:
	var out: Array = []
	for layer in layers:
		if not (layer is Array):
			continue
		for raw in layer:
			var nm := str(raw)
			if nm != "" and not out.has(nm):
				out.append(nm)
	return out


## 从多层池里挑一个还没用过的名字：
##   船级 / 海区 / 势力角色池 → 船级 / 海区 / 势力通用池 → 势力全池 → 兜底池逐层找
static func _pick_from_packs(role: String, packs: Dictionary, used: Dictionary, rng: RandomNumberGenerator) -> String:
	var fp: Dictionary = packs.get("faction", {})
	var rp: Dictionary = packs.get("region", {})
	var cp: Dictionary = packs.get("class", {})
	var all_names: Array = packs.get("all", [])
	var layers: Array = [
		_merge_layers([cp.get(role, []), rp.get(role, []), fp.get(role, [])]),
		_merge_layers([cp.get(ROLE_GENERIC, []), rp.get(ROLE_GENERIC, []), fp.get(ROLE_GENERIC, [])]),
		all_names, _fallback_role(role), _fallback_role(ROLE_GENERIC),
	]
	for layer in layers:
		if not (layer is Array):
			continue
		var fresh: Array = []
		for raw in layer:
			var nm := str(raw)
			if nm != "" and not used.has(nm) and not fresh.has(nm):
				fresh.append(nm)
		if not fresh.is_empty():
			return str(fresh[rng.randi_range(0, fresh.size() - 1)])
	# 全池用尽（或数据池被删空）：在同角色名后加番号，保证仍不重名
	var bases: Array = []
	for layer in [cp.get(role, []), rp.get(role, []), fp.get(role, []), _fallback_role(role)]:
		if not (layer is Array):
			continue
		for raw in layer:
			var b := str(raw)
			if b != "" and not bases.has(b):
				bases.append(b)
	if bases.is_empty():
		bases.append("敌船")
	var base := str(bases[rng.randi_range(0, bases.size() - 1)])
	var k := 2
	while true:
		var cand := "%s%d号" % [base, k]
		if not used.has(cand):
			return cand
		k += 1
	return base


## 旧内部口子：只按势力池挑
static func _pick_name(role: String, pools: Dictionary, all_names: Array, used: Dictionary,
		rng: RandomNumberGenerator) -> String:
	return _pick_from_packs(role, {"faction": pools, "region": {}, "class": {}, "all": all_names}, used, rng)


## 给一场敌舰起名。roles 逐艘给角色（flagship / boarder / harasser），最多取前 MAX_SHIPS 艘。
## rng_seed < 0 走随机种子；>= 0 时同种子同输入结果固定。返回数组内 100% 不重名。
static func generate_fleet_names(faction: String, roles: Array, rng_seed: int = -1) -> Array[String]:
	var out: Array[String] = []
	var n := mini(roles.size(), MAX_SHIPS)
	if n <= 0:
		return out
	var packs := _name_packs(faction, "", "")
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var used := {}
	for i in n:
		var role := _normalize_role(str(roles[i]))
		var picked := _pick_from_packs(role, packs, used, rng)
		out.append(picked)
		used[picked] = true
	return out


## 同一场里取一个船名：已用名记在 encounter_id 名下，重复调用不重名；满 MAX_SHIPS 艘后返回空串。
## role 认 flagship / boarder / harasser（skirmisher 归 harasser）；sea_region、ship_class 可留空。
static func draw_ship_name(role: String, faction: String, sea_region: String = "",
		ship_class: String = "", encounter_id: String = ENCOUNTER_DEFAULT, rng_seed: int = -1) -> String:
	var e := _encounter(encounter_id)
	var used: Dictionary = e.get("used", {})
	if used.size() >= MAX_SHIPS:
		return ""
	var r := normalize_role(role)
	if r == ROLE_GENERIC and role.strip_edges() == "":
		r = ROLE_BOARDER
	var packs := _name_packs(faction, sea_region, ship_class)
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var picked := _pick_from_packs(r, packs, used, rng)
	used[picked] = true
	e["used"] = used
	e["count"] = used.size()
	_encounters[_encounter_key(encounter_id)] = e
	return picked


## 同一场里一次给一队起名：接着这场已用名继续取，总数不超 MAX_SHIPS；ship_classes 按艘给，缺位留空。
static func generate_fleet_names_for_encounter(encounter_id: String, faction: String, roles: Array,
		sea_region: String = "", ship_classes: Array = [], rng_seed: int = -1) -> Array[String]:
	var out: Array[String] = []
	var e := _encounter(encounter_id)
	var used: Dictionary = e.get("used", {})
	var room := maxi(0, MAX_SHIPS - used.size())
	var n := mini(roles.size(), room)
	if n <= 0:
		return out
	var base_packs := _name_packs(faction, sea_region, "")
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	for i in n:
		var sc := str(ship_classes[i]) if i < ship_classes.size() else ""
		var packs := _name_packs(faction, sea_region, sc) if sc != "" else base_packs
		var role := _normalize_role(str(roles[i]))
		if role == ROLE_GENERIC:
			role = ROLE_BOARDER
		var picked := _pick_from_packs(role, packs, used, rng)
		out.append(picked)
		used[picked] = true
	e["used"] = used
	e["count"] = used.size()
	_encounters[_encounter_key(encounter_id)] = e
	return out


## 按船数排角色：首艘旗舰，次艘接舷，第三艘起接舷 / 游击交替；
## 船数压到 0..MAX_SHIPS（<= 0 返回空数组）。
static func assign_roles(ship_count: int) -> Array[String]:
	var out: Array[String] = []
	var n := clampi(ship_count, 0, MAX_SHIPS)
	for i in n:
		out.append(role_for_index(i))
	return out


## 单艘角色：0 旗舰，1 接舷，2 游击，其后接舷 / 游击交替
static func role_for_index(index: int) -> String:
	if index <= 0:
		return ROLE_FLAGSHIP
	if index == 1:
		return ROLE_BOARDER
	if index == 2:
		return ROLE_HARASSER
	return ROLE_BOARDER if index % 2 == 1 else ROLE_HARASSER


## 组合口子：按船数排角色再起名，方便调用方一行拿到整队船名（无状态旧口径）
static func generate_fleet_for_count(faction: String, ship_count: int, rng_seed: int = -1) -> Array[String]:
	return generate_fleet_names(faction, assign_roles(ship_count), rng_seed)


## 组合口子：同一 encounter 按船数排角色再起名
static func generate_encounter_fleet(encounter_id: String, faction: String, ship_count: int,
		sea_region: String = "", ship_classes: Array = [], rng_seed: int = -1) -> Array[String]:
	return generate_fleet_names_for_encounter(encounter_id, faction, assign_roles(ship_count), sea_region, ship_classes, rng_seed)
