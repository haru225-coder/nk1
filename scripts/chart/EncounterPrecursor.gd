class_name EncounterPrecursor
extends Node2D
## S3 遭遇前置轻量演出层（零 autoload 依赖，挂在 MapView SubViewport 内，z_index=8）。
## 风暴类：航线前方涌现墨色积云与电弧瞬闪；海寇/遇船类：远处海域浮现帆影与警示涟漪。
## 物理位于 SeaChart 顶层 UI 之下，绝不遮挡顶匾、罗盘、题记、比例尺与航向牌。

signal finished(skipped: bool)

const DURATION_STORM := 0.92
const DURATION_SAIL := 0.90

## 与 Voyage.EventKind 序号严格对齐：
## NONE=0 CALM=1 CURRENT=2 STORM=3 PIRATE=4 MERCHANT=5 DISCOVERY=6 MUTINY=7 SHOAL=8
## LOST=9 REQUISITION=10 YUAN_PATROL=11 REFUGEE=12 BLOCKADE=13 TREASURE=14
const KIND_STORM := 3
const KIND_PIRATE := 4
const KIND_MERCHANT := 5
const KIND_REQUISITION := 10
const KIND_YUAN_PATROL := 11
const KIND_REFUGEE := 12
const KIND_BLOCKADE := 13

var _active: bool = false
var _preview_mode: bool = false
var _kind: String = ""
var _anchor: Vector2 = Vector2.ZERO
var _heading: float = 0.0
var _zoom: float = 0.6
var _elapsed: float = 0.0
var _duration: float = DURATION_SAIL


static func classify_event_kind(kind: int) -> String:
	if kind == KIND_STORM:
		return "storm"
	if kind == KIND_PIRATE or kind == KIND_YUAN_PATROL or kind == KIND_BLOCKADE:
		return "sail_hostile"
	if kind == KIND_MERCHANT or kind == KIND_REQUISITION or kind == KIND_REFUGEE:
		return "sail_neutral"
	return ""


func start(kind_key: String, anchor_world: Vector2, heading_rad: float, cam_zoom: float) -> void:
	if kind_key == "":
		finished.emit(false)
		return
	_kind = kind_key
	_anchor = anchor_world
	_heading = heading_rad
	_zoom = maxf(cam_zoom, 0.25)
	_elapsed = 0.0
	_duration = DURATION_STORM if kind_key == "storm" else DURATION_SAIL
	_preview_mode = false
	_active = true
	visible = true
	queue_redraw()


func skip() -> void:
	if not _active:
		return
	_active = false
	_preview_mode = false
	visible = false
	queue_redraw()
	finished.emit(true)


func cancel() -> void:
	_active = false
	_preview_mode = false
	_kind = ""
	_elapsed = 0.0
	visible = false
	queue_redraw()


## 定格到指定进度（0..1），供截图探针捕获高辨识度预告相位
func set_preview_progress(kind_key: String, anchor_world: Vector2, heading_rad: float, cam_zoom: float, progress_01: float) -> void:
	_kind = kind_key
	_anchor = anchor_world
	_heading = heading_rad
	_zoom = maxf(cam_zoom, 0.25)
	_duration = DURATION_STORM if kind_key == "storm" else DURATION_SAIL
	_elapsed = clampf(progress_01, 0.0, 1.0) * _duration
	_preview_mode = true
	_active = false
	visible = (kind_key != "")
	queue_redraw()


func is_active() -> bool:
	return _active


func get_state() -> Dictionary:
	return {
		"active": _active,
		"preview": _preview_mode,
		"kind": _kind,
		"elapsed": _elapsed,
		"duration": _duration,
		"progress": 0.0 if _duration <= 0.0 else clampf(_elapsed / _duration, 0.0, 1.0),
		"anchor": _anchor,
	}


func _process(delta: float) -> void:
	if not _active or _preview_mode or delta <= 0.0:
		return
	_elapsed += minf(delta, 0.1)
	if _elapsed >= _duration:
		_elapsed = _duration
		_active = false
		visible = false
		queue_redraw()
		finished.emit(false)
		return
	queue_redraw()


func _draw() -> void:
	if not _active and not _preview_mode:
		return
	if _kind == "":
		return
	var t := 0.0 if _duration <= 0.0 else clampf(_elapsed / _duration, 0.0, 1.0)
	var inv_z := 1.0 / maxf(_zoom, 0.25)
	if _kind == "storm":
		_draw_storm(t, inv_z)
	elif _kind == "sail_hostile":
		_draw_sails(t, inv_z, true)
	elif _kind == "sail_neutral":
		_draw_sails(t, inv_z, false)


func _draw_storm(t: float, inv_z: float) -> void:
	var fade_in := smoothstep(0.0, 0.24, t)
	var fade_out := 1.0 - smoothstep(0.84, 1.0, t) * 0.35
	var alpha := clampf(fade_in * fade_out, 0.0, 1.0)
	var spread := (0.72 + 0.42 * smoothstep(0.0, 0.85, t)) * inv_z

	# 云底扩散波纹提示风涛骤起
	var wave_r := (42.0 + t * 56.0) * inv_z
	draw_arc(_anchor, wave_r, 0.0, TAU, 48, Color(0.12, 0.19, 0.26, 0.36 * (1.0 - t * 0.4) * alpha), 1.6 * inv_z, true)
	draw_arc(_anchor, wave_r * 0.72, 0.0, TAU, 40, Color(0.20, 0.30, 0.37, 0.26 * alpha), 1.0 * inv_z, true)

	# 局部电光晕（主闪 0.28..0.42，余闪 0.54..0.64）
	var flash := 0.0
	if t >= 0.28 and t <= 0.42:
		flash = 1.0 - absf((t - 0.35) / 0.07)
	elif t >= 0.54 and t <= 0.64:
		flash = 0.65 * (1.0 - absf((t - 0.59) / 0.05))
	flash = clampf(flash, 0.0, 1.0)

	if flash > 0.02:
		_draw_cloud_puff(_anchor + Vector2(0.0, -4.0) * inv_z, 86.0 * inv_z, 34.0 * inv_z, Color(0.88, 0.94, 0.98, 0.22 * flash))

	# 宋画横向泼墨积云（晕染椭圆叠层，告别硬边正圆）
	var ink_clouds := [
		[Vector2(-32.0, -2.0), 54.0, 22.0, Color(0.11, 0.15, 0.20, 0.28)],
		[Vector2(34.0, -6.0), 50.0, 20.0, Color(0.11, 0.15, 0.20, 0.26)],
		[Vector2(-10.0, -14.0), 62.0, 26.0, Color(0.07, 0.11, 0.16, 0.42)],
		[Vector2(16.0, -10.0), 48.0, 21.0, Color(0.08, 0.12, 0.17, 0.38)],
		[Vector2(0.0, -2.0), 74.0, 28.0, Color(0.06, 0.09, 0.14, 0.32)],
		[Vector2(-18.0, -22.0), 38.0, 15.0, Color(0.18, 0.24, 0.30, 0.30)],
	]
	for pf in ink_clouds:
		var offset: Vector2 = pf[0]
		var rx := float(pf[1]) * spread
		var ry := float(pf[2]) * spread
		var col: Color = pf[3]
		var drift := Vector2(sin(t * 2.2 + offset.x * 0.05) * 4.0, cos(t * 1.8) * 2.0) * inv_z
		var pos := _anchor + offset * spread + drift
		_draw_cloud_puff(pos, rx * 1.25, ry * 1.25, Color(col.r, col.g, col.b, col.a * 0.45 * alpha))
		_draw_cloud_puff(pos, rx, ry, Color(col.r, col.g, col.b, col.a * alpha))
		_draw_cloud_puff(pos + Vector2(0.0, -ry * 0.22), rx * 0.65, ry * 0.58, Color(col.r * 0.85, col.g * 0.85, col.b * 0.90, col.a * 0.65 * alpha))

	# 斜向淡墨急雨丝
	var rain_col := Color(0.20, 0.28, 0.35, 0.48 * alpha)
	for i in range(11):
		var rx := (float(i) - 5.0) * 10.5 * inv_z
		var ry_base := (10.0 + fmod(t * 68.0 + float(i) * 9.0, 26.0)) * inv_z
		var p0 := _anchor + Vector2(rx, ry_base)
		var p1 := p0 + Vector2(-8.0, 18.0) * inv_z
		draw_line(p0, p1, rain_col, 1.25 * inv_z, true)

	# 纤细电弧折线
	if flash > 0.05:
		var bolt := PackedVector2Array([
			_anchor + Vector2(-2.0, -24.0) * inv_z,
			_anchor + Vector2(10.0, -6.0) * inv_z,
			_anchor + Vector2(-4.0, 6.0) * inv_z,
			_anchor + Vector2(8.0, 26.0) * inv_z,
		])
		var branch := PackedVector2Array([
			_anchor + Vector2(10.0, -6.0) * inv_z,
			_anchor + Vector2(18.0, 4.0) * inv_z,
			_anchor + Vector2(22.0, 14.0) * inv_z,
		])
		draw_polyline(bolt, Color(0.72, 0.88, 0.98, 0.45 * flash), 4.0 * inv_z, true)
		draw_polyline(bolt, Color(0.96, 0.99, 1.0, 0.95 * flash), 1.6 * inv_z, true)
		draw_polyline(branch, Color(0.92, 0.97, 1.0, 0.72 * flash), 1.1 * inv_z, true)


func _draw_cloud_puff(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var segs := 20
	for i in range(segs):
		var a := float(i) / float(segs) * TAU
		var wobble := 1.0 + 0.08 * sin(a * 3.0) + 0.05 * cos(a * 5.0)
		pts.append(center + Vector2(cos(a) * rx * wobble, sin(a) * ry * wobble))
	draw_colored_polygon(pts, col)


func _draw_sails(t: float, inv_z: float, hostile: bool) -> void:
	var fade_in := smoothstep(0.0, 0.32, t)
	var fade_out := 1.0 - smoothstep(0.86, 1.0, t) * 0.25
	var alpha := clampf(fade_in * fade_out, 0.0, 1.0)
	var rise := (1.0 - smoothstep(0.0, 0.65, t)) * 12.0 * inv_z

	# 海雾托底
	draw_circle(_anchor + Vector2(0.0, 8.0) * inv_z, 54.0 * inv_z, Color(0.74, 0.78, 0.78, 0.20 * alpha))
	draw_circle(_anchor + Vector2(0.0, 10.0) * inv_z, 34.0 * inv_z, Color(0.14, 0.19, 0.23, 0.16 * alpha))

	# 扩散警讯/水波涟漪
	var rip_col := Color(0.66, 0.20, 0.16, 0.62) if hostile else Color(0.20, 0.41, 0.50, 0.52)
	for k in range(2):
		var ph := fmod(t * 1.15 + float(k) * 0.45, 1.0)
		var rr := (22.0 + ph * 48.0) * inv_z
		draw_arc(_anchor + Vector2(0.0, 8.0) * inv_z, rr, 0.0, TAU, 48, Color(rip_col.r, rip_col.g, rip_col.b, rip_col.a * (1.0 - ph) * alpha), 1.7 * inv_z, true)

	# 3 艘错落的宋代硬帆船剪影
	var ships := [
		[Vector2(-28.0, 6.0), 0.78],
		[Vector2(26.0, 2.0), 0.72],
		[Vector2(0.0, 12.0), 1.05],
	]
	var hull_col := Color(0.11, 0.10, 0.09, 0.90 * alpha) if hostile else Color(0.28, 0.22, 0.16, 0.84 * alpha)
	var sail_col := Color(0.16, 0.14, 0.13, 0.86 * alpha) if hostile else Color(0.62, 0.52, 0.36, 0.82 * alpha)
	var rib_col := Color(0.46, 0.40, 0.34, 0.52 * alpha) if hostile else Color(0.28, 0.22, 0.16, 0.45 * alpha)
	var flag_col := Color(0.72, 0.20, 0.16, 0.95 * alpha) if hostile else Color(0.20, 0.44, 0.48, 0.78 * alpha)

	for sp in ships:
		var p := _anchor + (sp[0] as Vector2) * inv_z + Vector2(0.0, rise * float(sp[1]))
		var sc := float(sp[1]) * inv_z
		_draw_junk_silhouette(p, sc, hull_col, sail_col, rib_col, flag_col, hostile)


func _draw_junk_silhouette(base: Vector2, sc: float, hull_col: Color, sail_col: Color, rib_col: Color, flag_col: Color, hostile: bool) -> void:
	# 船身短弧
	var hull := PackedVector2Array([
		base + Vector2(-19.0, -3.0) * sc,
		base + Vector2(-13.0, 4.5) * sc,
		base + Vector2(13.0, 4.5) * sc,
		base + Vector2(20.0, -4.5) * sc,
		base + Vector2(10.0, -1.0) * sc,
		base + Vector2(-10.0, -1.0) * sc,
	])
	draw_colored_polygon(hull, hull_col)

	# 主桅与硬帆
	draw_line(base + Vector2(0.0, -1.0) * sc, base + Vector2(0.0, -38.0) * sc, hull_col, maxf(1.2, 2.0 * sc), true)
	var main_sail := PackedVector2Array([
		base + Vector2(-1.0, -34.0) * sc,
		base + Vector2(14.0, -28.0) * sc,
		base + Vector2(16.0, -12.0) * sc,
		base + Vector2(10.0, -5.0) * sc,
		base + Vector2(-1.0, -6.0) * sc,
	])
	draw_colored_polygon(main_sail, sail_col)
	for ry in [-28.0, -22.0, -16.0, -10.0]:
		draw_line(base + Vector2(-1.0, ry) * sc, base + Vector2(13.5, ry + 1.5) * sc, rib_col, maxf(0.8, 1.0 * sc), true)

	# 偏帆
	draw_line(base + Vector2(-11.0, -1.0) * sc, base + Vector2(-11.0, -24.0) * sc, hull_col, maxf(1.0, 1.5 * sc), true)
	var fore_sail := PackedVector2Array([
		base + Vector2(-11.0, -22.0) * sc,
		base + Vector2(-2.0, -17.0) * sc,
		base + Vector2(-3.0, -7.0) * sc,
		base + Vector2(-11.0, -7.0) * sc,
	])
	draw_colored_polygon(fore_sail, sail_col)

	# 桅顶小旗（敌意船影用朱砂三角旗）
	var flag_pts := PackedVector2Array([
		base + Vector2(0.0, -38.0) * sc,
		base + Vector2(-11.0 if hostile else 9.0, -35.0) * sc,
		base + Vector2(0.0, -31.5) * sc,
	])
	draw_colored_polygon(flag_pts, flag_col)
