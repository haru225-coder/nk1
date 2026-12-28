class_name EventNet
extends RefCounted
## 动态事件网调度器：读 data/event_net.json，每次抵港最多出一条事件。
##
## 状态默认放在本实例里，可经 to_dict()/from_dict() 或 GameState.flags 的
## nk1_evnet_ 保留前缀读写；pick_event 返回的事件里 choices.effects 可用
## settle_effects() 按 meta.effect_keys 结算到 GameState/Economy/伙伴，接入方也可自行分派。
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
## 调度状态另存进 GameState.flags 的保留前缀里（只写 true 布尔旗标，经 SaveLoad 旗标归一览原样过档）。
const PERSIST_PREFIX := "nk1_evnet_"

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
	if ev.is_empty():
		return false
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


# ── 持久化：调度状态编进 GameState.flags 的保留前缀 ───────────────────────
# SaveLoad 只认布尔旗标、没有 event_net 分区，故用 nk1_evnet_ 前缀旗标逐条记
# 版本 / 回合 / 已触发（按下标保序）/ 冷却到期 / 互斥组。读写只动本前缀，
# 其余旗标（剧情、结局、return_to_port 等）一概原样保留。

## 生成带去重前缀的旗标副本（不改入参 existing）。
func to_flags(existing: Dictionary = {}) -> Dictionary:
	var out: Dictionary = existing.duplicate(true)
	for key in out.keys():
		if str(key).begins_with(PERSIST_PREFIX):
			out.erase(key)
	out[PERSIST_PREFIX + "v1"] = true
	out[PERSIST_PREFIX + "turn__" + str(current_turn)] = true
	for i in range(triggered.size()):
		out[PERSIST_PREFIX + "seen__%d__%s" % [i, str(triggered[i])]] = true
	for event_id in cooldowns.keys():
		out[PERSIST_PREFIX + "cd__%s__%d" % [str(event_id), int(cooldowns[event_id])]] = true
	for group in mutex_used.keys():
		out[PERSIST_PREFIX + "mx__%s__%s" % [str(group), str(mutex_used[group])]] = true
	return out


## 从旗标字典解出调度状态；只读保留前缀，非字典当空状态。
func from_flags(flags: Variant) -> void:
	cooldowns = {}
	triggered = []
	mutex_used = {}
	current_turn = 0
	port_arrival_triggered = 0
	if typeof(flags) != TYPE_DICTIONARY:
		return
	var src: Dictionary = flags
	var seen_rows: Array = []
	for key in src.keys():
		var flag_name := str(key)
		if not flag_name.begins_with(PERSIST_PREFIX):
			continue
		var val = src[key]
		if typeof(val) == TYPE_BOOL and not bool(val):
			continue
		var rest := flag_name.substr(PERSIST_PREFIX.length())
		if rest == "v1":
			continue
		if rest.begins_with("turn__"):
			current_turn = int(rest.substr(6))
		elif rest.begins_with("seen__"):
			var tail := rest.substr(6)
			var cut := tail.find("__")
			if cut > 0:
				var idx := int(tail.substr(0, cut))
				var event_id := tail.substr(cut + 2)
				if event_id != "":
					seen_rows.append([idx, event_id])
		elif rest.begins_with("cd__"):
			var tail := rest.substr(4)
			var cut := tail.rfind("__")
			if cut > 0:
				var event_id := tail.substr(0, cut)
				var expiry := int(tail.substr(cut + 2))
				if event_id != "":
					cooldowns[event_id] = expiry
		elif rest.begins_with("mx__"):
			var tail := rest.substr(4)
			var cut := tail.rfind("__")
			if cut > 0:
				var group := tail.substr(0, cut)
				var event_id := tail.substr(cut + 2)
				if group != "":
					mutex_used[group] = event_id
	seen_rows.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	for row in seen_rows:
		triggered.append(str(row[1]))


## 从 GameState.flags 读回调度状态；无 GameState（纯单测）返回 false，实例留空。
func load_persistent() -> bool:
	var gs := _autoload_node("GameState")
	if gs == null:
		return false
	var raw = gs.get("flags")
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	from_flags(raw)
	return true


## 把当前调度状态写回 GameState.flags，保留全部无关旗标；无 GameState 返回 false。
func save_persistent() -> bool:
	var gs := _autoload_node("GameState")
	if gs == null:
		return false
	var raw = gs.get("flags")
	if typeof(raw) != TYPE_DICTIONARY:
		raw = {}
		gs.set("flags", raw)
	var flags: Dictionary = raw
	var merged := to_flags(flags)
	flags.clear()
	flags.merge(merged, true)
	return true


func encode_persistent_flags(existing: Dictionary = {}) -> Dictionary:
	return to_flags(existing)


func decode_persistent_flags(flags: Variant) -> void:
	from_flags(flags)


func load_state() -> bool:
	return load_persistent()


func save_state() -> bool:
	return save_persistent()


# ── 事件后果结算：按 meta.effect_keys 回写 GameState / Economy / Districts / 伙伴 ──
# 动态解析 autoload，不在解析期引用 GameState/Economy/Calendar 单例名；
# 无 autoload 的纯单测下也不崩，回执照常带 applied / messages / companion.line。

## 结算一份 choices[i].effects，返回回执：
## {applied:[...], flags:[...], market:[命中港/货], hot_zone:[记录],
##  companion:{id,favor,line,previous,applied}, fame:{...}, line:"", messages:[...], event_id}
func settle_effects(effects: Variant, main: Control = null, event_id: String = "") -> Dictionary:
	var receipt := {
		"applied": [], "flags": [], "market": [], "hot_zone": [],
		"companion": {}, "fame": {}, "line": "", "messages": [], "event_id": event_id,
	}
	if typeof(effects) != TYPE_DICTIONARY:
		return receipt
	var eff: Dictionary = effects
	var gs := _autoload_node("GameState")
	var economy := _autoload_node("Economy")
	var calendar := _autoload_node("Calendar")
	var applied: Array = []

	if eff.has("money"):
		var amount := int(eff["money"])
		if gs != null and gs.has_method("add_money"):
			gs.call("add_money", amount)
		applied.append("money")
	if eff.has("fame"):
		var amount := int(eff["fame"])
		if gs != null and gs.has_method("add_fame"):
			var raw_fame = gs.call("add_fame", amount)
			if typeof(raw_fame) == TYPE_DICTIONARY:
				receipt["fame"] = raw_fame
				if bool((raw_fame as Dictionary).get("promoted", false)):
					var title_row = (raw_fame as Dictionary).get("title", {})
					if typeof(title_row) == TYPE_DICTIONARY:
						var title_name := str((title_row as Dictionary).get("name", ""))
						var msg := "市舶司案册改题「%s」。" % title_name
						(receipt["messages"] as Array).append(msg)
						if main != null and is_instance_valid(main) and main.has_method("log_msg"):
							main.call("log_msg", msg)
		applied.append("fame")
	for stat_key in ["network", "merchant_credit", "martial", "sea_tendency",
			"scholar_tendency", "hometown_tendency", "pu_attention"]:
		if not eff.has(stat_key):
			continue
		var floor_zero: bool = stat_key == "pu_attention"
		_bump_stat(gs, stat_key, int(eff[stat_key]), floor_zero)
		applied.append(stat_key)
	if eff.has("has_customs_permit"):
		if gs != null:
			gs.set("has_customs_permit", bool(eff["has_customs_permit"]))
		applied.append("has_customs_permit")

	if eff.has("flag"):
		var raw_flag = eff["flag"]
		var flag_names: Array = raw_flag if typeof(raw_flag) == TYPE_ARRAY else [raw_flag]
		var stored_flags: Array = []
		for raw_name in flag_names:
			var flag_name := str(raw_name).strip_edges()
			if flag_name == "":
				continue
			if gs != null:
				if gs.has_method("set_flag"):
					gs.call("set_flag", flag_name)
				else:
					var raw_flags = gs.get("flags")
					if typeof(raw_flags) == TYPE_DICTIONARY:
						(raw_flags as Dictionary)[flag_name] = true
			stored_flags.append(flag_name)
		if not stored_flags.is_empty():
			receipt["flags"] = stored_flags
			applied.append("flag")

	for note_key in ["note", "ledger_note"]:
		if not eff.has(note_key):
			continue
		var note_text := str(eff[note_key]).strip_edges()
		if note_text != "" and gs != null and gs.has_method("add_ledger_note"):
			gs.call("add_ledger_note", note_text)
		if note_text != "":
			applied.append(note_key)

	if eff.has("market"):
		var hits := _settle_market(eff["market"], economy)
		if not hits.is_empty() or _has_market_rows(eff["market"]):
			receipt["market"] = hits
			applied.append("market")
	if eff.has("hot_zone"):
		var zones := _settle_hot_zones(eff["hot_zone"], event_id, gs, calendar)
		if not zones.is_empty():
			receipt["hot_zone"] = zones
			applied.append("hot_zone")
	if eff.has("companion"):
		var comp := _settle_companion(eff["companion"], gs)
		if not comp.is_empty():
			receipt["companion"] = comp
			receipt["line"] = str(comp.get("line", ""))
			if str(comp.get("id", "")) != "":
				applied.append("companion")
			if str(comp.get("line", "")) != "":
				(receipt["messages"] as Array).append(str(comp["line"]))

	receipt["applied"] = applied
	if main != null and is_instance_valid(main) and main.has_method("update_status_panel"):
		main.call("update_status_panel")
	return receipt


func apply_effects(effects: Variant, main: Control = null, event_id: String = "") -> Dictionary:
	return settle_effects(effects, main, event_id)


func _autoload_node(node_name: String) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop == null or not (loop is SceneTree):
		return null
	var tree := loop as SceneTree
	if tree.root == null:
		return null
	return tree.root.get_node_or_null(NodePath(node_name))


func _bump_stat(gs: Node, stat_key: String, delta: int, floor_zero := false) -> void:
	if gs == null:
		return
	var prev = gs.get(stat_key)
	var cur := int(prev) if typeof(prev) in [TYPE_INT, TYPE_FLOAT] else 0
	var next := cur + delta
	if floor_zero:
		next = maxi(0, next)
	gs.set(stat_key, next)


func _has_market_rows(raw: Variant) -> bool:
	if typeof(raw) == TYPE_ARRAY:
		return not (raw as Array).is_empty()
	return typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty()


func _settle_market(raw: Variant, economy: Node) -> Array:
	var out: Array = []
	var rows: Array = []
	if typeof(raw) == TYPE_ARRAY:
		rows = raw
	elif typeof(raw) == TYPE_DICTIONARY:
		rows = [raw]
	for row in rows:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = row
		if economy != null and economy.has_method("apply_news_market"):
			var hit = economy.call("apply_news_market", entry)
			if typeof(hit) == TYPE_ARRAY:
				out.append_array(hit)
			else:
				out.append(str(entry.get("good_id", "")))
		else:
			out.append(str(entry.get("good_id", "")))
	return out


func _settle_hot_zones(raw: Variant, event_id: String, gs: Node, calendar: Node) -> Array:
	var out: Array = []
	var rows: Array = []
	if typeof(raw) == TYPE_ARRAY:
		rows = raw
	elif typeof(raw) == TYPE_DICTIONARY:
		rows = [raw]
	if rows.is_empty():
		return out
	var today := 0
	if calendar != null and calendar.has_method("absolute_day"):
		today = int(calendar.call("absolute_day"))
	for row in rows:
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var spec: Dictionary = row
		var district := str(spec.get("district", "")).strip_edges()
		if district == "":
			continue
		var port := str(spec.get("port", "")).strip_edges()
		var turns := maxi(0, int(spec.get("turns", 0)))
		var until := today + turns
		var record := {
			"port": port, "district": district, "turns": turns,
			"label": str(spec.get("label", "")), "event_id": event_id, "expires_day": until,
		}
		if gs != null:
			var registry := {}
			if gs.has_meta("event_net_hot_zones"):
				var old_reg = gs.get_meta("event_net_hot_zones")
				if typeof(old_reg) == TYPE_DICTIONARY:
					registry = (old_reg as Dictionary).duplicate(true)
			registry["%s|%s" % [port, district]] = record
			gs.set_meta("event_net_hot_zones", registry)
			var raw_districts = gs.get("districts")
			if typeof(raw_districts) == TYPE_DICTIONARY:
				var districts: Dictionary = raw_districts
				if typeof(districts.get("cool", null)) != TYPE_DICTIONARY:
					districts["cool"] = {}
				var cool: Dictionary = districts["cool"]
				cool["evnet_hz_" + district] = until
		out.append(record)
	return out


func _settle_companion(raw: Variant, gs: Node) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var spec: Dictionary = raw
	var comp_id := str(spec.get("id", "")).strip_edges()
	if comp_id == "":
		return {}
	var favor := int(spec.get("favor", 0))
	var line := str(spec.get("line", ""))
	var info := {"id": comp_id, "favor": favor, "line": line, "applied": false, "previous": 0}
	if gs == null:
		return info
	var block := {}
	if gs.has_meta("companions_v5"):
		var old_block = gs.get_meta("companions_v5")
		if typeof(old_block) == TYPE_DICTIONARY:
			block = (old_block as Dictionary).duplicate(true)
	var raw_bond = block.get("bond_flags", {})
	if typeof(raw_bond) != TYPE_DICTIONARY:
		raw_bond = {}
	var bond: Dictionary = raw_bond
	var prev := int(bond.get(comp_id, 0))
	bond[comp_id] = favor
	block["bond_flags"] = bond
	gs.set_meta("companions_v5", block)
	info["previous"] = prev
	info["applied"] = true
	return info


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


## 动态事件册页：与章节册页同占 main._chapter_host，但自己吃下确认/取消，
## 免得未聚焦按钮时 ui_accept 冒到 Main 被当成章节册页确认。
class EventSheet extends Control:
	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()


static func maybe_trigger_on_port(main: Control, port_id: String, wait_for_banner: bool) -> void:
	if not is_instance_valid(main) or not main.is_inside_tree():
		return
	if not wait_for_banner:
		_trigger_event_net_now(main, port_id, str(main.current_scene_id))
		return
	if main.has_meta("_event_net_pending") and bool(main.get_meta("_event_net_pending")):
		return
	main.set_meta("_event_net_pending", true)
	var tree: SceneTree = main.get_tree()
	if tree == null:
		main.set_meta("_event_net_pending", false)
		return
	var expected_scene := str(main.current_scene_id)
	# 2.75 秒：盖过抵港挂签 2.65 秒自退，留一拍余量。
	tree.create_timer(2.75).timeout.connect(func(): _trigger_event_net_now(main, port_id, expected_scene))


static func _trigger_event_net_now(main: Control, port_id: String, expected_scene: String) -> void:
	if not is_instance_valid(main) or not main.is_inside_tree():
		return
	if main.has_meta("_event_net_pending"):
		main.set_meta("_event_net_pending", false)
	if expected_scene != "" and str(main.current_scene_id) != expected_scene:
		return
	if GameManager.get_port_by_id(port_id).is_empty():
		return
	if _event_net_overlay_active(main):
		return
	var net := EventNet.new()
	if net.events.is_empty():
		return
	net.load_persistent()
	net.begin_port_arrival()
	var turn: int = Calendar.absolute_day()
	net.tick_turn(turn)
	var state := _event_net_state(port_id, turn)
	var ev := net.pick_event(state)
	if ev.is_empty():
		return
	_present_event_net(main, port_id, net, ev, turn)


static func _event_net_overlay_active(main: Control) -> bool:
	if GameState.is_ended() or GameState.siege_open():
		return true
	if main._chapter_host != null and is_instance_valid(main._chapter_host):
		return true
	if main._save_host != null and is_instance_valid(main._save_host):
		return true
	if main._codex != null and is_instance_valid(main._codex):
		return true
	if main._chars_wire != null and is_instance_valid(main._chars_wire):
		return true
	if main._vision_stage != null and is_instance_valid(main._vision_stage):
		return true
	if main._companion_preview != null and is_instance_valid(main._companion_preview):
		return true
	if main._companion_deck != null and is_instance_valid(main._companion_deck):
		return true
	var tm = main.get("_town_map_view")
	if tm != null and is_instance_valid(tm) and (tm as CanvasItem).visible:
		return true
	if main._ledger_layer != null and is_instance_valid(main._ledger_layer) and main._ledger_layer.visible:
		return true
	if main._cg_dialogue:
		return true
	if main.investigation_mode.visible or main.npc_mode.visible or main.title_mode.visible:
		return true
	if main._shore_kind_now != "port":
		return true
	return false


static func _event_net_state(port_id: String, turn: int) -> Dictionary:
	var companions: Array = []
	if GameState.has_meta("companions_v5"):
		var raw_block = GameState.get_meta("companions_v5")
		if typeof(raw_block) == TYPE_DICTIONARY:
			var active = (raw_block as Dictionary).get("active_ids", [])
			if typeof(active) == TYPE_ARRAY:
				for cid in active:
					var sid := str(cid)
					if sid != "" and not (sid in companions):
						companions.append(sid)
	var cargo: Dictionary = {}
	for gid in Fleet.cargo.keys():
		var stack = Fleet.cargo[gid]
		if typeof(stack) == TYPE_DICTIONARY:
			cargo[str(gid)] = int((stack as Dictionary).get("qty", 0))
		else:
			cargo[str(gid)] = int(stack)
	return {
		"chapter": GameState.chapter,
		"flags": GameState.flags.duplicate(true),
		"port": port_id,
		"year": Calendar.year,
		"month": Calendar.month,
		"turn": turn,
		"money": GameState.money,
		"fame": GameState.fame,
		"debt": GameState.debt,
		"pu_attention": GameState.pu_attention,
		"has_customs_permit": GameState.has_customs_permit,
		"identity": str(GameState.identity),
		"cargo": cargo,
		"companions": companions,
	}


static func _present_event_net(main: Control, port_id: String, net: EventNet, ev: Dictionary, turn: int) -> bool:
	if not is_instance_valid(main) or _event_net_overlay_active(main):
		return false
	if main._chapter_host != null and is_instance_valid(main._chapter_host):
		return false
	var event_id := str(ev.get("id", ""))
	if event_id == "":
		return false
	var host := EventSheet.new()
	host.name = "EventNetSheet"
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = UiTheme.DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(center)

	var sheet_w := 640
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", UiTheme.panel())
	sheet.custom_minimum_size = Vector2(sheet_w, 0)
	center.add_child(sheet)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	sheet.add_child(margin)

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(sheet_w - 44, 0)
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var kicker := Label.new()
	kicker.text = "抵港见闻"
	UiTheme.style_section_label(kicker)
	if UiTheme.IS_JUANBEN:
		kicker.add_theme_font_size_override("font_size", 16)
		kicker.add_theme_font_override("font", UiTheme.body_spaced(2))
	col.add_child(kicker)

	var head := Label.new()
	head.text = str(ev.get("title", ""))
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiTheme.style_heading(head)
	col.add_child(head)

	var summary_text := str(ev.get("summary", ""))
	var body_w := sheet_w - 80
	var body_h := 72
	if main.has_method("_chapter_body_height"):
		body_h = clampi(int(main.call("_chapter_body_height", summary_text, body_w)), 60, 260)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(body_w, body_h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	var body_label := Label.new()
	body_label.text = summary_text
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_label.custom_minimum_size = Vector2(body_w, 0)
	body_label.add_theme_font_override("font", UiTheme.font())
	body_label.add_theme_font_size_override("font_size", UiTheme.SIZE_BODY)
	body_label.add_theme_color_override("font_color", UiTheme.TEXT)
	body_label.add_theme_constant_override("line_spacing", UiTheme.LINE_BODY)
	scroll.add_child(body_label)
	col.add_child(UiTheme.fade_scroll(scroll, 24))

	var choices_box := VBoxContainer.new()
	choices_box.add_theme_constant_override("separation", 8)
	col.add_child(choices_box)
	var first_btn: Button = null
	var raw_choices = ev.get("choices", [])
	if typeof(raw_choices) == TYPE_ARRAY:
		for raw_choice in raw_choices:
			if typeof(raw_choice) != TYPE_DICTIONARY:
				continue
			var choice: Dictionary = raw_choice
			var label := str(choice.get("label", ""))
			if label == "":
				continue
			var btn := Button.new()
			btn.text = label
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			choices_box.add_child(btn)
			UiTheme.style_button(btn, false)
			btn.pressed.connect(func(): _on_event_choice(main, host, net, ev, choice, body_label, choices_box, turn))
			if first_btn == null:
				first_btn = btn
	if first_btn == null:
		host.free()
		return false

	main.add_child(host)
	main._chapter_host = host
	UiTheme.pop_in(sheet)
	net.mark_triggered(event_id, turn)
	net.save_persistent()
	first_btn.call_deferred("grab_focus")
	return true


static func _on_event_choice(
	main: Control, host: Control, net: EventNet, ev: Dictionary, choice: Dictionary,
	body_label: Label, choices_box: VBoxContainer, turn: int
) -> void:
	if not is_instance_valid(main) or not is_instance_valid(host):
		return
	if host.has_meta("_event_chosen") and bool(host.get_meta("_event_chosen")):
		return
	host.set_meta("_event_chosen", true)
	var event_id := str(ev.get("id", ""))
	var effects = choice.get("effects", {})
	var receipt: Dictionary = net.settle_effects(effects, main, event_id)
	var lines: Array = []
	var result_text := str(choice.get("result", ""))
	if result_text != "":
		lines.append(result_text)
	var comp_line := str(receipt.get("line", ""))
	if comp_line != "" and not (comp_line in result_text):
		lines.append(comp_line)
	var raw_msgs = receipt.get("messages", [])
	if typeof(raw_msgs) == TYPE_ARRAY:
		for raw_msg in raw_msgs:
			var msg := str(raw_msg)
			if msg != "" and msg != comp_line and not (msg in result_text) and not (msg in lines):
				lines.append(msg)
	var shown_text := "\n".join(lines) if not lines.is_empty() else "此事已了。"
	if is_instance_valid(body_label):
		body_label.text = shown_text
	if main.has_method("log_msg"):
		main.log_msg("【%s】%s" % [str(ev.get("title", "")), shown_text])
	if is_instance_valid(choices_box):
		for child in choices_box.get_children():
			child.queue_free()
		var done := Button.new()
		done.text = "记下了"
		done.alignment = HORIZONTAL_ALIGNMENT_CENTER
		choices_box.add_child(done)
		UiTheme.style_button(done, true)
		done.pressed.connect(func(): _close_event_sheet(main, host))
		done.call_deferred("grab_focus")
	if main.has_method("update_status_panel"):
		main.update_status_panel()


static func _close_event_sheet(main: Control, host: Control) -> void:
	if not is_instance_valid(host):
		return
	if is_instance_valid(main) and main._chapter_host == host:
		main._chapter_host = null
	host.queue_free()
	if is_instance_valid(main) and main.has_method("update_status_panel"):
		main.update_status_panel()
