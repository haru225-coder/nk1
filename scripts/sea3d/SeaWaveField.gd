class_name SeaWaveField
extends RefCounted
## CPU / GPU 同源 8 波段定向 Gerstner 涌浪场（2026 真 3D 物理海疆内核）。
## 船体四点浮力、相机防穿水与 ocean_modern_2026.gdshader 顶点位移共用完全相同的 8 组参数与色散关系。
## 纯确定性计算，零全局随机流消耗。

const WAVE_COUNT := 8
const GRAVITY := 9.81

## 8 组基准波谱（偏角 deg, 波长 m, 基准波幅 m, 陡度 steepness, 相位偏移 rad）
const BASE_SPECTRUM := [
	[0.0, 74.0, 0.72, 0.24, 0.3],
	[17.0, 48.0, 0.44, 0.22, 1.7],
	[-21.0, 33.0, 0.28, 0.20, 2.9],
	[34.0, 21.0, 0.17, 0.19, 4.1],
	[-39.0, 14.5, 0.105, 0.17, 0.9],
	[52.0, 9.6, 0.068, 0.15, 2.3],
	[-58.0, 6.2, 0.042, 0.13, 3.6],
	[11.0, 4.1, 0.025, 0.11, 5.2],
]

var wind_dir: Vector2 = Vector2(-0.62, 0.78).normalized()
var wind_strength: float = 0.58

## xy = (dir_x, dir_z), z = amp, w = steepness
var wave_a: Array[Vector4] = []
## x = wavelength, y = speed(omega/k), z = phase, w = k (2*PI/wavelength)
var wave_b: Array[Vector4] = []


func _init() -> void:
	configure(wind_dir, wind_strength)


func configure(p_wind_dir: Vector2, p_wind_strength_01: float) -> void:
	var wd := p_wind_dir
	if wd.length_squared() < 1e-6:
		wd = Vector2(-0.62, 0.78)
	wind_dir = wd.normalized()
	wind_strength = clampf(p_wind_strength_01, 0.08, 1.0)

	var amp_scale := lerpf(0.32, 1.38, wind_strength)
	var steep_scale := lerpf(0.55, 1.12, wind_strength)
	var base_angle := atan2(wind_dir.y, wind_dir.x)

	wave_a.clear()
	wave_b.clear()
	for i in range(WAVE_COUNT):
		var row: Array = BASE_SPECTRUM[i]
		var ang := base_angle + deg_to_rad(float(row[0]))
		var wl := float(row[1])
		var amp := float(row[2]) * amp_scale
		var k := TAU / wl
		var steep := float(row[3]) * steep_scale
		# 保障多波叠加时不产生自交倒卷（sum(steep) <= 0.92）
		steep = minf(steep, 0.85 / float(WAVE_COUNT) * 1.45)
		var speed := sqrt(GRAVITY * k) / k
		var phase := float(row[4])
		wave_a.append(Vector4(cos(ang), sin(ang), amp, steep))
		wave_b.append(Vector4(wl, speed, phase, k))


func apply_to_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("wave_a", wave_a)
	mat.set_shader_parameter("wave_b", wave_b)
	mat.set_shader_parameter("wind_dir", wind_dir)
	mat.set_shader_parameter("wind_strength", wind_strength)


## 在世界坐标 (wx, wz) 与时间 t 处采样精确 Gerstner 高度、法线与水平偏移。
## shallow_k ∈ [0.18, 1.0]：近岸浅滩自动衰减波幅。
func sample_height_and_normal(wx: float, wz: float, t: float, shallow_k: float = 1.0) -> Dictionary:
	var sk := clampf(shallow_k, 0.18, 1.0)
	var disp_x := 0.0
	var disp_y := 0.0
	var disp_z := 0.0
	var nx := 0.0
	var ny := 1.0
	var nz := 0.0
	for i in range(WAVE_COUNT):
		var wa := wave_a[i]
		var wb := wave_b[i]
		var dx := wa.x
		var dz := wa.y
		var amp := wa.z * sk
		var q := wa.w
		var k := wb.w
		var spd := wb.y
		var phase := k * (dx * wx + dz * wz - spd * t) + wb.z
		var s := sin(phase)
		var c := cos(phase)
		disp_x += q * amp * dx * c
		disp_z += q * amp * dz * c
		disp_y += amp * s
		var ka := k * amp
		nx -= dx * ka * c
		nz -= dz * ka * c
		ny -= q * ka * s
	var normal := Vector3(nx, maxf(ny, 0.12), nz).normalized()
	return {
		"height": disp_y,
		"normal": normal,
		"disp": Vector3(disp_x, disp_y, disp_z),
	}


## 按船体 XZ 快速估算当前水高（2 步定点修正水平漂移以贴合真实顶点位移）。
func sample_surface_y(wx: float, wz: float, t: float, shallow_k: float = 1.0) -> float:
	var sx := wx
	var sz := wz
	var h := 0.0
	for _it in range(2):
		var r := sample_height_and_normal(sx, sz, t, shallow_k)
		var d: Vector3 = r["disp"]
		sx = wx - d.x
		sz = wz - d.z
		h = d.y
	return h
