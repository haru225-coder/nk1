class_name ChartSoundscape
extends Node
## S3 航法三策声景桥与遭遇前置声效（零 autoload 标识符硬编码，绝不触碰 SfxCues / AudioHooks.journal）。
## 傍岸：近岸海鸥与轻水声（amb_port.ogg）；针路：标准海声（amb_sea.ogg）；
## 外洋：深海低沉浪声（amb_fog.ogg）+ 程序合成木船龙骨吱呀低频循环 + Amb 总线低通压暗高频。
## 离树或切换时自动清理低通滤镜与本地播放器；headless 与 -s 工具模式零播放器泄漏。

const ORDER_RUMB := 0
const ORDER_OFFSHORE := 1
const ORDER_COAST := 2

const AMB_LAYER_ID := "chart_order_amb"
const STREAM_PORT := "res://assets/audio/amb_port.ogg"
const STREAM_SEA := "res://assets/audio/amb_sea.ogg"
const STREAM_FOG := "res://assets/audio/amb_fog.ogg"

const PRECURSOR_STREAMS := {
	"storm": {"path": "res://assets/audio/chart_storm_1.ogg", "db": -10.0},
	"sail_hostile": {"path": "res://assets/audio/dist_bell_1.ogg", "db": -9.0},
	"sail_neutral": {"path": "res://assets/audio/dist_air.ogg", "db": -12.0},
}

const PORT_TRANSITION_STREAMS := {
	"depart": {"path": "res://assets/audio/chart_depart_1.ogg", "db": -12.0},
	"arrive": {"path": "res://assets/audio/dist_water_1.ogg", "db": -12.0},
}

const LOWPASS_META := &"nk1_chart_s3_lowpass"

var _course_order: int = ORDER_RUMB
var _lowpass_enabled: bool = false
var _lowpass_cutoff_hz: float = 14000.0
var _keel_active: bool = false
var _keel_db: float = -80.0
var _last_precursor_cue: String = ""
var _last_port_cue: String = ""
var _lowpass_fx: AudioEffectLowPassFilter = null
var _lowpass_bus_idx: int = -1
var _keel_player: AudioStreamPlayer = null
var _precursor_player: AudioStreamPlayer = null
var _keel_stream: AudioStreamWAV = null
var _applied_ad: bool = false


static func profile_for_order(order: int) -> Dictionary:
	if order == ORDER_COAST:
		return {
			"id": "coast",
			"amb_stream": STREAM_PORT,
			"amb_db": -16.0,
			"keel_active": false,
			"keel_db": -80.0,
			"lowpass_enabled": false,
			"lowpass_cutoff_hz": 18000.0,
			"lowpass_resonance": 0.5,
		}
	if order == ORDER_OFFSHORE:
		return {
			"id": "offshore",
			"amb_stream": STREAM_FOG,
			"amb_db": -11.5,
			"keel_active": true,
			"keel_db": -19.0,
			"lowpass_enabled": true,
			"lowpass_cutoff_hz": 1450.0,
			"lowpass_resonance": 0.55,
		}
	return {
		"id": "rumb",
		"amb_stream": STREAM_SEA,
		"amb_db": -18.0,
		"keel_active": false,
		"keel_db": -80.0,
		"lowpass_enabled": false,
		"lowpass_cutoff_hz": 14000.0,
		"lowpass_resonance": 0.5,
	}


func set_course_order(order: int) -> void:
	var valid := order if (order == ORDER_RUMB or order == ORDER_OFFSHORE or order == ORDER_COAST) else ORDER_RUMB
	_course_order = valid
	var p := profile_for_order(valid)
	_keel_active = bool(p["keel_active"])
	_keel_db = float(p["keel_db"])
	_lowpass_enabled = bool(p["lowpass_enabled"])
	_lowpass_cutoff_hz = float(p["lowpass_cutoff_hz"])

	_apply_amb_layer(str(p["amb_stream"]), float(p["amb_db"]))
	_apply_lowpass(_lowpass_enabled, _lowpass_cutoff_hz, float(p["lowpass_resonance"]))
	_apply_keel_layer(_keel_active, _keel_db)


## 播放遭遇前置预告短音效（仅真机创建播放器；无头与 -s 探针仅记状态，绝不触碰 AudioHooks.journal）
func play_precursor_cue(kind_key: String) -> void:
	_last_precursor_cue = kind_key
	if not PRECURSOR_STREAMS.has(kind_key):
		return
	if not _can_play_live_audio():
		return
	var spec: Dictionary = PRECURSOR_STREAMS[kind_key]
	var path := str(spec["path"])
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_stop_precursor_player()
	var pl := AudioStreamPlayer.new()
	pl.name = "ChartPrecursorCue"
	pl.stream = stream
	pl.volume_db = float(spec["db"])
	pl.bus = &"Amb" if AudioServer.get_bus_index(&"Amb") >= 0 else &"Master"
	pl.finished.connect(func() -> void:
		if is_instance_valid(pl):
			pl.queue_free()
		if _precursor_player == pl:
			_precursor_player = null
	)
	add_child(pl)
	_precursor_player = pl
	pl.play()


## 播放进出港 0.4s 过渡音效钩子（零污染 AudioHooks.journal；抵港时主动切回清透近岸浪声与海鸥并卸除外洋低通）
func play_port_transition_cue(kind: String) -> void:
	_last_port_cue = kind
	if kind == "arrive":
		_lowpass_enabled = false
		_keel_active = false
		_keel_db = -80.0
		_remove_lowpass()
		_stop_keel_player()
		_apply_amb_layer(STREAM_PORT, -13.0)
	if not PORT_TRANSITION_STREAMS.has(kind):
		return
	if not _can_play_live_audio():
		return
	var spec: Dictionary = PORT_TRANSITION_STREAMS[kind]
	var path := str(spec["path"])
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_stop_precursor_player()
	var pl := AudioStreamPlayer.new()
	pl.name = "ChartPortTransitionCue"
	pl.stream = stream
	pl.volume_db = float(spec["db"])
	pl.bus = &"Amb" if AudioServer.get_bus_index(&"Amb") >= 0 else &"Master"
	pl.finished.connect(func() -> void:
		if is_instance_valid(pl):
			pl.queue_free()
		if _precursor_player == pl:
			_precursor_player = null
	)
	add_child(pl)
	_precursor_player = pl
	pl.play()


func get_state() -> Dictionary:
	var p := profile_for_order(_course_order)
	return {
		"course_order": _course_order,
		"profile_id": str(p["id"]),
		"amb_stream": str(p["amb_stream"]),
		"amb_db": float(p["amb_db"]),
		"keel_active": _keel_active,
		"keel_db": _keel_db,
		"lowpass_enabled": _lowpass_enabled,
		"lowpass_cutoff_hz": _lowpass_cutoff_hz,
		"last_precursor_cue": _last_precursor_cue,
		"last_port_cue": _last_port_cue,
		"lowpass_attached": _has_attached_lowpass(),
	}


func cleanup() -> void:
	_remove_lowpass()
	_stop_keel_player()
	_stop_precursor_player()
	if _applied_ad:
		var ad := _audio_director()
		if ad != null and ad.has_method("clear_ambient_layer"):
			ad.call("clear_ambient_layer", AMB_LAYER_ID)
		_applied_ad = false


func _exit_tree() -> void:
	cleanup()


func _audio_director() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(^"AudioDirector")


func _is_tool_script_mode() -> bool:
	var ml := Engine.get_main_loop()
	return ml != null and ml.get_script() != null


func _can_play_live_audio() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return not _is_tool_script_mode()


func _apply_amb_layer(stream_path: String, volume_db: float) -> void:
	var ad := _audio_director()
	if ad == null or not ad.has_method("set_ambient_layer"):
		return
	# -s 有窗口工具脚本下不让 AudioDirector 创建真实音频播放器，防退出泄漏 ObjectDB
	if DisplayServer.get_name() != "headless" and _is_tool_script_mode():
		return
	ad.call("set_ambient_layer", AMB_LAYER_ID, stream_path, volume_db)
	_applied_ad = true


func _apply_lowpass(enabled: bool, cutoff_hz: float, resonance: float) -> void:
	var bus_idx := AudioServer.get_bus_index(&"Amb")
	if bus_idx < 0:
		return
	if not enabled:
		_remove_lowpass()
		return
	if _lowpass_fx == null or _lowpass_bus_idx != bus_idx:
		_remove_lowpass()
		var fx := AudioEffectLowPassFilter.new()
		fx.set_meta(LOWPASS_META, true)
		fx.cutoff_hz = cutoff_hz
		fx.resonance = resonance
		fx.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(bus_idx, fx)
		_lowpass_fx = fx
		_lowpass_bus_idx = bus_idx
	else:
		_lowpass_fx.cutoff_hz = cutoff_hz
		_lowpass_fx.resonance = resonance


func _has_attached_lowpass() -> bool:
	if _lowpass_fx == null or _lowpass_bus_idx < 0:
		return false
	var count := AudioServer.get_bus_effect_count(_lowpass_bus_idx)
	for i in range(count):
		if AudioServer.get_bus_effect(_lowpass_bus_idx, i) == _lowpass_fx:
			return true
	return false


func _remove_lowpass() -> void:
	if _lowpass_bus_idx >= 0:
		var count := AudioServer.get_bus_effect_count(_lowpass_bus_idx)
		for i in range(count - 1, -1, -1):
			var fx := AudioServer.get_bus_effect(_lowpass_bus_idx, i)
			if fx == _lowpass_fx or (fx != null and fx.has_meta(LOWPASS_META)):
				AudioServer.remove_bus_effect(_lowpass_bus_idx, i)
	_lowpass_fx = null
	_lowpass_bus_idx = -1


func _apply_keel_layer(active: bool, volume_db: float) -> void:
	if not active or not _can_play_live_audio():
		_stop_keel_player()
		return
	if _keel_player == null:
		if _keel_stream == null:
			_keel_stream = _build_keel_creak_wav()
		var pl := AudioStreamPlayer.new()
		pl.name = "ChartKeelCreak"
		pl.stream = _keel_stream
		pl.bus = &"Amb" if AudioServer.get_bus_index(&"Amb") >= 0 else &"Master"
		pl.volume_db = volume_db
		add_child(pl)
		_keel_player = pl
		pl.play()
	else:
		_keel_player.volume_db = volume_db
		if not _keel_player.playing:
			_keel_player.play()


func _stop_keel_player() -> void:
	if _keel_player != null and is_instance_valid(_keel_player):
		_keel_player.stop()
		_keel_player.queue_free()
	_keel_player = null


func _stop_precursor_player() -> void:
	if _precursor_player != null and is_instance_valid(_precursor_player):
		_precursor_player.stop()
		_precursor_player.queue_free()
	_precursor_player = null


## 程序合成 2.4 秒柔和木船龙骨低频吱呀循环（16-bit mono 22050Hz，无外部依赖）
func _build_keel_creak_wav() -> AudioStreamWAV:
	var rate := 22050
	var dur := 2.4
	var samples := int(float(rate) * dur)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12601103
	var lp := 0.0
	for i in range(samples):
		var t := float(i) / float(rate)
		var env := 0.5 - 0.5 * cos(TAU * t / dur)
		var pulse := pow(maxf(0.0, sin(TAU * t * 0.85)), 3.0)
		var hull_hum := sin(TAU * t * 52.0) * 0.30 + sin(TAU * t * 79.0 + 0.6) * 0.16
		var creak_freq := 148.0 + 36.0 * sin(TAU * t * 0.55)
		var creak := sin(TAU * t * creak_freq) * pulse * 0.22
		var n := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.94 + n * 0.06
		var v := clampf((hull_hum + creak + lp * 0.45) * (0.45 + 0.55 * env) * 0.55, -0.95, 0.95)
		var pcm := int(round(v * 32767.0))
		if pcm < 0:
			pcm += 65536
		data[i * 2] = pcm & 0xFF
		data[i * 2 + 1] = (pcm >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.mix_rate = rate
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples
	wav.data = data
	return wav
