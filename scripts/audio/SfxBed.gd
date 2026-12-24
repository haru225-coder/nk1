## 环境底声播放器（lane sfx-rec）：SfxBank 在真机开局时装到树根下。每半秒问 SfxBank.bed_for 该铺哪一样，
## 换样时两路交叉淡入淡出；静音（AudioHooks.enabled = false）时淡出。只在真机存在，headless 与探针里不建。
extends Node

const _BANK := preload("res://scripts/audio/SfxBank.gd")
const _AUDIO := preload("res://scripts/audio/AudioHooks.gd")

var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _cur := ""
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p in [_a, _b]:
		p.volume_db = -60.0
		p.bus = &"Amb" if AudioServer.get_bus_index(&"Amb") >= 0 else &"Master"
		add_child(p)


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	var want := _BANK.bed_for(get_tree()) if _AUDIO.enabled else ""
	if want == _cur:
		if _a.playing:
			_a.volume_db = move_toward(_a.volume_db, _BANK.BED_DB + _AUDIO.volume_db, 3.0)
		return
	_cur = want
	var old := _a
	_a = _b
	_b = old
	if _b.playing:
		var tw_out := create_tween()
		tw_out.tween_property(_b, "volume_db", -60.0, _BANK.BED_FADE)
		tw_out.tween_callback(_b.stop)
	var st := _BANK.bed_stream(want)
	if st != null:
		_a.stream = st
		_a.volume_db = -60.0
		var start := 0.0
		var length := st.get_length()
		if length > 1.0:
			start = _rng.randf() * (length - 1.0)
		_a.play(start)
		create_tween().tween_property(_a, "volume_db", _BANK.BED_DB + _AUDIO.volume_db, _BANK.BED_FADE)
