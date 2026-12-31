class_name SeaOcean3D
extends Node3D
## 2026 真 3D 径向多环嵌套海洋网格（无接缝极坐标指数环带，0 m → 8500 m 直抵物理地平线）。
## 与 SeaWaveField 同源同步 8 波段 Gerstner 涌浪、真实地理 SDF 纹理、太阳方向及船体尾迹。

const OCEAN_SHADER := "res://assets/shaders/sea3d/ocean_modern_2026.gdshader"

const RADIAL_SEGMENTS := 104
const RING_COUNT := 108
const MAX_RADIUS := 8500.0
const SNAP_STEP := 4.0
const MAX_REEF_POINTS := 8

## 风涛三档（1 起风 / 2 风涛 / 3 狂涛）对应的最低风强与浪花阈值增益
const STORM_WIND_BY_TIER := {1: 0.72, 2: 0.86, 3: 1.00}
const DEFAULT_FOAM := {"lo": 0.55, "hi": 0.90, "gain": 1.0}
const STORM_FOAM_BY_TIER := {
	1: {"lo": 0.50, "hi": 0.86, "gain": 1.10},
	2: {"lo": 0.44, "hi": 0.80, "gain": 1.25},
	3: {"lo": 0.38, "hi": 0.74, "gain": 1.40},
}

var mesh_inst: MeshInstance3D = null
var ocean_mat: ShaderMaterial = null
var wave_field = null
var _time: float = 0.0
var follow_target: Node3D = null

var _storm_tier: int = 0
var _storm_weight: float = 0.0
var _base_wind_strength: float = 0.58
var _base_wind_dir: Vector2 = Vector2(-0.62, 0.78)
var _wind_strength: float = 0.58
var _foam_crest_lo: float = 0.55
var _foam_crest_hi: float = 0.90
var _foam_gain: float = 1.0

var _shoal_tint_color: Color = Color(0.62, 0.58, 0.36)
var _shoal_depth_full: float = 0.0
var _shoal_depth_fade: float = 0.0
var _shoal_strength: float = 0.0
var _reef_pts: Array[Vector4] = []
var _reef_count: int = 0


func _init() -> void:
	_reset_reef_slots()


func _ready() -> void:
	_build_radial_mesh()


func _build_radial_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 指数分布环半径：近距 0..120m 细腻如丝，远距平滑伸向 8.5km 物理地平线
	var radii := PackedFloat32Array()
	radii.resize(RING_COUNT + 1)
	radii[0] = 0.0
	for ir in range(1, RING_COUNT + 1):
		var t := float(ir) / float(RING_COUNT)
		radii[ir] = MAX_RADIUS * (0.015 * t + 0.14 * t * t + 0.845 * pow(t, 3.6))

	var verts := PackedVector3Array()
	verts.resize((RING_COUNT + 1) * RADIAL_SEGMENTS)
	for ir in range(RING_COUNT + 1):
		var r := radii[ir]
		for ia in range(RADIAL_SEGMENTS):
			var ang := TAU * float(ia) / float(RADIAL_SEGMENTS)
			verts[ir * RADIAL_SEGMENTS + ia] = Vector3(cos(ang) * r, 0.0, sin(ang) * r)

	for ir in range(RING_COUNT):
		var row0 := ir * RADIAL_SEGMENTS
		var row1 := (ir + 1) * RADIAL_SEGMENTS
		for ia in range(RADIAL_SEGMENTS):
			var ia_next := (ia + 1) % RADIAL_SEGMENTS
			var a := verts[row0 + ia]
			var b := verts[row0 + ia_next]
			var c := verts[row1 + ia_next]
			var d := verts[row1 + ia]
			# Godot 4 正面绕序为 CW（从 +Y 俯看 ang 由 +X 向 +Z 顺时针增大）
			if ir == 0:
				st.set_normal(Vector3.UP)
				st.add_vertex(a)
				st.set_normal(Vector3.UP)
				st.add_vertex(d)
				st.set_normal(Vector3.UP)
				st.add_vertex(c)
			else:
				st.set_normal(Vector3.UP)
				st.add_vertex(a)
				st.set_normal(Vector3.UP)
				st.add_vertex(c)
				st.set_normal(Vector3.UP)
				st.add_vertex(b)

				st.set_normal(Vector3.UP)
				st.add_vertex(a)
				st.set_normal(Vector3.UP)
				st.add_vertex(d)
				st.set_normal(Vector3.UP)
				st.add_vertex(c)

	var mesh := st.commit()
	ocean_mat = ShaderMaterial.new()
	var sh := load(OCEAN_SHADER) as Shader
	if sh != null:
		ocean_mat.shader = sh

	mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "OceanSurface"
	mesh_inst.mesh = mesh
	mesh_inst.material_override = ocean_mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.extra_cull_margin = 16000.0
	mesh_inst.custom_aabb = AABB(Vector3(-12000, -100, -12000), Vector3(24000, 200, 24000))
	add_child(mesh_inst)
	_apply_material_state()


func bind_wave_field(wf) -> void:
	wave_field = wf
	if wave_field != null:
		var ws = wave_field.get("wind_strength")
		if ws != null:
			_base_wind_strength = clampf(float(ws), 0.08, 1.0)
		var wd = wave_field.get("wind_dir")
		if wd is Vector2 and (wd as Vector2).length_squared() > 1e-6:
			_base_wind_dir = (wd as Vector2).normalized()
		_wind_strength = _base_wind_strength
	if ocean_mat != null:
		if wave_field != null and wave_field.has_method("apply_to_material"):
			wave_field.apply_to_material(ocean_mat)
		_apply_material_state()


## 三档风涛（tier 0 恢复常态；weight 0..1 为叠加权重）
func set_storm_tier(tier: int, weight: float = 1.0) -> void:
	var t := clampi(tier, 0, 3)
	var w := 0.0 if t == 0 else clampf(weight, 0.0, 1.0)
	_storm_tier = t
	_storm_weight = w
	var target_wind := _base_wind_strength
	if t > 0:
		target_wind = maxf(_base_wind_strength, float(STORM_WIND_BY_TIER[t]))
	_wind_strength = lerpf(_base_wind_strength, target_wind, w)
	if wave_field != null and wave_field.has_method("configure"):
		wave_field.configure(_base_wind_dir, _wind_strength)
	var foam_target: Dictionary = DEFAULT_FOAM if t == 0 else STORM_FOAM_BY_TIER[t]
	_foam_crest_lo = lerpf(float(DEFAULT_FOAM["lo"]), float(foam_target["lo"]), w)
	_foam_crest_hi = lerpf(float(DEFAULT_FOAM["hi"]), float(foam_target["hi"]), w)
	_foam_gain = lerpf(float(DEFAULT_FOAM["gain"]), float(foam_target["gain"]), w)
	if ocean_mat != null:
		if wave_field != null and wave_field.has_method("apply_to_material"):
			wave_field.apply_to_material(ocean_mat)
		_apply_material_state()


func get_storm_tier() -> int:
	return _storm_tier


func get_storm_weight() -> float:
	return _storm_weight


func get_wind_strength() -> float:
	return _wind_strength


func get_foam_params() -> Dictionary:
	return {
		"foam_crest_lo": _foam_crest_lo,
		"foam_crest_hi": _foam_crest_hi,
		"foam_gain": _foam_gain,
	}


func set_shoal_params(tint_color: Color, depth_full: float = 1.2, depth_fade: float = 5.0, strength: float = 0.75) -> void:
	_shoal_tint_color = tint_color
	_shoal_depth_full = maxf(depth_full, 0.0)
	_shoal_depth_fade = maxf(depth_fade, _shoal_depth_full)
	_shoal_strength = clampf(strength, 0.0, 1.0)
	_apply_material_state()


func set_reef_points(points: Array) -> void:
	_reset_reef_slots()
	var n := mini(points.size(), MAX_REEF_POINTS)
	for i in range(n):
		var item = points[i]
		if item is Vector4:
			_reef_pts[i] = item
		elif item is Dictionary:
			var d: Dictionary = item
			_reef_pts[i] = Vector4(float(d.get("x", 0.0)), float(d.get("z", 0.0)), float(d.get("r", 6.0)), float(d.get("w", 1.0)))
	_reef_count = n
	_apply_material_state()


func get_reef_points() -> Array[Vector4]:
	return _reef_pts.duplicate()


func get_reef_count() -> int:
	return _reef_count


func _reset_reef_slots() -> void:
	_reef_pts.clear()
	for _i in range(MAX_REEF_POINTS):
		_reef_pts.append(Vector4.ZERO)
	_reef_count = 0


func _apply_material_state() -> void:
	if ocean_mat == null:
		return
	ocean_mat.set_shader_parameter("wind_strength", _wind_strength)
	ocean_mat.set_shader_parameter("foam_crest_lo", _foam_crest_lo)
	ocean_mat.set_shader_parameter("foam_crest_hi", _foam_crest_hi)
	ocean_mat.set_shader_parameter("foam_gain", _foam_gain)
	ocean_mat.set_shader_parameter("shoal_tint_color", _shoal_tint_color)
	ocean_mat.set_shader_parameter("shoal_depth_full", _shoal_depth_full)
	ocean_mat.set_shader_parameter("shoal_depth_fade", _shoal_depth_fade)
	ocean_mat.set_shader_parameter("shoal_strength", _shoal_strength)
	ocean_mat.set_shader_parameter("reef_pts", _reef_pts)
	ocean_mat.set_shader_parameter("reef_count", float(_reef_count))


func bind_geo_height(geo) -> void:
	if geo == null or not bool(geo.is_baked) or ocean_mat == null:
		return
	ocean_mat.set_shader_parameter("geo_map", geo.geo_texture)
	ocean_mat.set_shader_parameter("geo_center", geo.baked_center)
	ocean_mat.set_shader_parameter("geo_half_extent", geo.baked_half_extent)
	ocean_mat.set_shader_parameter("geo_enabled", 1.0)


func sync_sky(sky_node) -> void:
	if sky_node == null or ocean_mat == null:
		return
	var p: Dictionary = sky_node.call("get_preset_data")
	ocean_mat.set_shader_parameter("sun_dir", sky_node.call("get_sun_direction"))
	ocean_mat.set_shader_parameter("sun_color", p["sun_color"])
	ocean_mat.set_shader_parameter("sky_reflect_zenith", p["sky_zenith"])
	ocean_mat.set_shader_parameter("sky_reflect_horizon", p["sky_horizon"])
	ocean_mat.set_shader_parameter("shallow_color", p["shallow_color"])
	ocean_mat.set_shader_parameter("mid_color", p["mid_color"])
	ocean_mat.set_shader_parameter("deep_color", p["deep_color"])


func sync_ship(pos: Vector3, fwd_xz: Vector2, speed: float) -> void:
	if ocean_mat == null:
		return
	ocean_mat.set_shader_parameter("ship_pos", pos)
	ocean_mat.set_shader_parameter("ship_fwd", fwd_xz)
	ocean_mat.set_shader_parameter("ship_speed", speed)


func set_ocean_time(t: float) -> void:
	_time = t
	if ocean_mat != null:
		ocean_mat.set_shader_parameter("u_time", _time)


func get_ocean_time() -> float:
	return _time


func _process(delta: float) -> void:
	_time += delta
	if ocean_mat != null:
		ocean_mat.set_shader_parameter("u_time", _time)
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	var anchor := Vector3.ZERO
	if cam != null:
		anchor = cam.global_position
	elif follow_target != null and is_instance_valid(follow_target):
		anchor = follow_target.global_position
	var sx := roundf(anchor.x / SNAP_STEP) * SNAP_STEP
	var sz := roundf(anchor.z / SNAP_STEP) * SNAP_STEP
	global_position = Vector3(sx, 0.0, sz)
