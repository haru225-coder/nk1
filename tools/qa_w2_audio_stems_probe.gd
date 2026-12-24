extends SceneTree
## lane w2a-qa-gates：音频战斗 / 风暴 stem 分层专项探针（data/audio_music_map.json + AudioDirector，无头）。
##   一、音图：combat_layers 四层（base / skirmish / broadside / yashan_climax）与
##       storm_layers 三层（calm / squall / typhoon）status 皆 live，live_path 非空且文件真在盘。
##   二、战斗分层：set_combat_intensity(0.1 / 0.35 / 0.65 / 0.95) 后强度回读一致，
##       活动层沿 base → skirmish → broadside → yashan_climax 切换。
##   三、风暴分层：set_storm_intensity(0.1 / 0.5 / 0.9) 后强度回读一致，
##       活动层沿 calm → squall → typhoon 切换；两路互不串层。
##   四、clear_combat_stem() / clear_storm_stem()：清空各自活动层与强度、不误伤另一路，重复清无错，
##       清空后可再次起层。
##   五、无头守卫：VO ducking（Music −8 / Amb −6 dB）及解除、暂停衰减（−6 dB）及解除、
##       Music/Amb/Master 静音开关下起层 / 切层 / 清层全程 0 SCRIPT ERROR，收尾复原声场状态。
##   六、script_err_tally 两判：本进程 SCRIPT ERROR / Parse Error 即红。
## 用法：godot --headless --path . -s res://tools/qa_w2_audio_stems_probe.gd
## 末行 QA_W2_AUDIO_STEMS PASS|FAIL cases=N fails=M；fails>0 退 1。

const TAG := "QA_W2_AUDIO_STEMS"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const MAP_PATH := "res://data/audio_music_map.json"
const COMBAT_IDS := ["base", "skirmish", "broadside", "yashan_climax"]
const STORM_IDS := ["calm", "squall", "typhoon"]
const COMBAT_STEPS := [[0.1, "base"], [0.35, "skirmish"], [0.65, "broadside"], [0.95, "yashan_climax"]]
const STORM_STEPS := [[0.1, "calm"], [0.5, "squall"], [0.9, "typhoon"]]

var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false
var _ad: Node = null
var _orig_mute: Dictionary = {}


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_expect(false, "主流程跑到收尾（%s）" % _tally.abort_note())
		_report()


func _expect(ok: bool, what: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + what)
	else:
		_fails += 1
		print("  ✗ " + what)


func _report() -> void:
	_reported = true
	_cleanup_audio()
	for v in _tally.verdicts():
		_expect(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	await process_frame
	_ad = root.get_node_or_null("AudioDirector")
	print("== 一、音图：combat / storm 各层 status == live 且 live_path 文件在盘")
	var map := _load_map()
	_expect(not map.is_empty(), "解析 %s" % MAP_PATH)
	_check_layers(map, "combat_layers", COMBAT_IDS)
	_check_layers(map, "storm_layers", STORM_IDS)

	print("== 二、战斗分层切换 base → skirmish → broadside → yashan_climax")
	_expect(_ad != null, "AudioDirector autoload 在")
	if _ad == null:
		_report()
		return
	_remember_buses()
	_expect(_ad.has_method("set_combat_intensity") and _ad.has_method("get_combat_intensity"),
		"战斗强度 setter / getter 接口在")
	_expect(_ad.has_method("get_active_combat_layer") or _ad.has_method("resolve_combat_layer"),
		"战斗层解析接口在（get_active_combat_layer / resolve_combat_layer）")
	if _ad.has_method("set_combat_intensity") and _ad.has_method("get_combat_intensity"):
		for step in COMBAT_STEPS:
			var level: float = float(step[0])
			var want: String = str(step[1])
			_ad.call("set_combat_intensity", level)
			_expect(is_equal_approx(float(_ad.call("get_combat_intensity")), level),
				"set_combat_intensity(%.2f) 回读一致" % level)
			var got := _active_combat(level)
			_expect(got == want, "战斗强度 %.2f → 活动层 %s（实得 %s）" % [level, want, got])

	print("== 三、风暴分层切换 calm → squall → typhoon")
	_expect(_ad.has_method("set_storm_intensity") and _ad.has_method("get_storm_intensity"),
		"风暴强度 setter / getter 接口在")
	_expect(_ad.has_method("get_active_storm_layer") or _ad.has_method("resolve_storm_layer"),
		"风暴层解析接口在（get_active_storm_layer / resolve_storm_layer）")
	if _ad.has_method("set_storm_intensity") and _ad.has_method("get_storm_intensity"):
		for step in STORM_STEPS:
			var level: float = float(step[0])
			var want: String = str(step[1])
			_ad.call("set_storm_intensity", level)
			_expect(is_equal_approx(float(_ad.call("get_storm_intensity")), level),
				"set_storm_intensity(%.2f) 回读一致" % level)
			var got := _active_storm(level)
			_expect(got == want, "风暴强度 %.2f → 活动层 %s（实得 %s）" % [level, want, got])
		_expect(_active_combat(0.95) == "yashan_climax",
			"风暴切层不串动战斗层（仍为 yashan_climax）")

	print("== 四、clear_combat_stem() / clear_storm_stem()")
	_expect(_ad.has_method("clear_combat_stem"), "clear_combat_stem 接口在")
	_expect(_ad.has_method("clear_storm_stem"), "clear_storm_stem 接口在")
	if _ad.has_method("clear_combat_stem") and _ad.has_method("clear_storm_stem"):
		if _ad.has_method("set_combat_intensity"):
			_ad.call("set_combat_intensity", 0.95)
		if _ad.has_method("set_storm_intensity"):
			_ad.call("set_storm_intensity", 0.9)
		_ad.call("clear_combat_stem")
		_expect(_active_combat(0.0) == "", "clear_combat_stem 清空战斗活动层")
		if _ad.has_method("get_combat_intensity"):
			_expect(is_equal_approx(float(_ad.call("get_combat_intensity")), 0.0),
				"clear_combat_stem 战斗强度归零")
		_expect(_active_storm(0.9) == "typhoon", "clear_combat_stem 不误伤风暴层")
		_ad.call("clear_storm_stem")
		_expect(_active_storm(0.0) == "", "clear_storm_stem 清空风暴活动层")
		if _ad.has_method("get_storm_intensity"):
			_expect(is_equal_approx(float(_ad.call("get_storm_intensity")), 0.0),
				"clear_storm_stem 风暴强度归零")
		_expect(_active_combat(0.0) == "", "clear_storm_stem 不误伤战斗层")
		_ad.call("clear_combat_stem")
		_ad.call("clear_storm_stem")
		_expect(_active_combat(0.0) == "" and _active_storm(0.0) == "",
			"重复 clear 两路仍为空（幂等无错）")
		if _ad.has_method("set_combat_intensity") and _ad.has_method("set_storm_intensity"):
			_ad.call("set_combat_intensity", 0.35)
			_ad.call("set_storm_intensity", 0.5)
			_expect(_active_combat(0.35) == "skirmish" and _active_storm(0.5) == "squall",
				"清空后可再次起层（skirmish / squall）")
		_ad.call("clear_combat_stem")
		_ad.call("clear_storm_stem")

	print("== 五、VO ducking / 暂停 / 静音守卫（无头）")
	_test_vo_ducking()
	await _test_pause_guard()
	await _test_mute_guard()
	_cleanup_audio()
	_report()


func _test_vo_ducking() -> void:
	_expect(_ad.has_method("set_vo_ducking") and _ad.has_method("is_vo_ducking"),
		"VO ducking 接口在")
	if _ad.has_method("set_vo_ducking") and _ad.has_method("is_vo_ducking"):
		_ad.call("set_vo_ducking", true, true)
		_expect(bool(_ad.call("is_vo_ducking")), "set_vo_ducking(true) 生效")
		if _ad.has_method("get_bus_duck_offset_db"):
			_expect(is_equal_approx(float(_ad.call("get_bus_duck_offset_db", &"Music")), -8.0),
				"VO duck 时 Music 偏移 −8 dB")
			_expect(is_equal_approx(float(_ad.call("get_bus_duck_offset_db", &"Amb")), -6.0),
				"VO duck 时 Amb 偏移 −6 dB")
		_ad.call("set_vo_ducking", false, true)
		_expect(not bool(_ad.call("is_vo_ducking")), "set_vo_ducking(false) 解除")
		if _ad.has_method("get_bus_duck_offset_db"):
			_expect(is_equal_approx(float(_ad.call("get_bus_duck_offset_db", &"Music")), 0.0)
				and is_equal_approx(float(_ad.call("get_bus_duck_offset_db", &"Amb")), 0.0),
				"VO duck 解除后 Music / Amb 偏移归零")
	if _ad.has_method("notify_vo_started") and _ad.has_method("notify_vo_ended") and _ad.has_method("is_vo_ducking"):
		_ad.call("notify_vo_started", true)
		_expect(bool(_ad.call("is_vo_ducking")), "notify_vo_started(true) 生效")
		_ad.call("notify_vo_ended", true)
		_expect(not bool(_ad.call("is_vo_ducking")), "notify_vo_ended(true) 解除")


func _test_pause_guard() -> void:
	_expect(_ad.has_method("set_paused_attenuated") and _ad.has_method("is_paused_attenuated"),
		"暂停衰减接口在（set_paused_attenuated / is_paused_attenuated）")
	if _ad.has_method("set_combat_intensity"):
		_ad.call("set_combat_intensity", 0.65)
	if _ad.has_method("set_storm_intensity"):
		_ad.call("set_storm_intensity", 0.5)
	if _ad.has_method("set_paused_attenuated") and _ad.has_method("is_paused_attenuated"):
		_ad.call("set_paused_attenuated", true, true)
		_expect(bool(_ad.call("is_paused_attenuated")), "set_paused_attenuated(true) 生效")
		if _ad.has_method("get_bus_pause_offset_db"):
			_expect(is_equal_approx(float(_ad.call("get_bus_pause_offset_db", &"Music")), -6.0),
				"暂停衰减 Music −6 dB")
			_expect(is_equal_approx(float(_ad.call("get_bus_pause_offset_db", &"Amb")), -6.0),
				"暂停衰减 Amb −6 dB")
		if _ad.has_method("clear_combat_stem"):
			_ad.call("clear_combat_stem")
		if _ad.has_method("clear_storm_stem"):
			_ad.call("clear_storm_stem")
		await process_frame
		_ad.call("set_paused_attenuated", false, true)
		_expect(not bool(_ad.call("is_paused_attenuated")), "set_paused_attenuated(false) 解除")
		if _ad.has_method("get_bus_pause_offset_db"):
			_expect(is_equal_approx(float(_ad.call("get_bus_pause_offset_db", &"Music")), 0.0)
				and is_equal_approx(float(_ad.call("get_bus_pause_offset_db", &"Amb")), 0.0),
				"暂停解除后 Music / Amb 偏移归零")
	if _ad.has_method("notify_pause_started") and _ad.has_method("notify_pause_ended") and _ad.has_method("is_paused_attenuated"):
		_ad.call("notify_pause_started", true)
		_expect(bool(_ad.call("is_paused_attenuated")), "notify_pause_started(true) 生效")
		_ad.call("notify_pause_ended", true)
		_expect(not bool(_ad.call("is_paused_attenuated")), "notify_pause_ended(true) 解除")


func _test_mute_guard() -> void:
	var music_idx := AudioServer.get_bus_index(&"Music")
	var amb_idx := AudioServer.get_bus_index(&"Amb")
	var master_idx := AudioServer.get_bus_index(&"Master")
	_expect(music_idx >= 0 and amb_idx >= 0 and master_idx >= 0,
		"Music / Amb / Master 总线皆在")
	if music_idx < 0 or amb_idx < 0:
		return
	AudioServer.set_bus_mute(music_idx, false)
	AudioServer.set_bus_mute(amb_idx, false)
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, false)
	if _ad.has_method("set_combat_intensity"):
		_ad.call("set_combat_intensity", 0.65)
	if _ad.has_method("set_storm_intensity"):
		_ad.call("set_storm_intensity", 0.5)
	AudioServer.set_bus_mute(music_idx, true)
	AudioServer.set_bus_mute(amb_idx, true)
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, true)
	await process_frame
	await process_frame
	if _ad.has_method("set_combat_intensity"):
		_ad.call("set_combat_intensity", 0.95)
	if _ad.has_method("set_storm_intensity"):
		_ad.call("set_storm_intensity", 0.9)
	if _ad.has_method("clear_combat_stem"):
		_ad.call("clear_combat_stem")
	if _ad.has_method("clear_storm_stem"):
		_ad.call("clear_storm_stem")
	await process_frame
	_expect(_active_combat(0.0) == "" and _active_storm(0.0) == "",
		"静音守卫下切层并清层后两路活动层为空")
	AudioServer.set_bus_mute(music_idx, bool(_orig_mute.get(&"Music", false)))
	AudioServer.set_bus_mute(amb_idx, bool(_orig_mute.get(&"Amb", false)))
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, bool(_orig_mute.get(&"Master", false)))
	_expect(AudioServer.is_bus_mute(music_idx) == bool(_orig_mute.get(&"Music", false))
		and AudioServer.is_bus_mute(amb_idx) == bool(_orig_mute.get(&"Amb", false)),
		"静音开关复原")


# ── 小件 ─────────────────────────────────────────────

func _load_map() -> Dictionary:
	if not FileAccess.file_exists(MAP_PATH):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _check_layers(map: Dictionary, section: String, ids: Array) -> void:
	var raw = map.get(section, null)
	var layers: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	_expect(not layers.is_empty(), "%s 分区在" % section)
	for id in ids:
		var sid := str(id)
		var rec_raw = layers.get(sid, null)
		var is_dict: bool = typeof(rec_raw) == TYPE_DICTIONARY
		var rec: Dictionary = rec_raw if is_dict else {}
		var path := str(rec.get("live_path", ""))
		_expect(is_dict, "%s.%s 条目在" % [section, sid])
		_expect(is_dict and str(rec.get("status", "")) == "live",
			"%s.%s status == live（实为 %s）" % [section, sid, str(rec.get("status", "缺"))])
		_expect(path != "" and FileAccess.file_exists(path),
			"%s.%s live_path 文件在盘（%s）" % [section, sid, path])


func _active_combat(level: float) -> String:
	if _ad == null:
		return ""
	if _ad.has_method("get_active_combat_layer"):
		return str(_ad.call("get_active_combat_layer"))
	if _ad.has_method("resolve_combat_layer"):
		var rec = _ad.call("resolve_combat_layer", level)
		return str((rec as Dictionary).get("id", "")) if typeof(rec) == TYPE_DICTIONARY else ""
	return ""


func _active_storm(level: float) -> String:
	if _ad == null:
		return ""
	if _ad.has_method("get_active_storm_layer"):
		return str(_ad.call("get_active_storm_layer"))
	if _ad.has_method("resolve_storm_layer"):
		var rec = _ad.call("resolve_storm_layer", level)
		return str((rec as Dictionary).get("id", "")) if typeof(rec) == TYPE_DICTIONARY else ""
	return ""


func _remember_buses() -> void:
	for bus in [&"Master", &"Music", &"Amb"]:
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0:
			_orig_mute[bus] = AudioServer.is_bus_mute(idx)


func _cleanup_audio() -> void:
	if _ad != null:
		if _ad.has_method("clear_combat_stem"):
			_ad.call("clear_combat_stem")
		if _ad.has_method("clear_storm_stem"):
			_ad.call("clear_storm_stem")
		if _ad.has_method("set_vo_ducking"):
			_ad.call("set_vo_ducking", false, true)
		if _ad.has_method("set_paused_attenuated"):
			_ad.call("set_paused_attenuated", false, true)
	for bus in [&"Master", &"Music", &"Amb"]:
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0 and _orig_mute.has(bus):
			AudioServer.set_bus_mute(idx, bool(_orig_mute[bus]))
