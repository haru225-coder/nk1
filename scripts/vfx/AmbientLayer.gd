## 五层场景氛围层：底图锚点 / 昼夜调色 / 光源蒙版 / 天气粒子 / 海况表现。
## 对齐 data/combat_sea_state.json 的天气 id 与浪档词表（晴/阴/雨/雾/夜，另补雪/风浪/台风；0 平 / 1 微浪 / 2 中浪 / 3 大浪 / 4 狂涛）。
## 零外部贴图依赖：优先复用 assets/fx 的粒子图，缺图时用 GradientTexture2D 现场生成。
## headless 与门禁无头环境直接返回：不建子节点、不挂 shader（同 LivingBackdrop）。
##
##   var amb := AmbientLayer.attach(parent, {"time": "dusk", "weather": "rain", "sea_state": 1})
##   amb.set_time_of_day("night"); amb.set_weather("fog"); amb.set_sea_state(3)
##   AmbientLayer.detach(parent)
class_name AmbientLayer
extends Node2D

const Kit := preload("res://scripts/cutscene/cs_kit.gd")
const NODE_NAME := "AmbientLayer"

const QUALITIES := ["low", "med", "high"]
const MAX_PARTICLES := {"low": 150, "med": 400, "high": 700}

const TIMES := {
	"dawn": {"label": "黎明", "overlay": Color(0.68, 0.52, 0.62, 0.14), "lights": 0.3},
	"afternoon": {"label": "午后", "overlay": Color(0.96, 0.90, 0.78, 0.05), "lights": 0.0},
	"day": {"label": "白昼", "overlay": Color(0.95, 0.88, 0.72, 0.04), "lights": 0.0},
	"dusk": {"label": "黄昏", "overlay": Color(0.64, 0.40, 0.18, 0.20), "lights": 0.4},
	"night": {"label": "子夜", "overlay": Color(0.05, 0.08, 0.20, 0.48), "lights": 1.0},
}
const TIME_ALIAS := {
	"黎明": "dawn", "拂晓": "dawn", "清晨": "dawn",
	"午后": "afternoon", "下午": "afternoon", "晌午": "afternoon", "after": "afternoon",
	"白昼": "day", "白天": "day", "日间": "day", "午": "day", "正午": "day", "noon": "day",
	"黄昏": "dusk", "傍晚": "dusk", "暮": "dusk", "日暮": "dusk",
	"子夜": "night", "夜": "night", "夜晚": "night", "夜里": "night", "深夜": "night",
}

## 五个时辰/天气氛围预设占位（待 Hane 最终调色表替换 overlay/lights/sea_state）。
const PRESET_IDS := ["dawn", "afternoon", "dusk", "night", "mist_rain"]
const PRESETS := {
	"dawn": {"label": "黎明", "time": "dawn", "weather": "clear", "sea_state": 0, "overlay": Color(0.68, 0.52, 0.62, 0.14), "lights": 0.3},
	"afternoon": {"label": "午后", "time": "afternoon", "weather": "clear", "sea_state": 0, "overlay": Color(0.96, 0.90, 0.78, 0.05), "lights": 0.0},
	"dusk": {"label": "黄昏", "time": "dusk", "weather": "clear", "sea_state": 0, "overlay": Color(0.64, 0.40, 0.18, 0.20), "lights": 0.4},
	"night": {"label": "夜泊", "time": "night", "weather": "night", "sea_state": 0, "overlay": Color(0.05, 0.08, 0.20, 0.48), "lights": 1.0},
	"mist_rain": {"label": "烟雨", "time": "day", "weather": "rain", "sea_state": 1, "overlay": Color(0.44, 0.50, 0.54, 0.30), "lights": 0.25},
}
const PRESET_ALIAS := {
	"黎明": "dawn", "拂晓": "dawn", "清晨": "dawn",
	"午后": "afternoon", "下午": "afternoon", "day": "afternoon", "daytime": "afternoon",
	"黄昏": "dusk", "傍晚": "dusk", "暮": "dusk",
	"夜": "night", "子夜": "night", "夜晚": "night", "深夜": "night",
	"烟雨": "mist_rain", "雨雾": "mist_rain", "雾雨": "mist_rain", "mist": "mist_rain", "rain": "mist_rain", "mistrain": "mist_rain",
}

## 天气 id 与 combat_sea_state.json 对齐；overlay 为全屏调色，lights 为灯火强度下限。
const WEATHERS := {
	"clear": {"label": "晴", "overlay": Color(1.0, 1.0, 1.0, 0.0), "lights": 0.0},
	"overcast": {"label": "阴", "overlay": Color(0.25, 0.27, 0.30, 0.16), "lights": 0.15},
	"rain": {"label": "雨", "overlay": Color(0.20, 0.26, 0.32, 0.24), "lights": 0.2},
	"fog": {"label": "雾", "overlay": Color(0.62, 0.62, 0.58, 0.34), "lights": 0.25},
	"night": {"label": "夜", "overlay": Color(0.04, 0.06, 0.16, 0.42), "lights": 0.8},
	"snow": {"label": "雪", "overlay": Color(0.72, 0.78, 0.84, 0.18), "lights": 0.15},
	"wind_wave": {"label": "风浪", "overlay": Color(0.28, 0.34, 0.38, 0.10), "lights": 0.0},
	"typhoon": {"label": "台风", "overlay": Color(0.10, 0.13, 0.18, 0.42), "lights": 0.5},
}
const WEATHER_ALIAS := {
	"晴": "clear", "晴天": "clear", "sunny": "clear",
	"阴": "overcast", "阴天": "overcast", "cloudy": "overcast",
	"雨": "rain", "下雨": "rain", "雨天": "rain",
	"雾": "fog", "起雾": "fog", "mist": "fog",
	"夜": "night", "夜晚": "night", "黑夜": "night",
	"雪": "snow", "下雪": "snow", "snowy": "snow",
	"风浪": "wind_wave", "wind": "wind_wave", "wave": "wind_wave", "windwave": "wind_wave",
	"台风": "typhoon", "飓风": "typhoon", "storm": "typhoon", "tempest": "typhoon",
}

const SEA_STATES := ["平", "微浪", "中浪", "大浪", "狂涛"]
const SEA_ALIAS := {
	"0": 0, "平": 0, "calm": 0, "ping": 0, "flat": 0, "glassy": 0,
	"1": 1, "微浪": 1, "slight": 1, "wei": 1, "ripple": 1, "rippled": 1,
	"2": 2, "中浪": 2, "moderate": 2, "zhong": 2,
	"3": 3, "大浪": 3, "rough": 3, "da": 3, "heavy": 3,
	"4": 4, "狂涛": 4, "very_rough": 4, "veryrough": 4, "kuang": 4, "huge": 4, "violent": 4,
}

## 各档粒子预算（合计不超过 MAX_PARTICLES）。
const WEATHER_COUNTS := {
	"rain": {"low": 70, "med": 180, "high": 280},
	"typhoon": {"low": 90, "med": 220, "high": 360},
	"snow": {"low": 60, "med": 150, "high": 260},
	"fog": {"low": 0, "med": 8, "high": 12},
	"wind_wave": {"low": 20, "med": 50, "high": 90},
}
const MIST_COUNTS := {"low": 0, "med": 6, "high": 10}
const SEA_COUNTS := {
	0: {"low": 0, "med": 0, "high": 0},
	1: {"low": 0, "med": 4, "high": 6},
	2: {"low": 4, "med": 10, "high": 16},
	3: {"low": 10, "med": 24, "high": 36},
	4: {"low": 16, "med": 40, "high": 60},
}
const SEA_GLOW := [0.02, 0.04, 0.07, 0.10, 0.14]
const SEA_SWAY := [0.0, 0.0, 1.5, 3.0, 5.0]
const WARM_LIGHT := Color(1.0, 0.86, 0.62)

static var _proc_cache: Dictionary = {}

var _built := false
var _quality := "med"
var _time_id := "day"
var _weather_id := "clear"
var _sea_tier := 0
var _preset_id := ""
var _canvas_override := Vector2.ZERO
var _reduce_motion := false
var _reduce_flash := false
var _placeholder := false
var _base_tex: Texture2D
var _mask_tex: Texture2D
var _light_points: Array[Vector2] = []
var _rng_seed := 20261224
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _light_amount := 0.0
var _flash_wait := 6.0
var _flash := 0.0

var _layers_root: Node2D
var _layer_l0: Node2D
var _layer_l1: Node2D
var _layer_l2: Node2D
var _layer_l3: Node2D
var _layer_l4: Node2D
var _time_rect: ColorRect
var _weather_rect: ColorRect
var _light_holder: Node2D
var _light_sprites: Array[Sprite2D] = []
var _weather_particles: Array[CPUParticles2D] = []
var _sea_particles: Array[CPUParticles2D] = []
var _sea_glow: ColorRect
var _flash_rect: ColorRect
var _placeholder_rect: ColorRect
var _placeholder_tex: TextureRect


static func attach(parent: Node, opts := {}) -> AmbientLayer:
	if parent == null or is_headless_env():
		return null
	detach(parent)
	var d := AmbientLayer.new()
	d.name = NODE_NAME
	d.configure(opts)
	parent.add_child(d)
	return d


static func detach(parent: Node) -> void:
	if parent == null:
		return
	var d := parent.get_node_or_null(NODE_NAME)
	if d != null:
		parent.remove_child(d)
		d.queue_free()


static func is_attached(parent: Node) -> bool:
	return parent != null and parent.get_node_or_null(NODE_NAME) != null


## QA 稳定开关：headless 或门禁无头环境不建任何节点、不挂 shader。
static func is_headless_env() -> bool:
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless") or Kit.is_headless()


static func available_weathers() -> Array:
	return ["clear", "overcast", "rain", "fog", "night", "snow", "wind_wave", "typhoon"]


static func available_times() -> Array:
	return ["dawn", "afternoon", "day", "dusk", "night"]


static func available_presets() -> Array:
	return PRESET_IDS.duplicate()


static func available_qualities() -> Array:
	return ["low", "medium", "high"]


static func normalize_preset(id: String) -> String:
	var raw := id.strip_edges()
	var key := raw.to_lower()
	if key == "mist-rain":
		key = "mist_rain"
	if PRESETS.has(key):
		return key
	if PRESET_ALIAS.has(raw):
		return str(PRESET_ALIAS[raw])
	if PRESET_ALIAS.has(key):
		return str(PRESET_ALIAS[key])
	return ""


static func normalize_quality(q: String) -> String:
	var key := q.strip_edges().to_lower()
	match key:
		"low", "l", "低", "低档":
			return "low"
		"med", "medium", "m", "中", "中档", "mid", "normal":
			return "med"
		"high", "h", "高", "高档":
			return "high"
	return ""


static func canonical_quality(q: String) -> String:
	var nq := normalize_quality(q)
	if nq == "med":
		return "medium"
	return nq


static func normalize_time(id: String) -> String:
	var raw := id.strip_edges()
	var key := raw.to_lower()
	if TIMES.has(key):
		return key
	if TIME_ALIAS.has(raw):
		return str(TIME_ALIAS[raw])
	if TIME_ALIAS.has(key):
		return str(TIME_ALIAS[key])
	return ""


static func normalize_weather(id: String) -> String:
	var raw := id.strip_edges()
	var key := raw.to_lower()
	if WEATHERS.has(key):
		return key
	if WEATHER_ALIAS.has(raw):
		return str(WEATHER_ALIAS[raw])
	if WEATHER_ALIAS.has(key):
		return str(WEATHER_ALIAS[key])
	return ""


static func normalize_sea_state(state: Variant) -> int:
	if typeof(state) == TYPE_INT or typeof(state) == TYPE_FLOAT:
		var n := int(round(float(state)))
		if n >= 0 and n <= 4:
			return n
		return -1
	var raw := str(state).strip_edges()
	if raw == "":
		return -1
	var key := raw.to_lower()
	if SEA_ALIAS.has(key):
		return int(SEA_ALIAS[key])
	if SEA_ALIAS.has(raw):
		return int(SEA_ALIAS[raw])
	if key.is_valid_int():
		var n2 := int(key)
		if n2 >= 0 and n2 <= 4:
			return n2
	return -1


static func _auto_quality() -> String:
	if is_headless_env():
		return "med"
	var method := str(RenderingServer.get_current_rendering_method())
	var adapter := str(RenderingServer.get_video_adapter_name()).to_lower()
	if method == "gl_compatibility" or adapter.contains("llvmpipe") or adapter.contains("swiftshader") or adapter.contains("software"):
		return "low"
	return "med"


func configure(opts: Dictionary) -> void:
	if opts.has("quality"):
		var nq := normalize_quality(str(opts.get("quality", "")))
		_quality = nq if nq != "" else _auto_quality()
	else:
		_quality = _auto_quality()
	var raw_preset := str(opts.get("preset", opts.get("ambient_preset", ""))).strip_edges()
	var pid := normalize_preset(raw_preset) if raw_preset != "" else ""
	if pid != "":
		_preset_id = pid
		_apply_preset_fields(pid)
	else:
		_preset_id = ""
		_time_id = "day"
		_weather_id = "clear"
		_sea_tier = 0
	var raw_time := str(opts.get("time", opts.get("time_of_day", ""))).strip_edges()
	if raw_time != "":
		var nt := normalize_time(raw_time)
		if nt != "":
			if nt != _time_id:
				_time_id = nt
				if _preset_id != "":
					_preset_id = ""
		elif normalize_preset(raw_time) == "mist_rain":
			_preset_id = "mist_rain"
			_apply_preset_fields("mist_rain")
	var raw_weather := str(opts.get("weather", "")).strip_edges()
	if raw_weather != "":
		var nw := normalize_weather(raw_weather)
		if nw != "":
			if nw != _weather_id:
				_weather_id = nw
				if _preset_id != "":
					_preset_id = ""
		elif normalize_preset(raw_weather) == "mist_rain":
			_preset_id = "mist_rain"
			_apply_preset_fields("mist_rain")
	if opts.has("sea_state"):
		var ns := normalize_sea_state(opts.get("sea_state"))
		if ns >= 0:
			_sea_tier = ns
	var sz_v: Variant = opts.get("size", opts.get("canvas_size", null))
	if typeof(sz_v) == TYPE_VECTOR2:
		var sz: Vector2 = sz_v
		if sz.x > 0.0 and sz.y > 0.0:
			_canvas_override = sz
	_reduce_motion = bool(opts.get("reduce_motion", false))
	_reduce_flash = bool(opts.get("reduce_flash", false))
	_placeholder = bool(opts.get("placeholder", false))
	_rng_seed = int(opts.get("seed", 20261224))
	_rng.seed = _rng_seed
	_base_tex = _as_texture(opts.get("base_texture", null))
	_mask_tex = _as_texture(opts.get("light_mask", null))
	_light_points.clear()
	var pts: Variant = opts.get("lights", null)
	if typeof(pts) == TYPE_ARRAY:
		for pt in pts:
			if typeof(pt) == TYPE_VECTOR2:
				_light_points.append(pt)
			elif typeof(pt) == TYPE_ARRAY and (pt as Array).size() >= 2:
				var a: Array = pt
				_light_points.append(Vector2(float(a[0]), float(a[1])))
	if _built:
		_sync_all(true)


func _as_texture(v: Variant) -> Texture2D:
	if is_headless_env():
		return null
	if typeof(v) == TYPE_OBJECT and v is Texture2D:
		return v as Texture2D
	if typeof(v) == TYPE_STRING and str(v) != "":
		return Kit.load_texture(str(v))
	return null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if is_headless_env():
		set_process(false)
		return
	if _built:
		return
	_build()


func _build() -> void:
	_built = true
	_rng.seed = _rng_seed
	_layers_root = Node2D.new()
	_layers_root.name = "Layers"
	add_child(_layers_root)
	_layer_l0 = Node2D.new()
	_layer_l0.name = "L0_BaseAnchor"
	_layers_root.add_child(_layer_l0)
	_build_l0()
	_layer_l1 = Node2D.new()
	_layer_l1.name = "L1_Grade"
	_layers_root.add_child(_layer_l1)
	_time_rect = _make_rect("TimeTint")
	_layer_l1.add_child(_time_rect)
	_weather_rect = _make_rect("WeatherTint")
	_layer_l1.add_child(_weather_rect)
	_layer_l2 = Node2D.new()
	_layer_l2.name = "L2_Lights"
	_layers_root.add_child(_layer_l2)
	_light_holder = Node2D.new()
	_light_holder.name = "LightMask"
	_layer_l2.add_child(_light_holder)
	_layer_l3 = Node2D.new()
	_layer_l3.name = "L3_Weather"
	_layers_root.add_child(_layer_l3)
	_layer_l4 = Node2D.new()
	_layer_l4.name = "L4_SeaState"
	_layers_root.add_child(_layer_l4)
	_sea_glow = ColorRect.new()
	_sea_glow.name = "SeaShimmer"
	_sea_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sea_glow.color = Color(0.35, 0.52, 0.62, 1.0)
	_sea_glow.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_sea_glow.material = _add_mat()
	_layer_l4.add_child(_sea_glow)
	_flash_rect = ColorRect.new()
	_flash_rect.name = "TyphoonFlash"
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.color = Color(0.78, 0.84, 0.95, 1.0)
	_flash_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.material = _add_mat()
	_flash_rect.visible = false
	_layers_root.add_child(_flash_rect)
	_sync_all(true)
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
			vp.size_changed.connect(_on_viewport_resized)


func _build_l0() -> void:
	_placeholder_rect = ColorRect.new()
	_placeholder_rect.name = "BasePlaceholder"
	_placeholder_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder_rect.color = Color(0.053, 0.043, 0.035, 1.0)
	_placeholder_rect.visible = false
	_layer_l0.add_child(_placeholder_rect)
	_placeholder_tex = TextureRect.new()
	_placeholder_tex.name = "BaseTexture"
	_placeholder_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_placeholder_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_placeholder_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_placeholder_tex.visible = false
	_layer_l0.add_child(_placeholder_tex)


func _make_rect(node_name: String) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = Color(0.0, 0.0, 0.0, 0.0)
	r.position = Vector2.ZERO
	r.size = _canvas_size()
	return r


func _sync_all(rebuild: bool) -> void:
	if not _built:
		return
	_layout_rects()
	_apply_placeholder()
	_sync_tint()
	_rebuild_lights()
	_apply_lights()
	if rebuild:
		_rebuild_weather()
		_rebuild_sea()
	_apply_sea_visuals()
	_apply_motion()
	if _weather_id == "typhoon":
		_flash_wait = _rng.randf_range(6.0, 12.0)


func _on_viewport_resized() -> void:
	if not _built:
		return
	_sync_all(true)


func _canvas_size() -> Vector2:
	if _canvas_override.x > 0.0 and _canvas_override.y > 0.0:
		return _canvas_override
	if is_inside_tree():
		var sz := get_viewport().get_visible_rect().size
		if sz.x > 0.0 and sz.y > 0.0:
			return sz
	return Vector2(1280, 720)


func set_canvas_size(sz: Vector2) -> void:
	if sz.x <= 0.0 or sz.y <= 0.0:
		return
	if _canvas_override.is_equal_approx(sz):
		return
	_canvas_override = sz
	if _built:
		_sync_all(true)


func _layout_rects() -> void:
	var c := _canvas_size()
	for r in [_time_rect, _weather_rect, _flash_rect]:
		if r != null:
			(r as ColorRect).position = Vector2.ZERO
			(r as ColorRect).size = c
	if _sea_glow != null:
		_sea_glow.position = Vector2(0.0, c.y * 0.68)
		_sea_glow.size = Vector2(c.x, c.y * 0.32)
	if _placeholder_rect != null:
		_placeholder_rect.position = Vector2.ZERO
		_placeholder_rect.size = c
	if _placeholder_tex != null:
		_placeholder_tex.position = Vector2.ZERO
		_placeholder_tex.size = c


func _apply_placeholder() -> void:
	if _placeholder_rect == null or _placeholder_tex == null:
		return
	var show_tex := _base_tex != null
	_placeholder_tex.texture = _base_tex if show_tex else null
	_placeholder_tex.visible = show_tex
	_placeholder_rect.visible = _placeholder and not show_tex


func _sync_tint() -> void:
	if _time_rect == null or _weather_rect == null:
		return
	var t: Dictionary = TIMES.get(_time_id, TIMES["day"])
	var w: Dictionary = WEATHERS.get(_weather_id, WEATHERS["clear"])
	var time_tint: Color = t["overlay"]
	var weather_tint: Color = w["overlay"]
	if _preset_id != "" and PRESETS.has(_preset_id):
		var p: Dictionary = PRESETS[_preset_id]
		if p.has("overlay"):
			time_tint = p["overlay"]
			weather_tint = Color(0.0, 0.0, 0.0, 0.0)
	_time_rect.color = time_tint
	_weather_rect.color = weather_tint


func _rebuild_lights() -> void:
	if _light_holder == null:
		return
	for ch in _light_holder.get_children():
		_light_holder.remove_child(ch)
		ch.queue_free()
	_light_sprites.clear()
	var c := _canvas_size()
	var mat := _add_mat()
	if _mask_tex != null:
		var s := Sprite2D.new()
		s.name = "Mask"
		s.texture = _mask_tex
		s.centered = false
		s.position = Vector2.ZERO
		var ts := _mask_tex.get_size()
		if ts.x > 0.0 and ts.y > 0.0:
			s.scale = Vector2(c.x / ts.x, c.y / ts.y)
		s.material = mat
		s.modulate = Color(WARM_LIGHT.r, WARM_LIGHT.g, WARM_LIGHT.b, 0.0)
		s.set_meta("base_alpha", 0.9)
		s.visible = false
		_light_holder.add_child(s)
		_light_sprites.append(s)
		return
	var pts: Array[Vector2] = []
	if _light_points.is_empty():
		pts.append(Vector2(0.18, 0.66))
		pts.append(Vector2(0.5, 0.58))
		pts.append(Vector2(0.82, 0.52))
	else:
		pts = _light_points
	var tex := _glow_tex()
	var base_r := minf(c.x, c.y) * 0.2
	for i in pts.size():
		var p := pts[i]
		var s := Sprite2D.new()
		s.name = "Lamp%d" % i
		s.texture = tex
		s.position = Vector2(c.x * p.x, c.y * p.y)
		var sz := tex.get_size()
		if sz.x > 0.0:
			s.scale = Vector2.ONE * (base_r / (sz.x * 0.5))
		s.material = mat
		s.modulate = Color(WARM_LIGHT.r, WARM_LIGHT.g, WARM_LIGHT.b, 0.0)
		s.set_meta("base_alpha", 0.62)
		s.visible = false
		_light_holder.add_child(s)
		_light_sprites.append(s)


func _apply_lights() -> void:
	var t: Dictionary = TIMES.get(_time_id, TIMES["day"])
	var w: Dictionary = WEATHERS.get(_weather_id, WEATHERS["clear"])
	_light_amount = maxf(float(t["lights"]), float(w["lights"]))
	if _preset_id != "" and PRESETS.has(_preset_id) and PRESETS[_preset_id].has("lights"):
		_light_amount = float(PRESETS[_preset_id]["lights"])
	_update_light_flicker()


func _update_light_flicker() -> void:
	for i in _light_sprites.size():
		var s := _light_sprites[i]
		if not is_instance_valid(s):
			continue
		var base := float(s.get_meta("base_alpha", 0.62))
		var f := 1.0
		if not _reduce_flash and not _reduce_motion and _quality != "low":
			f = 0.84 + 0.16 * sin(_time * (1.9 + i * 0.43) + i * 1.7) * sin(_time * 0.7 + i)
		var a := clampf(_light_amount * base * f, 0.0, 1.0)
		s.modulate.a = a
		s.visible = a > 0.004


func _rebuild_weather() -> void:
	if _layer_l3 == null:
		return
	for ch in _layer_l3.get_children():
		_layer_l3.remove_child(ch)
		ch.queue_free()
	_weather_particles.clear()
	match _weather_id:
		"rain":
			_add_rain(false, int(WEATHER_COUNTS["rain"][_quality]))
			_add_mist(int(MIST_COUNTS[_quality]), Color(0.82, 0.88, 0.92))
		"typhoon":
			_add_rain(true, int(WEATHER_COUNTS["typhoon"][_quality]))
			_add_mist(int(MIST_COUNTS[_quality]), Color(0.70, 0.76, 0.82))
		"fog":
			_add_mist(int(WEATHER_COUNTS["fog"][_quality]), Color(0.86, 0.86, 0.82))
		"snow":
			_add_snow(int(WEATHER_COUNTS["snow"][_quality]))
		"wind_wave":
			_add_wind(int(WEATHER_COUNTS["wind_wave"][_quality]))
		_:
			pass
	_apply_motion()


func _add_rain(slant: bool, count: int) -> void:
	if count <= 0:
		return
	var c := _canvas_size()
	var p := CPUParticles2D.new()
	p.name = "TyphoonRain" if slant else "Rain"
	p.texture = _tex("rain")
	p.amount = count
	p.lifetime = 0.9 if slant else 0.8
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	p.position = Vector2(c.x * (0.56 if slant else 0.5), -c.y * 0.12)
	p.emission_rect_extents = Vector2(c.x * (0.78 if slant else 0.68), maxf(c.y * 0.08, 12.0))
	p.direction = Vector2(-0.62, 1.0) if slant else Vector2(-0.18, 1.0)
	p.spread = 4.0 if slant else 2.0
	p.gravity = Vector2(-260.0, 520.0) if slant else Vector2(-60.0, 500.0)
	p.initial_velocity_min = 760.0 if slant else 900.0
	p.initial_velocity_max = 1080.0 if slant else 1200.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.45 if slant else 0.5
	p.scale_amount_max = 1.0
	p.color = Color(0.76, 0.82, 0.90, 0.34)
	p.color_ramp = _ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.15, Color(1.0, 1.0, 1.0, 0.9)], [1.0, Color(1.0, 1.0, 1.0, 1.0)]])
	_layer_l3.add_child(p)
	_weather_particles.append(p)


func _add_mist(count: int, tint: Color) -> void:
	if count <= 0:
		return
	var c := _canvas_size()
	var p := CPUParticles2D.new()
	p.name = "Mist"
	p.texture = _tex("mist")
	p.amount = count
	p.lifetime = 18.0
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	p.position = Vector2(c.x * 0.5, c.y * 0.62)
	p.emission_rect_extents = Vector2(c.x * 0.62, c.y * 0.30)
	p.direction = Vector2(1.0, -0.05)
	p.spread = 10.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 20.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -2.0
	p.angular_velocity_max = 2.0
	p.scale_amount_min = 2.2
	p.scale_amount_max = 3.6
	p.color = tint
	p.color_ramp = _ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.3, Color(1.0, 1.0, 1.0, 0.2)], [0.7, Color(1.0, 1.0, 1.0, 0.2)], [1.0, Color(1.0, 1.0, 1.0, 0.0)]])
	_layer_l3.add_child(p)
	_weather_particles.append(p)


func _add_snow(count: int) -> void:
	if count <= 0:
		return
	var c := _canvas_size()
	var p := CPUParticles2D.new()
	p.name = "Snow"
	p.texture = _tex("snow")
	p.amount = count
	p.lifetime = 11.0
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	p.position = Vector2(c.x * 0.45, -c.y * 0.06)
	p.emission_rect_extents = Vector2(c.x * 0.66, maxf(c.y * 0.04, 10.0))
	p.direction = Vector2(0.12, 1.0)
	p.spread = 10.0
	p.gravity = Vector2(8.0, 12.0)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 62.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_min = 0.2
	p.scale_amount_max = 0.5
	p.color = Color(0.84, 0.89, 0.91, 0.85)
	p.color_ramp = _ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.06, Color(1.0, 1.0, 1.0, 1.0)], [0.88, Color(1.0, 1.0, 1.0, 1.0)], [1.0, Color(1.0, 1.0, 1.0, 0.0)]])
	_layer_l3.add_child(p)
	_weather_particles.append(p)


func _add_wind(count: int) -> void:
	if count <= 0:
		return
	var c := _canvas_size()
	var p := CPUParticles2D.new()
	p.name = "WindStreak"
	p.texture = _tex("rain")
	p.amount = count
	p.lifetime = 1.5
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	p.position = Vector2(c.x * 0.62, c.y * 0.42)
	p.emission_rect_extents = Vector2(c.x * 0.55, c.y * 0.40)
	p.direction = Vector2(1.0, -0.16)
	p.spread = 5.0
	p.gravity = Vector2(30.0, 0.0)
	p.initial_velocity_min = 260.0
	p.initial_velocity_max = 460.0
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.8
	p.color = Color(0.80, 0.86, 0.90, 0.18)
	p.color_ramp = _ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.3, Color(1.0, 1.0, 1.0, 0.8)], [0.7, Color(1.0, 1.0, 1.0, 0.8)], [1.0, Color(1.0, 1.0, 1.0, 0.0)]])
	_layer_l3.add_child(p)
	_weather_particles.append(p)


func _rebuild_sea() -> void:
	if _layer_l4 == null:
		return
	for ch in _layer_l4.get_children():
		if ch.has_meta("_sea_particle"):
			_layer_l4.remove_child(ch)
			ch.queue_free()
	_sea_particles.clear()
	var count := int(SEA_COUNTS[_sea_tier][_quality])
	if count <= 0:
		_apply_motion()
		return
	var spray_count := int(round(float(count) * 0.35)) if _sea_tier >= 3 else 0
	var foam_count := count - spray_count
	if foam_count > 0:
		_add_foam(foam_count)
	if spray_count > 0:
		_add_spray(spray_count)
	_apply_motion()


func _add_foam(count: int) -> void:
	var c := _canvas_size()
	var p := CPUParticles2D.new()
	p.name = "Foam"
	p.set_meta("_sea_particle", true)
	p.texture = _tex("foam")
	p.amount = count
	p.lifetime = 2.4
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	p.position = Vector2(c.x * 0.5, c.y * 0.94)
	p.emission_rect_extents = Vector2(c.x * 0.62, maxf(c.y * 0.035, 8.0))
	p.direction = Vector2(0.0, -1.0)
	p.spread = 35.0
	p.gravity = Vector2(0.0, 40.0)
	p.initial_velocity_min = 20.0 + _sea_tier * 18.0
	p.initial_velocity_max = 70.0 + _sea_tier * 40.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4 + _sea_tier * 0.2
	p.color = Color(0.86, 0.92, 0.95, 0.55)
	p.color_ramp = _ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.25, Color(1.0, 1.0, 1.0, 0.85)], [0.75, Color(1.0, 1.0, 1.0, 0.7)], [1.0, Color(1.0, 1.0, 1.0, 0.0)]])
	p.material = _add_mat()
	_layer_l4.add_child(p)
	_sea_particles.append(p)


func _add_spray(count: int) -> void:
	var c := _canvas_size()
	var p := CPUParticles2D.new()
	p.name = "SeaSpray"
	p.set_meta("_sea_particle", true)
	p.texture = _tex("spray")
	p.amount = count
	p.lifetime = 1.5
	p.preprocess = p.lifetime
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	p.position = Vector2(c.x * 0.5, c.y * 0.95)
	p.emission_rect_extents = Vector2(c.x * 0.58, maxf(c.y * 0.03, 8.0))
	p.direction = Vector2(0.2, -1.0)
	p.spread = 26.0
	p.gravity = Vector2(30.0, 420.0)
	p.initial_velocity_min = 160.0 + _sea_tier * 30.0
	p.initial_velocity_max = 320.0 + _sea_tier * 60.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color = Color(0.9, 0.95, 0.97, 0.7)
	p.color_ramp = _ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.08, Color(1.0, 1.0, 1.0, 1.0)], [0.7, Color(1.0, 1.0, 1.0, 0.7)], [1.0, Color(1.0, 1.0, 1.0, 0.0)]])
	p.material = _add_mat()
	_layer_l4.add_child(p)
	_sea_particles.append(p)


func _apply_sea_visuals() -> void:
	if _sea_glow == null:
		return
	var base := float(SEA_GLOW[_sea_tier])
	if _time_id == "night" or _weather_id == "night":
		base *= 0.8
	_sea_glow.set_meta("base_alpha", base)
	_sea_glow.modulate.a = base
	_sea_glow.visible = base > 0.001
	_apply_motion()


func _apply_motion() -> void:
	var visible_ok := not _reduce_motion
	for p in _weather_particles:
		if is_instance_valid(p):
			p.visible = visible_ok
			p.emitting = visible_ok
	for p in _sea_particles:
		if is_instance_valid(p):
			p.visible = visible_ok
			p.emitting = visible_ok
	if _layer_l4 != null and not visible_ok:
		_layer_l4.position = Vector2.ZERO
	if _flash_rect != null and not visible_ok and _reduce_flash:
		_flash = 0.0
		_flash_rect.visible = false


func _process(delta: float) -> void:
	if not _built:
		return
	_time += delta
	_update_light_flicker()
	_update_sea_motion()
	_update_flash(delta)


func _update_sea_motion() -> void:
	if _sea_glow != null and _sea_glow.has_meta("base_alpha"):
		var base := float(_sea_glow.get_meta("base_alpha"))
		if _reduce_motion:
			_sea_glow.modulate.a = base
		else:
			_sea_glow.modulate.a = base * (0.78 + 0.22 * sin(_time * 0.9 + _sea_tier * 0.6))
	if _layer_l4 != null:
		var amp := float(SEA_SWAY[_sea_tier])
		if _quality == "low":
			amp *= 0.5
		elif _quality == "med":
			amp *= 0.8
		if _reduce_motion:
			amp = 0.0
		_layer_l4.position = Vector2(sin(_time * 1.1) * amp * 0.5, sin(_time * 1.6 + 0.7) * amp)


func _update_flash(delta: float) -> void:
	if _flash_rect == null or not is_instance_valid(_flash_rect):
		return
	if _weather_id == "typhoon" and not _reduce_flash:
		_flash_wait -= delta
		if _flash_wait <= 0.0:
			_flash = 1.0
			_flash_wait = _rng.randf_range(6.0, 12.0)
	else:
		_flash = 0.0
		if _weather_id == "typhoon" and _reduce_flash:
			_flash_wait = _rng.randf_range(6.0, 12.0)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.6)
		_flash_rect.modulate.a = _flash * _flash * 0.38
		_flash_rect.visible = true
	else:
		_flash_rect.modulate.a = 0.0
		_flash_rect.visible = false


func _add_mat() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func _ramp(points: Array) -> Gradient:
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for pt in points:
		offs.append(float(pt[0]))
		cols.append(pt[1])
	var g := Gradient.new()
	g.offsets = offs
	g.colors = cols
	return g


func _tex(kind: String) -> Texture2D:
	match kind:
		"rain":
			var tr := Kit.fx_texture("rain_streak.png")
			return tr if tr != null else _proc_rain()
		"snow":
			var ts := Kit.fx_texture("snow_flake.png")
			return ts if ts != null else _proc_radial("snow", 32, 0.55)
		"mist":
			var tm := Kit.fx_texture("mist_puff.png")
			return tm if tm != null else _proc_radial("mist", 256, 0.0)
		"spray":
			var tp := Kit.fx_texture("spray_drop.png")
			return tp if tp != null else _proc_radial("spray", 24, 0.6)
		"foam":
			var tf := Kit.fx_texture("foam_ring.png")
			return tf if tf != null else _proc_radial("foam", 64, 0.35)
		_:
			var td := Kit.fx_texture("soft_dot.png")
			return td if td != null else _proc_radial("dot", 32, 0.5)


func _glow_tex() -> Texture2D:
	var tg := Kit.fx_texture("glow_warm.png")
	if tg != null:
		return tg
	return _proc_radial("glow", 64, 0.15)


func _proc_rain() -> Texture2D:
	var cached: Texture2D = _proc_cache.get("proc_rain", null)
	if cached != null:
		return cached
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.9), Color(1.0, 1.0, 1.0, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 8
	t.height = 96
	t.fill = GradientTexture2D.FILL_LINEAR
	t.fill_from = Vector2(0.5, 0.0)
	t.fill_to = Vector2(0.5, 1.0)
	_proc_cache["proc_rain"] = t
	return t


func _proc_radial(key: String, size: int, core: float) -> Texture2D:
	var cache_key := "proc_%s_%d_%s" % [key, size, str(core)]
	var cached: Texture2D = _proc_cache.get(cache_key, null)
	if cached != null:
		return cached
	var g := Gradient.new()
	if core > 0.01:
		g.offsets = PackedFloat32Array([0.0, core, 1.0])
		g.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0, 0.4), Color(1.0, 1.0, 1.0, 0.0)])
	else:
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.7), Color(1.0, 1.0, 1.0, 0.3), Color(1.0, 1.0, 1.0, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	_proc_cache[cache_key] = t
	return t


func set_quality(q: String) -> void:
	var nq := normalize_quality(q)
	if nq == "":
		push_warning("AmbientLayer 未知画质档：%s" % q)
		return
	if nq == _quality and _built:
		return
	_quality = nq
	if _built:
		_rebuild_weather()
		_rebuild_sea()
		_apply_sea_visuals()
		_update_light_flicker()


func _apply_preset_fields(pid: String) -> void:
	if not PRESETS.has(pid):
		return
	var p: Dictionary = PRESETS[pid]
	_time_id = str(p.get("time", "afternoon"))
	_weather_id = str(p.get("weather", "clear"))
	_sea_tier = clampi(int(p.get("sea_state", 0)), 0, 4)


func set_preset(id: String) -> void:
	var raw := id.strip_edges()
	if raw == "":
		if _preset_id != "":
			_preset_id = ""
			if _built:
				_sync_tint()
				_apply_lights()
		return
	var pid := normalize_preset(raw)
	if pid == "":
		push_warning("AmbientLayer 未知氛围预设：%s" % id)
		return
	if pid == _preset_id and _built:
		return
	_preset_id = pid
	_apply_preset_fields(pid)
	if _built:
		_sync_all(true)


func set_time_of_day(id: String) -> void:
	var nid := normalize_time(id)
	if nid == "":
		if normalize_preset(id) == "mist_rain":
			set_preset("mist_rain")
			return
		push_warning("AmbientLayer 未知时辰：%s" % id)
		return
	if nid == _time_id and _built:
		return
	_time_id = nid
	if _preset_id != "":
		_preset_id = ""
	if _built:
		_sync_tint()
		_apply_lights()
		_apply_sea_visuals()


func set_weather(id: String) -> void:
	var nid := normalize_weather(id)
	if nid == "":
		if normalize_preset(id) == "mist_rain":
			set_preset("mist_rain")
			return
		push_warning("AmbientLayer 未知天气：%s" % id)
		return
	if nid == _weather_id and _built:
		return
	_weather_id = nid
	if _preset_id != "":
		_preset_id = ""
	if _built:
		_sync_tint()
		_rebuild_weather()
		_apply_lights()
		_apply_sea_visuals()
		if nid == "typhoon":
			_flash_wait = _rng.randf_range(6.0, 12.0)
		else:
			_flash = 0.0
			if _flash_rect != null:
				_flash_rect.visible = false


func set_sea_state(state: Variant) -> void:
	var tier := normalize_sea_state(state)
	if tier < 0:
		push_warning("AmbientLayer 未知海况：%s" % str(state))
		return
	if tier == _sea_tier and _built:
		return
	_sea_tier = tier
	if _built:
		_rebuild_sea()
		_apply_sea_visuals()


func set_reduce_motion(on: bool) -> void:
	if on == _reduce_motion:
		return
	_reduce_motion = on
	if _built:
		_apply_motion()
		_update_light_flicker()


func set_reduce_flash(on: bool) -> void:
	if on == _reduce_flash:
		return
	_reduce_flash = on
	if _built:
		_update_light_flicker()
		if on and _flash_rect != null:
			_flash = 0.0
			_flash_rect.modulate.a = 0.0
			_flash_rect.visible = false


func apply_state(state: Dictionary) -> void:
	if state.has("preset"):
		set_preset(str(state["preset"]))
	if state.has("time"):
		set_time_of_day(str(state["time"]))
	if state.has("weather"):
		set_weather(str(state["weather"]))
	if state.has("sea_state"):
		set_sea_state(state["sea_state"])
	elif state.has("sea"):
		set_sea_state(state["sea"])


func set_from_sea_state(weather_id: String, sea_name: String) -> void:
	set_weather(weather_id)
	set_sea_state(sea_name)


func quality() -> String:
	return _quality


func get_quality() -> String:
	return canonical_quality(_quality)


func time_of_day() -> String:
	return _time_id


func get_time_of_day() -> String:
	return _time_id


func weather() -> String:
	return _weather_id


func get_weather() -> String:
	return _weather_id


func sea_state() -> int:
	return _sea_tier


func get_sea_state() -> int:
	return _sea_tier


func preset() -> String:
	return _preset_id


func get_preset() -> String:
	return _preset_id


func sea_state_name() -> String:
	return str(SEA_STATES[_sea_tier])


func total_particles() -> int:
	if not _built:
		return 0
	return _sum_particles(_layer_l3) + _sum_particles(_layer_l4)


func _sum_particles(node: Node) -> int:
	if node == null:
		return 0
	var total := 0
	if node is CPUParticles2D:
		total += (node as CPUParticles2D).amount
	for ch in node.get_children():
		total += _sum_particles(ch)
	return total
