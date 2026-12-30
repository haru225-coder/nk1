class_name SeaShip3D
extends Node3D
## 2026 真 3D 宋船实体：直入共享 3D 世界（脱离 SubViewport 纸片），四点 Gerstner 实时浮力、
## 风帆操舵机动与真实海岸线物理滑动碰撞。

const DEFAULT_MESH := "res://assets/ships/song_quanzhou.glb"
const SAIL_SHADER := "res://assets/shaders/song_sail.gdshader"
const TYPE_VISUAL_SCALES := {
	"sampan": 0.78,
	"pirate_boat": 0.86,
	"keel_boat": 0.92,
	"fu_ship_medium": 1.0,
	"sea_falcon": 1.04,
	"canton_ship": 1.12,
	"fu_ship_large": 1.24,
	"divine_ship": 1.35,
}

## 航向（弧度）：0 = 正北 (-Z)，PI/2 = 正东 (+X)，顺时针增加
var heading_rad: float = -0.68
var sail_gear: int = 1
const MAX_GEAR := 2
var speed: float = 0.0
var draft_offset_y: float = -0.28
var model_yaw_offset: float = PI
var sail_crimson: bool = false
var grounded_warning: bool = false
var current_depth_m: float = 35.0
var current_sdf_m: float = -500.0
var manual_control: bool = true

var _hull_yaw: Node3D = null
var _hull_float: Node3D = null
var _model_rig: Node3D = null
var _spray: CPUParticles3D = null
var _wave_field = null
var _geo = null
var _roll_cur: float = 0.0
var _pitch_cur: float = 0.0
var _y_cur: float = 0.0
var _steer_heel: float = 0.0
var _t_clock: float = 0.0
var _sail_mats: Array[ShaderMaterial] = []
var _sail_nodes: Array[Node3D] = []
var _sail_billow: float = 0.78


func setup(wf, geo, mesh_path: String = DEFAULT_MESH, crimson: bool = false) -> bool:
	_wave_field = wf
	_geo = geo
	sail_crimson = crimson

	if _hull_yaw != null:
		_hull_yaw.queue_free()
	_hull_yaw = Node3D.new()
	_hull_yaw.name = "HullYaw"
	add_child(_hull_yaw)

	_hull_float = Node3D.new()
	_hull_float.name = "HullFloat"
	_hull_yaw.add_child(_hull_float)

	var packed := load(mesh_path) as PackedScene
	if packed == null:
		push_error("SeaShip3D: 无法加载船模 %s" % mesh_path)
		return false
	var rig := packed.instantiate()
	rig.name = "Model"
	rig.rotation.y = model_yaw_offset
	rig.position.y = draft_offset_y
	_hull_float.add_child(rig)
	_model_rig = rig
	_sail_nodes.clear()
	_sail_mats.clear()
	# 隐藏模型自带静态纸片阴影，避免与 4-split PSSM 实时太阳阴影重影
	var baked_sh := rig.get_node_or_null("Shadow") as Node3D
	if baked_sh != null:
		baked_sh.visible = false
	_paint_sails(rig)
	_build_bow_spray()
	_apply_transform_immediate()
	return true


func set_ship_type_scale(type_id: String) -> void:
	if _model_rig == null:
		return
	var k := type_id.strip_edges().to_lower()
	var sc := clampf(float(TYPE_VISUAL_SCALES.get(k, 1.0)), 0.75, 1.38)
	_model_rig.scale = Vector3.ONE * sc


func _paint_sails(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var is_sail := (node.name == "Sails")
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat == null:
					continue
				if str(mat.resource_name) == "Sail" or node.name == "Sails":
					is_sail = true
					var sh := load(SAIL_SHADER) as Shader
					if sh == null:
						continue
					var sm := ShaderMaterial.new()
					sm.shader = sh
					var col := Color(0.62, 0.08, 0.07, 1.0) if sail_crimson else Color(0.95, 0.89, 0.74, 1.0)
					sm.set_shader_parameter("sail_color", col)
					mi.set_surface_override_material(i, sm)
					_sail_mats.append(sm)
			if is_sail and not _sail_nodes.has(mi):
				mi.set_meta("base_scale", mi.scale)
				mi.set_meta("base_rot_y", mi.rotation.y)
				_sail_nodes.append(mi)
	for c in node.get_children():
		_paint_sails(c)


func _build_bow_spray() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_spray = CPUParticles3D.new()
	_spray.name = "BowSpray3D"
	_spray.amount = 42
	_spray.lifetime = 0.55
	_spray.local_coords = false
	_spray.emitting = false
	_spray.position = Vector3(0.0, 0.35, -4.9)
	_spray.direction = Vector3(0.0, 0.72, 0.48)
	_spray.spread = 58.0
	_spray.initial_velocity_min = 1.6
	_spray.initial_velocity_max = 3.8
	_spray.gravity = Vector3(0.0, -9.8, 0.0)
	_spray.scale_amount_min = 0.08
	_spray.scale_amount_max = 0.22
	var mesh := SphereMesh.new()
	mesh.radius = 0.30
	mesh.height = 0.42
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.94, 0.96, 0.96, 0.38)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.55
	mesh.material = m
	_spray.mesh = mesh
	_hull_yaw.add_child(_spray)


func get_forward_xz() -> Vector2:
	return Vector2(sin(heading_rad), -cos(heading_rad)).normalized()


func get_forward_3d() -> Vector3:
	return Vector3(sin(heading_rad), 0.0, -cos(heading_rad)).normalized()


func set_gear(g: int) -> void:
	sail_gear = clampi(g, 0, MAX_GEAR)


func set_ocean_time(t: float) -> void:
	_t_clock = t


func _apply_transform_immediate() -> void:
	if _hull_yaw == null or _hull_float == null:
		return
	_hull_yaw.rotation.y = -heading_rad
	_hull_float.rotation.x = _pitch_cur
	_hull_float.rotation.z = _roll_cur + _steer_heel
	_hull_float.position.y = _y_cur


func _unhandled_input(event: InputEvent) -> void:
	if not manual_control:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_W or event.keycode == KEY_UP:
			sail_gear = mini(sail_gear + 1, MAX_GEAR)
		elif event.keycode == KEY_S or event.keycode == KEY_DOWN:
			sail_gear = maxi(sail_gear - 1, 0)


func step_physics(delta: float, steer_input: float, ocean_t: float) -> void:
	_t_clock = ocean_t
	var dt := maxf(delta, 0.0)

	# 1. 地形与水深采样
	if _geo != null and bool(_geo.is_baked):
		var tinfo: Dictionary = _geo.sample_terrain(global_position.x, global_position.z)
		current_sdf_m = float(tinfo["sdf_m"])
		current_depth_m = float(tinfo["depth_m"])
	else:
		current_sdf_m = -1000.0
		current_depth_m = 35.0
	grounded_warning = current_sdf_m > -65.0

	# 2. 转向与风帆受风机动
	var turn_rate := 0.58 * (0.48 + 0.52 * clampf(speed / 7.5, 0.0, 1.0))
	heading_rad = wrapf(heading_rad + steer_input * turn_rate * dt, -PI, PI)

	var fwd_xz := get_forward_xz()
	var wind_eff := 1.0
	if _wave_field != null:
		var wd: Vector2 = _wave_field.wind_dir
		var align := fwd_xz.dot(wd) # +1 顺风 / 0 横风 / -1 顶风
		wind_eff = clampf(0.55 + 0.45 * align + 0.25 * (1.0 - absf(align)), 0.42, 1.25)

	var gear_speeds: Array[float] = [0.0, 5.4, 10.6]
	var gear_speed: float = gear_speeds[sail_gear]
	var shoal_damp := clampf((-current_sdf_m - 12.0) / 48.0, 0.25, 1.0)
	var target_spd: float = gear_speed * wind_eff * shoal_damp
	speed = lerpf(speed, target_spd, clampf(dt * 1.15, 0.0, 1.0))

	# 3. 位移与真实海岸线物理滑动碰撞（严禁穿山穿岛）
	var next_x := global_position.x + fwd_xz.x * speed * dt
	var next_z := global_position.z + fwd_xz.y * speed * dt
	if _geo != null and bool(_geo.is_baked):
		var safe_sdf := -16.0
		var ninfo: Dictionary = _geo.sample_terrain(next_x, next_z)
		var ns := float(ninfo["sdf_m"])
		if ns > safe_sdf:
			var g: Vector2 = ninfo["grad_xz"]
			if g.length_squared() < 1e-4:
				g = (Vector2(next_x, next_z) - Vector2(global_position.x, global_position.z)).normalized()
			var push := ns - safe_sdf + 1.5
			next_x -= g.x * push
			next_z -= g.y * push
			speed *= 0.42
			# 若仍处于安全线内则退回上一位置
			var chk: Dictionary = _geo.sample_terrain(next_x, next_z)
			if float(chk["sdf_m"]) > safe_sdf:
				next_x = global_position.x - g.x * 2.0
				next_z = global_position.z - g.y * 2.0
				speed *= 0.25
	global_position.x = next_x
	global_position.z = next_z

	# 4. 四点 Gerstner 实时浮力耦合
	var shallow_k := clampf((-current_sdf_m - 10.0) / 130.0, 0.22, 1.0)
	if _wave_field != null:
		var fwd3 := get_forward_3d()
		var right3 := Vector3(-fwd3.z, 0.0, fwd3.x)
		var p := global_position
		var y_bow: float = _wave_field.sample_surface_y(p.x + fwd3.x * 3.8, p.z + fwd3.z * 3.8, ocean_t, shallow_k)
		var y_stn: float = _wave_field.sample_surface_y(p.x - fwd3.x * 3.8, p.z - fwd3.z * 3.8, ocean_t, shallow_k)
		var y_prt: float = _wave_field.sample_surface_y(p.x - right3.x * 1.55, p.z - right3.z * 1.55, ocean_t, shallow_k)
		var y_stb: float = _wave_field.sample_surface_y(p.x + right3.x * 1.55, p.z + right3.z * 1.55, ocean_t, shallow_k)
		var avg_y := (y_bow + y_stn + y_prt + y_stb) * 0.25
		var target_pitch := atan2(y_bow - y_stn, 7.6) * 0.72
		var target_roll := atan2(y_prt - y_stb, 3.1) * 0.62
		var k_f := clampf(dt * 4.5, 0.0, 1.0)
		_y_cur = lerpf(_y_cur, avg_y, k_f)
		_pitch_cur = lerpf(_pitch_cur, target_pitch, k_f)
		_roll_cur = lerpf(_roll_cur, target_roll, k_f)

	var target_heel := -steer_input * clampf(speed / 10.0, 0.0, 1.0) * 0.085
	_steer_heel = lerpf(_steer_heel, target_heel, clampf(dt * 3.2, 0.0, 1.0))

	# 5. 动态帆态升降与受风鼓胀（停帆收拢 / 半帆巡航 / 满帆鼓胀）
	var target_billow := 0.25 if sail_gear == 0 else (0.78 if sail_gear == 1 else (1.0 + clampf((wind_eff - 0.8) * 0.25, -0.05, 0.14)))
	_sail_billow = lerpf(_sail_billow, target_billow, clampf(dt * 3.8, 0.0, 1.0))
	var sail_sy := lerpf(0.62, 1.04, clampf((_sail_billow - 0.25) / 0.80, 0.0, 1.0))
	var sail_sz := lerpf(0.92, 1.10, clampf((_sail_billow - 0.25) / 0.80, 0.0, 1.0))
	for sn in _sail_nodes:
		if sn != null and is_instance_valid(sn):
			var bs: Vector3 = sn.get_meta("base_scale", Vector3.ONE)
			sn.scale = Vector3(bs.x, bs.y * sail_sy, bs.z * sail_sz)

	_apply_transform_immediate()

	if _spray != null:
		_spray.emitting = speed > 3.2


func _physics_process(delta: float) -> void:
	if not manual_control:
		return
	var steer := 0.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer -= 1.0
	step_physics(delta, steer, _t_clock)


func get_buoyancy_state() -> Dictionary:
	return {
		"y": _y_cur,
		"pitch_deg": rad_to_deg(_pitch_cur),
		"roll_deg": rad_to_deg(_roll_cur),
		"heading_deg": fposmod(rad_to_deg(heading_rad), 360.0),
		"speed": speed,
		"sail_gear": sail_gear,
		"depth_m": current_depth_m,
		"sdf_m": current_sdf_m,
		"grounded_warning": grounded_warning,
	}
