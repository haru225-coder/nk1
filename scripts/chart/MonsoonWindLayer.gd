class_name MonsoonWindLayer
extends Node2D
## 独立海域流动季风层（S1）：按 ne / sw / calm 三态在海面绘制淡墨细风纹与稀疏薄云影。
## 零 autoload 依赖、严格纯只读，依托 mapdata 陆地掩膜确保风纹不压内陆山川。

const GRID_W := 128
const GRID_H := 135
const SEA_ALPHA_THRESHOLD := 0.35

var monsoon_state: String = "calm"
var wind_bearing: float = -1.0
var wind_strength: float = 0.3
var enabled: bool = true
var phase: float = 0.0

var _map_size: Vector2 = Vector2(4096.0, 4318.0)
var _sea_grid: PackedByteArray = PackedByteArray()
var _has_mask: bool = false
var _view_rect: Rect2 = Rect2(0.0, 0.0, 4096.0, 4318.0)
var _zoom: float = 0.6

var _last_streams: Array = []
var _last_clouds: Array = []
var _last_dir: Vector2 = Vector2.RIGHT
var _last_land_hits: int = 0


func configure(p_map_size: Vector2, mapdata_img: Image = null) -> void:
	_map_size = p_map_size if (p_map_size.x > 0.0 and p_map_size.y > 0.0) else Vector2(4096.0, 4318.0)
	_sea_grid.clear()
	_has_mask = false
	if mapdata_img == null or mapdata_img.is_empty():
		return
	var img := mapdata_img
	if img.is_compressed():
		img = img.duplicate() as Image
		img.decompress()
	var iw := img.get_width()
	var ih := img.get_height()
	if iw <= 0 or ih <= 0:
		return

	var raw := PackedByteArray()
	raw.resize(GRID_W * GRID_H)
	var sea_cnt := 0
	for gy in range(GRID_H):
		var py := clampi(int((float(gy) + 0.5) / float(GRID_H) * float(ih)), 0, ih - 1)
		for gx in range(GRID_W):
			var px := clampi(int((float(gx) + 0.5) / float(GRID_W) * float(iw)), 0, iw - 1)
			var is_sea := img.get_pixel(px, py).a < SEA_ALPHA_THRESHOLD
			raw[gy * GRID_W + gx] = 1 if is_sea else 0
			if is_sea:
				sea_cnt += 1

	# 轻微保守内缩：贴近陆地 1 格的边界视为非开放海面，避免长弧风纹扫上岸线。
	_sea_grid.resize(GRID_W * GRID_H)
	for gy in range(GRID_H):
		for gx in range(GRID_W):
			if raw[gy * GRID_W + gx] == 0:
				_sea_grid[gy * GRID_W + gx] = 0
				continue
			var ok := 1
			for oy in range(-1, 2):
				var ny := gy + oy
				if ny < 0 or ny >= GRID_H:
					continue
				for ox in range(-1, 2):
					var nx := gx + ox
					if nx < 0 or nx >= GRID_W:
						continue
					if raw[ny * GRID_W + nx] == 0:
						ok = 0
						break
				if ok == 0:
					break
			_sea_grid[gy * GRID_W + gx] = ok
	_has_mask = true


func set_monsoon(state: String, bearing_deg: float, strength: float = 0.8) -> void:
	var norm_state := _normalize_state(state, bearing_deg)
	monsoon_state = norm_state
	wind_bearing = bearing_deg
	wind_strength = clampf(strength, 0.0, 1.0)
	_recompute()
	if DisplayServer.get_name() != "headless":
		queue_redraw()


func set_enabled(on: bool) -> void:
	enabled = on
	visible = on
	_recompute()
	if DisplayServer.get_name() != "headless":
		queue_redraw()


func set_view_state(view_rect: Rect2, cam_zoom: float) -> void:
	_view_rect = view_rect
	_zoom = maxf(cam_zoom, 0.15)


func step_phase(delta: float) -> void:
	var speed := 0.22 if monsoon_state == "calm" else (0.55 + 0.35 * wind_strength)
	phase += delta * speed
	if enabled:
		_recompute()
		if DisplayServer.get_name() != "headless":
			queue_redraw()


func is_sea_world(world_pos: Vector2) -> bool:
	if world_pos.x < 0.0 or world_pos.y < 0.0 or world_pos.x >= _map_size.x or world_pos.y >= _map_size.y:
		return false
	if not _has_mask:
		return true
	var gx := clampi(int(world_pos.x / _map_size.x * float(GRID_W)), 0, GRID_W - 1)
	var gy := clampi(int(world_pos.y / _map_size.y * float(GRID_H)), 0, GRID_H - 1)
	return _sea_grid[gy * GRID_W + gx] == 1


static func _normalize_state(state: String, bearing_deg: float) -> String:
	var s := state.strip_edges().to_lower()
	if s in ["ne", "sw", "calm"]:
		return s
	if bearing_deg < 0.0:
		return "calm"
	var d_ne := absf(wrapf(bearing_deg - 225.0, -180.0, 180.0))
	var d_sw := absf(wrapf(bearing_deg - 45.0, -180.0, 180.0))
	return "ne" if d_ne <= d_sw else "sw"


static func _cell_hash(ui: int, vi: int, salt: int = 0) -> float:
	var n := (ui * 73856093) ^ (vi * 19349663) ^ (salt * 83492791)
	n = abs(n) % 10000
	return float(n) / 10000.0


func _px(screen_px: float) -> float:
	return screen_px / _zoom


func _recompute() -> void:
	_last_streams.clear()
	_last_clouds.clear()
	_last_land_hits = 0
	if not enabled or _view_rect.size.x <= 1.0 or _view_rect.size.y <= 1.0:
		return

	var eff_bearing := wind_bearing
	if monsoon_state == "ne" and eff_bearing < 0.0:
		eff_bearing = 225.0
	elif monsoon_state == "sw" and eff_bearing < 0.0:
		eff_bearing = 45.0
	elif monsoon_state == "calm":
		eff_bearing = 90.0

	var dir := Vector2(sin(deg_to_rad(eff_bearing)), -cos(deg_to_rad(eff_bearing))).normalized()
	var perp := Vector2(-dir.y, dir.x)
	_last_dir = dir

	var is_calm := (monsoon_state == "calm")
	var spacing := _px(120.0 if is_calm else 72.0)
	var base_len := _px(22.0 if is_calm else 42.0)
	var amp := _px(2.0 if is_calm else 4.2)

	var corners := [
		_view_rect.position,
		Vector2(_view_rect.end.x, _view_rect.position.y),
		_view_rect.end,
		Vector2(_view_rect.position.x, _view_rect.end.y),
	]
	var umin := INF
	var umax := -INF
	var vmin := INF
	var vmax := -INF
	for c in corners:
		var cv: Vector2 = c
		umin = minf(umin, cv.dot(dir))
		umax = maxf(umax, cv.dot(dir))
		vmin = minf(vmin, cv.dot(perp))
		vmax = maxf(vmax, cv.dot(perp))

	var u0 := int(floorf((umin - spacing * 1.5) / spacing))
	var u1 := int(ceilf((umax + spacing * 1.5) / spacing))
	var v0 := int(floorf((vmin - spacing * 1.5) / spacing))
	var v1 := int(ceilf((vmax + spacing * 1.5) / spacing))
	var shift := fmod(phase * spacing * 0.42, spacing)
	var view_pad := _view_rect.grow(spacing * 0.6)

	for vi in range(v0, v1 + 1):
		var stagger := 0.5 * spacing if (abs(vi) % 2 == 0) else 0.0
		for ui in range(u0, u1 + 1):
			var h := _cell_hash(ui, vi, 1)
			var h2 := _cell_hash(ui, vi, 2)
			# 平静期更稀疏，避免像有强风。
			if is_calm and h < 0.42:
				continue
			if (not is_calm) and h < 0.14:
				continue
			var jitter_v := (h2 - 0.5) * spacing * 0.42
			var center := dir * (float(ui) * spacing + shift + stagger) + perp * (float(vi) * spacing + jitter_v)
			if not view_pad.has_point(center):
				continue
			var seg_len := base_len * (0.72 + 0.56 * h)
			var p_start := center - dir * (seg_len * 0.5)
			var p_end := center + dir * (seg_len * 0.5)
			if not (is_sea_world(p_start) and is_sea_world(center) and is_sea_world(p_end)):
				continue
			var pts := PackedVector2Array()
			var curve_sign := -1.0 if h2 < 0.5 else 1.0
			var all_sea := true
			for k in range(5):
				var t := float(k) / 4.0
				var base := p_start.lerp(p_end, t)
				var wave := sin(t * PI) * amp * curve_sign
				var pt := base + perp * wave
				if not is_sea_world(pt):
					all_sea = false
					break
				pts.append(pt)
			if not all_sea:
				continue
			_last_streams.append({
				"points": pts,
				"alpha": (0.28 + 0.14 * h) if is_calm else (0.40 + 0.20 * h),
			})

	# 稀疏海面薄云影（随风缓缓漂移，严格检查中心位于海域）
	var c_spacing := _px(280.0 if is_calm else 210.0)
	var cu0 := int(floorf((umin - c_spacing) / c_spacing))
	var cu1 := int(ceilf((umax + c_spacing) / c_spacing))
	var cv0 := int(floorf((vmin - c_spacing) / c_spacing))
	var cv1 := int(ceilf((vmax + c_spacing) / c_spacing))
	var c_shift := fmod(phase * c_spacing * 0.16, c_spacing)
	for cvi in range(cv0, cv1 + 1):
		for cui in range(cu0, cu1 + 1):
			var ch := _cell_hash(cui, cvi, 7)
			if ch < (0.66 if is_calm else 0.48):
				continue
			var cc := dir * (float(cui) * c_spacing + c_shift) + perp * (float(cvi) * c_spacing + (ch - 0.5) * c_spacing * 0.35)
			if not _view_rect.grow(c_spacing * 0.5).has_point(cc):
				continue
			if not is_sea_world(cc):
				continue
			_last_clouds.append({
				"center": cc,
				"rx": _px(54.0 + 44.0 * ch),
				"ry": _px(22.0 + 16.0 * ch),
				"alpha": 0.10 if is_calm else 0.15,
			})

	# 自查陆地命中数（供探针断言）
	for st in _last_streams:
		var pts: PackedVector2Array = st["points"]
		if not (is_sea_world(pts[0]) and is_sea_world(pts[2]) and is_sea_world(pts[4])):
			_last_land_hits += 1
	for cl in _last_clouds:
		if not is_sea_world(cl["center"]):
			_last_land_hits += 1


func compute_visible_streams() -> Array:
	_recompute()
	return _last_streams


func get_last_stats() -> Dictionary:
	return {
		"state": monsoon_state,
		"stream_count": _last_streams.size(),
		"cloud_count": _last_clouds.size(),
		"land_hits": _last_land_hits,
		"dir": _last_dir,
	}


func _draw() -> void:
	if not enabled or _last_streams.is_empty() and _last_clouds.is_empty():
		return
	var is_calm := (monsoon_state == "calm")
	# 1. 海面稀疏薄云影（柔和淡白薄纱）
	for cl in _last_clouds:
		var c: Vector2 = cl["center"]
		var rx: float = float(cl["rx"])
		var ry: float = float(cl["ry"])
		var a: float = float(cl["alpha"]) * 0.55
		var col := Color(0.953, 0.925, 0.855, a)
		draw_set_transform(c, _last_dir.angle(), Vector2(1.0, ry / maxf(rx, 1.0)))
		draw_circle(Vector2.ZERO, rx, col)
		draw_circle(Vector2(rx * 0.28, -rx * 0.10), rx * 0.68, col)
		draw_circle(Vector2(-rx * 0.25, rx * 0.08), rx * 0.62, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 2. 淡墨石青季风细弧流线（克制不喧宾夺主；头尾淡、中段显）
	var base_rgb := Color(0.22, 0.32, 0.38) if is_calm else (Color(0.16, 0.31, 0.43) if monsoon_state == "ne" else Color(0.18, 0.37, 0.36))
	var w_mid := _px(1.35 if is_calm else 1.75)
	var w_end := _px(0.90 if is_calm else 1.15)
	for st in _last_streams:
		var pts: PackedVector2Array = st["points"]
		var a: float = float(st["alpha"]) * 0.82
		draw_line(pts[0], pts[1], Color(base_rgb, a * 0.50), w_end, true)
		draw_line(pts[1], pts[2], Color(base_rgb, a), w_mid, true)
		draw_line(pts[2], pts[3], Color(base_rgb, a), w_mid, true)
		draw_line(pts[3], pts[4], Color(base_rgb, a * 0.60), w_end, true)
		if not is_calm:
			var tip_dir := (pts[4] - pts[3]).normalized()
			var tip_perp := Vector2(-tip_dir.y, tip_dir.x)
			draw_line(pts[4], pts[4] - tip_dir * _px(5.2) + tip_perp * _px(2.8), Color(base_rgb, a * 0.85), w_end, true)
			draw_line(pts[4], pts[4] - tip_dir * _px(5.2) - tip_perp * _px(2.8), Color(base_rgb, a * 0.85), w_end, true)
