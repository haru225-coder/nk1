class_name SeaOcean3D
extends Node3D
## 2026 真 3D 径向多环嵌套海洋网格（无接缝极坐标指数环带，0 m → 8500 m 直抵物理地平线）。
## 与 SeaWaveField 同源同步 8 波段 Gerstner 涌浪、真实地理 SDF 纹理、太阳方向及船体尾迹。

const OCEAN_SHADER := "res://assets/shaders/sea3d/ocean_modern_2026.gdshader"

const RADIAL_SEGMENTS := 104
const RING_COUNT := 108
const MAX_RADIUS := 8500.0
const SNAP_STEP := 4.0

var mesh_inst: MeshInstance3D = null
var ocean_mat: ShaderMaterial = null
var wave_field = null
var _time: float = 0.0
var follow_target: Node3D = null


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


func bind_wave_field(wf) -> void:
	wave_field = wf
	if wave_field != null and ocean_mat != null:
		wave_field.apply_to_material(ocean_mat)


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
