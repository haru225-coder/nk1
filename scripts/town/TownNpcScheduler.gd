class_name TownNpcScheduler
extends RefCounted
## 城镇鸟瞰坊市确定性 NPC 调度器（P0-P3 四层优先级，预留 time_slot）。
## 纯函数不存盘，人物生卒 / 名签走 GameManager 取数口，保证同一日同一 NPC 全局唯一且不与在船伙伴冲突。

const VALID_TIME_SLOTS := ["any", "morning", "noon", "dusk"]
const SIEGE_WAR_STATES := ["besieged", "closed"]

const _NPC_PATH := "res://data/npcs.json"
const _COMP_PATH := "res://data/companions.json"


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("TownNpcScheduler: 找不到文件 %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_warning("TownNpcScheduler: JSON 解析失败 %s" % path)
	return {}


static func _all_characters() -> Array:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return []
	var root := (loop as SceneTree).root
	if root == null:
		return []
	var gm := root.get_node_or_null("GameManager")
	if gm == null or not gm.has_method("all_characters"):
		return []
	var data: Variant = gm.call("all_characters")
	return data if data is Array else []


static func load_catalog() -> Dictionary:
	var chars_by_id: Dictionary = {}
	var npcs_by_id: Dictionary = {}
	var comps_by_id: Dictionary = {}

	var ch_list: Variant = _all_characters()
	if ch_list is Array:
		for item in ch_list:
			if item is Dictionary and item.has("id"):
				chars_by_id[str(item["id"])] = item

	var np_root := _read_json_dict(_NPC_PATH)
	var np_list: Variant = np_root.get("npcs", [])
	if np_list is Array:
		for item in np_list:
			if item is Dictionary and item.has("id"):
				npcs_by_id[str(item["id"])] = item

	var cp_root := _read_json_dict(_COMP_PATH)
	var cp_map: Variant = cp_root.get("companions", {})
	if cp_map is Dictionary:
		for cid in cp_map.keys():
			var item: Variant = cp_map[cid]
			if item is Dictionary:
				comps_by_id[str(cid)] = item

	return {
		"characters": chars_by_id,
		"npcs": npcs_by_id,
		"companions": comps_by_id,
	}


static func resolve_all(port_id: String, ctx: Dictionary) -> Dictionary:
	var map_data := _read_json_dict("res://data/town_maps/%s.json" % port_id)
	var sched_data := _read_json_dict("res://data/town_schedules/%s.json" % port_id)
	var catalog := load_catalog()
	return resolve_from_data(map_data, sched_data, ctx, catalog)


static func _as_int_if_num(val: Variant) -> Array:
	var t := typeof(val)
	if t == TYPE_INT or t == TYPE_FLOAT:
		return [true, int(val)]
	return [false, 0]


static func _flag_set(flags: Variant, key: String) -> bool:
	if flags is Dictionary:
		return bool(flags.get(key, false))
	if flags is Array:
		return flags.has(key)
	return false


static func _list_has_str(arr_val: Variant, target: String) -> bool:
	if arr_val is Array:
		for item in arr_val:
			if str(item) == target:
				return true
	return false


static func _parse_ym(raw: String) -> Array:
	var parts := raw.strip_edges().split("-")
	if parts.size() < 2:
		return [false, 0, 0]
	if not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return [false, 0, 0]
	return [true, int(parts[0]), int(parts[1])]


static func _is_unavailable(npc_id: String, ctx: Dictionary, catalog: Dictionary) -> bool:
	if _list_has_str(ctx.get("dead_npc_ids", []), npc_id):
		return true
	if _list_has_str(ctx.get("departed_npc_ids", []), npc_id):
		return true

	var flags: Variant = ctx.get("flags", {})
	if _flag_set(flags, "npc_dead_" + npc_id) or _flag_set(flags, "npc_departed_" + npc_id):
		return true
	if npc_id == "lin_hua" and _flag_set(flags, "lin_hua_departed"):
		return true

	var year := int(ctx.get("year", 1265))
	var month := int(ctx.get("month", 1))
	var chars: Dictionary = catalog.get("characters", {})
	var ch: Variant = chars.get(npc_id, null)
	if ch is Dictionary:
		var died_ym_raw: Variant = ch.get("died_ym", "")
		if died_ym_raw is String and not died_ym_raw.strip_edges().is_empty():
			var ym := _parse_ym(died_ym_raw)
			if bool(ym[0]):
				var dy := int(ym[1])
				var dm := int(ym[2])
				if year > dy or (year == dy and month >= dm):
					return true
		else:
			var died_res := _as_int_if_num(ch.get("died", null))
			if bool(died_res[0]) and year > int(died_res[1]):
				return true
		var born_res := _as_int_if_num(ch.get("born", null))
		if bool(born_res[0]) and year < int(born_res[1]):
			return true

	return false


static func _npc_name(npc_id: String, fallback_name: String, catalog: Dictionary) -> String:
	if not fallback_name.is_empty():
		return fallback_name
	for bucket in ["characters", "npcs", "companions"]:
		var table: Variant = catalog.get(bucket, {})
		if table is Dictionary and table.has(npc_id):
			var rec: Variant = table[npc_id]
			if rec is Dictionary:
				var n := str(rec.get("name", "")).strip_edges()
				if not n.is_empty():
					return n
	return npc_id


static func _stable_hash(text: String) -> int:
	# 确定性 FNV-1a 32-bit 哈希，避免不同引擎版本 String.hash() 差异。
	var h: int = 0x811C9DC5
	var buf := text.to_utf8_buffer()
	for b in buf:
		h = (h ^ int(b)) & 0xFFFFFFFF
		h = (h * 0x01000193) & 0xFFFFFFFF
	return h


static func _arr_contains_int(raw: Variant, target: int) -> bool:
	if not (raw is Array):
		return false
	for item in raw:
		var parsed := _as_int_if_num(item)
		if bool(parsed[0]) and int(parsed[1]) == target:
			return true
	return false


static func _arr_contains_str(raw: Variant, target: String) -> bool:
	if not (raw is Array):
		return false
	for item in raw:
		if str(item) == target:
			return true
	return false


static func match_when(when: Dictionary, ctx: Dictionary) -> bool:
	var year := int(ctx.get("year", 1265))
	var month := int(ctx.get("month", 1))
	var day := int(ctx.get("day", 1))
	var monsoon := str(ctx.get("monsoon", "calm"))
	var war_status := str(ctx.get("war_status", "peace"))
	var ctx_slot := str(ctx.get("time_slot", "any"))
	if ctx_slot.is_empty():
		ctx_slot = "any"
	var flags: Variant = ctx.get("flags", {})

	if when.has("time_slot"):
		var rule_slot := str(when.get("time_slot", "any"))
		if rule_slot.is_empty():
			rule_slot = "any"
		if rule_slot != "any" and rule_slot != ctx_slot:
			return false

	if when.has("war_in") and not _arr_contains_str(when.get("war_in", []), war_status):
		return false

	if when.has("war_not") and _arr_contains_str(when.get("war_not", []), war_status):
		return false

	if when.has("monsoon_in") and not _arr_contains_str(when.get("monsoon_in", []), monsoon):
		return false

	if when.has("days") and not _arr_contains_int(when.get("days", []), day):
		return false

	if when.has("day_mod"):
		var dm: Variant = when.get("day_mod", [])
		if not (dm is Array) or dm.size() < 2:
			return false
		var mod_base := int(dm[0])
		var mod_rem := int(dm[1])
		if mod_base <= 0 or (day % mod_base) != mod_rem:
			return false

	if when.has("months") and not _arr_contains_int(when.get("months", []), month):
		return false

	if when.has("years") and not _arr_contains_int(when.get("years", []), year):
		return false

	if when.has("require_flag"):
		var req: Variant = when.get("require_flag", "")
		if req is String and not req.is_empty() and not _flag_set(flags, req):
			return false
		if req is Array:
			for f in req:
				if not _flag_set(flags, str(f)):
					return false

	if when.has("hide_if_flag"):
		var hf: Variant = when.get("hide_if_flag", "")
		if hf is String and not hf.is_empty() and _flag_set(flags, hf):
			return false
		if hf is Array:
			for f in hf:
				if _flag_set(flags, str(f)):
					return false

	if when.has("any_of"):
		var branches: Variant = when.get("any_of", [])
		if branches is Array and not branches.is_empty():
			var any_ok := false
			for br in branches:
				if br is Dictionary and match_when(br, ctx):
					any_ok = true
					break
			if not any_ok:
				return false

	return true


static func eval_special_open(landmark: Dictionary, ctx: Dictionary) -> Dictionary:
	var raw_special: Variant = landmark.get("special_open", null)
	var has_special := raw_special is Dictionary
	var label := str(raw_special.get("label", "")) if has_special else ""
	var war_status := str(ctx.get("war_status", "peace"))
	var open_when_siege := bool(landmark.get("open_when_siege", true))

	if SIEGE_WAR_STATES.has(war_status) and not open_when_siege:
		return {
			"has_special": has_special,
			"open": false,
			"siege_closed": true,
			"label": label,
			"stamp": "战时戒严",
		}

	if not has_special:
		return {
			"has_special": false,
			"open": true,
			"siege_closed": false,
			"label": "",
			"stamp": "",
		}

	var sp: Dictionary = raw_special
	var is_open := match_when(sp, ctx)
	return {
		"has_special": true,
		"open": is_open,
		"siege_closed": false,
		"label": label,
		"stamp": "" if is_open else str(sp.get("closed_stamp", "未逢期")),
	}


static func resolve_from_data(
	map_data: Dictionary,
	schedule_data: Dictionary,
	ctx: Dictionary,
	catalog: Dictionary = {}
) -> Dictionary:
	var resolved: Dictionary = {}
	var valid_landmarks: Dictionary = {}
	var landmarks: Variant = map_data.get("landmarks", [])
	if landmarks is Array:
		for lm in landmarks:
			if lm is Dictionary:
				var lm_id := str(lm.get("id", "")).strip_edges()
				if not lm_id.is_empty():
					valid_landmarks[lm_id] = true
					resolved[lm_id] = []

	var entry_lm := str(map_data.get("entry_landmark", "houzhu_dock"))
	if not valid_landmarks.has(entry_lm) and not valid_landmarks.is_empty():
		entry_lm = str(valid_landmarks.keys()[0])

	var port_id := str(schedule_data.get("port_id", map_data.get("port_id", "")))
	var year := int(ctx.get("year", 1265))
	var month := int(ctx.get("month", 1))
	var day := int(ctx.get("day", 1))

	var placed_ids: Dictionary = {}
	var excluded_ids: Dictionary = {}

	# P1: 剧情与事件强钉位（高于日常作息与在船泊位；但仍受 P0 生死/离港门禁约束）。
	var story_pins: Variant = ctx.get("story_pins", [])
	if story_pins is Array:
		for pin in story_pins:
			if not (pin is Dictionary):
				continue
			var nid := str(pin.get("npc_id", "")).strip_edges()
			var lm_id := str(pin.get("landmark", "")).strip_edges()
			if nid.is_empty() or not valid_landmarks.has(lm_id):
				continue
			if _is_unavailable(nid, ctx, catalog):
				excluded_ids[nid] = true
				continue
			if placed_ids.has(nid):
				continue
			placed_ids[nid] = true
			(resolved[lm_id] as Array).append({
				"npc_id": nid,
				"name": _npc_name(nid, str(pin.get("name", "")), catalog),
				"landmark": lm_id,
				"status": str(pin.get("status", "有事相商")),
				"layer": "story_pin",
				"pinned": true,
				"badge": str(pin.get("badge", "事件")),
			})

	# P0: 在船伙伴泊港位（仅驻 entry_landmark，绝不与其他地标重复）。
	var active_comps: Variant = ctx.get("active_companion_ids", [])
	if active_comps is Array and valid_landmarks.has(entry_lm):
		for raw_cid in active_comps:
			var cid := str(raw_cid).strip_edges()
			if cid.is_empty():
				continue
			if _is_unavailable(cid, ctx, catalog):
				excluded_ids[cid] = true
				continue
			if placed_ids.has(cid):
				continue
			placed_ids[cid] = true
			(resolved[entry_lm] as Array).append({
				"npc_id": cid,
				"name": _npc_name(cid, "", catalog),
				"landmark": entry_lm,
				"status": "随船泊于码头",
				"layer": "onboard",
				"pinned": false,
				"badge": "在船",
			})

	# P2: 常驻日程表。
	var residents: Variant = schedule_data.get("residents", [])
	if residents is Array:
		for res in residents:
			if not (res is Dictionary):
				continue
			var nid := str(res.get("npc_id", "")).strip_edges()
			if nid.is_empty():
				continue
			if _is_unavailable(nid, ctx, catalog):
				excluded_ids[nid] = true
				continue
			if placed_ids.has(nid):
				continue
			var rules: Variant = res.get("rules", [])
			if not (rules is Array):
				continue
			for rule in rules:
				if not (rule is Dictionary):
					continue
				var lm_id := str(rule.get("landmark", "")).strip_edges()
				if not valid_landmarks.has(lm_id):
					continue
				var when: Variant = rule.get("when", {})
				if when is Dictionary and match_when(when, ctx):
					placed_ids[nid] = true
					(resolved[lm_id] as Array).append({
						"npc_id": nid,
						"name": _npc_name(nid, str(res.get("name", "")), catalog),
						"landmark": lm_id,
						"status": str(rule.get("status", "")),
						"layer": "resident",
						"rule_id": str(rule.get("id", "")),
						"pinned": false,
						"badge": "",
					})
					break

	# P3: 过客偶遇池（确定性种子抽选，严格过滤 excluded_ids 与 placed_ids）。
	var vpool: Variant = schedule_data.get("visitor_pool", {})
	if vpool is Dictionary:
		var daily_count := int(vpool.get("daily_count", 0))
		var valid_preferred: Array[String] = []
		var raw_pref: Variant = vpool.get("preferred_landmarks", [])
		if raw_pref is Array:
			for p in raw_pref:
				var plm := str(p).strip_edges()
				if valid_landmarks.has(plm):
					valid_preferred.append(plm)
		if daily_count > 0 and not valid_preferred.is_empty():
			var raw_candidates: Array[String] = []
			var cfg_cands: Variant = vpool.get("candidates", [])
			if cfg_cands is Array and not cfg_cands.is_empty():
				for c in cfg_cands:
					raw_candidates.append(str(c).strip_edges())
			else:
				var comps: Dictionary = catalog.get("companions", {})
				for cid in comps.keys():
					var rec: Variant = comps[cid]
					if rec is Dictionary:
						var duty: Variant = rec.get("duty", {})
						if duty is Dictionary and str(duty.get("home_port", "")) == port_id:
							raw_candidates.append(str(cid))
			raw_candidates.sort()

			var has_unlock_filter := false
			var unlocked_set: Dictionary = {}
			var raw_unlocked: Variant = ctx.get("unlocked_companion_ids", [])
			if raw_unlocked is Array and not raw_unlocked.is_empty():
				has_unlock_filter = true
				for u in raw_unlocked:
					unlocked_set[str(u)] = true

			var scored: Array = []
			var seen_cand: Dictionary = {}
			for cid in raw_candidates:
				if cid.is_empty() or seen_cand.has(cid):
					continue
				seen_cand[cid] = true
				if has_unlock_filter and not unlocked_set.has(cid):
					continue
				if excluded_ids.has(cid) or placed_ids.has(cid):
					continue
				if _is_unavailable(cid, ctx, catalog):
					excluded_ids[cid] = true
					continue
				var key := _stable_hash("%s|%d|%d|%d|%s" % [port_id, year, month, day, cid])
				scored.append({"hash": key, "id": cid})

			scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if int(a["hash"]) != int(b["hash"]):
					return int(a["hash"]) < int(b["hash"])
				return str(a["id"]) < str(b["id"])
			)

			var pick_n := mini(daily_count, scored.size())
			for i in range(pick_n):
				var cid := str(scored[i]["id"])
				if placed_ids.has(cid):
					continue
				var lm_idx := _stable_hash("lm|%s|%d|%d|%d|%s" % [port_id, year, month, day, cid]) % valid_preferred.size()
				var lm_id := valid_preferred[lm_idx]
				placed_ids[cid] = true
				(resolved[lm_id] as Array).append({
					"npc_id": cid,
					"name": _npc_name(cid, "", catalog),
					"landmark": lm_id,
					"status": "暂驻坊市听风",
					"layer": "visitor",
					"pinned": false,
					"badge": "过客",
				})

	return resolved


static func find_duplicates(resolved: Dictionary) -> PackedStringArray:
	var seen: Dictionary = {}
	var dups: Dictionary = {}
	for lm_id in resolved.keys():
		var entries: Variant = resolved[lm_id]
		if not (entries is Array):
			continue
		for item in entries:
			if not (item is Dictionary):
				continue
			var nid := str(item.get("npc_id", ""))
			if nid.is_empty():
				continue
			if seen.has(nid):
				dups[nid] = true
			else:
				seen[nid] = true
	var keys: Array = dups.keys()
	keys.sort()
	var out := PackedStringArray()
	for k in keys:
		out.append(str(k))
	return out
