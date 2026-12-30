class_name TownLivingWorld
extends RefCounted
## 南宋十四城开放世界活态生态与水墨程序渲染引擎。
## 严格零 autoload 依赖、零全局随机流（randf/randi）消耗，全部基于 FNV-1a 确定性哈希与连续时间。

const _GLOW_TEX_PATH := "res://assets/fx/glow_warm.png"

var _t: float = 0.0
var _port_id: String = ""
var _seed_key: String = ""
var _glow_tex: Texture2D = null

var _road_polylines: Array = [] # Array[Dictionary]: {pts: PackedVector2Array, seg_lens: PackedFloat32Array, total_len: float}
var _lm_pos: Dictionary = {} # lm_id -> Vector2
var _lm_neighbors: Dictionary = {} # lm_id -> Array[Vector2]

var _boats: Array = []
var _crowd: Array = []
var _living_npcs: Array = []
var _chimneys: Array = []
var _lanterns: Array = []
var _birds: Array = []
var _rain_ripples: Array = []
var _click_ripples: Array = []
var _foot_dust: Array = []
var _smoke_puffs: Array = []
var _waterways: Array = []
var _water_polys: Array = []
var _ambient_cache: String = "afternoon"


static func _hash_u(key: String) -> int:
	var h: int = 0x811C9DC5
	for b in key.to_utf8_buffer():
		h = (h ^ int(b)) & 0xFFFFFFFF
		h = (h * 0x01000193) & 0xFFFFFFFF
	return h


static func _hash_f(key: String) -> float:
	return float(_hash_u(key) & 0x00FFFFFF) / float(0x01000000)


static func _vec2_from_arr(raw: Variant) -> Vector2:
	if raw is Vector2:
		return raw
	if raw is Array and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO


static func _load_glow_tex() -> Texture2D:
	if ResourceLoader.exists(_GLOW_TEX_PATH):
		var t := ResourceLoader.load(_GLOW_TEX_PATH) as Texture2D
		if t != null:
			return t
	if FileAccess.file_exists(_GLOW_TEX_PATH):
		var bytes := FileAccess.get_file_as_bytes(_GLOW_TEX_PATH)
		var img := Image.new()
		if img.load_png_from_buffer(bytes) == OK:
			return ImageTexture.create_from_image(img)
	return null


static func _make_poly_entry(pts: PackedVector2Array) -> Dictionary:
	var seg_lens := PackedFloat32Array()
	var total := 0.0
	for i in range(pts.size() - 1):
		var l := pts[i].distance_to(pts[i + 1])
		seg_lens.append(l)
		total += l
	return {
		"pts": pts,
		"seg_lens": seg_lens,
		"total_len": total,
	}


static func _sample_poly(entry: Dictionary, dist_t: float) -> Dictionary:
	var pts: PackedVector2Array = entry["pts"]
	var seg_lens: PackedFloat32Array = entry["seg_lens"]
	var total: float = float(entry["total_len"])
	if pts.is_empty():
		return {"pos": Vector2(0.5, 0.5), "dir": Vector2.RIGHT}
	if pts.size() == 1 or total <= 0.0001:
		return {"pos": pts[0], "dir": Vector2.RIGHT}
	var d := clampf(dist_t, 0.0, 1.0) * total
	var acc := 0.0
	for i in range(seg_lens.size()):
		var sl := seg_lens[i]
		if sl <= 0.00001:
			continue
		if d <= acc + sl or i == seg_lens.size() - 1:
			var frac := clampf((d - acc) / sl, 0.0, 1.0)
			var a := pts[i]
			var b := pts[i + 1]
			var dv := (b - a).normalized()
			return {"pos": a.lerp(b, frac), "dir": dv if dv.length_squared() > 0.0001 else Vector2.RIGHT}
		acc += sl
	return {"pos": pts[pts.size() - 1], "dir": Vector2.RIGHT}


func setup(map_data: Dictionary, schedule_result: Dictionary, ctx: Dictionary) -> void:
	_port_id = str(map_data.get("port_id", "port"))
	var y := int(ctx.get("year", 1266))
	var m := int(ctx.get("month", 3))
	var d := int(ctx.get("day", 1))
	_seed_key = "%s|%d-%d-%d" % [_port_id, y, m, d]
	_t = 0.0
	if _glow_tex == null:
		_glow_tex = _load_glow_tex()

	_lm_pos.clear()
	_lm_neighbors.clear()
	var lms: Variant = map_data.get("landmarks", [])
	if lms is Array:
		for raw_lm in lms:
			if raw_lm is Dictionary and raw_lm.has("id"):
				var lid := str(raw_lm["id"])
				_lm_pos[lid] = _vec2_from_arr(raw_lm.get("pos", [0.5, 0.5]))
				_lm_neighbors[lid] = []

	_road_polylines.clear()
	var roads: Variant = map_data.get("roads", [])
	if roads is Array:
		for edge in roads:
			if not (edge is Dictionary):
				continue
			var u := str(edge.get("from", ""))
			var v := str(edge.get("to", ""))
			if not _lm_pos.has(u) or not _lm_pos.has(v):
				continue
			var pts := PackedVector2Array()
			pts.append(_lm_pos[u])
			var wps: Variant = edge.get("waypoints", [])
			if wps is Array:
				for wp in wps:
					pts.append(_vec2_from_arr(wp))
			pts.append(_lm_pos[v])
			var entry := _make_poly_entry(pts)
			if float(entry["total_len"]) > 0.02:
				_road_polylines.append(entry)
				var first_u: Vector2 = pts[1] if pts.size() >= 2 else (_lm_pos[v] as Vector2)
				var first_v: Vector2 = pts[pts.size() - 2] if pts.size() >= 2 else (_lm_pos[u] as Vector2)
				(_lm_neighbors[u] as Array).append(first_u)
				(_lm_neighbors[v] as Array).append(first_v)

	_waterways = []
	_water_polys.clear()
	var wraw: Variant = map_data.get("waterways", [])
	if wraw is Array:
		for w in wraw:
			if not (w is Dictionary):
				continue
			var wp_raw: Variant = w.get("points", [])
			if wp_raw is Array and wp_raw.size() >= 2:
				var wpts := PackedVector2Array()
				for p in wp_raw:
					wpts.append(_vec2_from_arr(p))
				var wentry := _make_poly_entry(wpts)
				if float(wentry["total_len"]) > 0.05:
					_waterways.append(w)
					_water_polys.append(wentry)

	_build_boats()
	_build_chimneys(lms if lms is Array else [])
	_build_lanterns(lms if lms is Array else [])
	_build_birds()
	_build_rain_ripples()
	_click_ripples.clear()
	_foot_dust.clear()
	_smoke_puffs.clear()
	sync_state(schedule_result, ctx)


func sync_state(schedule_result: Dictionary, ctx: Dictionary) -> void:
	var y := int(ctx.get("year", 1266))
	var m := int(ctx.get("month", 3))
	var d := int(ctx.get("day", 1))
	var slot := str(ctx.get("time_slot", "any"))
	var war := str(ctx.get("war_status", "peace"))
	_ambient_cache = str(ctx.get("ambient_preset", "afternoon"))
	_seed_key = "%s|%d-%d-%d|%s|%s" % [_port_id, y, m, d, slot, war]
	_build_crowd(slot, war)
	_build_living_npcs(schedule_result, slot)


func _build_boats() -> void:
	_boats.clear()
	if _water_polys.is_empty():
		return
	var total_all := 0.0
	for we in _water_polys:
		total_all += float(we["total_len"])
	var target_boats := clampi(int(round(total_all * 4.2)), 3, 5)
	for i in range(target_boats):
		var wi := i % _water_polys.size()
		var key := "%s|boat|%d" % [_port_id, i]
		var h1 := _hash_f(key + "|t")
		var h2 := _hash_f(key + "|s")
		var h3 := _hash_f(key + "|style")
		var style := "wupeng"
		if h3 > 0.66:
			style = "junk"
		elif h3 > 0.34:
			style = "barge"
		_boats.append({
			"water_idx": wi,
			"t": fposmod(float(i) / float(target_boats) + h1 * 0.22, 0.88) + 0.06,
			"dir": 1.0 if (i % 2 == 0) else -1.0,
			"speed": (0.015 + h2 * 0.013) * (0.78 if style == "junk" else 1.0),
			"style": style,
			"phase": _hash_f(key + "|ph") * TAU,
			"lane_off": (_hash_f(key + "|ln") - 0.5) * 0.008,
		})


func _build_crowd(slot: String, war: String) -> void:
	_crowd.clear()
	if _road_polylines.is_empty():
		return
	var is_siege := war in ["besieged", "closed"]
	var count := 20
	if is_siege:
		count = 8
	elif slot == "morning":
		count = 16
	elif slot == "noon":
		count = 22
	elif slot == "dusk":
		count = 13

	var palettes := {
		"villager": [Color("#6A7463"), Color("#7B6F5C"), Color("#5E6B6B"), Color("#87735B")],
		"porter": [Color("#7A5E45"), Color("#685646")],
		"merchant": [Color("#4A6372"), Color("#805B3A"), Color("#5E684B")],
		"guard": [Color("#7A332C"), Color("#59322C")],
	}

	for i in range(count):
		var key := "%s|crowd|%d" % [_port_id, i]
		var ri := _hash_u(key + "|r") % _road_polylines.size()
		var h_role := _hash_f(key + "|role")
		var role := "villager"
		if is_siege and h_role < 0.48:
			role = "guard"
		elif h_role > 0.78:
			role = "merchant"
		elif h_role > 0.52:
			role = "porter"
		elif h_role < 0.14:
			role = "guard"
		var pal: Array = palettes[role]
		var col: Color = pal[_hash_u(key + "|c") % pal.size()]
		var has_lantern := (slot == "dusk" or _ambient_cache == "dusk") and (_hash_f(key + "|lt") > 0.44 or role == "guard")
		var init_t := _hash_f(key + "|t")
		var entry: Dictionary = _road_polylines[ri]
		var smp := _sample_poly(entry, init_t)
		_crowd.append({
			"road_idx": ri,
			"t": init_t,
			"dir": 1.0 if (_hash_u(key + "|d") % 2 == 0) else -1.0,
			"speed": 0.048 + _hash_f(key + "|sp") * 0.042,
			"pause_left": 0.0,
			"role": role,
			"robe": col,
			"lantern": has_lantern,
			"umbrella": _hash_f(key + "|umb") > 0.25,
			"phase": _hash_f(key + "|ph") * TAU,
			"pos": smp["pos"],
			"facing": 1.0 if (smp["dir"] as Vector2).x >= 0.0 else -1.0,
		})


func _classify_npc_style(npc_id: String, name_txt: String, layer: String) -> String:
	var low := npc_id.to_lower()
	if layer == "story_pin":
		return "official" if (low.contains("pu_") or name_txt.contains("官") or name_txt.contains("陈瓒") or name_txt.contains("王")) else "scholar"
	if low.contains("monk") or low.contains("shami") or low.contains("nampo") or name_txt.contains("僧") or name_txt.contains("沙弥") or name_txt.contains("净海"):
		return "monk"
	if low.contains("maru") or low.contains("abu") or low.contains("kham") or low.contains("al_") or low.contains("kata") or name_txt.contains("蕃") or name_txt.contains("大食"):
		return "foreign"
	if low.contains("pu_") or low.contains("wang_gang") or low.contains("chen_zan") or low.contains("shoni") or low.contains("eiso") or low.contains("so_suke") or name_txt.contains("市舶") or name_txt.contains("商长") or name_txt.contains("头目"):
		return "official"
	if low.contains("mother") or low.contains("niang") or name_txt.contains("氏") or name_txt.contains("娘"):
		return "lady"
	if low.contains("pilot") or low.contains("dock") or low.contains("laodao") or low.contains("lin_hua") or low.contains("awu") or low.contains("veteran") or low.contains("tiemao") or name_txt.contains("舵") or name_txt.contains("船"):
		return "sailor"
	if low.contains("xie_") or low.contains("uncle") or low.contains("huang_quan") or low.contains("bae_") or low.contains("jeong_") or name_txt.contains("学") or name_txt.contains("叔"):
		return "scholar"
	return "merchant"


func _npc_style_colors(style: String) -> Dictionary:
	match style:
		"official":
			return {"robe": Color("#8D352B"), "trim": Color("#D9AF4A"), "hat": "futou"}
		"monk":
			return {"robe": Color("#B87B3A"), "trim": Color("#6B4423"), "hat": "bald"}
		"foreign":
			return {"robe": Color("#3A6D72"), "trim": Color("#E3C88B"), "hat": "turban"}
		"sailor":
			return {"robe": Color("#37536B"), "trim": Color("#C9B48B"), "hat": "bandana"}
		"lady":
			return {"robe": Color("#8E5766"), "trim": Color("#E6C8A0"), "hat": "hairpin"}
		"scholar":
			return {"robe": Color("#466963"), "trim": Color("#EDE3C8"), "hat": "cap"}
		_:
			return {"robe": Color("#7A5A3A"), "trim": Color("#DEC89A"), "hat": "cap"}


func _short_chatter(rec: Dictionary, slot: String) -> String:
	var st := str(rec.get("status", "")).strip_edges()
	if st.length() >= 2 and st.length() <= 10:
		return st
	if not st.is_empty():
		return st.substr(0, 8) + "…"
	if slot == "morning":
		return "早市开了"
	if slot == "dusk":
		return "将收摊矣"
	return "风信正好"


func _build_living_npcs(schedule_result: Dictionary, slot: String) -> void:
	_living_npcs.clear()
	var lm_keys: Array = schedule_result.keys()
	lm_keys.sort()
	for lid_v in lm_keys:
		var lid := str(lid_v)
		if not _lm_pos.has(lid):
			continue
		var anchor: Vector2 = _lm_pos[lid]
		var nbs: Array = _lm_neighbors.get(lid, [])
		var arr: Variant = schedule_result[lid_v]
		if not (arr is Array):
			continue
		for idx in range((arr as Array).size()):
			var rec: Dictionary = arr[idx]
			var nid := str(rec.get("npc_id", ""))
			var nname := str(rec.get("name", nid))
			var layer := str(rec.get("layer", "resident"))
			var key := "%s|npc|%s|%s" % [_port_id, lid, nid]
			var dir_vec := Vector2(cos(_hash_f(key + "|ang") * TAU), sin(_hash_f(key + "|ang") * TAU))
			if not nbs.is_empty():
				var nb_pt: Vector2 = nbs[idx % nbs.size()]
				var to_nb := nb_pt - anchor
				if to_nb.length() > 0.01:
					dir_vec = to_nb.normalized()
			var perp := Vector2(-dir_vec.y, dir_vec.x)
			var lateral := ((float(idx) - 0.5) * 0.012) if (arr as Array).size() > 1 else 0.0
			var home := (anchor + dir_vec * (0.016 + float(idx % 3) * 0.008) + perp * lateral)
			home = Vector2(clampf(home.x, 0.06, 0.94), clampf(home.y, 0.12, 0.86))
			var stroll_r := 0.014 + _hash_f(key + "|sr") * 0.012
			var pt_a := Vector2(clampf(home.x - dir_vec.x * stroll_r, 0.05, 0.95), clampf(home.y - dir_vec.y * stroll_r, 0.11, 0.87))
			var pt_b := Vector2(clampf(home.x + dir_vec.x * stroll_r, 0.05, 0.95), clampf(home.y + dir_vec.y * stroll_r, 0.11, 0.87))
			var style := _classify_npc_style(nid, nname, layer)
			var init_u := _hash_f(key + "|u")
			var start_p := pt_a.lerp(pt_b, init_u)
			_living_npcs.append({
				"npc_id": nid,
				"name": nname,
				"landmark_id": lid,
				"layer": layer,
				"pinned": bool(rec.get("pinned", false)),
				"status": str(rec.get("status", "")),
				"chatter": _short_chatter(rec, slot),
				"style": style,
				"colors": _npc_style_colors(style),
				"pt_a": pt_a,
				"pt_b": pt_b,
				"u": init_u,
				"dir": 1.0 if (_hash_u(key + "|dir") % 2 == 0) else -1.0,
				"speed": 0.24 + _hash_f(key + "|sp") * 0.14,
				"pause_left": _hash_f(key + "|pz") * 1.4,
				"pos": start_p,
				"facing": 1.0 if (pt_b.x >= pt_a.x) else -1.0,
				"phase": _hash_f(key + "|ph") * TAU,
				"chat_phase": _hash_f(key + "|cp") * 18.0,
				"record": rec,
			})


func _build_chimneys(lms: Array) -> void:
	_chimneys.clear()
	for i in range(lms.size()):
		if not (lms[i] is Dictionary):
			continue
		var lm: Dictionary = lms[i]
		var kind := str(lm.get("icon_kind", "lane"))
		if not (kind in ["lane", "market", "temple", "suburb"]):
			continue
		if _chimneys.size() >= 8:
			break
		var p := _vec2_from_arr(lm.get("pos", [0.5, 0.5]))
		var key := "%s|chim|%d" % [_port_id, i]
		var off := Vector2((_hash_f(key + "|x") - 0.5) * 0.06, -0.025 - _hash_f(key + "|y") * 0.03)
		_chimneys.append({
			"pos": Vector2(clampf(p.x + off.x, 0.06, 0.94), clampf(p.y + off.y, 0.10, 0.84)),
			"phase": _hash_f(key + "|ph") * 10.0,
			"scale": 0.8 + _hash_f(key + "|sc") * 0.45,
		})


func _build_lanterns(lms: Array) -> void:
	_lanterns.clear()
	for i in range(lms.size()):
		if not (lms[i] is Dictionary):
			continue
		var p := _vec2_from_arr((lms[i] as Dictionary).get("pos", [0.5, 0.5]))
		for j in range(2):
			var key := "%s|lan|%d|%d" % [_port_id, i, j]
			var ang := _hash_f(key + "|a") * TAU
			var rad := 0.014 + _hash_f(key + "|r") * 0.024
			_lanterns.append({
				"pos": Vector2(clampf(p.x + cos(ang) * rad, 0.04, 0.96), clampf(p.y + sin(ang) * rad * 0.72, 0.09, 0.88)),
				"phase": _hash_f(key + "|ph") * TAU,
				"size": 0.92 + _hash_f(key + "|sz") * 0.48,
			})
	for ri in range(_road_polylines.size()):
		if _lanterns.size() >= 42:
			break
		var entry: Dictionary = _road_polylines[ri]
		var smp := _sample_poly(entry, 0.5)
		var mp: Vector2 = smp["pos"]
		var key := "%s|rlan|%d" % [_port_id, ri]
		var off := Vector2((_hash_f(key + "|x") - 0.5) * 0.022, (_hash_f(key + "|y") - 0.5) * 0.018)
		_lanterns.append({
			"pos": Vector2(clampf(mp.x + off.x, 0.04, 0.96), clampf(mp.y + off.y, 0.09, 0.88)),
			"phase": _hash_f(key + "|ph") * TAU,
			"size": 0.72 + _hash_f(key + "|sz") * 0.35,
		})


func _build_birds() -> void:
	_birds.clear()
	for i in range(3):
		var key := "%s|bird|%d" % [_port_id, i]
		_birds.append({
			"pos": Vector2(_hash_f(key + "|x"), 0.14 + _hash_f(key + "|y") * 0.42),
			"vel": Vector2(0.026 + _hash_f(key + "|vx") * 0.016, (_hash_f(key + "|vy") - 0.52) * 0.010),
			"count": 3 + (_hash_u(key + "|n") % 3),
			"phase": _hash_f(key + "|ph") * TAU,
		})


func _build_rain_ripples() -> void:
	_rain_ripples.clear()
	if _water_polys.is_empty():
		return
	for i in range(12):
		var wi := i % _water_polys.size()
		var key := "%s|rr|%d" % [_port_id, i]
		var smp := _sample_poly(_water_polys[wi], _hash_f(key + "|t"))
		var p: Vector2 = smp["pos"] + Vector2((_hash_f(key + "|ox") - 0.5) * 0.016, (_hash_f(key + "|oy") - 0.5) * 0.010)
		_rain_ripples.append({
			"pos": p,
			"phase": _hash_f(key + "|ph") * 2.2,
			"period": 1.6 + _hash_f(key + "|pd") * 1.1,
		})


func add_click_ripple(norm_pos: Vector2) -> void:
	_click_ripples.append({"pos": norm_pos, "age": 0.0, "max_age": 0.85})
	if _click_ripples.size() > 6:
		_click_ripples.pop_front()


func add_foot_dust(norm_pos: Vector2) -> void:
	var h := _hash_f("%s|dust|%.2f" % [_port_id, _t * 17.0])
	_foot_dust.append({
		"pos": norm_pos + Vector2((h - 0.5) * 0.004, 0.002),
		"age": 0.0,
		"max_age": 0.55,
	})
	if _foot_dust.size() > 16:
		_foot_dust.pop_front()


func step(dt: float) -> void:
	var d := maxf(dt, 0.0)
	_t += d

	# 舟楫
	for b in _boats:
		var we: Dictionary = _water_polys[int(b["water_idx"])]
		var nt := float(b["t"]) + float(b["dir"]) * float(b["speed"]) * d / maxf(float(we["total_len"]), 0.2)
		if nt > 0.96:
			nt = 0.96
			b["dir"] = -1.0
		elif nt < 0.04:
			nt = 0.04
			b["dir"] = 1.0
		b["t"] = nt

	# 市井行人
	for p in _crowd:
		var pz := float(p["pause_left"])
		if pz > 0.0:
			p["pause_left"] = maxf(0.0, pz - d)
			continue
		var entry: Dictionary = _road_polylines[int(p["road_idx"])]
		var tot := maxf(float(entry["total_len"]), 0.08)
		var nt := float(p["t"]) + float(p["dir"]) * float(p["speed"]) * d / tot
		if nt >= 0.98:
			nt = 0.98
			p["dir"] = -1.0
			p["pause_left"] = 0.8 + fposmod(_t + float(p["phase"]), 1.8)
		elif nt <= 0.02:
			nt = 0.02
			p["dir"] = 1.0
			p["pause_left"] = 0.8 + fposmod(_t * 1.3 + float(p["phase"]), 1.6)
		p["t"] = nt
		var smp := _sample_poly(entry, nt)
		p["pos"] = smp["pos"]
		var dv: Vector2 = smp["dir"] * float(p["dir"])
		if absf(dv.x) > 0.05:
			p["facing"] = 1.0 if dv.x > 0.0 else -1.0

	# 在册活态 NPC
	for n in _living_npcs:
		var pz := float(n["pause_left"])
		if pz > 0.0:
			n["pause_left"] = maxf(0.0, pz - d)
			continue
		var nu := float(n["u"]) + float(n["dir"]) * float(n["speed"]) * d
		if nu >= 1.0:
			nu = 1.0
			n["dir"] = -1.0
			n["pause_left"] = 1.6 + fposmod(float(n["phase"]) + _t * 0.3, 1.8)
		elif nu <= 0.0:
			nu = 0.0
			n["dir"] = 1.0
			n["pause_left"] = 1.6 + fposmod(float(n["phase"]) * 1.7 + _t * 0.2, 1.8)
		n["u"] = nu
		var pa: Vector2 = n["pt_a"]
		var pb: Vector2 = n["pt_b"]
		n["pos"] = pa.lerp(pb, nu)
		var dx := (pb.x - pa.x) * float(n["dir"])
		if absf(dx) > 0.001:
			n["facing"] = 1.0 if dx > 0.0 else -1.0

	# 飞鸟
	for fl in _birds:
		var bp: Vector2 = fl["pos"] + fl["vel"] * d
		if bp.x > 1.08:
			bp.x = -0.08
			bp.y = clampf(0.14 + fposmod(bp.y + 0.19, 0.44), 0.12, 0.58)
		elif bp.x < -0.08:
			bp.x = 1.08
		if bp.y < 0.08:
			bp.y = 0.56
		elif bp.y > 0.68:
			bp.y = 0.12
		fl["pos"] = bp

	# 涟漪与尘烟衰减
	var i := _click_ripples.size() - 1
	while i >= 0:
		var r: Dictionary = _click_ripples[i]
		r["age"] = float(r["age"]) + d
		if float(r["age"]) >= float(r["max_age"]):
			_click_ripples.remove_at(i)
		i -= 1

	var j := _foot_dust.size() - 1
	while j >= 0:
		var fd: Dictionary = _foot_dust[j]
		fd["age"] = float(fd["age"]) + d
		if float(fd["age"]) >= float(fd["max_age"]):
			_foot_dust.remove_at(j)
		j -= 1


func get_living_npcs() -> Array:
	return _living_npcs


func get_npc_world_pos(npc_id: String, fallback: Vector2 = Vector2(0.5, 0.5)) -> Vector2:
	for n in _living_npcs:
		if str(n["npc_id"]) == npc_id:
			return n["pos"]
	return fallback


func get_counts() -> Dictionary:
	return {
		"boats": _boats.size(),
		"crowd": _crowd.size(),
		"living_npcs": _living_npcs.size(),
		"chimneys": _chimneys.size(),
		"lanterns": _lanterns.size(),
		"birds": _birds.size(),
		"click_ripples": _click_ripples.size(),
	}


# --- 分层水墨绘制接口 ---

func draw_water_life(canvas: CanvasItem, w2s: Callable, eff_k: float, ambient: String) -> void:
	# 柔和舟楫
	for b in _boats:
		var we: Dictionary = _water_polys[int(b["water_idx"])]
		var smp := _sample_poly(we, float(b["t"]))
		var dir_v: Vector2 = (smp["dir"] as Vector2) * float(b["dir"])
		var perp := Vector2(-dir_v.y, dir_v.x)
		var norm_p: Vector2 = (smp["pos"] as Vector2) + perp * float(b["lane_off"])
		var sp: Vector2 = w2s.call(norm_p)
		var bob := sin(_t * 1.9 + float(b["phase"])) * 1.6 * eff_k
		sp.y += bob
		var fwd_s := dir_v.normalized()
		var side_s := Vector2(-fwd_s.y, fwd_s.x)
		var style := str(b["style"])
		var bl := (13.0 if style == "junk" else (10.5 if style == "barge" else 8.2)) * eff_k
		var bw := (4.2 if style == "junk" else 3.2) * eff_k

		# V 字淡尾波
		var stern := sp - fwd_s * bl * 0.9
		canvas.draw_line(stern, stern - fwd_s * 14.0 * eff_k + side_s * 5.2 * eff_k, Color(0.95, 0.94, 0.88, 0.30), maxf(1.0, 1.1 * eff_k), true)
		canvas.draw_line(stern, stern - fwd_s * 14.0 * eff_k - side_s * 5.2 * eff_k, Color(0.95, 0.94, 0.88, 0.30), maxf(1.0, 1.1 * eff_k), true)

		# 船身倒影 + 船体
		var hull := PackedVector2Array([
			sp + fwd_s * bl,
			sp + fwd_s * (bl * 0.35) + side_s * bw,
			sp - fwd_s * (bl * 0.72) + side_s * (bw * 0.82),
			sp - fwd_s * (bl * 0.98),
			sp - fwd_s * (bl * 0.72) - side_s * (bw * 0.82),
			sp + fwd_s * (bl * 0.35) - side_s * bw,
		])
		var sh_hull := PackedVector2Array()
		for pt in hull:
			sh_hull.append(pt + Vector2(0.0, 2.5 * eff_k))
		canvas.draw_colored_polygon(sh_hull, Color(0.10, 0.14, 0.16, 0.25))
		var hull_col := Color("#5A3E28") if style != "wupeng" else Color("#4C3829")
		canvas.draw_colored_polygon(hull, hull_col)
		canvas.draw_polyline(hull, Color("#2A1E14"), maxf(1.0, 1.0 * eff_k), true)

		if style == "wupeng":
			var cap_a := sp - fwd_s * (bl * 0.35)
			var cap_b := sp + fwd_s * (bl * 0.30)
			canvas.draw_line(cap_a, cap_b, Color("#7B6F5A"), maxf(2.0, bw * 1.45), true)
		elif style == "junk":
			# 宋式硬帆（随水体宽度克制尺寸，避免过窄支流显得突兀）
			var mast := sp + Vector2(0.0, -1.5 * eff_k)
			var w_s := 0.80 * eff_k
			var sail := PackedVector2Array([
				mast + Vector2(-4.2 * w_s, -11.0 * w_s),
				mast + Vector2(4.8 * w_s, -9.8 * w_s),
				mast + Vector2(3.6 * w_s, -1.2 * w_s),
				mast + Vector2(-3.6 * w_s, -2.0 * w_s),
			])
			canvas.draw_colored_polygon(sail, Color("#EFE2C4"))
			canvas.draw_polyline(sail, Color("#8C7352"), maxf(1.0, 0.9 * eff_k), true)
			canvas.draw_line(mast + Vector2(-3.9 * w_s, -6.2 * w_s), mast + Vector2(4.1 * w_s, -5.8 * w_s), Color("#9C825E"), 0.85 * eff_k, true)
		if ambient == "dusk":
			var bow := sp + fwd_s * (bl * 0.72) + Vector2(0.0, -2.5 * eff_k)
			_draw_glow_dot(canvas, bow, 10.0 * eff_k, Color(1.0, 0.74, 0.30, 0.55))
			canvas.draw_circle(bow, maxf(1.2, 1.6 * eff_k), Color(1.0, 0.88, 0.52, 0.95))

	# 雨滴水面细圈
	if ambient == "mist_rain":
		for rr in _rain_ripples:
			var frac := fposmod(_t + float(rr["phase"]), float(rr["period"])) / float(rr["period"])
			var alpha := (1.0 - frac) * 0.42
			var rad := (2.0 + frac * 11.0) * eff_k
			var rp: Vector2 = w2s.call(rr["pos"])
			canvas.draw_arc(rp, rad, 0.0, TAU, 16, Color(0.90, 0.94, 0.95, alpha), maxf(0.8, 0.9 * eff_k), true)


func draw_ground_fx(canvas: CanvasItem, w2s: Callable, eff_k: float, trail_pts: PackedVector2Array, player_norm: Vector2) -> void:
	# 脚步微尘
	for fd in _foot_dust:
		var frac := clampf(float(fd["age"]) / float(fd["max_age"]), 0.0, 1.0)
		var p: Vector2 = w2s.call(fd["pos"]) + Vector2(0.0, -frac * 4.5 * eff_k)
		canvas.draw_circle(p, (2.2 + frac * 3.8) * eff_k, Color(0.90, 0.84, 0.70, (1.0 - frac) * 0.28))

	# 点击地面金墨双圈涟漪
	for r in _click_ripples:
		var frac := clampf(float(r["age"]) / float(r["max_age"]), 0.0, 1.0)
		var p: Vector2 = w2s.call(r["pos"])
		var ease_f := 1.0 - pow(1.0 - frac, 2.0)
		var rad1 := (5.0 + ease_f * 24.0) * eff_k
		var rad2 := (2.0 + ease_f * 13.0) * eff_k
		canvas.draw_arc(p, rad1, 0.0, TAU, 24, Color(0.86, 0.69, 0.28, (1.0 - frac) * 0.78), maxf(1.0, 1.6 * eff_k), true)
		canvas.draw_arc(p, rad2, 0.0, TAU, 20, Color(0.70, 0.20, 0.16, (1.0 - frac) * 0.56), maxf(0.9, 1.2 * eff_k), true)

	# 仅在自动前往目标途中画极轻淡的 4~8 枚渐隐步迹微点，绝不画实线或虚线
	if trail_pts.size() >= 2:
		var entry := _make_poly_entry(trail_pts)
		var tot := float(entry["total_len"])
		if tot > 0.015:
			var step_n := clampi(int(round(tot / 0.026)), 3, 9)
			for i in range(1, step_n + 1):
				var frac := float(i) / float(step_n + 1)
				var smp := _sample_poly(entry, frac)
				var pt_w: Vector2 = smp["pos"]
				if pt_w.distance_to(player_norm) < 0.014:
					continue
				var sp: Vector2 = w2s.call(pt_w)
				var alpha := (0.28 + 0.34 * frac) * (0.72 + 0.28 * sin(_t * 3.8 - float(i) * 0.7))
				canvas.draw_circle(sp, (2.2 + 0.8 * frac) * eff_k, Color(0.96, 0.86, 0.56, alpha))
				canvas.draw_arc(sp, (3.2 + 0.8 * frac) * eff_k, 0.0, TAU, 10, Color(0.56, 0.24, 0.16, alpha * 0.55), maxf(0.8, 0.9 * eff_k), true)


func draw_characters_ysorted(
	canvas: CanvasItem,
	w2s: Callable,
	eff_k: float,
	ambient: String,
	font: Font,
	player_state: Dictionary,
	hover_npc_id: String,
	near_npc_id: String,
	zoom: float
) -> void:
	var items: Array = []
	for p in _crowd:
		items.append({"y": float((p["pos"] as Vector2).y), "kind": "crowd", "data": p})
	for n in _living_npcs:
		items.append({"y": float((n["pos"] as Vector2).y), "kind": "npc", "data": n})
	var pnorm: Vector2 = player_state.get("pos", Vector2(0.5, 0.5))
	items.append({"y": pnorm.y + 0.0005, "kind": "player", "data": player_state})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["y"]) < float(b["y"])
	)

	var chatter_budget := 2 if zoom > 1.12 else 0
	var used_tag_rects: Array[Rect2] = []
	var player_foot: Vector2 = w2s.call(pnorm)
	for item in items:
		var kind := str(item["kind"])
		var d: Dictionary = item["data"]
		if kind == "crowd":
			_draw_crowd_person(canvas, w2s.call(d["pos"]), eff_k, ambient, d)
		elif kind == "npc":
			var nid := str(d["npc_id"])
			var is_hi := (nid == hover_npc_id or nid == near_npc_id)
			var show_chat := false
			var chat_alpha := 0.0
			if chatter_budget > 0 and not is_hi:
				var cyc := fposmod(_t + float(d["chat_phase"]), 18.0)
				if cyc < 4.0:
					show_chat = true
					chat_alpha = sin((cyc / 4.0) * PI) * 0.90
					chatter_budget -= 1
			_draw_npc_person(canvas, w2s.call(d["pos"]), eff_k, ambient, font, d, is_hi, zoom, show_chat, chat_alpha, used_tag_rects, player_foot)
		else:
			_draw_player_person(canvas, player_foot, eff_k, ambient, font, d)


func _draw_shadow_ellipse(canvas: CanvasItem, foot: Vector2, rx: float, ry: float, alpha: float = 0.28) -> void:
	var pts := PackedVector2Array()
	for i in range(12):
		var a := float(i) * TAU / 12.0
		pts.append(foot + Vector2(cos(a) * rx, sin(a) * ry))
	canvas.draw_colored_polygon(pts, Color(0.08, 0.07, 0.05, alpha))


func _draw_umbrella(canvas: CanvasItem, top: Vector2, r: float, col: Color, k: float) -> void:
	var pts := PackedVector2Array()
	pts.append(top + Vector2(-r, 0.0))
	for i in range(9):
		var a := PI + (float(i) / 8.0) * PI
		pts.append(top + Vector2(cos(a) * r, sin(a) * r * 0.62))
	pts.append(top + Vector2(r, 0.0))
	canvas.draw_colored_polygon(pts, col)
	canvas.draw_polyline(pts, Color(0.36, 0.26, 0.16, 0.78), maxf(0.8, 0.9 * k), true)


func _draw_crowd_person(canvas: CanvasItem, foot: Vector2, k: float, ambient: String, d: Dictionary) -> void:
	var pz := float(d["pause_left"]) > 0.0
	var bob := 0.0 if pz else absf(sin(_t * 6.5 + float(d["phase"]))) * 1.4 * k
	var s := 0.74 * k
	_draw_shadow_ellipse(canvas, foot, 3.8 * s, 1.5 * s, 0.24)
	var robe: Color = d["robe"]
	var hip := foot + Vector2(0.0, -4.5 * s - bob)
	var head := foot + Vector2(0.0, -10.8 * s - bob)
	var body := PackedVector2Array([
		foot + Vector2(-2.7 * s, -bob * 0.4),
		foot + Vector2(2.7 * s, -bob * 0.4),
		hip + Vector2(2.2 * s, -4.2 * s),
		hip + Vector2(-2.2 * s, -4.2 * s),
	])
	canvas.draw_colored_polygon(body, robe)
	canvas.draw_circle(head, 2.3 * s, Color("#E7D0B0"))
	canvas.draw_circle(head + Vector2(0.0, -0.8 * s), 2.1 * s, Color("#2E2620"))
	if str(d["role"]) == "porter":
		var fdir := float(d["facing"])
		canvas.draw_line(hip + Vector2(-6.0 * s, -2.5 * s), hip + Vector2(6.0 * s, -2.5 * s), Color("#5E442A"), maxf(1.0, 1.2 * s), true)
		canvas.draw_circle(hip + Vector2(-6.0 * s, -0.8 * s), 1.8 * s, Color("#B59769"))
		canvas.draw_circle(hip + Vector2(6.0 * s * fdir, -0.8 * s), 1.8 * s, Color("#B59769"))
	elif str(d["role"]) == "guard":
		canvas.draw_line(foot + Vector2(3.5 * s, -1.0 * s), foot + Vector2(4.2 * s, -14.5 * s), Color("#554638"), maxf(1.0, 1.0 * s), true)
	if ambient == "mist_rain" and bool(d["umbrella"]):
		_draw_umbrella(canvas, head + Vector2(0.0, -1.8 * s), 6.2 * s, Color("#C8A878"), k)
	if ambient == "dusk" and bool(d["lantern"]):
		var lp := hip + Vector2(float(d["facing"]) * 4.4 * s, -1.8 * s)
		_draw_glow_dot(canvas, lp, 9.0 * k, Color(1.0, 0.72, 0.28, 0.48))
		canvas.draw_circle(lp, maxf(1.1, 1.5 * s), Color(1.0, 0.86, 0.48, 0.95))


func _draw_npc_person(
	canvas: CanvasItem,
	foot: Vector2,
	k: float,
	ambient: String,
	font: Font,
	d: Dictionary,
	is_hi: bool,
	zoom: float,
	show_chat: bool,
	chat_alpha: float,
	used_tag_rects: Array[Rect2],
	player_foot: Vector2
) -> void:
	var layer := str(d["layer"])
	var pinned := bool(d["pinned"])
	var moving := float(d["pause_left"]) <= 0.0
	var bob := absf(sin(_t * 6.0 + float(d["phase"]))) * (1.7 * k) if moving else 0.0
	var swing := sin(_t * 6.0 + float(d["phase"])) * (2.2 * k) if moving else 0.0
	var s := 1.05 * k
	var colors: Dictionary = d["colors"]
	var robe: Color = colors["robe"]
	var trim: Color = colors["trim"]
	var hat := str(colors["hat"])
	var facing := float(d["facing"])

	# 层级微环（贴地，轻盈辨识）
	var ring_col := Color("#C03B30") if (pinned or layer == "story_pin") else (Color("#3C7094") if layer == "onboard" else (Color("#C89B42") if layer == "resident" else Color("#538559")))
	var ring_a := 0.88 if (is_hi or pinned) else 0.46
	var rpts := PackedVector2Array()
	var rr := (7.8 if is_hi else 6.0) * s
	for i in range(16):
		var a := float(i) * TAU / 16.0
		rpts.append(foot + Vector2(cos(a) * rr, sin(a) * rr * 0.42))
	rpts.append(rpts[0])
	canvas.draw_polyline(rpts, Color(ring_col, ring_a), maxf(1.0, (1.8 if is_hi else 1.2) * k), true)
	if pinned:
		var pulse := 0.5 + 0.5 * sin(_t * 3.2)
		canvas.draw_arc(foot + Vector2(0.0, -10.0 * s), (12.0 + 3.0 * pulse) * k, 0.0, TAU, 20, Color(0.84, 0.24, 0.18, 0.34 - 0.18 * pulse), 1.4 * k, true)

	_draw_shadow_ellipse(canvas, foot, 5.2 * s, 2.1 * s, 0.30)

	# 双足
	canvas.draw_line(foot + Vector2(-1.6 * s, -2.5 * s), foot + Vector2(-1.6 * s - swing * 0.5, 0.0), Color("#2B231C"), maxf(1.3, 1.8 * s), true)
	canvas.draw_line(foot + Vector2(1.6 * s, -2.5 * s), foot + Vector2(1.6 * s + swing * 0.5, 0.0), Color("#2B231C"), maxf(1.3, 1.8 * s), true)

	# 宋制袍裙
	var top_y := -10.6 * s - bob
	var skirt := PackedVector2Array([
		foot + Vector2(-3.8 * s, -1.6 * s - bob * 0.3),
		foot + Vector2(3.8 * s, -1.6 * s - bob * 0.3),
		foot + Vector2(3.2 * s, top_y),
		foot + Vector2(-3.2 * s, top_y),
	])
	canvas.draw_colored_polygon(skirt, robe)
	canvas.draw_polyline(skirt, Color("#261E16", 0.65), maxf(0.8, 0.9 * k), true)
	# 腰带 / 领襟
	canvas.draw_line(foot + Vector2(-3.1 * s, -5.8 * s - bob * 0.6), foot + Vector2(3.1 * s, -5.8 * s - bob * 0.6), trim, maxf(1.0, 1.5 * s), true)
	canvas.draw_line(foot + Vector2(-1.5 * s, top_y), foot + Vector2(facing * 0.8 * s, -7.2 * s - bob * 0.7), trim, maxf(0.9, 1.2 * s), true)

	# 头部与衣冠
	var head := foot + Vector2(0.0, -13.6 * s - bob)
	canvas.draw_circle(head, 3.0 * s, Color("#EED4B2"))
	match hat:
		"futou":
			canvas.draw_rect(Rect2(head + Vector2(-2.9 * s, -4.0 * s), Vector2(5.8 * s, 2.8 * s)), Color("#231D18"), true)
			canvas.draw_line(head + Vector2(-7.2 * s, -2.5 * s), head + Vector2(7.2 * s, -2.5 * s), Color("#231D18"), maxf(1.2, 1.5 * s), true)
		"turban":
			canvas.draw_circle(head + Vector2(0.0, -1.4 * s), 3.3 * s, Color("#EFE3C8"))
			canvas.draw_arc(head + Vector2(0.0, -1.4 * s), 3.2 * s, PI * 0.9, TAU * 1.05, 10, Color("#B98A2F"), 1.0 * k, true)
		"bald":
			canvas.draw_arc(head, 3.0 * s, PI * 1.05, TAU * 0.95, 10, Color("#B69878"), 0.8 * k, true)
		"lady":
			canvas.draw_circle(head + Vector2(0.0, -1.7 * s), 3.0 * s, Color("#241E19"))
			canvas.draw_line(head + Vector2(-4.0 * s, -2.6 * s), head + Vector2(4.0 * s, -2.0 * s), Color("#D9AF4A"), 1.1 * k, true)
		_:
			canvas.draw_circle(head + Vector2(0.0, -1.2 * s), 2.7 * s, Color("#2E2620"))
			if hat == "cap":
				canvas.draw_rect(Rect2(head + Vector2(-2.2 * s, -4.2 * s), Vector2(4.4 * s, 2.0 * s)), Color("#2E2620"), true)

	if ambient == "mist_rain":
		_draw_umbrella(canvas, head + Vector2(0.0, -2.6 * s), 8.2 * s, Color("#C69B66"), k)
	if ambient == "dusk":
		var lp := foot + Vector2(facing * 5.6 * s, -7.2 * s - bob)
		_draw_glow_dot(canvas, lp, 12.0 * k, Color(1.0, 0.72, 0.30, 0.56))
		canvas.draw_circle(lp, maxf(1.4, 1.8 * s), Color(1.0, 0.90, 0.58, 0.95))

	# 漫游态 / 悬停 / 近身时浮现轻盈姓名微签（防与主角印或相邻 NPC 名签重叠）
	if font != null and (zoom > 1.12 or is_hi):
		var nname := str(d["name"])
		var fs := int(round(clampf(10.5 * k, 10.0, 14.0)))
		var tsz := font.get_string_size(nname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var tag_w := tsz.x + 10.0
		var tag_h := float(fs) + 5.0
		var tag_pos := head + Vector2(-tag_w * 0.5, -tag_h - (8.0 if ambient == "mist_rain" else 5.0) * s)
		var tr := Rect2(tag_pos, Vector2(tag_w, tag_h))
		var player_zone := Rect2(player_foot + Vector2(-14.0 * k, -42.0 * k), Vector2(28.0 * k, 46.0 * k))
		var tries := 0
		while tries < 4:
			var clash := tr.intersects(player_zone) and not is_hi
			if not clash:
				for prev_r in used_tag_rects:
					if tr.intersects(prev_r.grow(2.0)):
						clash = true
						break
			if not clash:
				break
			tag_pos.y -= (tag_h + 3.0)
			tr = Rect2(tag_pos, Vector2(tag_w, tag_h))
			tries += 1
		used_tag_rects.append(tr)
		canvas.draw_rect(tr, Color(0.09, 0.08, 0.065, 0.86 if is_hi else 0.72), true)
		canvas.draw_rect(tr, ring_col if is_hi else Color(ring_col, 0.78), false, (1.4 if is_hi else 1.0))
		canvas.draw_string(font, tag_pos + Vector2(5.0, float(fs) + 1.0), nname, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#F6EEDB"))

		if show_chat and chat_alpha > 0.08:
			var chat := str(d["chatter"])
			var cfs := int(round(clampf(9.5 * k, 9.0, 12.0)))
			var csz := font.get_string_size(chat, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs)
			var cw := csz.x + 10.0
			var ch := float(cfs) + 5.0
			var cp := tag_pos + Vector2((tag_w - cw) * 0.5, -ch - 4.0)
			var cr := Rect2(cp, Vector2(cw, ch))
			var chat_clash := false
			for prev_r in used_tag_rects:
				if cr.intersects(prev_r.grow(1.0)):
					chat_clash = true
					break
			if not chat_clash:
				used_tag_rects.append(cr)
				canvas.draw_rect(cr, Color(0.95, 0.90, 0.78, chat_alpha * 0.92), true)
				canvas.draw_rect(cr, Color(0.55, 0.42, 0.24, chat_alpha * 0.80), false, 1.0)
				canvas.draw_string(font, cp + Vector2(5.0, float(cfs) + 1.0), chat, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, Color(0.18, 0.14, 0.10, chat_alpha))


func _draw_player_person(canvas: CanvasItem, foot: Vector2, k: float, ambient: String, font: Font, st: Dictionary) -> void:
	var moving := bool(st.get("moving", false))
	var sprinting := bool(st.get("sprinting", false))
	var facing := float(st.get("facing", 1.0))
	var freq := 11.5 if sprinting else 8.2
	var bob := absf(sin(_t * freq)) * (2.4 * k) if moving else sin(_t * 2.2) * 0.5 * k
	var swing := sin(_t * freq) * (3.1 * k) if moving else 0.0
	var lean := facing * (1.8 * k if sprinting else (0.9 * k if moving else 0.0))
	var s := 1.24 * k

	# 极淡朱砂定位底环，确保全城一眼辨认主角
	var pulse := 0.5 + 0.5 * sin(_t * 2.8)
	var rpts := PackedVector2Array()
	var rr := (9.2 + 1.4 * pulse) * s
	for i in range(20):
		var a := float(i) * TAU / 20.0
		rpts.append(foot + Vector2(cos(a) * rr, sin(a) * rr * 0.42))
	rpts.append(rpts[0])
	canvas.draw_polyline(rpts, Color(0.76, 0.22, 0.18, 0.72), maxf(1.2, 1.8 * k), true)

	_draw_shadow_ellipse(canvas, foot, 6.2 * s, 2.5 * s, 0.34)

	# 暮色随身灯笼柔和光晕
	if ambient == "dusk":
		_draw_glow_dot(canvas, foot + Vector2(facing * 4.5 * s, -8.5 * s), 34.0 * k, Color(1.0, 0.74, 0.32, 0.34))

	# 双足
	canvas.draw_line(foot + Vector2(-1.9 * s, -3.0 * s), foot + Vector2(-1.9 * s - swing * 0.65, 0.0), Color("#231B15"), maxf(1.6, 2.1 * s), true)
	canvas.draw_line(foot + Vector2(1.9 * s, -3.0 * s), foot + Vector2(1.9 * s + swing * 0.65, 0.0), Color("#231B15"), maxf(1.6, 2.1 * s), true)

	# 青墨宋式襕衫 + 金褐腰带 + 白领
	var top_y := -11.4 * s - bob
	var robe_pts := PackedVector2Array([
		foot + Vector2(-4.4 * s, -1.8 * s - bob * 0.25),
		foot + Vector2(4.4 * s, -1.8 * s - bob * 0.25),
		foot + Vector2(3.8 * s + lean * 0.6, top_y),
		foot + Vector2(-3.8 * s + lean * 0.6, top_y),
	])
	canvas.draw_colored_polygon(robe_pts, Color("#2A4B5C"))
	canvas.draw_polyline(robe_pts, Color("#18252E"), maxf(1.0, 1.1 * k), true)
	# 白里衣襟 & 朱金腰带
	canvas.draw_line(foot + Vector2(-1.8 * s + lean * 0.5, top_y), foot + Vector2(facing * 1.4 * s + lean * 0.5, -7.2 * s - bob * 0.7), Color("#F2E8D0"), maxf(1.1, 1.5 * s), true)
	canvas.draw_line(foot + Vector2(-3.7 * s + lean * 0.35, -6.0 * s - bob * 0.5), foot + Vector2(3.7 * s + lean * 0.35, -6.0 * s - bob * 0.5), Color("#C9A14A"), maxf(1.2, 1.8 * s), true)
	# 背后小行囊
	var pack := Rect2(foot + Vector2(-facing * 5.2 * s + lean * 0.4, -10.5 * s - bob), Vector2(3.2 * s, 4.6 * s))
	canvas.draw_rect(pack, Color("#7A5230"), true)
	canvas.draw_rect(pack, Color("#D9AF4A"), false, 0.9 * k)

	# 头部与宋式巾帻
	var head := foot + Vector2(lean * 0.85, -14.6 * s - bob)
	canvas.draw_circle(head, 3.3 * s, Color("#F2D8B6"))
	canvas.draw_circle(head + Vector2(0.0, -1.4 * s), 3.1 * s, Color("#241E19"))
	canvas.draw_line(head + Vector2(-4.4 * s, -2.0 * s), head + Vector2(4.4 * s, -2.0 * s), Color("#241E19"), maxf(1.2, 1.5 * s), true)
	canvas.draw_line(head + Vector2(-facing * 2.8 * s, -2.2 * s), head + Vector2(-facing * 5.8 * s, -0.6 * s), Color("#B0302A"), maxf(1.1, 1.4 * s), true)

	if ambient == "mist_rain":
		_draw_umbrella(canvas, head + Vector2(0.0, -3.0 * s), 9.6 * s, Color("#B0302A"), k)
	if ambient == "dusk":
		var hand_p := foot + Vector2(facing * 6.8 * s + lean * 0.4, -7.8 * s - bob)
		canvas.draw_line(foot + Vector2(facing * 3.8 * s + lean * 0.3, -9.2 * s - bob), hand_p + Vector2(0.0, -2.0 * s), Color("#4A3524"), 1.0 * k, true)
		_draw_glow_dot(canvas, hand_p, 16.0 * k, Color(1.0, 0.78, 0.36, 0.65))
		canvas.draw_circle(hand_p, maxf(1.8, 2.2 * s), Color(1.0, 0.93, 0.68, 0.98))

	# 极简朱砂「己」小印角标悬浮头顶
	if font != null:
		var badge_p := head + Vector2(0.0, -(12.5 if ambient == "mist_rain" else 9.0) * s)
		var bh := 7.0 * clampf(k, 0.85, 1.25)
		var br := Rect2(badge_p - Vector2(bh, bh), Vector2(bh * 2.0, bh * 2.0))
		canvas.draw_rect(br, Color(0.69, 0.19, 0.16, 0.94), true)
		canvas.draw_rect(br, Color("#F6EEDB"), false, 1.1)
		var fs := int(round(clampf(10.0 * clampf(k, 0.85, 1.25), 9.0, 13.0)))
		var sz := font.get_string_size("己", HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		canvas.draw_string(font, badge_p + Vector2(-sz.x * 0.5, float(fs) * 0.36), "己", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#F6EEDB"))


func draw_atmosphere_and_sky(
	canvas: CanvasItem,
	w2s: Callable,
	eff_k: float,
	ambient: String,
	map_rect: Rect2,
	war_status: String
) -> void:
	var is_siege := war_status in ["besieged", "closed"]

	# 屋檐青烟（柔和飘散，战时减弱）
	var smoke_a := 0.08 if is_siege else 0.17
	for ch in _chimneys:
		var base: Vector2 = w2s.call(ch["pos"])
		var sc := float(ch["scale"]) * eff_k
		for pi in range(3):
			var cyc := fposmod(_t * 0.42 + float(ch["phase"]) + float(pi) * 0.34, 1.0)
			var ox := cyc * 14.0 * sc + sin(_t * 1.4 + float(pi) * 2.1 + float(ch["phase"])) * 4.5 * sc
			var oy := -cyc * 28.0 * sc
			var a := sin(cyc * PI) * smoke_a
			canvas.draw_circle(base + Vector2(ox, oy), (3.5 + cyc * 8.5) * sc, Color(0.92, 0.91, 0.87, a))

	# 暮色万家灯火柔光
	if ambient == "dusk":
		for ln in _lanterns:
			var lp: Vector2 = w2s.call(ln["pos"])
			if not map_rect.grow(36.0).has_point(lp):
				continue
			var fl := 0.86 + 0.14 * sin(_t * 2.8 + float(ln["phase"]))
			var ls := float(ln["size"]) * eff_k
			_draw_glow_dot(canvas, lp, 29.0 * ls, Color(1.0, 0.70, 0.28, 0.50 * fl))
			canvas.draw_circle(lp, maxf(1.6, 2.3 * ls), Color(1.0, 0.92, 0.62, 0.95 * fl))

	# 掠空飞鸟（白鹭/海鸥 V 阵）
	for fl in _birds:
		var lead: Vector2 = w2s.call(fl["pos"])
		var cnt := int(fl["count"])
		var ph := float(fl["phase"])
		for bi in range(cnt):
			var side := -1.0 if (bi % 2 == 1) else 1.0
			var rank := float((bi + 1) / 2)
			var bpos := lead + Vector2(-rank * 12.0 * eff_k, side * rank * 6.5 * eff_k)
			if not map_rect.grow(24.0).has_point(bpos):
				continue
			var wing := sin(_t * 5.8 + ph + float(bi) * 0.9) * 3.8 * eff_k
			var col := Color(0.18, 0.16, 0.14, 0.62) if ambient != "dusk" else Color(0.16, 0.10, 0.06, 0.72)
			canvas.draw_line(bpos + Vector2(-5.5 * eff_k, -wing), bpos, col, maxf(1.0, 1.2 * eff_k), true)
			canvas.draw_line(bpos, bpos + Vector2(5.5 * eff_k, -wing), col, maxf(1.0, 1.2 * eff_k), true)


func _draw_glow_dot(canvas: CanvasItem, center: Vector2, radius: float, mod_col: Color) -> void:
	if _glow_tex != null:
		canvas.draw_texture_rect(_glow_tex, Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)), false, mod_col)
	else:
		canvas.draw_circle(center, radius * 0.52, Color(mod_col.r, mod_col.g, mod_col.b, mod_col.a * 0.45))
