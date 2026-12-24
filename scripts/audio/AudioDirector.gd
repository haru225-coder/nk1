## Central audio director: five-bus layout, base volumes, VO ducking,
## multi-layer ambience and intensity hooks. Safe in headless mode.
extends Node

const BUS_MASTER := &"Master"
const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUS_AMB := &"Amb"
const BUS_VO := &"VO"

const VO_DUCK_MUSIC_DB := -8.0
const VO_DUCK_AMB_DB := -6.0
const DUCK_FADE_IN := 0.18
const DUCK_FADE_OUT := 0.35

const MUSIC_MAP_PATH := "res://data/audio_music_map.json"

const _ALL_BUSES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_SFX, BUS_AMB, BUS_VO]
const _DUCK_BUSES: Array[StringName] = [BUS_MUSIC, BUS_AMB]

var _base_db: Dictionary = {}
var _duck_offsets: Dictionary = {}
var _duck_targets: Dictionary = {}
var _duck_speeds: Dictionary = {}
var _ducking := false
var _buses_initialized := false

var _ambient_layers: Dictionary = {}
var _ambient_players: Dictionary = {}

var _combat_intensity := 0.0
var _storm_intensity := 0.0
var _combat_stem_path := ""
var _storm_stem_path := ""

var _music_map: Dictionary = {}
var _music_map_loaded := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()


static func bus_or_master(bus_name: StringName) -> StringName:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return bus_name
	return BUS_MASTER


func _ensure_buses() -> void:
	if _buses_initialized:
		return
	_buses_initialized = true
	for bus_name in _ALL_BUSES:
		var idx := AudioServer.get_bus_index(bus_name)
		_base_db[bus_name] = AudioServer.get_bus_volume_db(idx) if idx >= 0 else 0.0
		_duck_offsets[bus_name] = 0.0
		_duck_targets[bus_name] = 0.0
		_duck_speeds[bus_name] = 0.0


func _apply_bus(bus_name: StringName) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var base := float(_base_db.get(bus_name, 0.0))
	var offset := float(_duck_offsets.get(bus_name, 0.0))
	AudioServer.set_bus_volume_db(idx, base + offset)


func set_base_bus_volume_db(bus_name: StringName, volume_db: float) -> void:
	_ensure_buses()
	_base_db[bus_name] = volume_db
	_apply_bus(bus_name)


func get_base_bus_volume_db(bus_name: StringName) -> float:
	_ensure_buses()
	return float(_base_db.get(bus_name, 0.0))


func set_bus_volume_db(bus_name: StringName, volume_db: float) -> void:
	set_base_bus_volume_db(bus_name, volume_db)


func get_bus_volume_db(bus_name: StringName) -> float:
	return get_base_bus_volume_db(bus_name) + get_bus_duck_offset_db(bus_name)


func get_bus_duck_offset_db(bus_name: StringName) -> float:
	_ensure_buses()
	return float(_duck_offsets.get(bus_name, 0.0))


func notify_vo_started(immediate: bool = false) -> void:
	set_vo_ducking(true, immediate)


func notify_vo_ended(immediate: bool = false) -> void:
	set_vo_ducking(false, immediate)


func set_vo_ducking(active: bool, immediate: bool = false) -> void:
	_ensure_buses()
	_ducking = active
	_set_duck_target(BUS_MUSIC, VO_DUCK_MUSIC_DB if active else 0.0, immediate)
	_set_duck_target(BUS_AMB, VO_DUCK_AMB_DB if active else 0.0, immediate)


func is_vo_ducking() -> bool:
	return _ducking


func _set_duck_target(bus_name: StringName, target_db: float, immediate: bool) -> void:
	var cur := float(_duck_offsets.get(bus_name, 0.0))
	_duck_targets[bus_name] = target_db
	if immediate or is_equal_approx(cur, target_db):
		_duck_offsets[bus_name] = target_db
		_duck_speeds[bus_name] = 0.0
		_apply_bus(bus_name)
		return
	var duration := DUCK_FADE_IN if absf(target_db) > absf(cur) else DUCK_FADE_OUT
	_duck_speeds[bus_name] = absf(target_db - cur) / maxf(duration, 0.001)


func _process(delta: float) -> void:
	if not _buses_initialized:
		_ensure_buses()
	for bus_name in _DUCK_BUSES:
		var cur := float(_duck_offsets.get(bus_name, 0.0))
		var target := float(_duck_targets.get(bus_name, 0.0))
		if is_equal_approx(cur, target):
			continue
		var speed := float(_duck_speeds.get(bus_name, 0.0))
		var nxt := move_toward(cur, target, speed * delta)
		_duck_offsets[bus_name] = nxt
		_apply_bus(bus_name)
		if is_equal_approx(nxt, target):
			_duck_offsets[bus_name] = target
			_duck_speeds[bus_name] = 0.0
			_apply_bus(bus_name)


func set_ambient_layer(layer_id: String, stream_path: String, volume_db: float = -18.0) -> bool:
	if layer_id == "" or stream_path == "":
		return false
	_ambient_layers[layer_id] = {"stream_path": stream_path, "volume_db": volume_db}
	if DisplayServer.get_name() == "headless":
		return true
	if not ResourceLoader.exists(stream_path):
		_ambient_layers.erase(layer_id)
		return false
	var stream := ResourceLoader.load(stream_path) as AudioStream
	if stream == null:
		_ambient_layers.erase(layer_id)
		return false
	var old: Variant = _ambient_players.get(layer_id)
	if old is AudioStreamPlayer and is_instance_valid(old):
		_fade_out_ambient(old as AudioStreamPlayer)
	var player := AudioStreamPlayer.new()
	player.name = "Ambient_" + layer_id.validate_node_name()
	player.stream = stream
	player.bus = bus_or_master(BUS_AMB)
	player.volume_db = -60.0
	add_child(player)
	_ambient_players[layer_id] = player
	player.play()
	if is_inside_tree():
		var tw := create_tween()
		tw.tween_property(player, "volume_db", volume_db, 0.8)
	else:
		player.volume_db = volume_db
	return true


func clear_ambient_layer(layer_id: String) -> void:
	_ambient_layers.erase(layer_id)
	var old: Variant = _ambient_players.get(layer_id)
	_ambient_players.erase(layer_id)
	if old is AudioStreamPlayer and is_instance_valid(old):
		var player := old as AudioStreamPlayer
		if DisplayServer.get_name() == "headless" or not is_inside_tree():
			player.stop()
			player.queue_free()
		else:
			_fade_out_ambient(player)


func clear_all_ambient_layers() -> void:
	var ids := _ambient_layers.keys()
	for layer_id in _ambient_players.keys():
		if not ids.has(layer_id):
			ids.append(layer_id)
	for layer_id in ids:
		clear_ambient_layer(str(layer_id))


func get_active_ambient_layers() -> Dictionary:
	return _ambient_layers.duplicate(true)


func _fade_out_ambient(player: AudioStreamPlayer) -> void:
	if player == null or not is_instance_valid(player):
		return
	var tw := create_tween()
	tw.tween_property(player, "volume_db", -60.0, 0.5)
	tw.tween_callback(func() -> void:
		if is_instance_valid(player):
			player.stop()
			player.queue_free()
	)


func set_combat_intensity(level: float) -> void:
	_combat_intensity = clampf(level, 0.0, 1.0)
	_apply_stem_intensity(_combat_stem_path, _combat_intensity)


func set_storm_intensity(level: float) -> void:
	_storm_intensity = clampf(level, 0.0, 1.0)
	_apply_stem_intensity(_storm_stem_path, _storm_intensity)


func get_combat_intensity() -> float:
	return _combat_intensity


func get_storm_intensity() -> float:
	return _storm_intensity


func _apply_stem_intensity(stem_path: String, _intensity: float) -> void:
	if stem_path == "":
		return
	if not ResourceLoader.exists(stem_path):
		return


func get_music_map() -> Dictionary:
	if not _music_map_loaded:
		_music_map_loaded = true
		if FileAccess.file_exists(MUSIC_MAP_PATH):
			var raw := FileAccess.get_file_as_string(MUSIC_MAP_PATH)
			var parsed: Variant = JSON.parse_string(raw)
			if typeof(parsed) == TYPE_DICTIONARY:
				_music_map = parsed
	return _music_map


func resolve_port_track(port_id: String, fallback_track: String = "bgm_minzhe") -> String:
	var map := get_music_map()
	var ports: Variant = map.get("ports", {})
	if typeof(ports) == TYPE_DICTIONARY:
		var ports_dict := ports as Dictionary
		if ports_dict.has(port_id):
			var rec: Variant = ports_dict[port_id]
			if typeof(rec) == TYPE_DICTIONARY:
				var track := str((rec as Dictionary).get("playback_track", ""))
				if track != "":
					return track
	if fallback_track != "" and fallback_track != "bgm_minzhe":
		return fallback_track
	var def := str(map.get("default_port_track", ""))
	if def != "":
		return def
	if fallback_track != "":
		return fallback_track
	return "bgm_minzhe"


func resolve_track_path(track_id: String) -> String:
	if track_id == "":
		return ""
	if track_id.begins_with("res://"):
		return track_id
	var map := get_music_map()
	var tracks: Variant = map.get("tracks", {})
	if typeof(tracks) == TYPE_DICTIONARY:
		var p := str((tracks as Dictionary).get(track_id, ""))
		if p != "":
			return p
	var ports: Variant = map.get("ports", {})
	if typeof(ports) == TYPE_DICTIONARY:
		for port_id in (ports as Dictionary):
			var rec: Variant = (ports as Dictionary)[port_id]
			if typeof(rec) == TYPE_DICTIONARY and str((rec as Dictionary).get("playback_track", "")) == track_id:
				var pp := str((rec as Dictionary).get("playback_path", ""))
				if pp != "":
					return pp
	return ""
