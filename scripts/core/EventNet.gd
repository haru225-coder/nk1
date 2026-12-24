class_name EventNet
extends RefCounted
## 动态事件网调度器：读 data/event_net.json，每次抵港最多出一条事件。
##
## 状态只放在本实例里，由调用方经 to_dict()/from_dict() 写进存档 event_net 分区。
## 本模块不碰 autoload，也不结算奖励；pick_event 返回的事件里 choices.effects
## 交给接入方按 meta.effect_keys 分派到 GameState/Economy/Districts/Companions。
##
## state 可带字段（缺省按空处理）：
##   chapter：章序；flags：旗标字典或旗标名数组；port：当前港 id；
##   port_tags：额外港标签数组，与 meta.port_tags[port] 合并；事件未列具体港时按标签匹配
##   year/month/monsoon：可选，用来校验 year_range 与 monsoon；
##   money/fame/debt/pu_attention/has_customs_permit/identity/cargo/companions：
##   可选，用来校验事件 require_state；
##   roll：0..1 固定落点；rng_seed：固定随机种子；两者都不给时按港、回合、章序与触发记录定种。

const PATH := "res://data/event_net.json"
const VERSION := 1
const DEFAULT_PRIORITY := 1
const MONSOON_OF_MONTH := {
	"ne": [10, 11, 12, 1, 2],
	"sw": [5, 6, 7, 8],
	"calm": [3, 4, 9],
}

var events: Array = []
var meta: Dictionary = {}
var cooldowns: Dictionary = {}
var triggered: Array = []
var mutex_used: Dictionary = {}
var port_arrival_triggered: int = 0
var current_turn: int = 0


func _init(path: String = PATH) -> void:
	load_from(path)


func load_from(path: String = PATH) -> bool:
	events.clear()
	meta = {}
	if not FileAccess.file_exists(path):
		push_warning("事件网文件不存在：%s" % path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("事件网文件不是合法对象：%s" % path)
		return false
	var root: Dictionary = parsed
	var raw_meta = root.get("meta", {})
	if typeof(raw_meta) == TYPE_DICTIONARY:
		var meta_dict: Dictionary = raw_meta
		meta = meta_dict
	var raw_events = root.get("events", [])
	if typeof(raw_events) != TYPE_ARRAY:
		push_warning("事件网缺 events 数组：%s" % path)
		return false
	for row in raw_events:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = row
		if str(ev.get("id", "")) == "":
			continue
		events.append(ev.duplicate(true))
	return not events.is_empty()


func event_def(event_id: String) -> Dictionary:
	var ev := _event_by_id(event_id)
	if ev.is_empty():
		return {}
	return ev.duplicate(true)


func has_triggered(event_id: String) -> bool:
	return triggered.has(event_id)


## 每次抵港先调一次，重新给本次靠港一个事件名额。
func begin_port_arrival() -> void:
	port_arrival_triggered = 0


func can_trigger(ev: Dictionary, state: Dictionary) -> bool:
	return _eligible(ev, state, _state_turn(state), _flag_set(state.get("flags", {})))


## 选一条当前可出的事件；同一抵达最多出一次，选不中返回空字典。
func pick_event(state: Dictionary) -> Dictionary:
	if port_arrival_triggered >= 1:
		return {}
	var turn := _state_turn(state)
	var flags := _flag_set(state.get("flags", {}))
	var best_priority: int = -2147483648
	var pool: Array = []
	for row in events:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = row
		if not _eligible(ev, state, turn, flags):
			continue
		var pr: int = int(ev.get("priority", DEFAULT_PRIORITY))
		if pr > best_priority:
			best_priority = pr
			pool.clear()
			pool.append(ev)
		elif pr == best_priority:
			pool.append(ev)
	if pool.is_empty():
		return {}
	var chosen: Dictionary = _weighted_pick(pool, state, turn)
	if chosen.is_empty():
		return {}
	port_arrival_triggered += 1
	return chosen.duplicate(true)


## 出过事件后记账：触发列表、冷却、互斥组。未知事件返回 false。
func mark_triggered(event_id: String, turn: int = -1) -> bool:
	var ev := _event_by_id(event_id)
	if ev.is_empty():
		return false
	if bool(ev.get("once", false)) and triggered.has(event_id):
		return false
	var t: int = turn if turn >= 0 else current_turn
	if t > current_turn:
		current_turn = t
	triggered.append(event_id)
	var cd: int = int(ev.get("cooldown_turns", ev.get("cooldown_days", 0)))
	if cd > 0:
		cooldowns[event_id] = t + cd
	else:
		cooldowns.erase(event_id)
	var group: String = str(ev.get("mutex_group", ""))
	if group != "":
		mutex_used[group] = event_id
	return true


## 推进回合并清掉已到期的冷却，返回清掉的条数。
func tick_turn(turn: int) -> int:
	if turn > current_turn:
		current_turn = turn
	var expired := 0
	for event_id in cooldowns.keys():
		if int(cooldowns[event_id]) <= current_turn:
			cooldowns.erase(event_id)
			expired += 1
	return expired


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"current_turn": current_turn,
		"cooldowns": cooldowns.duplicate(true),
		"triggered": triggered.duplicate(),
		"mutex_used": mutex_used.duplicate(true),
	}


func from_dict(data) -> void:
	cooldowns = {}
	triggered = []
	mutex_used = {}
	current_turn = 0
	port_arrival_triggered = 0
	if typeof(data) != TYPE_DICTIONARY:
		return
	var d: Dictionary = data
	current_turn = int(d.get("current_turn", 0))
	var raw_cd = d.get("cooldowns", {})
	if typeof(raw_cd) == TYPE_DICTIONARY:
		var cd_map: Dictionary = raw_cd
		for k in cd_map.keys():
			var v = cd_map[k]
			if typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				cooldowns[str(k)] = int(v)
	var raw_tr = d.get("triggered", [])
	if typeof(raw_tr) == TYPE_ARRAY:
		for x in raw_tr:
			if typeof(x) in [TYPE_STRING, TYPE_STRING_NAME]:
				var event_id := str(x)
				if event_id != "":
					triggered.append(event_id)
	elif typeof(raw_tr) == TYPE_DICTIONARY:
		var tr_map: Dictionary = raw_tr
		for k in tr_map.keys():
			var count := 1
			if typeof(tr_map[k]) in [TYPE_INT, TYPE_FLOAT]:
				count = maxi(0, int(tr_map[k]))
			elif typeof(tr_map[k]) == TYPE_BOOL and not bool(tr_map[k]):
				count = 0
			for _i in range(count):
				triggered.append(str(k))
	var raw_mx = d.get("mutex_used", {})
	if typeof(raw_mx) == TYPE_DICTIONARY:
		var mx_map: Dictionary = raw_mx
		for k in mx_map.keys():
			var v = mx_map[k]
			if typeof(v) in [TYPE_STRING, TYPE_STRING_NAME]:
				mutex_used[str(k)] = str(v)
			elif typeof(v) == TYPE_BOOL and bool(v):
				mutex_used[str(k)] = ""
	elif typeof(raw_mx) == TYPE_ARRAY:
		for g in raw_mx:
			var group := str(g)
			if group != "":
				mutex_used[group] = ""


func _event_by_id(event_id: String) -> Dictionary:
	for row in events:
		if typeof(row) == TYPE_DICTIONARY:
			var row_ev: Dictionary = row
			if str(row_ev.get("id", "")) == event_id:
				return row_ev
	return {}


func _eligible(ev: Dictionary, state: Dictionary, turn: int, flags: Dictionary) -> bool:
	var event_id := str(ev.get("id", ""))
	if event_id == "":
		return false
	var chapter := int(state.get("chapter", 0))
	var min_ch := int(ev.get("min_chapter", 0))
	var max_ch := int(ev.get("max_chapter", 0))
	if min_ch > 0 and chapter < min_ch:
		return false
	if max_ch > 0 and chapter > max_ch:
		return false
	for f in _as_array(ev.get("required_flags", [])):
		if not flags.has(str(f)):
			return false
	for f in _as_array(ev.get("excluded_flags", [])):
		if flags.has(str(f)):
			return false
	if bool(ev.get("once", false)) and triggered.has(event_id):
		return false
	if cooldowns.has(event_id) and turn < int(cooldowns[event_id]):
		return false
	var group := str(ev.get("mutex_group", ""))
	if group != "" and mutex_used.has(group):
		return false
	if not _port_matches(ev, state):
		return false
	if not _year_matches(ev, state):
		return false
	if not _monsoon_matches(ev, state):
		return false
	if not _require_met(ev.get("require_state", {}), state):
		return false
	return true


## 港匹配：ports 非空时按具体港；ports 为空时按 port_tags 与港口标签取交集。
func _port_matches(ev: Dictionary, state: Dictionary) -> bool:
	var ports := _as_array(ev.get("ports", []))
	var tags := _as_array(ev.get("port_tags", []))
	if not ports.is_empty():
		var cur_port := str(state.get("port", ""))
		return cur_port != "" and ports.has(cur_port)
	if tags.is_empty():
		return true
	var port_id := str(state.get("port", ""))
	var have := {}
	for t in _meta_port_tags(port_id):
		have[str(t)] = true
	var extra = state.get("port_tags", [])
	if typeof(extra) == TYPE_ARRAY:
		for t in extra:
			have[str(t)] = true
	for t in tags:
		if have.has(str(t)):
			return true
	return false


func _year_matches(ev: Dictionary, state: Dictionary) -> bool:
	if not state.has("year"):
		return true
	var raw = state.get("year")
	if raw == null or str(raw) == "":
		return true
	var year := int(raw)
	var raw_range = ev.get("year_range", [])
	if typeof(raw_range) == TYPE_ARRAY and raw_range.size() >= 2:
		var y0 := int(raw_range[0])
		var y1 := int(raw_range[1])
		if y0 > 0 and year < y0:
			return false
		if y1 > 0 and year > y1:
			return false
	return true


func _monsoon_matches(ev: Dictionary, state: Dictionary) -> bool:
	var allowed := _as_array(ev.get("monsoon", []))
	if allowed.is_empty():
		return true
	var mon := _monsoon_of_state(state)
	if mon == "":
		return true
	return allowed.has(mon)


func _monsoon_of_state(state: Dictionary) -> String:
	var explicit := str(state.get("monsoon", ""))
	if MONSOON_OF_MONTH.has(explicit):
		return explicit
	if not state.has("month"):
		return ""
	var month := int(state.get("month", 0))
	for key in MONSOON_OF_MONTH.keys():
		var months = MONSOON_OF_MONTH[key]
		if months.has(month):
			return str(key)
	return ""


func _require_met(raw_req, state: Dictionary) -> bool:
	if typeof(raw_req) != TYPE_DICTIONARY:
		return true
	var req: Dictionary = raw_req
	if req.is_empty():
		return true
	var money := int(state.get("money", 0))
	if req.has("money_min") and money < int(req["money_min"]):
		return false
	if req.has("money_max") and money > int(req["money_max"]):
		return false
	var fame := int(state.get("fame", 0))
	if req.has("fame_min") and fame < int(req["fame_min"]):
		return false
	var debt := int(state.get("debt", 0))
	if req.has("debt_min") and debt < int(req["debt_min"]):
		return false
	if req.has("pu_attention_min") and int(state.get("pu_attention", 0)) < int(req["pu_attention_min"]):
		return false
	if req.has("has_customs_permit"):
		if bool(state.get("has_customs_permit", false)) != bool(req["has_customs_permit"]):
			return false
	if req.has("identity_in"):
		var ids := _as_array(req["identity_in"])
		if not ids.has(str(state.get("identity", ""))):
			return false
	if req.has("cargo_any"):
		var cargo := _item_ids(state.get("cargo", []))
		var cargo_ok := false
		for g in _as_array(req["cargo_any"]):
			if cargo.has(str(g)):
				cargo_ok = true
				break
		if not cargo_ok:
			return false
	if req.has("companions_any"):
		var crew := _item_ids(state.get("companions", []))
		var crew_any_ok := false
		for c in _as_array(req["companions_any"]):
			if crew.has(str(c)):
				crew_any_ok = true
				break
		if not crew_any_ok:
			return false
	if req.has("companions_all"):
		var crew_all := _item_ids(state.get("companions", []))
		for c in _as_array(req["companions_all"]):
			if not crew_all.has(str(c)):
				return false
	return true


func _weighted_pick(pool: Array, state: Dictionary, turn: int) -> Dictionary:
	var total := 0.0
	for row in pool:
		var ev: Dictionary = row
		total += maxf(0.001, float(ev.get("weight", 1)))
	if total <= 0.0:
		return {}
	var roll := 0.0
	if state.has("roll") and (typeof(state.get("roll")) in [TYPE_INT, TYPE_FLOAT]):
		roll = clampf(float(state.get("roll")), 0.0, 1.0) * total
	else:
		roll = _rng_roll(state, turn) * total
	var acc := 0.0
	for row in pool:
		var ev: Dictionary = row
		acc += maxf(0.001, float(ev.get("weight", 1)))
		if roll <= acc:
			return ev
	var last_ev: Dictionary = pool[pool.size() - 1]
	return last_ev


func _rng_roll(state: Dictionary, turn: int) -> float:
	var rng := RandomNumberGenerator.new()
	if state.has("rng_seed"):
		rng.seed = int(state.get("rng_seed", 0))
	else:
		var seed_text := "%s|%d|%d|%d|%d" % [
			str(state.get("port", "")), turn,
			int(state.get("chapter", 0)), triggered.size(), port_arrival_triggered,
		]
		rng.seed = absi(seed_text.hash())
	return rng.randf()


func _state_turn(state: Dictionary) -> int:
	var raw = state.get("turn", current_turn)
	if typeof(raw) in [TYPE_INT, TYPE_FLOAT]:
		return int(raw)
	return current_turn


func _meta_port_tags(port_id: String) -> Array:
	if port_id == "":
		return []
	var raw_map = meta.get("port_tags", {})
	if typeof(raw_map) != TYPE_DICTIONARY:
		return []
	var port_map: Dictionary = raw_map
	var raw_tags = port_map.get(port_id, [])
	if typeof(raw_tags) == TYPE_ARRAY:
		var tag_list: Array = raw_tags
		return tag_list
	return []


func _flag_set(raw) -> Dictionary:
	var out := {}
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		for k in d.keys():
			var v = d[k]
			var on := false
			match typeof(v):
				TYPE_BOOL:
					on = bool(v)
				TYPE_INT, TYPE_FLOAT:
					on = float(v) != 0.0
				TYPE_STRING, TYPE_STRING_NAME:
					var flag_text := str(v)
					on = flag_text != "" and flag_text != "false" and flag_text != "0"
				_:
					on = false
			if on:
				out[str(k)] = true
	elif typeof(raw) == TYPE_ARRAY:
		for x in raw:
			if x == null:
				continue
			var flag_name := str(x)
			if flag_name != "":
				out[flag_name] = true
	return out


func _item_ids(raw) -> Dictionary:
	var out := {}
	if typeof(raw) == TYPE_ARRAY:
		for x in raw:
			if typeof(x) == TYPE_DICTIONARY:
				var item_row: Dictionary = x
				var item_id := str(item_row.get("id", item_row.get("good_id", item_row.get("good", ""))))
				if item_id == "":
					continue
				if item_row.has("qty"):
					if int(item_row["qty"]) > 0:
						out[item_id] = true
				elif item_row.has("count"):
					if int(item_row["count"]) > 0:
						out[item_id] = true
				else:
					out[item_id] = true
			elif x != null:
				var item_text := str(x)
				if item_text != "":
					out[item_text] = true
	elif typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		for k in d.keys():
			var v = d[k]
			var has_item := true
			if typeof(v) == TYPE_DICTIONARY:
				var item_value: Dictionary = v
				if item_value.has("qty"):
					has_item = int(item_value["qty"]) > 0
				elif item_value.has("count"):
					has_item = int(item_value["count"]) > 0
			elif typeof(v) == TYPE_BOOL:
				has_item = bool(v)
			elif typeof(v) in [TYPE_INT, TYPE_FLOAT]:
				has_item = float(v) > 0.0
			if has_item:
				out[str(k)] = true
	return out


func _as_array(raw) -> Array:
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw
		return arr
	if typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		var out: Array = []
		for x in raw:
			out.append(str(x))
		return out
	return []
