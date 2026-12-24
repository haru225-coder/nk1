class_name Chronicle
extends Node
## 跨档纪事：重读结局画廊、二周目轻继承与变体锁。
## 数据单独落在 user://nk1_chronicle.json，不随单局存档回滚。
## 也允许传入临时路径，便于无头单元测试；所有方法在无场景树时同样可用。

const DEFAULT_PATH := "user://nk1_chronicle.json"
const CHRONICLE_PATH := DEFAULT_PATH
const SCHEMA_VERSION := 1
const CORRUPT_SUFFIX := ".corrupt"
const TMP_SUFFIX := ".tmp"
const BAK_SUFFIX := ".bak"

## 当前仓库能核到的终局标识：data/endings.json 四条、chapters.json 六条、
## Main/GameState 的历史终局七条；south_sea 两处重合，合起来共十六个。
const KNOWN_ENDING_IDS := [
	"south_sea",
	"exam_road",
	"temple_post",
	"ledger_open",
	"yashan_south",
	"pu_register",
	"sea_letter",
	"history_wind",
	"ledger_distance",
	"忠肃",
	"未归",
	"城里",
	"海上宋鬼",
	"泉州蒲氏的船",
	"纲首",
	"岸上的根",
]

## 二周目起始可带的三处变体锁。新档全部锁着，解锁后跨周目保留。
const DEFAULT_VARIANT_LOCKS := {
	"sea_route_variant": false,
	"exam_route_variant": false,
	"temple_route_variant": false,
}

## 当前使用的纪事文件路径；构造时可覆盖。
var path: String = DEFAULT_PATH
## 二周目可继承的代币数。
var carryover_tokens: int = 0
## 已解锁的二周目特权 id；保持登记顺序。
var unlocked_perks: Array = []
## 变体锁状态：键为变体名，值为是否已解锁。
var variant_locks: Dictionary = {}

var _endings: Dictionary = {}


## 可传临时路径：Chronicle.new("/tmp/nk1_chronicle.json")。
func _init(file_path: String = DEFAULT_PATH) -> void:
	path = DEFAULT_PATH if file_path.strip_edges() == "" else file_path
	_reset_data()
	read_from_disk()


## 重读磁盘上的纪事；文件缺失返回 false，坏档备份为 .corrupt 后回退到默认结构。
func read_from_disk() -> bool:
	_reset_data()
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_backup_corrupt("")
		_reset_data()
		_save()
		return false
	var raw := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(raw) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		_backup_corrupt(raw)
		_reset_data()
		_save()
		return false
	_apply_loaded(parser.data)
	return true


## 切换纪事文件并重读；返回 true 表示读到了一份有效旧档。
func use_path(file_path: String) -> bool:
	path = DEFAULT_PATH if file_path.strip_edges() == "" else file_path
	return read_from_disk()


func reload() -> bool:
	return read_from_disk()


func save() -> bool:
	return _save()


func flush() -> bool:
	return _save()


## 记下一次结局达成。重复达成同一结局会累加次数并合并 meta，首次时间不变。
func record_ending(ending_id: String, meta: Dictionary = {}) -> bool:
	var key := ending_id.strip_edges()
	if key == "":
		return false
	var now := int(Time.get_unix_time_from_system())
	var clean_meta := _clean_meta_dict(meta)
	if _endings.has(key) and typeof(_endings[key]) == TYPE_DICTIONARY:
		var rec: Dictionary = (_endings[key] as Dictionary).duplicate(true)
		var old_meta: Variant = rec.get("meta", {})
		var merged: Dictionary = {}
		if typeof(old_meta) == TYPE_DICTIONARY:
			merged = (old_meta as Dictionary).duplicate(true)
		for k in clean_meta.keys():
			merged[k] = clean_meta[k]
		rec["meta"] = merged
		rec["last_at"] = now
		rec["count"] = maxi(1, _as_int(rec.get("count", 1), 1)) + 1
		if not rec.has("first_at"):
			rec["first_at"] = now
		if not rec.has("unlocked_at"):
			rec["unlocked_at"] = rec["first_at"]
		_endings[key] = rec
	else:
		_endings[key] = {
			"id": key,
			"meta": clean_meta,
			"unlocked_at": now,
			"first_at": now,
			"last_at": now,
			"count": 1,
		}
	_save()
	return true


func has_ending(ending_id: String) -> bool:
	return _endings.has(ending_id.strip_edges())


func is_ending_unlocked(ending_id: String) -> bool:
	return has_ending(ending_id)


## 已解锁结局 id，按首次记入的先后排列；返回副本，改它不影响内部状态。
func get_unlocked_endings() -> Array:
	var out: Array = []
	for key in _endings.keys():
		if typeof(_endings[key]) == TYPE_DICTIONARY:
			out.append(str(key))
	return out


## 未解锁返回空字典。
func get_ending_record(ending_id: String) -> Dictionary:
	var key := ending_id.strip_edges()
	if not _endings.has(key) or typeof(_endings[key]) != TYPE_DICTIONARY:
		return {}
	return (_endings[key] as Dictionary).duplicate(true)


func unlocked_count() -> int:
	return get_unlocked_endings().size()


func get_known_ending_ids() -> Array:
	return KNOWN_ENDING_IDS.duplicate()


func add_carryover_tokens(amount: int = 1) -> int:
	if amount <= 0:
		return carryover_tokens
	carryover_tokens += amount
	_save()
	return carryover_tokens


func get_carryover_tokens() -> int:
	return carryover_tokens


func set_carryover_tokens(amount: int) -> int:
	carryover_tokens = maxi(0, amount)
	_save()
	return carryover_tokens


func spend_carryover_tokens(amount: int = 1) -> bool:
	if amount < 0 or carryover_tokens < amount:
		return false
	if amount == 0:
		return true
	carryover_tokens -= amount
	_save()
	return true


## 解锁二周目特权；空 id 不接受，重复解锁不重复入表。
func unlock_perk(perk_id: String) -> bool:
	var key := perk_id.strip_edges()
	if key == "":
		return false
	if not (key in unlocked_perks):
		unlocked_perks.append(key)
		_save()
	return true


func is_perk_unlocked(perk_id: String) -> bool:
	return perk_id.strip_edges() in unlocked_perks


func has_perk(perk_id: String) -> bool:
	return is_perk_unlocked(perk_id)


func get_unlocked_perks() -> Array:
	return unlocked_perks.duplicate()


func unlocked_perk_count() -> int:
	return unlocked_perks.size()


## 解锁一处变体；未知的具名变体也可登记，现有三处默认键始终保留。
func unlock_variant(variant_id: String) -> bool:
	var key := variant_id.strip_edges()
	if key == "":
		return false
	var was_unlocked := bool(variant_locks.get(key, false))
	variant_locks[key] = true
	if not was_unlocked:
		_save()
	return true


## 仅用于回退或测试：把已有变体锁回 false，键仍保留。
func lock_variant(variant_id: String) -> bool:
	var key := variant_id.strip_edges()
	if key == "" or not variant_locks.has(key):
		return false
	if bool(variant_locks.get(key, false)):
		variant_locks[key] = false
		_save()
	return true


func is_variant_unlocked(variant_id: String) -> bool:
	return bool(variant_locks.get(variant_id.strip_edges(), false))


func get_variant_locks() -> Dictionary:
	return variant_locks.duplicate(true)


func _save() -> bool:
	var data := {
		"version": SCHEMA_VERSION,
		"endings": _endings.duplicate(true),
		"carryover_tokens": carryover_tokens,
		"unlocked_perks": unlocked_perks.duplicate(),
		"variant_locks": variant_locks.duplicate(true),
	}
	return _write_atomic(JSON.stringify(data, "\t", false))


## 先写 .tmp 并读回逐字核对，再用 rename_absolute 落位；改名失败时先备份旧档重试，
## 仍不行才退回原地覆写。任何一步都不把半截 JSON 留在正式路径上。
func _write_atomic(text: String) -> bool:
	var dir := path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var tmp := path + TMP_SUFFIX
	if not _write_verified(tmp, text):
		return false
	if DirAccess.rename_absolute(tmp, path) == OK:
		return true

	var bak := path + BAK_SUFFIX
	if FileAccess.file_exists(bak):
		DirAccess.remove_absolute(bak)
	if FileAccess.file_exists(path) and DirAccess.rename_absolute(path, bak) == OK:
		if DirAccess.rename_absolute(tmp, path) == OK:
			DirAccess.remove_absolute(bak)
			return true
		DirAccess.rename_absolute(bak, path)

	if _write_verified(path, text):
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		return true
	if FileAccess.file_exists(tmp):
		DirAccess.remove_absolute(tmp)
	return false


func _write_verified(target: String, text: String) -> bool:
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		return false
	var stored := f.store_string(text)
	f.close()
	var back := FileAccess.open(target, FileAccess.READ)
	var same := back != null and back.get_as_text() == text
	if back != null:
		back.close()
	if stored and same:
		return true
	DirAccess.remove_absolute(target)
	return false


## 坏档原文另存 <路径>.corrupt，随后由调用方重置内存并写回干净默认结构。
func _backup_corrupt(raw: String) -> void:
	var backup := path + CORRUPT_SUFFIX
	var f := FileAccess.open(backup, FileAccess.WRITE)
	if f != null:
		f.store_string(raw)
		f.close()
		return
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, backup)


func _reset_data() -> void:
	_endings = {}
	carryover_tokens = 0
	unlocked_perks = []
	variant_locks = DEFAULT_VARIANT_LOCKS.duplicate(true)


func _apply_loaded(data: Dictionary) -> void:
	_endings = _normalize_endings(data.get("endings", {}))

	var ng: Dictionary = {}
	var ng_raw: Variant = data.get("ng_plus", {})
	if typeof(ng_raw) == TYPE_DICTIONARY:
		ng = ng_raw as Dictionary
	var tokens_raw: Variant = data.get("carryover_tokens", ng.get("carryover_tokens", 0))
	carryover_tokens = maxi(0, _as_int(tokens_raw, 0))
	var perks_raw: Variant = data.get("unlocked_perks", ng.get("unlocked_perks", []))
	unlocked_perks = _normalize_perks(perks_raw)
	var locks_raw: Variant = data.get("variant_locks", ng.get("variant_locks", {}))
	variant_locks = _normalize_variant_locks(locks_raw)


func _normalize_endings(raw: Variant) -> Dictionary:
	var out: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	var now := int(Time.get_unix_time_from_system())
	var src: Dictionary = raw as Dictionary
	for key in src.keys():
		var ending_id := str(key).strip_edges()
		if ending_id == "":
			continue
		var value: Variant = src[key]
		if typeof(value) == TYPE_BOOL:
			if not bool(value):
				continue
			out[ending_id] = {
				"id": ending_id,
				"meta": {},
				"unlocked_at": now,
				"first_at": now,
				"last_at": now,
				"count": 1,
			}
			continue
		if typeof(value) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = value as Dictionary
		var meta_raw: Variant = rec.get("meta", {})
		var meta: Dictionary = {}
		if typeof(meta_raw) == TYPE_DICTIONARY:
			meta = _clean_meta_dict(meta_raw)
		elif not rec.has("first_at") and not rec.has("unlocked_at") and not rec.has("count"):
			# 兼容直接把 meta 当作记录值写入的旧草稿。
			meta = _clean_meta_dict(rec)
		var first := _as_int(rec.get("first_at", rec.get("unlocked_at", now)), now)
		if first <= 0:
			first = now
		var last := _as_int(rec.get("last_at", first), first)
		if last < first:
			last = first
		out[ending_id] = {
			"id": ending_id,
			"meta": meta,
			"unlocked_at": first,
			"first_at": first,
			"last_at": last,
			"count": maxi(1, _as_int(rec.get("count", 1), 1)),
		}
	return out


func _normalize_perks(raw: Variant) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in (raw as Array):
		var perk_id := str(item).strip_edges()
		if perk_id != "" and not (perk_id in out):
			out.append(perk_id)
	return out


func _normalize_variant_locks(raw: Variant) -> Dictionary:
	var out: Dictionary = DEFAULT_VARIANT_LOCKS.duplicate(true)
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for key in (raw as Dictionary).keys():
		var name := str(key).strip_edges()
		if name == "":
			continue
		out[name] = bool((raw as Dictionary)[key])
	return out


func _clean_meta_dict(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var cleaned: Variant = _clean_meta(value)
	return cleaned if typeof(cleaned) == TYPE_DICTIONARY else {}


## 只保留 JSON 能稳定往返的值；对象、向量等杂项转成字符串，避免整份纪事写失败。
func _clean_meta(value: Variant) -> Variant:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return value
		TYPE_STRING_NAME:
			return str(value)
		TYPE_DICTIONARY:
			var out_dict: Dictionary = {}
			var src: Dictionary = value as Dictionary
			for key in src.keys():
				out_dict[str(key)] = _clean_meta(src[key])
			return out_dict
		TYPE_ARRAY:
			var out_list: Array = []
			for item in (value as Array):
				out_list.append(_clean_meta(item))
			return out_list
		_:
			return str(value)


func _as_int(value: Variant, fallback: int = 0) -> int:
	match typeof(value):
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return int(value)
		TYPE_STRING:
			var text := str(value)
			return int(text) if text.is_valid_int() else fallback
		_:
			return fallback
