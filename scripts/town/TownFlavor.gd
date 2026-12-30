class_name TownFlavor
extends RefCounted
## 南宋 14 港坊市风物掌故与三时段活城演算助手。
## 严格零 autoload 依赖、纯文件只读与确定性匹配，不消耗全局随机流。

const _ICON_KIND_GROUPS := {
	"port": ["dock", "ferry", "harbor", "bay", "inlet"],
	"office": ["office", "gate", "exam", "yamen", "watch", "wall", "academy"],
	"market": ["market", "workshop", "warehouse", "smithy", "guild", "kiln", "shop", "salt"],
	"temple": ["temple", "shrine", "pagoda", "church", "mosque"],
	"lane": ["street", "lane", "teahouse", "tavern", "inn", "residence", "warehouse", "alley"],
	"suburb": ["hill", "grove", "bridge", "pavilion", "kiln", "dam", "island", "suburb", "pasture"],
}

const _GENERIC_FALLBACK := {
	"port": "%s潮信来往不绝，舟人于此泊锚起货、候风辨汐。",
	"office": "%s门檐肃穆，吏卒照例查验行引、登记往来商籍。",
	"market": "%s市声熙攘，行牙与客商在此议价过秤、互通货信。",
	"temple": "%s香火清幽，当地百姓与远航船户常来添香祈安。",
	"lane": "%s檐影交错，茶坊客肆间多有往来旅人停驻闲谈。",
	"suburb": "%s负山面水，出城即可见风土物产与水陆驿道。",
}

const _GENERIC_NOISE_WORDS := ["城郊", "码头", "渡口", "市舶", "牙行", "客栈", "坊市", "官衙", "老街", "山坡", "海口", "书馆", "寺观"]

const _ERRAND_TYPES := ["favour", "rumor", "buy", "sell", "choice"]
const _ERRAND_FALLBACK_BY_LM := {
	"ph_chuanwu": [
		{
			"id": "ph_chuanwu_hull_check",
			"type": "favour",
			"label": "问船匠海况",
			"text": "你递上一包烟茶，避风澳的老船匠顺口指点了几处近海暗礁与候风窍门。",
			"cost": 15,
			"once_per": "month",
			"effects": {"favour": 1, "sea_tendency": 1, "network": 1},
		},
	],
	"jj_horse": [
		{
			"id": "jj_horse_pasture_watch",
			"type": "favour",
			"label": "观牧群问马价",
			"text": "牧人吹了一声短笛唤回马群，与你细说耽罗官马与北来商船的草料行市。",
			"cost": 15,
			"once_per": "month",
			"effects": {"favour": 1, "merchant_credit": 1, "network": 1},
		},
	],
}

static var _districts_loaded: bool = false
static var _districts_by_port: Dictionary = {}
static var _lore_cache: Dictionary = {}
static var _brief_cache: Dictionary = {}


static func resolve_time_slot(ap_left: int) -> String:
	if ap_left >= 3:
		return "morning"
	if ap_left == 2:
		return "noon"
	return "dusk"


static func resolve_ambient_preset(port_id: String, month: int, day: int, monsoon: String, time_slot: String) -> String:
	if time_slot == "dusk":
		return "dusk"
	var rainy_season := (month >= 3 and month <= 6) or monsoon == "calm"
	if rainy_season and ((month * 31 + day + port_id.length() * 7) % 5 == 0):
		return "mist_rain"
	if time_slot == "morning":
		return "dawn"
	return "afternoon"


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _ensure_live_districts() -> void:
	if _districts_loaded:
		return
	_districts_loaded = true
	var root := _read_json_dict("res://data/districts.json")
	var list: Variant = root.get("districts", [])
	if list is Array:
		for item in list:
			if item is Dictionary:
				var pid := str(item.get("port", "")).strip_edges()
				if pid.is_empty():
					continue
				if not _districts_by_port.has(pid):
					_districts_by_port[pid] = []
				(_districts_by_port[pid] as Array).append(item)


static func load_port_lore(port_id: String) -> Array:
	var pid := port_id.strip_edges()
	if pid.is_empty():
		return []
	if _lore_cache.has(pid):
		return _lore_cache[pid]
	_ensure_live_districts()
	var items: Array = []
	if _districts_by_port.has(pid) and not (_districts_by_port[pid] as Array).is_empty():
		items = (_districts_by_port[pid] as Array).duplicate()
	else:
		var pend := _read_json_dict("res://data/districts_pending/%s.json" % pid)
		var plist: Variant = pend.get("districts", [])
		if plist is Array:
			items = plist
	_lore_cache[pid] = items
	return items


static func _stable_hash(text: String) -> int:
	var h: int = 0x811C9DC5
	for b in text.to_utf8_buffer():
		h = (h ^ int(b)) & 0xFFFFFFFF
		h = (h * 0x01000193) & 0xFFFFFFFF
	return h


static func _longest_common_len(a: String, b: String) -> int:
	if a.is_empty() or b.is_empty():
		return 0
	var cleaned_a := a
	for noise in _GENERIC_NOISE_WORDS:
		cleaned_a = cleaned_a.replace(noise, "")
	if cleaned_a.length() < 2:
		cleaned_a = a
	var best := 0
	var na := cleaned_a.length()
	for i in range(na):
		for l in range(na - i, 1, -1):
			if l <= best:
				break
			var sub := cleaned_a.substr(i, l)
			if sub in _GENERIC_NOISE_WORDS:
				continue
			if b.contains(sub):
				best = l
				break
	return best


static func _find_best_lore(port_id: String, lm: Dictionary) -> Dictionary:
	var lore := load_port_lore(port_id)
	if lore.is_empty():
		return {}

	var by_id: Dictionary = {}
	for entry in lore:
		if entry is Dictionary and entry.has("id"):
			by_id[str(entry["id"])] = entry

	# 1. 精确匹配 district_ids 首条或任意一条
	var dist_ids: Variant = lm.get("district_ids", [])
	if dist_ids is Array:
		for did in dist_ids:
			var k := str(did)
			if by_id.has(k):
				return by_id[k]

	# 2. 匹配地标 id 与条目 id 相等，或地标名与条目名有 ≥2 字公共子串
	var lm_id := str(lm.get("id", ""))
	if by_id.has(lm_id):
		return by_id[lm_id]

	var lm_name := str(lm.get("name", ""))
	var best_entry: Dictionary = {}
	var best_score := 0
	for entry in lore:
		if not (entry is Dictionary):
			continue
		var ename := str(entry.get("name", ""))
		var score := _longest_common_len(lm_name, ename)
		if score >= 2 and score > best_score:
			best_score = score
			best_entry = entry
	if not best_entry.is_empty():
		return best_entry

	# 3. 按 icon_kind 映射到 kind 簇，用确定性哈希择一
	var icon_kind := str(lm.get("icon_kind", "lane"))
	var kinds: Array = _ICON_KIND_GROUPS.get(icon_kind, _ICON_KIND_GROUPS["lane"])
	var candidates: Array = []
	for entry in lore:
		if entry is Dictionary and str(entry.get("kind", "")) in kinds:
			candidates.append(entry)
	if candidates.is_empty():
		candidates = lore
	var idx := _stable_hash("%s|%s" % [port_id, lm_id]) % candidates.size()
	return candidates[idx]


static func _season_note(ctx: Dictionary) -> String:
	var monsoon := str(ctx.get("monsoon", "calm"))
	var war := str(ctx.get("war_status", "peace"))
	if war in ["besieged", "closed"]:
		return "眼下兵革戒严，巷口往来稀落，巡哨格外严紧。"
	if war == "contested":
		return "时局吃紧，码头与街市间时有军船消息流传。"
	if monsoon == "ne":
		return "东北季风正紧，街檐旗幡南斜，往南洋去的船客多来打探潮信。"
	if monsoon == "sw":
		return "西南风起，海气湿润，远来蕃货与旧友多聚于此。"
	return "风信平缓，市井各色人等照常作息往来。"


static func _pick_vignette(entry: Dictionary, lm: Dictionary, ctx: Dictionary) -> Array:
	var lm_name := str(lm.get("name", "此地"))
	var ixs: Variant = entry.get("interactions", [])
	var chosen: Dictionary = {}
	if ixs is Array:
		for ix in ixs:
			if ix is Dictionary and str(ix.get("type", "")) == "look" and not str(ix.get("text", "")).strip_edges().is_empty():
				chosen = ix
				break
		if chosen.is_empty():
			for ix in ixs:
				if ix is Dictionary and not str(ix.get("text", "")).strip_edges().is_empty():
					chosen = ix
					break
	var season_tail := _season_note(ctx)
	if not chosen.is_empty():
		var title := str(chosen.get("label", "驻足采风")).strip_edges()
		if title.is_empty():
			title = "驻足采风"
		var body := str(chosen.get("text", "")).strip_edges()
		if not body.is_empty():
			return [title, "%s\n%s" % [body, season_tail]]
	return ["驻足观览", "你在%s放慢脚步，记下眼前风土与人情。%s" % [lm_name, season_tail]]


static func landmark_brief(port_id: String, lm: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var lm_id := str(lm.get("id", ""))
	var lm_name := str(lm.get("name", lm_id))
	var icon_kind := str(lm.get("icon_kind", "lane"))
	var monsoon := str(ctx.get("monsoon", "calm"))
	var war := str(ctx.get("war_status", "peace"))
	var own_desc := str(lm.get("desc", "")).strip_edges()
	var cache_key := "%s|%s|%s|%s|%d" % [port_id, lm_id, monsoon, war, own_desc.length()]
	if _brief_cache.has(cache_key):
		return _brief_cache[cache_key]

	var matched := _find_best_lore(port_id, lm)
	var desc := own_desc
	if desc.is_empty() and not matched.is_empty():
		desc = str(matched.get("description", "")).strip_edges()
	if desc.is_empty():
		var tpl: String = str(_GENERIC_FALLBACK.get(icon_kind, _GENERIC_FALLBACK["lane"]))
		desc = tpl % lm_name
		var sp: Variant = lm.get("special_open", null)
		if sp is Dictionary and not str(sp.get("label", "")).strip_edges().is_empty():
			desc += "逢期更有「%s」。" % str(sp.get("label", ""))

	var vig := _pick_vignette(matched, lm, ctx)
	var out := {
		"desc": desc,
		"vignette_title": str(vig[0]),
		"vignette_body": str(vig[1]),
	}
	_brief_cache[cache_key] = out
	return out


static func landmark_errands(port_id: String, lm: Dictionary) -> Array:
	var pid := port_id.strip_edges()
	_ensure_live_districts()
	if _districts_by_port.has(pid) and not (_districts_by_port[pid] as Array).is_empty():
		return []
	var dist_ids: Variant = lm.get("district_ids", [])
	if dist_ids is Array and not (dist_ids as Array).is_empty():
		return []
	var lm_id := str(lm.get("id", ""))
	var lm_name := str(lm.get("name", lm_id))
	var out: Array = []
	if _ERRAND_FALLBACK_BY_LM.has(lm_id):
		for fb in _ERRAND_FALLBACK_BY_LM[lm_id]:
			if fb is Dictionary:
				var copy_fb: Dictionary = (fb as Dictionary).duplicate(true)
				copy_fb["_source_dist_name"] = lm_name
				out.append(copy_fb)
		return out
	var matched := _find_best_lore(port_id, lm)
	var src_name := str(matched.get("name", lm_name)).strip_edges()
	if src_name.is_empty():
		src_name = lm_name
	var ixs: Variant = matched.get("interactions", [])
	if ixs is Array:
		for raw_ix in ixs:
			if raw_ix is Dictionary and str(raw_ix.get("type", "")) in _ERRAND_TYPES:
				var copy_ix: Dictionary = (raw_ix as Dictionary).duplicate(true)
				copy_ix["_source_dist_name"] = src_name
				out.append(copy_ix)
	return out
