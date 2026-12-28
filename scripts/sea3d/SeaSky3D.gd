class_name SeaSky3D
extends Node3D
## 2026 物理天空穹顶与 AgX 光照氛围系统（支持晨 / 晴 / 暮 / 崖山雾 4 档实时切换）。
## Headless 模式下自动关闭阴影、SSAO、Glow 与 VolumetricFog，确保零报错零告警。

const SKY_SHADER := "res://assets/shaders/sea3d/sky_modern_2026.gdshader"

const PRESETS := {
	"morning": {
		"label": "破晓晨光",
		"sun_rot_deg": Vector3(-16.0, -58.0, 0.0),
		"sun_color": Color(1.0, 0.84, 0.64),
		"sun_energy": 1.65,
		"ambient_energy": 0.45,
		"sky_zenith": Color(0.16, 0.30, 0.46),
		"sky_horizon": Color(0.86, 0.78, 0.68),
		"fog_tint": Color(0.76, 0.74, 0.70),
		"cloud_lit": Color(0.98, 0.90, 0.80),
		"cloud_shade": Color(0.46, 0.50, 0.56),
		"cloud_coverage": 0.50,
		"cloud_speed": 0.008,
		"sun_glow": 1.45,
		"fog_density": 0.00023,
		"vol_fog": false,
		"exposure": 1.0,
		"shallow_color": Color(0.19, 0.47, 0.44),
		"mid_color": Color(0.08, 0.25, 0.33),
		"deep_color": Color(0.03, 0.10, 0.17),
	},
	"clear": {
		"label": "晴空朗日",
		"sun_rot_deg": Vector3(-28.0, -34.0, 0.0),
		"sun_color": Color(1.0, 0.94, 0.82),
		"sun_energy": 1.95,
		"ambient_energy": 0.50,
		"sky_zenith": Color(0.11, 0.28, 0.46),
		"sky_horizon": Color(0.68, 0.79, 0.81),
		"fog_tint": Color(0.65, 0.75, 0.78),
		"cloud_lit": Color(0.96, 0.95, 0.91),
		"cloud_shade": Color(0.43, 0.51, 0.58),
		"cloud_coverage": 0.46,
		"cloud_speed": 0.009,
		"sun_glow": 1.20,
		"fog_density": 0.00017,
		"vol_fog": false,
		"exposure": 1.0,
		"shallow_color": Color(0.20, 0.54, 0.49),
		"mid_color": Color(0.09, 0.29, 0.38),
		"deep_color": Color(0.032, 0.11, 0.19),
	},
	"dusk": {
		"label": "落日熔金",
		"sun_rot_deg": Vector3(-8.5, 42.0, 0.0),
		"sun_color": Color(1.0, 0.62, 0.34),
		"sun_energy": 1.55,
		"ambient_energy": 0.36,
		"sky_zenith": Color(0.10, 0.16, 0.29),
		"sky_horizon": Color(0.84, 0.54, 0.38),
		"fog_tint": Color(0.68, 0.50, 0.42),
		"cloud_lit": Color(0.98, 0.72, 0.50),
		"cloud_shade": Color(0.28, 0.26, 0.32),
		"cloud_coverage": 0.56,
		"cloud_speed": 0.011,
		"sun_glow": 1.85,
		"fog_density": 0.00022,
		"vol_fog": false,
		"exposure": 1.04,
		"shallow_color": Color(0.18, 0.38, 0.36),
		"mid_color": Color(0.07, 0.19, 0.26),
		"deep_color": Color(0.025, 0.07, 0.13),
	},
	"yashan_fog": {
		"label": "崖山重雾",
		"sun_rot_deg": Vector3(-24.0, -25.0, 0.0),
		"sun_color": Color(0.82, 0.86, 0.86),
		"sun_energy": 0.82,
		"ambient_energy": 0.58,
		"sky_zenith": Color(0.32, 0.39, 0.42),
		"sky_horizon": Color(0.56, 0.61, 0.61),
		"fog_tint": Color(0.52, 0.57, 0.58),
		"cloud_lit": Color(0.68, 0.72, 0.72),
		"cloud_shade": Color(0.32, 0.37, 0.40),
		"cloud_coverage": 0.84,
		"cloud_speed": 0.013,
		"sun_glow": 0.45,
		"fog_density": 0.00056,
		"vol_fog": true,
		"exposure": 0.96,
		"shallow_color": Color(0.18, 0.34, 0.34),
		"mid_color": Color(0.08, 0.20, 0.25),
		"deep_color": Color(0.04, 0.10, 0.14),
	},
}

var world_env: WorldEnvironment = null
var env: Environment = null
var sky_mat: ShaderMaterial = null
var sun: DirectionalLight3D = null
var fill_light: DirectionalLight3D = null
var current_preset: String = "clear"
var is_headless: bool = false
var _dynamic_active: bool = false
var _last_dynamic_data: Dictionary = {}

## 连续日夜时辰关键帧（hour, label, sun_rot_deg, sun_color, sun_energy, ambient_energy,
## sky_zenith, sky_horizon, fog_tint, cloud_lit, cloud_shade, cloud_coverage, sun_glow, fog_density, exposure, shallow, mid, deep）
const DAY_KEYS := [
	{"h": 0.0, "label": "子夜月海", "rot": Vector3(-34.0, 28.0, 0.0), "sun": Color(0.62, 0.75, 0.94), "se": 0.62, "ae": 0.34,
		"zen": Color(0.032, 0.064, 0.140), "hor": Color(0.13, 0.21, 0.30), "fog": Color(0.11, 0.18, 0.26),
		"clit": Color(0.42, 0.52, 0.66), "csh": Color(0.10, 0.15, 0.24), "cc": 0.42, "sg": 0.78, "fd": 0.00024, "ex": 1.12,
		"sh": Color(0.06, 0.18, 0.24), "md": Color(0.03, 0.10, 0.18), "dp": Color(0.015, 0.045, 0.095)},
	{"h": 5.6, "label": "卯时破晓", "rot": Vector3(-12.0, -68.0, 0.0), "sun": Color(1.0, 0.80, 0.58), "se": 1.48, "ae": 0.44,
		"zen": Color(0.14, 0.27, 0.44), "hor": Color(0.86, 0.74, 0.63), "fog": Color(0.72, 0.68, 0.65),
		"clit": Color(0.98, 0.88, 0.76), "csh": Color(0.42, 0.46, 0.54), "cc": 0.50, "sg": 1.50, "fd": 0.00024, "ex": 1.02,
		"sh": Color(0.18, 0.44, 0.42), "md": Color(0.08, 0.24, 0.32), "dp": Color(0.03, 0.095, 0.16)},
	{"h": 12.0, "label": "午时晴日", "rot": Vector3(-42.0, -24.0, 0.0), "sun": Color(1.0, 0.96, 0.88), "se": 2.02, "ae": 0.52,
		"zen": Color(0.10, 0.28, 0.48), "hor": Color(0.68, 0.80, 0.82), "fog": Color(0.65, 0.76, 0.79),
		"clit": Color(0.97, 0.96, 0.92), "csh": Color(0.44, 0.53, 0.60), "cc": 0.45, "sg": 1.15, "fd": 0.00016, "ex": 1.00,
		"sh": Color(0.20, 0.55, 0.50), "md": Color(0.09, 0.30, 0.39), "dp": Color(0.032, 0.11, 0.19)},
	{"h": 17.8, "label": "酉时暮金", "rot": Vector3(-8.5, 48.0, 0.0), "sun": Color(1.0, 0.62, 0.34), "se": 1.56, "ae": 0.38,
		"zen": Color(0.10, 0.16, 0.30), "hor": Color(0.84, 0.54, 0.38), "fog": Color(0.66, 0.49, 0.41),
		"clit": Color(0.98, 0.72, 0.50), "csh": Color(0.28, 0.26, 0.32), "cc": 0.54, "sg": 1.85, "fd": 0.00022, "ex": 1.04,
		"sh": Color(0.18, 0.38, 0.36), "md": Color(0.07, 0.19, 0.26), "dp": Color(0.025, 0.07, 0.13)},
	{"h": 20.8, "label": "戌时初夜", "rot": Vector3(-28.0, 32.0, 0.0), "sun": Color(0.58, 0.71, 0.90), "se": 0.60, "ae": 0.34,
		"zen": Color(0.035, 0.068, 0.148), "hor": Color(0.14, 0.22, 0.32), "fog": Color(0.12, 0.19, 0.27),
		"clit": Color(0.42, 0.52, 0.66), "csh": Color(0.11, 0.16, 0.25), "cc": 0.44, "sg": 0.80, "fd": 0.00024, "ex": 1.12,
		"sh": Color(0.06, 0.18, 0.24), "md": Color(0.03, 0.10, 0.18), "dp": Color(0.015, 0.045, 0.095)},
	{"h": 24.0, "label": "子夜月海", "rot": Vector3(-34.0, 28.0, 0.0), "sun": Color(0.62, 0.75, 0.94), "se": 0.62, "ae": 0.34,
		"zen": Color(0.032, 0.064, 0.140), "hor": Color(0.13, 0.21, 0.30), "fog": Color(0.11, 0.18, 0.26),
		"clit": Color(0.42, 0.52, 0.66), "csh": Color(0.10, 0.15, 0.24), "cc": 0.42, "sg": 0.78, "fd": 0.00024, "ex": 1.12,
		"sh": Color(0.06, 0.18, 0.24), "md": Color(0.03, 0.10, 0.18), "dp": Color(0.015, 0.045, 0.095)},
]


func _ready() -> void:
	is_headless = (DisplayServer.get_name() == "headless")
	_build()
	apply_preset(current_preset)


func _build() -> void:
	var sh := load(SKY_SHADER) as Shader
	sky_mat = ShaderMaterial.new()
	if sh != null:
		sky_mat.shader = sh

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 1.15
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_aerial_perspective = 0.72
	env.fog_sky_affect = 0.35

	if not is_headless:
		env.ssao_enabled = true
		env.ssao_intensity = 1.15
		env.ssao_radius = 1.4
		env.glow_enabled = true
		env.glow_intensity = 0.28
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.15
	else:
		env.ssao_enabled = false
		env.glow_enabled = false
		env.volumetric_fog_enabled = false

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.shadow_enabled = not is_headless
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 320.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)

	fill_light = DirectionalLight3D.new()
	fill_light.name = "SkyFillLight"
	fill_light.rotation_degrees = Vector3(-35.0, 145.0, 0.0)
	fill_light.light_color = Color(0.62, 0.74, 0.84)
	fill_light.light_energy = 0.24
	fill_light.shadow_enabled = false
	add_child(fill_light)


func apply_preset(preset_id: String) -> Dictionary:
	if not PRESETS.has(preset_id):
		preset_id = "clear"
	current_preset = preset_id
	_dynamic_active = false
	var p: Dictionary = PRESETS[preset_id]
	_apply_dict(p)
	return p


func apply_time_of_day(hour_0_24: float) -> Dictionary:
	var h := fposmod(hour_0_24, 24.0)
	var a: Dictionary = DAY_KEYS[0]
	var b: Dictionary = DAY_KEYS[DAY_KEYS.size() - 1]
	for i in range(DAY_KEYS.size() - 1):
		var ka: Dictionary = DAY_KEYS[i]
		var kb: Dictionary = DAY_KEYS[i + 1]
		if h >= float(ka["h"]) and h <= float(kb["h"]):
			a = ka
			b = kb
			break
	var span := maxf(float(b["h"]) - float(a["h"]), 0.001)
	var t := clampf((h - float(a["h"])) / span, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var label := str(a["label"]) if t < 0.55 else str(b["label"])
	var data := {
		"label": label,
		"hour": h,
		"sun_rot_deg": (a["rot"] as Vector3).lerp(b["rot"] as Vector3, t),
		"sun_color": (a["sun"] as Color).lerp(b["sun"] as Color, t),
		"sun_energy": lerpf(float(a["se"]), float(b["se"]), t),
		"ambient_energy": lerpf(float(a["ae"]), float(b["ae"]), t),
		"sky_zenith": (a["zen"] as Color).lerp(b["zen"] as Color, t),
		"sky_horizon": (a["hor"] as Color).lerp(b["hor"] as Color, t),
		"fog_tint": (a["fog"] as Color).lerp(b["fog"] as Color, t),
		"cloud_lit": (a["clit"] as Color).lerp(b["clit"] as Color, t),
		"cloud_shade": (a["csh"] as Color).lerp(b["csh"] as Color, t),
		"cloud_coverage": lerpf(float(a["cc"]), float(b["cc"]), t),
		"cloud_speed": 0.009,
		"sun_glow": lerpf(float(a["sg"]), float(b["sg"]), t),
		"fog_density": lerpf(float(a["fd"]), float(b["fd"]), t),
		"vol_fog": false,
		"exposure": lerpf(float(a["ex"]), float(b["ex"]), t),
		"shallow_color": (a["sh"] as Color).lerp(b["sh"] as Color, t),
		"mid_color": (a["md"] as Color).lerp(b["md"] as Color, t),
		"deep_color": (a["dp"] as Color).lerp(b["dp"] as Color, t),
	}
	_dynamic_active = true
	_last_dynamic_data = data
	current_preset = "dynamic"
	_apply_dict(data)
	return data


func _apply_dict(p: Dictionary) -> void:
	if sun != null:
		sun.rotation_degrees = p["sun_rot_deg"]
		sun.light_color = p["sun_color"]
		sun.light_energy = float(p["sun_energy"])
	if env != null:
		env.ambient_light_energy = float(p["ambient_energy"])
		env.fog_light_color = p["fog_tint"]
		env.fog_density = float(p["fog_density"])
		env.tonemap_exposure = float(p["exposure"])
		if not is_headless:
			env.volumetric_fog_enabled = bool(p.get("vol_fog", false))
			if env.volumetric_fog_enabled:
				env.volumetric_fog_density = 0.008
				env.volumetric_fog_albedo = p["fog_tint"]
	if sky_mat != null:
		sky_mat.set_shader_parameter("sky_zenith", p["sky_zenith"])
		sky_mat.set_shader_parameter("sky_horizon", p["sky_horizon"])
		sky_mat.set_shader_parameter("fog_tint", p["fog_tint"])
		sky_mat.set_shader_parameter("sun_tint", p["sun_color"])
		sky_mat.set_shader_parameter("cloud_lit", p["cloud_lit"])
		sky_mat.set_shader_parameter("cloud_shade", p["cloud_shade"])
		sky_mat.set_shader_parameter("cloud_coverage", float(p["cloud_coverage"]))
		sky_mat.set_shader_parameter("cloud_speed", float(p["cloud_speed"]))
		sky_mat.set_shader_parameter("sun_glow", float(p["sun_glow"]))


## 指向太阳的单位向量（与 DirectionalLight3D / Sky shader LIGHT0_DIRECTION 严格同向）
func get_sun_direction() -> Vector3:
	if sun == null:
		return Vector3(-0.5, 0.42, -0.75).normalized()
	return sun.global_transform.basis.z.normalized()


func get_preset_data() -> Dictionary:
	if _dynamic_active and not _last_dynamic_data.is_empty():
		return _last_dynamic_data
	return PRESETS.get(current_preset, PRESETS["clear"])
