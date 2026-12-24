class_name CompanionRoster
extends RefCounted
## 伙伴名册只读索引：懒载 data/companions.json 并缓存。

const DATA_PATH := "res://data/companions.json"
const CAP_MIN := 2
const CAP_MAX := 5

const REASON_OK := ""
const REASON_UNKNOWN := "unknown_companion"
const REASON_ALREADY_ACTIVE := "already_active"
const REASON_CAP_REACHED := "cap_reached"

const FATE_LOCK_FALLBACK := {
	"lin_hua": {"year": 1277, "month": 3, "event_id": "xinghua_falls_1276", "mandatory": true},
	"he_sanhao": {"year": 1279, "month": 2, "event_id": "yashan_tide", "mandatory": false},
	"yan_zhongan": {"year": 1279, "month": 12, "event_id": "yan_zhongan_return_yan", "mandatory": false},
	"tsushima_tajiro_yajiro": {"year": 1274, "month": 10, "event_id": "tsushima_return_1274", "mandatory": true},
	"tsushima_kotaro": {"year": 1279, "month": 12, "event_id": "tsushima_kotaro_home", "mandatory": false},
	"jeong_yusun": {"year": 1274, "month": 6, "event_id": "jeong_levy", "mandatory": false},
	"zeng_yan": {"year": 1283, "month": 12, "event_id": "zeng_yan_champa_1283", "mandatory": false},
	"kata_panduranga_pilot": {"year": 1283, "month": 12, "event_id": "kata_panduranga_return", "mandatory": false},
	"awang_foluoan": {"year": 1281, "month": 12, "event_id": "awang_growth_1281", "mandatory": false},
	"pu_yingjia": {"year": 1268, "month": 12, "event_id": "pu_yingjia_boni", "mandatory": false},
	"zheng_zhen": {"year": 1280, "month": 12, "event_id": "zheng_zhen_leave_1280", "mandatory": false},
	"hasan_baghdadi": {"year": 1278, "month": 12, "event_id": "hasan_summon", "mandatory": false},
}

static var _loaded: bool = false
static var _by_id: Dictionary = {}
static var _all: Array = []
static var _root_fate_locks: Dictionary = {}


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_by_id = {}
	_all = []
	_root_fate_locks = {}
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("CompanionRoster: 无法读取 %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("CompanionRoster: %s 不是合法 JSON 对象" % DATA_PATH)
		return
	var root: Dictionary = parsed
	var raw: Variant = root.get("companions", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for key in (raw as Dictionary).keys():
			var rec: Variant = (raw as Dictionary)[key]
			if typeof(rec) != TYPE_DICTIONARY:
				continue
			var cid: String = str((rec as Dictionary).get("id", key))
			if cid.is_empty():
				continue
			_by_id[cid] = rec
			_all.append(rec)
	elif typeof(raw) == TYPE_ARRAY:
		for rec in raw:
			if typeof(rec) != TYPE_DICTIONARY:
				continue
			var cid: String = str((rec as Dictionary).get("id", ""))
			if cid.is_empty():
				continue
			_by_id[cid] = rec
			_all.append(rec)
	var locks: Variant = root.get("fate_locks", {})
	if typeof(locks) == TYPE_DICTIONARY:
		_root_fate_locks = locks


static func get_all() -> Array:
	_ensure_loaded()
	return _all.duplicate()


static func count() -> int:
	_ensure_loaded()
	return _by_id.size()


static func get_by_id(companion_id: String) -> Dictionary:
	_ensure_loaded()
	var rec: Variant = _by_id.get(companion_id, null)
	return rec if typeof(rec) == TYPE_DICTIONARY else {}


static func get_by_port(port_id: String) -> Array:
	_ensure_loaded()
	var out: Array = []
	for rec in _all:
		var appear: Variant = rec.get("appear", {})
		if typeof(appear) != TYPE_DICTIONARY:
			continue
		var windows: Variant = (appear as Dictionary).get("windows", [])
		if typeof(windows) != TYPE_ARRAY:
			continue
		var matched := false
		for w in windows:
			if typeof(w) != TYPE_DICTIONARY:
				continue
			var ports: Variant = (w as Dictionary).get("ports", [])
			if typeof(ports) == TYPE_ARRAY and port_id in ports:
				matched = true
				break
		if matched:
			out.append(rec)
	return out


static func get_by_chapter(chapter: int) -> Array:
	_ensure_loaded()
	var out: Array = []
	for rec in _all:
		var appear: Variant = rec.get("appear", {})
		if typeof(appear) != TYPE_DICTIONARY:
			continue
		if int((appear as Dictionary).get("chapter_min", -1)) == chapter:
			out.append(rec)
	return out


static func get_p1_companions() -> Array:
	_ensure_loaded()
	var out: Array = []
	for rec in _all:
		if bool(rec.get("p1", false)):
			out.append(rec)
	return out


static func get_fate_lock(companion_id: String) -> Dictionary:
	_ensure_loaded()
	var rec := get_by_id(companion_id)
	if not rec.is_empty():
		for key in ["fate_lock", "fate_locks"]:
			var direct: Variant = rec.get(key, null)
			if typeof(direct) == TYPE_DICTIONARY and not (direct as Dictionary).is_empty():
				return (direct as Dictionary).duplicate(true)
		var fate: Variant = rec.get("fate", null)
		if typeof(fate) == TYPE_DICTIONARY:
			for key in ["lock", "fate_lock"]:
				var nested: Variant = (fate as Dictionary).get(key, null)
				if typeof(nested) == TYPE_DICTIONARY and not (nested as Dictionary).is_empty():
					return (nested as Dictionary).duplicate(true)
	var from_root: Variant = _root_fate_locks.get(companion_id, null)
	if typeof(from_root) == TYPE_DICTIONARY and not (from_root as Dictionary).is_empty():
		return (from_root as Dictionary).duplicate(true)
	var fallback: Variant = FATE_LOCK_FALLBACK.get(companion_id, null)
	if typeof(fallback) == TYPE_DICTIONARY:
		return (fallback as Dictionary).duplicate(true)
	return {}


static func cap_for_title_rank(rank: int) -> int:
	if rank <= 0:
		return CAP_MIN
	if rank == 1:
		return 3
	if rank == 2:
		return 4
	return CAP_MAX


static func can_recruit(active_ids: Array, companion_id: String, title_rank: int) -> Dictionary:
	var cap := cap_for_title_rank(title_rank)
	if get_by_id(companion_id).is_empty():
		return {"ok": false, "reason": REASON_UNKNOWN, "cap": cap}
	if active_ids.has(companion_id):
		return {"ok": false, "reason": REASON_ALREADY_ACTIVE, "cap": cap}
	if active_ids.size() >= cap:
		return {"ok": false, "reason": REASON_CAP_REACHED, "cap": cap}
	return {"ok": true, "reason": REASON_OK, "cap": cap}
