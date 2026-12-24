class_name EnemyNaming
extends RefCounted
## 敌舰命名池（lane w1-enemy-naming）：按阵营与角色（旗舰 / 接舷 / 游击）给一场海战里的敌船起名。
## 读 data/enemy_fleets.json；读不到或阵营不认识时退回本文件内置的兜底池，不会因为缺文件崩。
## 同一次返回的数组内保证不重名：逐艘跨角色池、通用池、兜底池查找未用过的名字，全用尽再缀番号。
## 纯静态、不建节点、不读 autoload，探针可直接调。

const DATA_PATH := "res://data/enemy_fleets.json"
## 同屏敌船上限，与 V0928-8 / 崖山 SCREEN_CAP 的 8 船口径一致
const MAX_SHIPS := 8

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


## 角色名归一：认英文标准名、缩写与中文叫法，不认识的按接舷算
static func _normalize_role(raw: String) -> String:
	var k := raw.strip_edges().to_lower()
	match k:
		"flagship", "flag", "commander", "captain", "旗舰":
			return ROLE_FLAGSHIP
		"harasser", "harass", "skirmish", "raider", "游击", "游奕":
			return ROLE_HARASSER
		"boarder", "board", "grapple", "接舷", "跳帮":
			return ROLE_BOARDER
		_:
			return ROLE_BOARDER


## 按 id 或别名找阵营条目；找不到返回空字典
static func _faction_entry(faction: String) -> Dictionary:
	var key := faction.strip_edges()
	if key == "":
		return {}
	var factions: Variant = _data().get("factions", {})
	if not (factions is Dictionary):
		return {}
	var fs := factions as Dictionary
	var low := key.to_lower()
	if fs.has(key) and fs[key] is Dictionary:
		return fs[key] as Dictionary
	if fs.has(low) and fs[low] is Dictionary:
		return fs[low] as Dictionary
	for fid in fs.keys():
		var e: Variant = fs[fid]
		if not (e is Dictionary):
			continue
		var d := e as Dictionary
		if str(d.get("id", fid)).to_lower() == low:
			return d
		for a in _str_list(d.get("aliases", [])):
			if str(a).to_lower() == low:
				return d
	return {}


## 内置兜底池的一份拷贝
static func _fallback_role(role: String) -> Array:
	var out: Array = []
	for n in FALLBACK_POOLS.get(role, []):
		out.append(str(n))
	return out


## 某阵营可用的各角色池；缺角色或整条找不到就逐项用兜底池补
static func _faction_pools(faction: String) -> Dictionary:
	var entry := _faction_entry(faction)
	var role_map: Variant = entry.get("roles", {})
	if not (role_map is Dictionary):
		role_map = {}
	var out := {}
	for role in ROLE_ORDER:
		var arr := _str_list((role_map as Dictionary).get(role, []))
		if arr.is_empty():
			arr = _fallback_role(role)
		out[role] = arr
	return out


## 从池里挑一个还没用过的名字；角色池 → 通用池 → 本阵营全池 → 兜底池逐层找
static func _pick_name(role: String, pools: Dictionary, all_names: Array, used: Dictionary,
		rng: RandomNumberGenerator) -> String:
	var layers: Array = [
		pools.get(role, []),
		pools.get(ROLE_GENERIC, []),
		all_names,
		_fallback_role(role),
		_fallback_role(ROLE_GENERIC),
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
	for raw in pools.get(role, []):
		bases.append(str(raw))
	for raw in _fallback_role(role):
		bases.append(str(raw))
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


## 给一场敌舰起名。roles 逐艘给角色（flagship / boarder / harasser），最多取前 MAX_SHIPS 艘。
## rng_seed < 0 走随机种子；>= 0 时同种子同输入结果固定。返回数组内 100% 不重名。
static func generate_fleet_names(faction: String, roles: Array, rng_seed: int = -1) -> Array[String]:
	var out: Array[String] = []
	var n := mini(roles.size(), MAX_SHIPS)
	if n <= 0:
		return out
	var pools := _faction_pools(faction)
	var all_names: Array = []
	for role_key in ROLE_ORDER:
		for raw in pools.get(role_key, []):
			var nm := str(raw)
			if nm != "" and not all_names.has(nm):
				all_names.append(nm)
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var used := {}
	for i in n:
		var role := _normalize_role(str(roles[i]))
		var picked := _pick_name(role, pools, all_names, used, rng)
		out.append(picked)
		used[picked] = true
	return out


## 按船数排角色：首艘旗舰，次艘接舷，第三艘起接舷 / 游击交替；
## 船数压到 0..MAX_SHIPS（<= 0 返回空数组）。
static func assign_roles(ship_count: int) -> Array[String]:
	var out: Array[String] = []
	var n := clampi(ship_count, 0, MAX_SHIPS)
	if n <= 0:
		return out
	out.append(ROLE_FLAGSHIP)
	for i in range(1, n):
		if i == 1:
			out.append(ROLE_BOARDER)
		elif i == 2:
			out.append(ROLE_HARASSER)
		elif i % 2 == 1:
			out.append(ROLE_BOARDER)
		else:
			out.append(ROLE_HARASSER)
	return out


## 组合口子：按船数排角色再起名，方便调用方一行拿到整队船名
static func generate_fleet_for_count(faction: String, ship_count: int, rng_seed: int = -1) -> Array[String]:
	return generate_fleet_names(faction, assign_roles(ship_count), rng_seed)
