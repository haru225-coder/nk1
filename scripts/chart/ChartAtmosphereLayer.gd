class_name ChartAtmosphereLayer
extends Node2D
## S3 航法三策海图氛围层（零 autoload 依赖、纯只读表现）。
## 位于 MapView 内 layer_mat 之后、layer_labels / layer_ports / ship 之前，确保绝不压暗港名、船标、罗盘与顶层 UI。

const ORDER_RUMB := 0
const ORDER_OFFSHORE := 1
const ORDER_COAST := 2

const _SHADER_PATH := "res://assets/shaders/ChartOffshoreAtmosphere.gdshader"

var _overlay: Sprite2D = null
var _shader_mat: ShaderMaterial = null
var _map_size: Vector2 = Vector2(4096.0, 4318.0)
var _view_rect: Rect2 = Rect2(0.0, 0.0, 4096.0, 4318.0)
var _enabled: bool = true

var _course_order: int = ORDER_RUMB
var _vignette: float = 0.05
var _fog_density: float = 0.14
var _clarity: float = 0.0
var _horizon_haze: float = 0.22
var _target_vignette: float = 0.05
var _target_fog_density: float = 0.14
var _target_clarity: float = 0.0
var _target_horizon_haze: float = 0.22
var _time: float = 0.0


static func profile_for_order(order: int) -> Dictionary:
	if order == ORDER_COAST:
		return {
			"id": "coast",
			"vignette": 0.0,
			"fog_density": 0.06,
			"clarity": 0.035,
			"horizon_haze": 0.14,
		}
	if order == ORDER_OFFSHORE:
		return {
			"id": "offshore",
			"vignette": 0.44,
			"fog_density": 0.54,
			"clarity": -0.025,
			"horizon_haze": 0.38,
		}
	return {
		"id": "rumb",
		"vignette": 0.05,
		"fog_density": 0.14,
		"clarity": 0.0,
		"horizon_haze": 0.22,
	}


func configure(map_size: Vector2, mapdata_tex: Texture2D = null) -> void:
	if map_size.x > 0.0 and map_size.y > 0.0:
		_map_size = map_size
	if _overlay == null:
		_overlay = Sprite2D.new()
		_overlay.name = "AtmosphereSprite"
		_overlay.centered = false
		var blank := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		blank.fill(Color.WHITE)
		_overlay.texture = ImageTexture.create_from_image(blank)
		add_child(_overlay)

	if DisplayServer.get_name() != "headless":
		if _shader_mat == null and ResourceLoader.exists(_SHADER_PATH):
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = load(_SHADER_PATH)
			_overlay.material = _shader_mat
		if _shader_mat != null:
			if mapdata_tex != null:
				_shader_mat.set_shader_parameter("mapdata", mapdata_tex)
			_shader_mat.set_shader_parameter("canvas_px", _map_size)
		_overlay.visible = _enabled
	else:
		_overlay.visible = false

	_apply_profile(_course_order, true)
	_sync_overlay_transform()
	_sync_shader_params()


func set_course_order(order: int, immediate: bool = false) -> void:
	var valid := order if (order == ORDER_RUMB or order == ORDER_OFFSHORE or order == ORDER_COAST) else ORDER_RUMB
	_course_order = valid
	var snap := immediate or (DisplayServer.get_name() == "headless")
	_apply_profile(valid, snap)
	_sync_shader_params()


func set_view_rect(view_rect: Rect2) -> void:
	if view_rect.size.x <= 0.0 or view_rect.size.y <= 0.0:
		return
	_view_rect = view_rect
	_sync_overlay_transform()
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("view_rect", Vector4(view_rect.position.x, view_rect.position.y, view_rect.size.x, view_rect.size.y))


func set_enabled(on: bool) -> void:
	_enabled = on
	if _overlay != null:
		_overlay.visible = on and DisplayServer.get_name() != "headless"


func get_state() -> Dictionary:
	var p := profile_for_order(_course_order)
	return {
		"course_order": _course_order,
		"profile_id": str(p["id"]),
		"vignette": _vignette,
		"fog_density": _fog_density,
		"clarity": _clarity,
		"horizon_haze": _horizon_haze,
		"target_vignette": _target_vignette,
		"target_fog_density": _target_fog_density,
		"target_horizon_haze": _target_horizon_haze,
		"enabled": _enabled,
	}


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or not _enabled or delta <= 0.0:
		return
	var dt := minf(delta, 0.1)
	_time += dt
	var rate := 1.0 - exp(-dt * 3.8)
	_vignette = lerpf(_vignette, _target_vignette, rate)
	_fog_density = lerpf(_fog_density, _target_fog_density, rate)
	_clarity = lerpf(_clarity, _target_clarity, rate)
	_horizon_haze = lerpf(_horizon_haze, _target_horizon_haze, rate)
	if absf(_vignette - _target_vignette) < 0.001:
		_vignette = _target_vignette
	if absf(_fog_density - _target_fog_density) < 0.001:
		_fog_density = _target_fog_density
	if absf(_clarity - _target_clarity) < 0.001:
		_clarity = _target_clarity
	if absf(_horizon_haze - _target_horizon_haze) < 0.001:
		_horizon_haze = _target_horizon_haze
	_sync_shader_params()


func _apply_profile(order: int, immediate: bool) -> void:
	var p := profile_for_order(order)
	_target_vignette = float(p["vignette"])
	_target_fog_density = float(p["fog_density"])
	_target_clarity = float(p["clarity"])
	_target_horizon_haze = float(p["horizon_haze"])
	if immediate:
		_vignette = _target_vignette
		_fog_density = _target_fog_density
		_clarity = _target_clarity
		_horizon_haze = _target_horizon_haze


func _sync_overlay_transform() -> void:
	if _overlay == null:
		return
	_overlay.position = _view_rect.position
	_overlay.scale = _view_rect.size * 0.5


func _sync_shader_params() -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("vignette_strength", _vignette)
	_shader_mat.set_shader_parameter("fog_density", _fog_density)
	_shader_mat.set_shader_parameter("clarity_tint", _clarity)
	_shader_mat.set_shader_parameter("horizon_haze", _horizon_haze)
	_shader_mat.set_shader_parameter("u_time", _time)
	_shader_mat.set_shader_parameter("view_rect", Vector4(_view_rect.position.x, _view_rect.position.y, _view_rect.size.x, _view_rect.size.y))
