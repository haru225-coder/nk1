extends SceneTree
## 3D 风涛 / 浅滩暗礁 / 测深与人心 HUD 探针（V2+V5+V6+V7+V11）
## 校验：
##   - SeaSky3D 三档风涛 fog_density / cloud_coverage / sun_energy 不被日夜循环覆盖；
##   - headless 下体积雾、雨粒子、闪电不启用；
##   - SeaOcean3D 风强三档、浪花阈值增益、浅滩与暗礁 shader uniform 读写；
##   - DepthSoundingWidget / CrewMoraleWidget 四态边界与预警阶段。
## 运行：godot --headless --path . -s res://tools/qa_sea3d_vfx_hud_probe.gd

const TAG := "QA_SEA3D_VFX_HUD"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const SkyScript := preload("res://scripts/sea3d/SeaSky3D.gd")
const OceanScript := preload("res://scripts/sea3d/SeaOcean3D.gd")
const WaveFieldScript := preload("res://scripts/sea3d/SeaWaveField.gd")
const DepthScript := preload("res://scripts/ui/DepthSoundingWidget.gd")
const MoraleScript := preload("res://scripts/ui/CrewMoraleWidget.gd")

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_check(false, "主流程跑到收尾（%s）" % _tally.abort_note())
		_report()


func _check(ok: bool, msg: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		_fails += 1
		print("  ✗ " + msg)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _approx(a: float, b: float, eps: float = 0.000001) -> bool:
	return absf(a - b) <= eps


func _run() -> void:
	var is_headless := (DisplayServer.get_name() == "headless")
	print("== A、SeaSky3D 风涛叠加层（headless=%s）" % str(is_headless))
	await _sec_sky(is_headless)
	print("== B、SeaOcean3D 风强 / 浪花 / 浅滩暗礁 uniform")
	await _sec_ocean()
	print("== C、测深铅锤与人心组件四态边界")
	await _sec_widgets()
	_report()


func _sec_sky(is_headless: bool) -> void:
	var sky: Node3D = SkyScript.new()
	sky.name = "ProbeSky"
	root.add_child(sky)
	await _frames(2)
	var env: Environment = sky.get("env")
	var mat: ShaderMaterial = sky.get("sky_mat")
	var sun: DirectionalLight3D = sky.get("sun")
	_check(env != null and mat != null and sun != null, "SeaSky3D 构建 env / sky_mat / sun")
	if env == null or mat == null or sun == null:
		root.remove_child(sky)
		sky.free()
		return

	var expect := {
		1: {"fog": 0.00045, "cloud": 0.70, "sun": 1.30},
		2: {"fog": 0.00090, "cloud": 0.86, "sun": 0.85},
		3: {"fog": 0.00160, "cloud": 0.97, "sun": 0.55},
	}
	for tier in [1, 2, 3]:
		sky.call("set_storm_tier", tier, 1.0)
		await _frames(1)
		var e: Dictionary = expect[tier]
		_check(_approx(env.fog_density, float(e["fog"]), 0.00001),
			"风涛档 %d fog_density=%.5f（期望 %.5f）" % [tier, env.fog_density, float(e["fog"])])
		var cc = mat.get_shader_parameter("cloud_coverage")
		_check(cc != null and _approx(float(cc), float(e["cloud"]), 0.001),
			"风涛档 %d cloud_coverage=%.2f（期望 %.2f）" % [tier, float(cc) if cc != null else -1.0, float(e["cloud"])])
		_check(_approx(sun.light_energy, float(e["sun"]), 0.001),
			"风涛档 %d sun_energy=%.2f（期望 %.2f）" % [tier, sun.light_energy, float(e["sun"])])
		_check(int(sky.call("get_storm_tier")) == tier, "get_storm_tier() == %d" % tier)

	# 日夜循环必须叠在风暴之上，不能把风暴值覆盖回晴日
	var d: Dictionary = sky.call("apply_time_of_day", 12.0)
	_check(_approx(env.fog_density, 0.00160, 0.00001), "apply_time_of_day 后 fog_density 仍保持狂涛值（%.5f）" % env.fog_density)
	var cc2 = mat.get_shader_parameter("cloud_coverage")
	_check(cc2 != null and _approx(float(cc2), 0.97, 0.001), "apply_time_of_day 后 cloud_coverage 仍保持 0.97")
	_check(_approx(sun.light_energy, 0.55, 0.001), "apply_time_of_day 后 sun_energy 仍保持 0.55")
	_check(d.has("label"), "apply_time_of_day 返回数据仍含时段标签")
	if is_headless:
		_check(not env.volumetric_fog_enabled, "headless 下不启用体积雾")
		_check(sky.get_node_or_null("StormRain3D") == null, "headless 下不创建雨粒子节点")

	# 档位 0 恢复常态，再切回档位验证动态日夜末尾不被覆盖
	sky.call("set_storm_tier", 2, 1.0)
	sky.call("apply_time_of_day", 6.5)
	_check(_approx(env.fog_density, 0.00090, 0.00001), "晨间日夜更新后仍为风涛 fog_density（%.5f）" % env.fog_density)
	sky.call("set_storm_tier", 0, 0.0)
	await _frames(1)
	_check(int(sky.call("get_storm_tier")) == 0, "set_storm_tier(0) 恢复常态档")
	_check(env.fog_density < 0.00040, "常态 fog_density 已回落（%.5f）" % env.fog_density)

	root.remove_child(sky)
	sky.free()


func _sec_ocean() -> void:
	var ocean: Node3D = OceanScript.new()
	ocean.name = "ProbeOcean"
	root.add_child(ocean)
	await _frames(2)
	var mat: ShaderMaterial = ocean.get("ocean_mat")
	_check(mat != null, "SeaOcean3D 构建 ocean_mat")
	if mat == null:
		root.remove_child(ocean)
		ocean.free()
		return
	var sh: Shader = mat.shader
	var names: Array = []
	if sh != null:
		for u in sh.get_shader_uniform_list():
			names.append(str(u.get("name", "")))
	for req in ["foam_crest_lo", "foam_crest_hi", "foam_gain", "shoal_tint_color", "shoal_depth_full", "shoal_depth_fade", "shoal_strength", "reef_pts", "reef_count"]:
		_check(names.has(req), "海面 shader 声明 uniform：%s" % req)

	var wf = WaveFieldScript.new()
	ocean.call("bind_wave_field", wf)
	var base_wind := float(wf.get("wind_strength"))
	_check(_approx(base_wind, 0.58, 0.001), "SeaWaveField 默认风强 0.58（%.2f）" % base_wind)

	var wind_expect := {1: 0.72, 2: 0.86, 3: 1.00}
	for tier in [1, 2, 3]:
		ocean.call("set_storm_tier", tier, 1.0)
		await _frames(1)
		var ew: float = wind_expect[tier]
		var wf_w := float(wf.get("wind_strength"))
		var mw = mat.get_shader_parameter("wind_strength")
		_check(_approx(wf_w, ew, 0.001), "风涛档 %d WaveField.wind_strength=%.2f（期望 %.2f）" % [tier, wf_w, ew])
		_check(mw != null and _approx(float(mw), ew, 0.001), "风涛档 %d ocean_mat wind_strength=%.2f" % [tier, float(mw) if mw != null else -1.0])
		_check(int(ocean.call("get_storm_tier")) == tier, "SeaOcean3D get_storm_tier() == %d" % tier)
		var foam: Dictionary = ocean.call("get_foam_params")
		_check(float(foam["foam_gain"]) > 1.0, "风涛档 %d foam_gain 增强（%.2f）" % [tier, float(foam["foam_gain"])])
		var lo = mat.get_shader_parameter("foam_crest_lo")
		_check(lo != null and float(lo) < 0.55, "风涛档 %d foam_crest_lo 降低（%.2f）" % [tier, float(lo) if lo != null else -1.0])
	ocean.call("set_storm_tier", 0, 0.0)
	await _frames(1)
	_check(_approx(float(wf.get("wind_strength")), base_wind, 0.001), "set_storm_tier(0) 恢复默认风强（%.2f）" % float(wf.get("wind_strength")))
	var mw0 = mat.get_shader_parameter("wind_strength")
	_check(mw0 != null and _approx(float(mw0), base_wind, 0.001), "set_storm_tier(0) 恢复海面 shader wind_strength")

	# 浅滩 uniform
	var tint := Color(0.62, 0.58, 0.36)
	ocean.call("set_shoal_params", tint, 1.2, 5.0, 0.75)
	var t0 = mat.get_shader_parameter("shoal_tint_color")
	_check(t0 is Color and (t0 as Color).is_equal_approx(tint), "shoal_tint_color 读写一致")
	_check(_approx(float(mat.get_shader_parameter("shoal_depth_full")), 1.2, 0.001), "shoal_depth_full == 1.2")
	_check(_approx(float(mat.get_shader_parameter("shoal_depth_fade")), 5.0, 0.001), "shoal_depth_fade == 5.0")
	_check(_approx(float(mat.get_shader_parameter("shoal_strength")), 0.75, 0.001), "shoal_strength == 0.75")

	# 暗礁 uniform（最多 8 个，超量截断并补零）
	var pts: Array = []
	for i in range(10):
		pts.append(Vector4(float(i) * 10.0, float(i) * -4.0, 6.0 + float(i), 0.45 + 0.05 * float(i)))
	ocean.call("set_reef_points", pts)
	var rp = mat.get_shader_parameter("reef_pts")
	_check(rp != null and (rp as Array).size() == 8, "reef_pts 固定 8 槽位")
	if rp is Array and (rp as Array).size() == 8:
		_check((rp[0] as Vector4).is_equal_approx(Vector4(0.0, 0.0, 6.0, 0.45)), "reef_pts[0] 写入正确")
		_check((rp[7] as Vector4).is_equal_approx(Vector4(70.0, -28.0, 13.0, 0.80)), "reef_pts[7] 超量截断保留前 8 点")
		_check((rp[0] as Vector4).length() > 0.0, "reef_pts 非空")
	_check(_approx(float(mat.get_shader_parameter("reef_count")), 8.0, 0.001), "reef_count 截断为 8")
	_check(int(ocean.call("get_reef_count")) == 8, "get_reef_count() == 8")
	_check((ocean.call("get_reef_points") as Array).size() == 8, "get_reef_points() 返回 8 槽")

	root.remove_child(ocean)
	ocean.free()


func _sec_widgets() -> void:
	print("-- 测深")
	var depth: Control = DepthScript.new()
	depth.name = "ProbeDepth"
	root.add_child(depth)
	await _frames(2)
	_check(depth.size.x > 0.0 and depth.size.y > 0.0, "DepthSoundingWidget 具备可见尺寸")

	var d_expect := [
		[12.0, "deep", 0],
		[8.0, "deep", 0],
		[6.0, "deep", 0],
		[5.99, "gradual", 1],
		[3.0, "gradual", 1],
		[2.99, "shallow", 2],
		[1.8, "shallow", 2],
		[1.79, "danger", 3],
		[0.0, "danger", 3],
	]
	for row in d_expect:
		var dval: float = row[0]
		var st: String = row[1]
		var tr: int = row[2]
		depth.call("update_depth", dval, false)
		_check(str(depth.call("get_depth_state")) == st and int(depth.call("get_depth_tier")) == tr,
			"测深 %.2fm → %s（tier=%d）" % [dval, st, tr])
	depth.call("update_depth", 12.0, true)
	_check(str(depth.call("get_depth_state")) == "danger", "is_shoal=true 时即使深水也进入 danger")
	_check(bool(depth.call("is_shoal_warning")), "is_shoal_warning() 为真")

	print("-- 测深数字与危险色")
	var dlabel: Label = depth.call("get_depth_label") as Label
	_check(dlabel != null, "测深组件带可读 Label 子节点（headless 可读）")
	_check(str(depth.call("get_depth_text")).contains("拓") and str(depth.call("get_depth_text")).contains("浅"),
		"is_shoal 危险态文本含「浅」与「拓」")
	_check(dlabel != null and dlabel.text == str(depth.call("get_depth_text")), "Label 文本与组件文本一致")
	_check((depth.call("get_depth_color") as Color).is_equal_approx(UiTheme.SEAL),
		"危险态数字色为 UiTheme.SEAL")
	_check((depth.call("get_frame_color") as Color).is_equal_approx(UiTheme.SEAL),
		"危险态边框色为 UiTheme.SEAL")
	depth.call("update_depth", 0.8, false)
	_check(str(depth.call("get_depth_text")) == "浅 0.4拓", "浅水 0.8m（<1.8m）文本按拓换算并带「浅」：%s" % str(depth.call("get_depth_text")))
	_check(dlabel != null and dlabel.text == "浅 0.4拓", "浅水 Label 文本随深度更新")
	_check((depth.call("get_depth_color") as Color).is_equal_approx(UiTheme.SEAL),
		"浅水 depth<DEPTH_SHALLOW 数字为危险色")
	var txt_shallow := str(depth.call("get_depth_text"))
	depth.call("update_depth", 12.0, false)
	var txt_deep := str(depth.call("get_depth_text"))
	_check(txt_deep != txt_shallow and txt_deep == "6.6拓", "深水 12m 文本换算为 6.6拓（%s）" % txt_deep)
	_check(dlabel != null and dlabel.text == txt_deep, "深水 Label 文本随深度更新")
	_check((depth.call("get_depth_color") as Color) != UiTheme.SEAL, "深水数字不处于危险色")
	depth.call("update_depth", 1.2, false)
	_check((depth.call("get_depth_color") as Color).is_equal_approx(UiTheme.SEAL), "1.2m 浅滩数字进入危险色")
	depth.call("update_depth", 2.5, false)
	_check(str(depth.call("get_depth_text")) == "1.4拓" and not str(depth.call("get_depth_text")).contains("浅"),
		"2.5m 浅水过渡区文本仍按拓换算且不加「浅」")
	await _frames(1)

	print("-- 人心")
	var morale: Control = MoraleScript.new()
	morale.name = "ProbeMorale"
	root.add_child(morale)
	await _frames(2)
	_check(_approx(morale.size.x, 180.0, 0.01) and _approx(morale.size.y, 36.0, 0.01),
		"CrewMoraleWidget 尺寸 180×36（%.0f×%.0f）" % [morale.size.x, morale.size.y])

	var m_expect := [
		[100, "steady", 0],
		[60, "steady", 0],
		[59, "uneasy", 1],
		[40, "uneasy", 1],
		[39, "unrest", 2],
		[19, "unrest", 2],
		[18, "mutiny", 3],
		[0, "mutiny", 3],
	]
	for row in m_expect:
		var mv: int = row[0]
		var st: String = row[1]
		var tr: int = row[2]
		morale.call("update_morale", mv, false, false)
		_check(str(morale.call("get_morale_state")) == st and int(morale.call("get_morale_tier")) == tr,
			"人心 %d → %s（tier=%d）" % [mv, st, tr])

	# 预警 / 临界 / 爆发
	morale.call("update_morale", 25, false, false)
	_check(str(morale.call("get_warning_phase")) == "warning", "19–29 进入预警 warning（alpha=0.88）")
	_check(_approx(float(morale.call("get_badge_alpha")), 0.88, 0.001), "预警牌 alpha 0.88")
	morale.call("update_morale", 18, false, false)
	_check(str(morale.call("get_warning_phase")) == "critical", "≤18 且未就绪进入临界 critical")
	morale.call("update_morale", 18, true, false)
	_check(str(morale.call("get_warning_phase")) == "critical", "≤18 就绪待触发保持临界")
	morale.call("update_morale", 10, false, true)
	_check(str(morale.call("get_warning_phase")) == "burst", "active_mutiny 进入爆发 burst")
	var a0 := float(morale.call("get_badge_alpha"))
	morale.call("_process", 0.15)
	morale.call("_process", 0.15)
	var a1 := float(morale.call("get_badge_alpha"))
	_check(_approx(a0, a1, 0.0001), "headless 下爆发牌不闪烁（alpha 保持 %.2f）" % a1)
	morale.call("update_morale", 70, false, false)
	_check(str(morale.call("get_warning_phase")) == "none", "安定高人心无预警牌")
	await _frames(1)

	root.remove_child(depth)
	depth.free()
	root.remove_child(morale)
	morale.free()


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(0 if _fails == 0 else 1)
