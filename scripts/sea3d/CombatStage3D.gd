class_name CombatStage3D
extends Node
## B 线真 3D 物理海战舞台（Milestone 3D-2）。
## 复用 3D-1 共享物理海疆（SeaWaveField / SeaGeoHeight / SeaSky3D / SeaOcean3D / SeaCoastChunk3D / SeaShip3D / SeaCamera3D），
## 完全保持 WorldMap 既有 2D 战斗/AI/弹道/接舷/士气/HUD 与存档零改动。
## 受 CombatSwitches.combat_3d_stage 控制（默认 false，零开销休眠）；F8 可实时热切换 3D 舞台 ↔ 2D 战术视图。

const _Switches := preload("res://scripts/combat/CombatSwitches.gd")
const _WaveField := preload("res://scripts/sea3d/SeaWaveField.gd")
const _GeoHeight := preload("res://scripts/sea3d/SeaGeoHeight.gd")
const _Sky := preload("res://scripts/sea3d/SeaSky3D.gd")
const _Ocean := preload("res://scripts/sea3d/SeaOcean3D.gd")
const _Coast := preload("res://scripts/sea3d/SeaCoastChunk3D.gd")
const _Ship := preload("res://scripts/sea3d/SeaShip3D.gd")
const _Cam := preload("res://scripts/sea3d/SeaCamera3D.gd")

const NODE_NAME := "CombatStage3D"
const LAYER_NAME := "CombatStage3DLayer"
const SWITCH_KEY := "combat_3d_stage"
const PX_TO_3D := 0.044
const GEO_SCALE := 20.0
const HALF_EXTENT := 6400.0
const GRID_RES := 224

const SHIP_2D_VISUAL_NAMES := [
	"Sprite2D", "HullWater", "HullLight",
	"WakeParticles", "BowWaveLeft", "BowWaveRight",
	"SplinterParticles", "DamageFx", "DamageTag",
	"FoePennant", "OwnPennant",
	"FxFire", "FxFlood", "FxStrike", "HullSmoke",
]

const TYPE_SCALES := {
	"sampan": 0.72,
	"pirate_boat": 0.84,
	"keel_boat": 0.92,
	"fu_ship_medium": 1.0,
	"sea_falcon": 1.04,
	"canton_ship": 1.08,
	"fu_ship_large": 1.18,
	"divine_ship": 1.28,
}

var world: Node2D = null
var flagship_2d: Node2D = null
var pb: Dictionary = {}

var _enabled: bool = false
var _built: bool = false
var _layer: CanvasLayer = null
var _vp_container: SubViewportContainer = null
var _vp: SubViewport = null
var _root3d: Node3D = null
var _overlay: Control = null

var _wave_field = null
var _geo = null
var _sky: Node3D = null
var _ocean: Node3D = null
var _coast: Node3D = null
var _rig_cam: Node3D = null

var _loc_info: Dictionary = {}
var _origin_2d: Vector2 = Vector2.ZERO
var _origin_3d_xz: Vector2 = Vector2.ZERO
var _ocean_t: float = 0.0

## 2D instance_id → {node2d, ship3d, is_enemy, is_flagship, type_id, scale, y, pitch, roll, banner, fire_node, label_name}
var _ships: Dictionary = {}
## 2D instance_id → {node2d, mesh, trail, is_lob, is_fiery}
var _projectiles: Dictionary = {}
## 瞬态水柱/爆焰/黑烟 VFX 列表: [{root, age, dur, kind}]
var _vfx_list: Array = []
## 倾覆下沉中的 3D 船只列表: [{ship3d, age, dur, start_y, roll_dir}]
var _sinking_ships: Array = []
## 接舷钩缆 3D 线段节点
var _rope_meshes: Array = []
## 热切回 2D 所需的可见性还原表: instance_id → bool
var _hidden_restore: Dictionary = {}
var _tracked_world_ids: Dictionary = {}
var _cruise_cam_dist: float = 44.0
var _was_boarding: bool = false
var _offscreen_indicator_count: int = 0

var _font_res: Font = null
var _shared_sphere_mesh: SphereMesh = null
var _shared_bolt_mesh: BoxMesh = null
var _mat_stone: StandardMaterial3D = null
var _mat_fire: StandardMaterial3D = null
var _mat_bolt: StandardMaterial3D = null
var _mat_splash: StandardMaterial3D = null
var _mat_smoke: StandardMaterial3D = null
var _mat_rope: StandardMaterial3D = null
var _mat_banner: StandardMaterial3D = null


static func attach(p_world: Node2D, p_flagship: Node2D, p_pb: Dictionary = {}) -> Node:
	if p_world == null or not is_instance_valid(p_world):
		return null
	var have := p_world.get_node_or_null(NODE_NAME)
	if have != null:
		return have
	var st: Node = (load("res://scripts/sea3d/CombatStage3D.gd") as GDScript).new()
	st.name = NODE_NAME
	st.world = p_world
	st.flagship_2d = p_flagship
	st.pb = p_pb.duplicate(true)
	p_world.add_child(st)
	return st


static func of(p_world: Node) -> Node:
	if p_world == null or not is_instance_valid(p_world):
		return null
	return p_world.get_node_or_null(NODE_NAME)


## 纯静态海域经纬与天气预设映射（零 autoload 依赖、零全局随机流消耗）
static func sea_location_for(sea_name: String, region_id: String, weather: String) -> Dictionary:
	var sn := sea_name.strip_edges()
	var rid := region_id.strip_edges().to_lower()
	var w := weather.strip_edges().to_lower()
	var is_yashan := sn.find("崖山") >= 0
	var base := {"lon": 125.0, "lat": 29.0, "has_coast": false, "weather_preset": "clear"}

	if is_yashan:
		base = {"lon": 113.10, "lat": 22.12, "has_coast": true, "weather_preset": "yashan_fog"}
	elif rid == "min" or sn.find("泉州") >= 0 or sn.find("兴化") >= 0 or sn.find("福州") >= 0 or sn.find("漳州") >= 0:
		base = {"lon": 118.78, "lat": 24.78, "has_coast": true, "weather_preset": "clear"}
	elif rid == "penghu" or sn.find("澎湖") >= 0:
		base = {"lon": 119.48, "lat": 23.62, "has_coast": true, "weather_preset": "clear"}
	elif rid == "zhe" or sn.find("温州") >= 0 or sn.find("明州") >= 0 or sn.find("庆元") >= 0:
		base = {"lon": 122.25, "lat": 29.85, "has_coast": true, "weather_preset": "clear"}

	if not is_yashan:
		if w == "fog":
			base["weather_preset"] = "yashan_fog"
		elif w == "rain" or w == "overcast":
			base["weather_preset"] = "morning"
	return base


static func ship_scale_for(type_id: String) -> float:
	var k := type_id.strip_edges().to_lower()
	return float(TYPE_SCALES.get(k, 1.0))


func _ready() -> void:
	_font_res = load("res://assets/fonts/LXGWWenKai-Medium.ttf") as Font
	if _Switches.on(SWITCH_KEY):
		set_enabled(true)


func _exit_tree() -> void:
	_disconnect_world_signals()
	_restore_2d_visibility()
	for sk in _sinking_ships:
		var s3d: Node3D = sk.get("ship3d", null)
		if s3d != null and is_instance_valid(s3d):
			s3d.queue_free()
	_sinking_ships.clear()
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
		_layer = null


func _disconnect_world_signals() -> void:
	if world != null and is_instance_valid(world):
		if world.child_entered_tree.is_connected(_on_world_child_added):
			world.child_entered_tree.disconnect(_on_world_child_added)


func set_enabled(on: bool) -> void:
	if _enabled == on and (not on or _built):
		return
	_enabled = on
	if _enabled:
		if not _built:
			_build_stage()
		if _layer != null:
			_layer.visible = true
		_hide_2d_visuals()
		_sync_wind(0.0)
		_sync_ships(0.0)
		_sync_projectiles()
		_sync_boarding_ropes()
		if _rig_cam != null:
			_rig_cam.call("update_pose", 0.0, true)
		if _overlay != null:
			_overlay.queue_redraw()
	else:
		if _layer != null:
			_layer.visible = false
		_restore_2d_visibility()


func is_enabled() -> bool:
	return _enabled


func _build_stage() -> void:
	if world == null or not is_instance_valid(world):
		return
	_origin_2d = flagship_2d.global_position if flagship_2d != null and is_instance_valid(flagship_2d) else Vector2.ZERO

	var sea_name := str(pb.get("sea_name", "外海"))
	var region_id := ""
	var weather := "clear"
	var sea = world.call("sea_state") if world.has_method("sea_state") else null
	if sea != null:
		var r_v: Variant = sea.get("region_id")
		if r_v != null:
			region_id = str(r_v)
		var w_v: Variant = sea.get("weather")
		if w_v != null:
			weather = str(w_v)
	_loc_info = sea_location_for(sea_name, region_id, weather)

	# 1. 构建置于 WorldMap HUD CanvasLayer 之前的全屏 3D 层
	_layer = CanvasLayer.new()
	_layer.name = LAYER_NAME
	_layer.layer = 1
	world.add_child(_layer)
	var hud_layer := world.get_node_or_null("CanvasLayer")
	if hud_layer != null:
		world.move_child(_layer, hud_layer.get_index())

	_vp_container = SubViewportContainer.new()
	_vp_container.name = "Viewport3D"
	_vp_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_vp_container)

	_vp = SubViewport.new()
	_vp.name = "World3DVP"
	_vp.own_world_3d = true
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = false
	if DisplayServer.get_name() != "headless":
		_vp.msaa_3d = SubViewport.MSAA_2X
	_vp_container.add_child(_vp)

	_root3d = Node3D.new()
	_root3d.name = "Stage3DRoot"
	_vp.add_child(_root3d)

	# 2. 共享 3D 海疆内核
	_wave_field = _WaveField.new()
	_wave_field.configure(Vector2(-0.62, 0.78), 0.56)

	var has_coast := bool(_loc_info.get("has_coast", false))
	_origin_3d_xz = Vector2.ZERO
	if has_coast:
		_geo = _GeoHeight.new()
		if _geo.load_sources(float(_loc_info["lon"]), float(_loc_info["lat"]), GEO_SCALE):
			var bi: Dictionary = _geo.bake_region(0.0, 0.0, HALF_EXTENT, GRID_RES)
			# 将交战原点锚在足够开阔的深水航道，让真实海岸山脉与灯塔立于远方视野
			var target_xz := Vector2(0.0, 0.0)
			var qz_w: Vector2 = bi.get("quanzhou_world", Vector2(-360.0, -280.0))
			if str(sea_name).find("崖山") >= 0:
				target_xz = Vector2(220.0, 220.0)
			elif bool(_geo.sample_terrain(0.0, 0.0)["is_land"]) or float(_geo.sample_terrain(0.0, 0.0)["sdf_m"]) > -340.0:
				target_xz = qz_w + Vector2(560.0, 420.0)
			_origin_3d_xz = _geo.find_open_water_near(target_xz.x, target_xz.y, -340.0, 3200.0)
		else:
			has_coast = false
			_loc_info["has_coast"] = false

	_sky = _Sky.new()
	_sky.name = "SeaSky3D"
	_sky.set("current_preset", str(_loc_info.get("weather_preset", "clear")))
	_root3d.add_child(_sky)

	_ocean = _Ocean.new()
	_ocean.name = "SeaOcean3D"
	_root3d.add_child(_ocean)
	_ocean.bind_wave_field(_wave_field)
	if has_coast and _geo != null and bool(_geo.is_baked):
		_ocean.bind_geo_height(_geo)
	_ocean.sync_sky(_sky)

	if has_coast and _geo != null and bool(_geo.is_baked):
		_coast = _Coast.new()
		_coast.name = "SeaCoastChunk3D"
		_root3d.add_child(_coast)
		var anchor_w: Vector2 = _geo.lonlat_to_world(float(_loc_info["lon"]), float(_loc_info["lat"]))
		if sea_name.find("泉州") >= 0:
			anchor_w = _geo.lonlat_to_world(118.68, 24.87)
		_coast.build_from_geo(_geo, anchor_w)

	_init_shared_vfx_resources()

	# 3. 3D 船顶名牌投影覆盖层（位于 3D 画面之上、2D HUD 之下）
	_overlay = Control.new()
	_overlay.name = "Labels3DOverlay"
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_ship_labels)
	_layer.add_child(_overlay)

	# 4. 先发现并同步旗舰再绑定海战透视镜头
	_sync_ships(0.0)
	_rig_cam = _Cam.new()
	_rig_cam.name = "SeaCamera3D"
	_root3d.add_child(_rig_cam)
	var flag_entry: Variant = _ships.get(flagship_2d.get_instance_id(), null) if flagship_2d != null else null
	var cam_target: Node3D = flag_entry["ship3d"] if flag_entry is Dictionary else null
	if cam_target != null:
		_rig_cam.call("setup", cam_target, _wave_field)
		_rig_cam.call("set_orbit", 16.0, -18.0, 44.0, true)
		_ocean.follow_target = cam_target

	if not world.child_entered_tree.is_connected(_on_world_child_added):
		world.child_entered_tree.connect(_on_world_child_added)

	_built = true


func _init_shared_vfx_resources() -> void:
	_shared_sphere_mesh = SphereMesh.new()
	_shared_sphere_mesh.radius = 0.55
	_shared_sphere_mesh.height = 1.0
	_shared_bolt_mesh = BoxMesh.new()
	_shared_bolt_mesh.size = Vector3(0.22, 0.22, 1.8)

	_mat_stone = StandardMaterial3D.new()
	_mat_stone.albedo_color = Color(0.56, 0.52, 0.45)
	_mat_stone.roughness = 0.85

	_mat_fire = StandardMaterial3D.new()
	_mat_fire.albedo_color = Color(1.0, 0.55, 0.18)
	_mat_fire.emission_enabled = true
	_mat_fire.emission = Color(1.0, 0.42, 0.10)
	_mat_fire.emission_energy_multiplier = 4.6

	_mat_bolt = StandardMaterial3D.new()
	_mat_bolt.albedo_color = Color(0.92, 0.86, 0.68)
	_mat_bolt.emission_enabled = true
	_mat_bolt.emission = Color(0.85, 0.72, 0.42)
	_mat_bolt.emission_energy_multiplier = 0.85

	_mat_splash = StandardMaterial3D.new()
	_mat_splash.albedo_color = Color(0.93, 0.96, 0.96, 0.78)
	_mat_splash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_splash.roughness = 0.55

	_mat_smoke = StandardMaterial3D.new()
	_mat_smoke.albedo_color = Color(0.22, 0.20, 0.18, 0.72)
	_mat_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_smoke.roughness = 0.95

	_mat_rope = StandardMaterial3D.new()
	_mat_rope.albedo_color = Color(0.62, 0.48, 0.28)
	_mat_rope.roughness = 0.9

	_mat_banner = StandardMaterial3D.new()
	_mat_banner.albedo_color = Color(0.94, 0.92, 0.86)
	_mat_banner.roughness = 0.75
	_mat_banner.cull_mode = BaseMaterial3D.CULL_DISABLED


func _to_3d_xz(p2: Vector2) -> Vector2:
	var d := (p2 - _origin_2d) * PX_TO_3D
	return _origin_3d_xz + d


func _hide_node_once(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	if not (n is CanvasItem or n is CanvasLayer):
		return
	var id := n.get_instance_id()
	if not _hidden_restore.has(id):
		_hidden_restore[id] = bool(n.get("visible"))
	n.set("visible", false)


func _hide_2d_visuals() -> void:
	if world == null or not is_instance_valid(world):
		return
	for nm in ["Ocean", "CoastlineLayer", "SeaAtmosphere", "SeaHaze"]:
		var n := world.get_node_or_null(nm)
		if n != null:
			_hide_node_once(n)
	for c in world.get_children():
		if _is_ship_node(c):
			_hide_ship_2d_children(c as Node2D)
		elif c.has_method("weapon_id") and c is CanvasItem:
			_hide_node_once(c)


func _hide_ship_2d_children(s2d: Node2D) -> void:
	if s2d == null or not is_instance_valid(s2d):
		return
	for nm in SHIP_2D_VISUAL_NAMES:
		var ch := s2d.get_node_or_null(nm)
		if ch != null:
			_hide_node_once(ch)


func _restore_2d_visibility() -> void:
	for id in _hidden_restore.keys():
		var obj := instance_from_id(int(id))
		if obj != null and is_instance_valid(obj) and (obj is CanvasItem or obj is CanvasLayer):
			obj.set("visible", bool(_hidden_restore[id]))
	_hidden_restore.clear()


func _is_ship_node(c: Node) -> bool:
	if not (c is Node2D):
		return false
	if c == flagship_2d:
		return true
	var nm := String(c.name)
	return nm.begins_with("PirateShip") or nm.begins_with("EscortShip_")


func _on_world_child_added(n: Node) -> void:
	if not _enabled or not _built:
		return
	if n == null or not is_instance_valid(n):
		return
	var sfp := n.scene_file_path
	if sfp.ends_with("WaterSplash.tscn") and n is Node2D:
		var p2 := (n as Node2D).global_position
		_spawn_water_column(_to_3d_xz(p2))
		_hide_node_once(n)
	elif sfp.ends_with("ImpactExplosion.tscn") and n is Node2D:
		var p2 := (n as Node2D).global_position
		_spawn_impact_burst(_to_3d_xz(p2))
		_hide_node_once(n)
	elif n.has_method("weapon_id") and n is Node2D:
		_hide_node_once(n)
		_register_projectile(n as Node2D)


func _sync_wind(delta: float) -> void:
	if world == null or _wave_field == null:
		return
	var sea = world.call("sea_state") if world.has_method("sea_state") else null
	if sea == null:
		return
	var wt: Variant = sea.get("wind_to")
	var wdir := Vector2(-0.62, 0.78)
	if wt is Vector2 and (wt as Vector2).length_squared() > 1e-4:
		wdir = (wt as Vector2).normalized()
	var spd := float(sea.get("wind_speed")) if sea.get("wind_speed") != null else 72.0
	var strength := clampf(spd / 130.0, 0.14, 1.0)
	_wave_field.configure(wdir, strength)
	if _ocean != null:
		_ocean.bind_wave_field(_wave_field)
	_ocean_t += maxf(delta, 0.0)


func _sync_ships(delta: float) -> void:
	if world == null or _root3d == null:
		return
	var seen := {}
	for c in world.get_children():
		if not _is_ship_node(c):
			continue
		var n2 := c as Node2D
		if n2.is_queued_for_deletion():
			continue
		var id := n2.get_instance_id()
		seen[id] = true
		if _enabled:
			_hide_ship_2d_children(n2)
		if not _ships.has(id):
			_register_ship(n2)
		var entry: Dictionary = _ships[id]
		var s3d: Node3D = entry["ship3d"]
		var xz := _to_3d_xz(n2.global_position)
		var heading := n2.rotation
		var vel: Variant = n2.get("velocity")
		var spd_3d := (vel as Vector2).length() * PX_TO_3D if vel is Vector2 else 0.0
		_apply_ship_pose(entry, xz, heading, spd_3d, delta)
		if bool(entry["is_flagship"]) and _ocean != null:
			_ocean.sync_ship(s3d.global_position, Vector2(sin(heading), -cos(heading)).normalized(), spd_3d)

		# 同步降幡与火烟损毁态
		var struck := bool(n2.get("struck")) if n2.get("struck") != null else false
		var banner: MeshInstance3D = entry["banner"]
		if banner != null:
			banner.visible = struck
		var fire_lv := float(n2.get("fire_level")) if n2.get("fire_level") != null else 0.0
		var hp := float(n2.get("hull_hp")) if n2.get("hull_hp") != null else 100.0
		var hmax := float(n2.get("max_hp")) if n2.get("max_hp") != null else (float(n2.get("hull_max")) if n2.get("hull_max") != null else 100.0)
		var damaged_heavy := (hmax > 0.0 and hp / hmax < 0.35) or fire_lv > 0.12
		var fire_node: Node3D = entry["fire_node"]
		if fire_node != null:
			fire_node.visible = damaged_heavy
			for fc in fire_node.get_children():
				if fc is CPUParticles3D:
					(fc as CPUParticles3D).emitting = damaged_heavy

	# 清理已沉没/离场的 3D 船（平滑倾覆下沉，不再瞬时消失）
	var dead_ids: Array = []
	for id in _ships.keys():
		if not seen.has(id):
			dead_ids.append(id)
	for id in dead_ids:
		var entry: Dictionary = _ships[id]
		var s3d: Node3D = entry["ship3d"]
		if s3d != null and is_instance_valid(s3d):
			_spawn_water_column(Vector2(s3d.global_position.x, s3d.global_position.z), 1.8)
			_sinking_ships.append({
				"ship3d": s3d,
				"age": 0.0,
				"dur": 1.2,
				"start_y": float(entry.get("y", 0.0)),
				"roll_dir": 1.0 if (int(id) % 2 == 0) else -1.0,
			})
		_ships.erase(id)


func _register_ship(n2: Node2D) -> void:
	var is_flag := (n2 == flagship_2d)
	var is_enemy := String(n2.name).begins_with("PirateShip")
	var type_id := ""
	if is_flag:
		var fleet_n := get_node_or_null("/root/Fleet")
		var fs: Dictionary = fleet_n.call("flagship") if fleet_n != null and fleet_n.has_method("flagship") else {}
		type_id = str(fs.get("type", "fu_ship_medium"))
	else:
		var tv: Variant = n2.get("ship_type")
		if tv != null:
			type_id = str(tv)
	var sc := ship_scale_for(type_id)

	var s3d: Node3D = _Ship.new()
	s3d.name = "Ship3D_%s" % n2.name
	s3d.set("manual_control", false)
	_root3d.add_child(s3d)
	s3d.call("setup", _wave_field, _geo, _Ship.DEFAULT_MESH, is_enemy)
	s3d.scale = Vector3.ONE * sc

	# 桅顶素白降幡（平时隐藏，struck=true 时展开）
	var banner := MeshInstance3D.new()
	banner.name = "StrikeBanner3D"
	var bm := QuadMesh.new()
	bm.size = Vector2(2.6, 1.5)
	banner.mesh = bm
	banner.material_override = _mat_banner
	banner.position = Vector3(1.4, 5.4, 0.0)
	banner.visible = false
	var hull_yaw: Node3D = s3d.get_node_or_null("HullYaw") as Node3D
	if hull_yaw != null:
		hull_yaw.add_child(banner)

	# 3D 损毁火烟挂点（headless 不建粒子）
	var fire_node := Node3D.new()
	fire_node.name = "DamageFire3D"
	fire_node.visible = false
	s3d.add_child(fire_node)
	if DisplayServer.get_name() != "headless":
		var smoke := CPUParticles3D.new()
		smoke.amount = 18
		smoke.lifetime = 1.6
		smoke.position = Vector3(0.0, 2.8, 0.0)
		smoke.direction = Vector3(0.0, 1.0, 0.0)
		smoke.spread = 28.0
		smoke.initial_velocity_min = 1.4
		smoke.initial_velocity_max = 3.2
		smoke.gravity = Vector3(0.4, 1.2, 0.0)
		smoke.scale_amount_min = 0.55
		smoke.scale_amount_max = 1.25
		smoke.mesh = _shared_sphere_mesh
		smoke.material_override = _mat_smoke
		smoke.emitting = false
		fire_node.add_child(smoke)

	var disp_name := "旗舰" if is_flag else ""
	if not is_flag:
		var bn: Variant = n2.get("battle_name")
		var sn: Variant = n2.get("ship_name")
		disp_name = str(bn) if bn != null and str(bn) != "" else (str(sn) if sn != null else ("敌舰" if is_enemy else "护航"))

	_ships[n2.get_instance_id()] = {
		"node2d": n2,
		"ship3d": s3d,
		"is_flagship": is_flag,
		"is_enemy": is_enemy,
		"type_id": type_id,
		"scale": sc,
		"y": 0.0,
		"pitch": 0.0,
		"roll": 0.0,
		"banner": banner,
		"fire_node": fire_node,
		"label_name": disp_name,
	}


func _apply_ship_pose(entry: Dictionary, xz: Vector2, heading: float, spd: float, delta: float) -> void:
	var s3d: Node3D = entry["ship3d"]
	s3d.set("heading_rad", heading)
	s3d.set("speed", spd)
	var shallow_k := 1.0
	if _geo != null and bool(_geo.is_baked):
		var ti: Dictionary = _geo.sample_terrain(xz.x, xz.y)
		shallow_k = clampf((-float(ti["sdf_m"]) - 10.0) / 130.0, 0.25, 1.0)
	var y_cur := float(entry["y"])
	var pitch_cur := float(entry["pitch"])
	var roll_cur := float(entry["roll"])
	if _wave_field != null:
		var fwd3 := Vector3(sin(heading), 0.0, -cos(heading)).normalized()
		var right3 := Vector3(-fwd3.z, 0.0, fwd3.x)
		var sc := float(entry["scale"])
		var yb: float = _wave_field.sample_surface_y(xz.x + fwd3.x * 3.8 * sc, xz.y + fwd3.z * 3.8 * sc, _ocean_t, shallow_k)
		var ys: float = _wave_field.sample_surface_y(xz.x - fwd3.x * 3.8 * sc, xz.y - fwd3.z * 3.8 * sc, _ocean_t, shallow_k)
		var yp: float = _wave_field.sample_surface_y(xz.x - right3.x * 1.5 * sc, xz.y - right3.z * 1.5 * sc, _ocean_t, shallow_k)
		var yt: float = _wave_field.sample_surface_y(xz.x + right3.x * 1.5 * sc, xz.y + right3.z * 1.5 * sc, _ocean_t, shallow_k)
		var avg_y := (yb + ys + yp + yt) * 0.25
		var t_pitch := atan2(yb - ys, 7.6 * sc) * 0.65
		var t_roll := atan2(yp - yt, 3.0 * sc) * 0.55
		var kf := 1.0 if delta <= 0.0 else clampf(delta * 5.0, 0.0, 1.0)
		y_cur = lerpf(y_cur, avg_y, kf)
		pitch_cur = lerpf(pitch_cur, t_pitch, kf)
		roll_cur = lerpf(roll_cur, t_roll, kf)
	entry["y"] = y_cur
	entry["pitch"] = pitch_cur
	entry["roll"] = roll_cur

	s3d.global_position = Vector3(xz.x, 0.0, xz.y)
	var hull_yaw := s3d.get_node_or_null("HullYaw") as Node3D
	var hull_float := hull_yaw.get_node_or_null("HullFloat") as Node3D if hull_yaw != null else null
	if hull_yaw != null:
		hull_yaw.rotation.y = -heading
	if hull_float != null:
		hull_float.position.y = y_cur
		hull_float.rotation.x = pitch_cur
		hull_float.rotation.z = roll_cur


func _register_projectile(p2d: Node2D) -> void:
	var id := p2d.get_instance_id()
	if _projectiles.has(id) or _root3d == null:
		return
	var is_lob := bool(p2d.get("_lob")) if p2d.get("_lob") != null else false
	var is_fiery := bool(p2d.get("_fiery")) if p2d.get("_fiery") != null else false
	var mi := MeshInstance3D.new()
	mi.name = "Proj3D_%d" % id
	if is_lob:
		mi.mesh = _shared_sphere_mesh
		mi.material_override = _mat_fire if is_fiery else _mat_stone
		mi.scale = Vector3.ONE * (1.25 if is_fiery else 0.95)
	else:
		mi.mesh = _shared_bolt_mesh
		mi.material_override = _mat_fire if is_fiery else _mat_bolt
	_root3d.add_child(mi)
	_projectiles[id] = {
		"node2d": p2d,
		"mesh": mi,
		"is_lob": is_lob,
		"is_fiery": is_fiery,
	}


func _sync_projectiles() -> void:
	if world == null or _root3d == null:
		return
	var seen := {}
	for c in world.get_children():
		if not (c is Node2D) or not c.has_method("weapon_id"):
			continue
		var p2d := c as Node2D
		if p2d.is_queued_for_deletion():
			continue
		var id := p2d.get_instance_id()
		seen[id] = true
		if _enabled:
			_hide_node_once(p2d)
		if not _projectiles.has(id):
			_register_projectile(p2d)
		var pe: Dictionary = _projectiles[id]
		var now_lob := bool(p2d.get("_lob")) if p2d.get("_lob") != null else false
		var now_fiery := bool(p2d.get("_fiery")) if p2d.get("_fiery") != null else false
		var mi: MeshInstance3D = pe["mesh"]
		# child_entered_tree 早于 Cannonball._ready()：就绪后刷新抛射/火焰外观，防止火砲退化为细箭
		if now_lob != bool(pe["is_lob"]) or now_fiery != bool(pe["is_fiery"]):
			pe["is_lob"] = now_lob
			pe["is_fiery"] = now_fiery
			if now_lob:
				mi.mesh = _shared_sphere_mesh
				mi.material_override = _mat_fire if now_fiery else _mat_stone
				mi.scale = Vector3.ONE * (0.95 if now_fiery else 0.78)
			else:
				mi.mesh = _shared_bolt_mesh
				mi.material_override = _mat_fire if now_fiery else _mat_bolt
				mi.scale = Vector3.ONE
		var xz := _to_3d_xz(p2d.global_position)
		var h_2d := float(p2d.get("_height")) if p2d.get("_height") != null else 0.0
		var y3 := (2.4 + h_2d * PX_TO_3D * 1.55) if now_lob else 2.6
		var pos3 := Vector3(xz.x, y3, xz.y)
		mi.global_position = pos3
		if not now_lob:
			var dir_v: Variant = p2d.get("direction")
			if dir_v is Vector2 and (dir_v as Vector2).length_squared() > 1e-4:
				var d2 := dir_v as Vector2
				mi.rotation.y = -atan2(d2.x, -d2.y)
		# 火砲抛射动态残影尾迹（最多 4 枚渐小火星球；用 position 避免入树前写 global_position 报错）
		if now_lob and now_fiery:
			var trail: Array = pe.get("trail", [])
			if trail.is_empty() or pos3.distance_to((trail[0] as MeshInstance3D).position) > 0.95:
				var spark := MeshInstance3D.new()
				spark.mesh = _shared_sphere_mesh
				spark.material_override = _mat_fire
				spark.position = pos3
				spark.scale = Vector3.ONE * 0.56
				_root3d.add_child(spark)
				trail.push_front(spark)
				while trail.size() > 4:
					var old_sp: MeshInstance3D = trail.pop_back()
					if is_instance_valid(old_sp):
						old_sp.queue_free()
				for ti in range(trail.size()):
					var sp_n: MeshInstance3D = trail[ti]
					if is_instance_valid(sp_n):
						sp_n.scale = Vector3.ONE * maxf(0.16, 0.58 - float(ti) * 0.13)
				pe["trail"] = trail

	var dead: Array = []
	for id in _projectiles.keys():
		if not seen.has(id):
			dead.append(id)
	for id in dead:
		var pe: Dictionary = _projectiles[id]
		var mi: MeshInstance3D = pe["mesh"]
		if mi != null and is_instance_valid(mi):
			mi.queue_free()
		for sp in pe.get("trail", []):
			if sp is Node and is_instance_valid(sp):
				(sp as Node).queue_free()
		_projectiles.erase(id)


func _spawn_water_column(xz: Vector2, scale_mul: float = 1.0) -> void:
	if _root3d == null:
		return
	var r := Node3D.new()
	r.position = Vector3(xz.x, 0.2, xz.y)
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.65 * scale_mul
	cyl.bottom_radius = 0.72 * scale_mul
	cyl.height = 5.4 * scale_mul
	col.mesh = cyl
	col.material_override = _mat_splash
	col.position = Vector3(0.0, 2.5 * scale_mul, 0.0)
	r.add_child(col)
	_root3d.add_child(r)
	_vfx_list.append({"root": r, "age": 0.0, "dur": 0.75, "kind": "splash"})


func _spawn_impact_burst(xz: Vector2) -> void:
	if _root3d == null:
		return
	var r := Node3D.new()
	r.position = Vector3(xz.x, 2.4, xz.y)
	var core := MeshInstance3D.new()
	core.mesh = _shared_sphere_mesh
	core.material_override = _mat_fire
	core.scale = Vector3.ONE * 2.1
	r.add_child(core)
	_root3d.add_child(r)
	_vfx_list.append({"root": r, "age": 0.0, "dur": 0.55, "kind": "impact"})
	if DisplayServer.get_name() != "headless":
		var sm := Node3D.new()
		sm.position = Vector3(xz.x, 3.2, xz.y)
		var puff := MeshInstance3D.new()
		puff.mesh = _shared_sphere_mesh
		puff.material_override = _mat_smoke
		puff.scale = Vector3.ONE * 1.4
		sm.add_child(puff)
		_root3d.add_child(sm)
		_vfx_list.append({"root": sm, "age": 0.0, "dur": 0.95, "kind": "smoke"})
	if _rig_cam != null and _rig_cam.has_method("trigger_shake"):
		_rig_cam.call("trigger_shake", 0.35, 0.16)


func _tick_sinking_ships(delta: float) -> void:
	var keep: Array = []
	for sk in _sinking_ships:
		var s3d: Node3D = sk["ship3d"]
		if s3d == null or not is_instance_valid(s3d):
			continue
		var age := float(sk["age"]) + delta
		var dur := float(sk["dur"])
		if age >= dur:
			s3d.queue_free()
			continue
		sk["age"] = age
		var k := age / dur
		var hull_yaw := s3d.get_node_or_null("HullYaw") as Node3D
		var hull_float := hull_yaw.get_node_or_null("HullFloat") as Node3D if hull_yaw != null else null
		if hull_float != null:
			hull_float.position.y = float(sk["start_y"]) - 5.2 * k * k
			hull_float.rotation.z = deg_to_rad(52.0) * float(sk["roll_dir"]) * k
			hull_float.rotation.x = deg_to_rad(16.0) * k
		keep.append(sk)
	_sinking_ships = keep


func _tick_vfx(delta: float) -> void:
	var keep: Array = []
	for v in _vfx_list:
		var root_n: Node3D = v["root"]
		if root_n == null or not is_instance_valid(root_n):
			continue
		var age := float(v["age"]) + delta
		var dur := float(v["dur"])
		if age >= dur:
			root_n.queue_free()
			continue
		v["age"] = age
		var k := age / dur
		var vkind := str(v["kind"])
		if vkind == "splash":
			root_n.scale = Vector3(1.0 + k * 0.65, sin(k * PI) * 1.15 + 0.08, 1.0 + k * 0.65)
		elif vkind == "smoke":
			root_n.position.y += delta * 2.8
			root_n.scale = Vector3.ONE * (1.0 + k * 1.7)
		else:
			root_n.scale = Vector3.ONE * (0.65 + k * 1.8)
		keep.append(v)
	_vfx_list = keep


func _sync_boarding_ropes() -> void:
	for rm in _rope_meshes:
		if is_instance_valid(rm):
			rm.queue_free()
	_rope_meshes.clear()
	if world == null or not bool(world.get("boarding")):
		return
	var bt: Variant = world.get("boarding_target")
	if not (bt is Node2D) or flagship_2d == null:
		return
	var fe: Variant = _ships.get(flagship_2d.get_instance_id(), null)
	var be: Variant = _ships.get((bt as Node2D).get_instance_id(), null)
	if not (fe is Dictionary and be is Dictionary):
		return
	var a: Node3D = fe["ship3d"]
	var b: Node3D = be["ship3d"]
	var pa := a.global_position + Vector3(0.0, 2.2, 0.0)
	var pb_pos := b.global_position + Vector3(0.0, 2.2, 0.0)
	var ab := pb_pos - pa
	var dist := ab.length()
	if dist < 0.5:
		return
	var side := Vector3(-ab.z, 0.0, ab.x).normalized()
	for i in range(3):
		var off := side * (float(i) - 1.0) * 1.8
		var rope := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, dist)
		rope.mesh = bm
		rope.material_override = _mat_rope
		_root3d.add_child(rope)
		var mid := (pa + pb_pos) * 0.5 + off
		rope.look_at_from_position(mid, pb_pos + off, Vector3.UP)
		_rope_meshes.append(rope)


func _draw_ship_labels() -> void:
	if _overlay == null or _rig_cam == null:
		return
	var cam: Camera3D = _rig_cam.get("cam") as Camera3D
	if cam == null:
		return
	var vp_size := Vector2(_vp.size) if _vp != null else Vector2(1280, 720)
	var scale_xy := _overlay.size / vp_size if vp_size.x > 0.0 and vp_size.y > 0.0 else Vector2.ONE
	_offscreen_indicator_count = 0

	var flag_pos := Vector3.ZERO
	if flagship_2d != null and _ships.has(flagship_2d.get_instance_id()):
		var fs3d: Node3D = _ships[flagship_2d.get_instance_id()]["ship3d"]
		if fs3d != null and is_instance_valid(fs3d):
			flag_pos = fs3d.global_position

	for entry in _ships.values():
		if bool(entry["is_flagship"]):
			continue
		var n2: Node2D = entry["node2d"]
		var s3d: Node3D = entry["ship3d"]
		if n2 == null or not is_instance_valid(n2) or s3d == null or not is_instance_valid(s3d):
			continue
		var head_w := s3d.global_position + Vector3(0.0, 7.6 * float(entry["scale"]), 0.0)
		var is_enemy := bool(entry["is_enemy"])
		var struck := bool(n2.get("struck")) if n2.get("struck") != null else false
		var fire_lv := float(n2.get("fire_level")) if n2.get("fire_level") != null else 0.0
		var flood_lv := float(n2.get("flood_level")) if n2.get("flood_level") != null else 0.0
		var nm := str(entry["label_name"])
		if struck:
			nm += "·降"
		if fire_lv > 0.12:
			nm += "·火"
		if flood_lv > 0.20:
			nm += "·浸"
		var is_behind := cam.is_position_behind(head_w)
		var p2 := cam.unproject_position(head_w) * scale_xy
		var left_safe := 308.0
		var in_bounds := (not is_behind) and p2.x >= left_safe and p2.x <= _overlay.size.x - 24.0 and p2.y >= 88.0 and p2.y <= _overlay.size.y - 82.0
		if not in_bounds:
			if is_enemy:
				var local_dir := cam.global_transform.basis.inverse() * (head_w - cam.global_position)
				var sx := local_dir.x
				var sy := -local_dir.y
				if local_dir.z > 0.0 and absf(sx) < 0.05 and absf(sy) < 0.05:
					sy = 1.0
				var edge_x := clampf(_overlay.size.x * 0.5 + sx * 420.0, left_safe + 4.0, _overlay.size.x - 110.0)
				var edge_y := clampf(_overlay.size.y * 0.5 + sy * 280.0, 128.0, _overlay.size.y - 86.0)
				if edge_x > _overlay.size.x - 220.0 and edge_y > _overlay.size.y - 210.0:
					edge_y = _overlay.size.y - 210.0
				if local_dir.z > 0.0 and edge_x > left_safe + 40.0 and edge_x < _overlay.size.x - 160.0 and edge_y > 140.0 and edge_y < _overlay.size.y - 120.0:
					edge_y = _overlay.size.y - 86.0
				var dist_tag := "近" if s3d.global_position.distance_to(flag_pos) < 45.0 else "远"
				var tag := ("◂ %s·%s" % [nm, dist_tag]) if edge_x <= (_overlay.size.x + left_safe) * 0.5 else ("%s·%s ▸" % [nm, dist_tag])
				var off_col := Color(0.70, 0.76, 0.78) if struck else Color(0.95, 0.44, 0.36)
				if _font_res != null:
					var tsz_o := _font_res.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
					_overlay.draw_rect(Rect2(Vector2(edge_x - 5.0, edge_y - 13.0), Vector2(tsz_o.x + 10.0, 18.0)), Color(0.05, 0.05, 0.04, 0.72), true)
					_overlay.draw_string_outline(_font_res, Vector2(edge_x, edge_y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 2, Color(0.03, 0.04, 0.05, 0.90))
					_overlay.draw_string(_font_res, Vector2(edge_x, edge_y), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, off_col)
				_offscreen_indicator_count += 1
			continue
		var hp := float(n2.get("hull_hp")) if n2.get("hull_hp") != null else 100.0
		var hmax := maxf(float(n2.get("hull_max")) if n2.get("hull_max") != null else 100.0, 1.0)
		var ratio := clampf(hp / hmax, 0.0, 1.0)
		var col := Color(0.70, 0.76, 0.78) if struck else (Color(0.95, 0.44, 0.36) if is_enemy else Color(0.56, 0.88, 0.72))
		var bar_w := 56.0
		var bar_rect := Rect2(p2.x - bar_w * 0.5, p2.y, bar_w, 4.0)
		_overlay.draw_rect(bar_rect.grow(1.0), Color(0.05, 0.06, 0.07, 0.82))
		_overlay.draw_rect(Rect2(bar_rect.position, Vector2(bar_w * ratio, 4.0)), col)
		if _font_res != null:
			var tsz := _font_res.get_string_size(nm, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
			_overlay.draw_string_outline(_font_res, Vector2(p2.x - tsz.x * 0.5, p2.y - 7.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.03, 0.04, 0.05, 0.92))
			_overlay.draw_string(_font_res, Vector2(p2.x - tsz.x * 0.5, p2.y - 7.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.94, 0.88))

	if _font_res != null:
		var ctrl_hint := "右键环视 · 滚轮缩放 · F8 切2D"
		var hsz := _font_res.get_string_size(ctrl_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var hp_pos := Vector2(maxf(_overlay.size.x - 486.0, 16.0), 102.0)
		_overlay.draw_rect(Rect2(hp_pos + Vector2(-8.0, -14.0), Vector2(hsz.x + 16.0, 20.0)), Color(0.06, 0.06, 0.05, 0.62), true)
		_overlay.draw_string_outline(_font_res, hp_pos, ctrl_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 2, Color(0.03, 0.04, 0.05, 0.85))
		_overlay.draw_string(_font_res, hp_pos, ctrl_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.96, 0.93, 0.84, 0.95))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		set_enabled(not _enabled)
		return
	if _enabled and _rig_cam != null:
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			_rig_cam.call("_unhandled_input", event)


func _process(delta: float) -> void:
	if not _enabled or not _built:
		return
	_sync_wind(delta)
	_sync_ships(delta)
	_sync_projectiles()
	_sync_boarding_ropes()
	_tick_sinking_ships(delta)
	_tick_vfx(delta)
	if _ocean != null:
		_ocean.set_ocean_time(_ocean_t)
	if _rig_cam != null:
		_rig_cam.call("set_ocean_time", _ocean_t)
		var now_boarding := world != null and bool(world.get("boarding"))
		if now_boarding and not _was_boarding:
			_cruise_cam_dist = float(_rig_cam.get("target_dist"))
			_rig_cam.set("target_dist", 24.0)
		elif not now_boarding and _was_boarding:
			_rig_cam.set("target_dist", _cruise_cam_dist)
		_was_boarding = now_boarding
	if _overlay != null:
		_overlay.queue_redraw()


func set_camera_orbit(yaw_deg: float, pitch_deg: float, dist: float, snap: bool = true) -> void:
	if _rig_cam != null:
		_rig_cam.call("set_orbit", yaw_deg, pitch_deg, dist, snap)


func get_stage_state() -> Dictionary:
	var hud := world.get_node_or_null("CanvasLayer") if world != null else null
	var enemy_n := 0
	for e in _ships.values():
		if bool(e["is_enemy"]):
			enemy_n += 1
	return {
		"enabled": _enabled,
		"built": _built,
		"has_coast": bool(_loc_info.get("has_coast", false)),
		"weather_preset": str(_sky.get("current_preset")) if _sky != null else "",
		"ship_count": _ships.size(),
		"enemy_count": enemy_n,
		"projectile_count": _projectiles.size(),
		"layer_index": _layer.get_index() if _layer != null else -1,
		"hud_index": hud.get_index() if hud != null else -1,
		"camera": _rig_cam.call("get_camera_state") if _rig_cam != null else {},
		"vfx_count": _vfx_list.size(),
		"sinking_count": _sinking_ships.size(),
		"offscreen_indicators": _offscreen_indicator_count,
		"was_boarding": _was_boarding,
	}
