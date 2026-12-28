class_name SeaWorld3D
extends Node3D
## 2026 真 3D 物理海疆独立可试驾切片（Milestone 3D-1：泉州湾）。
## 整合 SeaWaveField / SeaGeoHeight / SeaSky3D / SeaOcean3D / SeaCoastChunk3D / SeaShip3D / SeaCamera3D，
## 零修改既有 2D 逻辑与门禁。支持 1-4 切换晨/晴/暮/崖山雾、W/S 帆档、A/D 操舵、右键环视、滚轮视距。

const _WaveField := preload("res://scripts/sea3d/SeaWaveField.gd")
const _GeoHeight := preload("res://scripts/sea3d/SeaGeoHeight.gd")
const _Sky := preload("res://scripts/sea3d/SeaSky3D.gd")
const _Ocean := preload("res://scripts/sea3d/SeaOcean3D.gd")
const _Coast := preload("res://scripts/sea3d/SeaCoastChunk3D.gd")
const _Ship := preload("res://scripts/sea3d/SeaShip3D.gd")
const _Cam := preload("res://scripts/sea3d/SeaCamera3D.gd")

const ORIGIN_LON := 118.78
const ORIGIN_LAT := 24.78
const QUANZHOU_LON := 118.68
const QUANZHOU_LAT := 24.87
const GEO_SCALE := 20.0
const HALF_EXTENT := 6400.0
const GRID_RES := 256

var wave_field = null
var geo = null
var sky: Node3D = null
var ocean: Node3D = null
var coast: Node3D = null
var ship: Node3D = null
var rig_cam: Node3D = null
var bake_info: Dictionary = {}
var coast_info: Dictionary = {}
var _hud_info: Label = null
var _hud_refresh_t: float = 0.0
var _initialized: bool = false


func _ready() -> void:
	_build_world()
	_build_hud()
	_initialized = true


func _build_world() -> void:
	wave_field = _WaveField.new()
	wave_field.configure(Vector2(-0.62, 0.78).normalized(), 0.58)

	geo = _GeoHeight.new()
	if not geo.load_sources(ORIGIN_LON, ORIGIN_LAT, GEO_SCALE):
		push_error("SeaWorld3D: 真实地理源加载失败")
		return
	bake_info = geo.bake_region(0.0, 0.0, HALF_EXTENT, GRID_RES)

	sky = _Sky.new()
	sky.name = "SeaSky3D"
	add_child(sky)

	ocean = _Ocean.new()
	ocean.name = "SeaOcean3D"
	add_child(ocean)
	ocean.bind_wave_field(wave_field)
	ocean.bind_geo_height(geo)
	ocean.sync_sky(sky)

	coast = _Coast.new()
	coast.name = "SeaCoastChunk3D"
	add_child(coast)
	var qz_world: Vector2 = bake_info.get("quanzhou_world", Vector2(-300.0, -250.0))
	coast_info = coast.build_from_geo(geo, qz_world)

	ship = _Ship.new()
	ship.name = "SeaShip3D"
	add_child(ship)
	ship.setup(wave_field, geo)

	# 定位在泉州湾灯塔东南侧足够开阔的近岸航道，开场即平视真实泉州湾海岸与望楼灯塔
	var anchor_xz := qz_world
	if bool(coast_info.get("beacon_ok", false)):
		var bp: Vector3 = coast_info["beacon_pos"]
		anchor_xz = Vector2(bp.x, bp.z)
	var spawn_target := anchor_xz + Vector2(360.0, 260.0)
	var safe_spawn: Vector2 = geo.find_open_water_near(spawn_target.x, spawn_target.y, -260.0, 2200.0)
	ship.global_position = Vector3(safe_spawn.x, 0.0, safe_spawn.y)
	var to_coast := anchor_xz - safe_spawn
	if to_coast.length_squared() > 1.0:
		# 让船首略朝向泉州湾岸线与望楼灯塔（偏左前 25° 留出右前方广阔海平线）
		ship.heading_rad = atan2(to_coast.x, -to_coast.y) + deg_to_rad(22.0)
	ship.sail_gear = 1
	ship.speed = 4.6
	ship.step_physics(0.016, 0.0, 0.0)

	ocean.follow_target = ship
	ocean.sync_ship(ship.global_position, ship.get_forward_xz(), ship.speed)

	rig_cam = _Cam.new()
	rig_cam.name = "SeaCamera3D"
	add_child(rig_cam)
	rig_cam.setup(ship, wave_field)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "MinimalHUD"
	layer.layer = 5
	add_child(layer)

	var top_box := PanelContainer.new()
	top_box.position = Vector2(18, 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.10, 0.12, 0.62)
	sb.border_color = Color(0.79, 0.69, 0.45, 0.48)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	top_box.add_theme_stylebox_override("panel", sb)
	layer.add_child(top_box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	top_box.add_child(vb)

	var title := Label.new()
	title.text = "泉州湾 · 真 3D 物理海疆（1:20）"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.95, 0.87, 0.68))
	vb.add_child(title)

	_hud_info = Label.new()
	_hud_info.add_theme_font_size_override("font_size", 13)
	_hud_info.add_theme_color_override("font_color", Color(0.88, 0.90, 0.86))
	_hud_info.text = "载入中……"
	vb.add_child(_hud_info)

	var font_res := load("res://assets/fonts/LXGWWenKai-Medium.ttf") as Font
	if font_res != null:
		title.add_theme_font_override("font", font_res)
		_hud_info.add_theme_font_override("font", font_res)

	var hint := Label.new()
	hint.text = "W/S 帆档 · A/D 操舵 · 右键拖拽 360° 环视 · 滚轮拉近/拉远 · 1-4 晨/晴/暮/崖山雾"
	hint.position = Vector2(20, 684)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88, 0.95))
	hint.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.06, 0.85))
	hint.add_theme_constant_override("outline_size", 3)
	hint.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 1)
	if font_res != null:
		hint.add_theme_font_override("font", font_res)
	layer.add_child(hint)
	_refresh_hud()


func _refresh_hud() -> void:
	if _hud_info == null or ship == null or geo == null:
		return
	var bs: Dictionary = ship.get_buoyancy_state()
	var ll: Vector2 = geo.world_to_lonlat(ship.global_position.x, ship.global_position.z)
	var p: Dictionary = sky.get_preset_data() if sky != null else {}
	var warn := "  【近岸浅滩】" if bool(bs["grounded_warning"]) else ""
	_hud_info.text = "东经 %.3f°  北纬 %.3f°  |  航向 %03d°  帆档 %d/2  航速 %.1f m/s  水深 %.1f m  |  %s%s" % [
		ll.x, ll.y,
		int(round(float(bs["heading_deg"]))) % 360,
		int(bs["sail_gear"]),
		float(bs["speed"]),
		float(bs["depth_m"]),
		str(p.get("label", "晴空朗日")),
		warn,
	]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				set_weather_preset("morning")
			KEY_2:
				set_weather_preset("clear")
			KEY_3:
				set_weather_preset("dusk")
			KEY_4:
				set_weather_preset("yashan_fog")


func set_weather_preset(preset_id: String) -> Dictionary:
	if sky == null:
		return {}
	var p: Dictionary = sky.apply_preset(preset_id)
	if ocean != null:
		ocean.sync_sky(sky)
	_refresh_hud()
	return p


func set_camera_orbit(yaw_deg: float, pitch_deg: float, dist: float, snap: bool = true) -> void:
	if rig_cam != null:
		rig_cam.set_orbit(yaw_deg, pitch_deg, dist, snap)


func _process(delta: float) -> void:
	if not _initialized:
		return
	var t: float = ocean.get_ocean_time() if ocean != null else 0.0
	if ship != null:
		ship.set_ocean_time(t)
		if ocean != null:
			ocean.sync_ship(ship.global_position, ship.get_forward_xz(), ship.speed)
	if rig_cam != null:
		rig_cam.set_ocean_time(t)
	_hud_refresh_t += delta
	if _hud_refresh_t >= 0.12:
		_hud_refresh_t = 0.0
		_refresh_hud()


func get_diagnostics() -> Dictionary:
	return {
		"initialized": _initialized,
		"bake_info": bake_info,
		"coast_info": coast_info,
		"ship": ship.get_buoyancy_state() if ship != null else {},
		"ship_pos": ship.global_position if ship != null else Vector3.ZERO,
		"camera": rig_cam.get_camera_state() if rig_cam != null else {},
		"weather": sky.current_preset if sky != null else "",
		"ocean_time": ocean.get_ocean_time() if ocean != null else 0.0,
	}
