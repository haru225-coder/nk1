class_name SaveMigrationV5
extends RefCounted
## 伙伴双层 v4 → v5 存档迁移（纯数据变换，不引用 autoload）。
## 所有函数只改传入数据的深拷贝，v4 原字段原样保留。
##
## companions_v5 分区：
##   active_ids        在船伙伴 id 列表（去重、保序）
##   assigned_posts     Crew 六职事位 → 兼任伙伴 id，空缺为 ""
##   bond_flags         伙伴 id → 情义值（0 初识 / 1 同舟 / 2 托付 / -1 离心）
##   unpaid_months      连续欠饷月数（2 月告警，3 月离队）
##   exempt_skip_years  跳年职事流失豁免，固定 true
##   fate_locks         伙伴 id → 史实命运锁记录（{year, month, event_id, mandatory}）

const SAVE_VERSION_V5 := 5
const SAVE_SCHEMA_V5 := 5
const COMPANIONS_KEY := "companions_v5"

## 与 data/crew.json 的 roles 顺序一致。
const CREW_ROLES := ["huozhang", "duogong", "zongguan", "zashi", "tongshi", "yiren"]

const COMPANION_CAP_MIN := 2
const COMPANION_CAP_MAX := 5


## 随船名额按职衔放开：白身 2 → 纲首 3 → 赐绯/提举 4 → 最高 5。
## rank 为职衔档序：0 白身、1 纲首、2 赐绯/提举、3 及以上最高；越界夹到两端。
static func companion_cap_for_title_rank(rank: int) -> int:
	if rank <= 0:
		return COMPANION_CAP_MIN
	if rank == 1:
		return 3
	if rank == 2:
		return 4
	return COMPANION_CAP_MAX


## v4 → v5：升级 version/save_schema 到 5，补齐 companions_v5。
## 对已经是 v5 的存档再次调用结果不变；重复调用不会叠加或重置已有内容。
static func migrate_v4_to_v5(save_data: Dictionary) -> Dictionary:
	var out: Dictionary = save_data.duplicate(true)
	out["version"] = SAVE_VERSION_V5
	out["save_schema"] = SAVE_SCHEMA_V5
	out[COMPANIONS_KEY] = _normalise_companions_v5(out.get(COMPANIONS_KEY, null))
	return out


static func _normalise_companions_v5(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) == TYPE_DICTIONARY:
		out = (raw as Dictionary).duplicate(true)
	out["active_ids"] = _clean_active_ids(out.get("active_ids", []))
	out["assigned_posts"] = _clean_assigned_posts(out.get("assigned_posts", {}))
	out["bond_flags"] = _clean_bond_flags(out.get("bond_flags", {}))
	out["unpaid_months"] = _clean_unpaid_months(out.get("unpaid_months", 0))
	out["exempt_skip_years"] = true
	out["fate_locks"] = _clean_fate_locks(out.get("fate_locks", {}))
	return out


static func _clean_active_ids(raw: Variant) -> Array:
	var ids: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return ids
	for item in raw:
		if typeof(item) != TYPE_STRING:
			continue
		var id: String = item
		if id.is_empty() or ids.has(id):
			continue
		ids.append(id)
	return ids


static func _clean_assigned_posts(raw: Variant) -> Dictionary:
	var posts: Dictionary = {}
	for role in CREW_ROLES:
		posts[role] = ""
	if typeof(raw) != TYPE_DICTIONARY:
		return posts
	var src: Dictionary = raw
	for role in CREW_ROLES:
		var value: Variant = src.get(role, "")
		if typeof(value) == TYPE_STRING:
			var text: String = value
			if not text.is_empty():
				posts[role] = text
	return posts


static func _clean_bond_flags(raw: Variant) -> Dictionary:
	var flags: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return flags
	var src: Dictionary = raw
	for key in src.keys():
		if typeof(key) != TYPE_STRING:
			continue
		var id: String = key
		if id.is_empty():
			continue
		var value: Variant = src[key]
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			flags[id] = int(value)
	return flags


static func _clean_unpaid_months(raw: Variant) -> int:
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return maxi(0, int(raw))
	return 0


static func _clean_fate_locks(raw: Variant) -> Dictionary:
	var locks: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return locks
	var src: Dictionary = raw
	for key in src.keys():
		if typeof(key) != TYPE_STRING:
			continue
		var id: String = key
		if id.is_empty():
			continue
		var value: Variant = src[key]
		if typeof(value) == TYPE_DICTIONARY:
			locks[id] = (value as Dictionary).duplicate(true)
	return locks
