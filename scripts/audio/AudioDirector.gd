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
const PAUSE_ATTENUATION_DB := -6.0
const DUCK_FADE_IN := 0.18
const DUCK_FADE_OUT := 0.35
const STEM_FADE := 0.8
const STEM_BASE_DB := -6.0
const STEM_SILENCE_DB := -80.0

const MUSIC_MAP_PATH := "res://data/audio_music_map.json"

const _ALL_BUSES: Array[StringName] = [BUS_MASTER, BUS_MUSIC, BUS_SFX, BUS_AMB, BUS_VO]
const _DUCK_BUSES: Array[StringName] = [BUS_MUSIC, BUS_AMB]

const _COMBAT_LAYER_IDS: Array[String] = ["base", "skirmish", "broadside", "yashan_climax"]
const _STORM_LAYER_IDS: Array[String] = ["calm", "squall", "typhoon"]
const _COMBAT_LAYER_FALLBACK := {
	"base": {"intensity_min": 0.0, "intensity_max": 0.25,
		"live_path": "res://assets/audio/music/stems/combat_base.ogg"},
	"skirmish": {"intensity_min": 0.25, "intensity_max": 0.5,
		"live_path": "res://assets/audio/music/stems/combat_skirmish.ogg"},
	"broadside": {"intensity_min": 0.5, "intensity_max": 0.8,
		"live_path": "res://assets/audio/music/stems/combat_broadside.ogg"},
	"yashan_climax": {"intensity_min": 0.8, "intensity_max": 1.0,
		"live_path": "res://assets/audio/music/stems/combat_yashan_climax.ogg"},
}
const _STORM_LAYER_FALLBACK := {
	"calm": {"intensity_min": 0.0, "intensity_max": 0.33,
		"live_path": "res://assets/audio/amb_sea.ogg",
		"planned_path": "res://assets/audio/amb_sea.ogg"},
	"squall": {"intensity_min": 0.33, "intensity_max": 0.66,
		"live_path": "res://assets/audio/music/stems/storm_squall.ogg"},
	"typhoon": {"intensity_min": 0.66, "intensity_max": 1.0,
		"live_path": "res://assets/audio/music/stems/storm_typhoon.ogg"},
}

var _base_db: Dictionary = {}
var _duck_offsets: Dictionary = {}
var _duck_targets: Dictionary = {}
var _duck_speeds: Dictionary = {}
var _pause_offsets: Dictionary = {}
var _pause_targets: Dictionary = {}
var _pause_speeds: Dictionary = {}
var _ducking := false
var _paused_attenuated := false
var _applied_paused := false
var _buses_initialized := false

var _ambient_layers: Dictionary = {}
var _ambient_players: Dictionary = {}

var _combat_intensity := 0.0
var _storm_intensity := 0.0
var _active_combat_layer := ""
var _active_storm_layer := ""
var _combat_stem_path := ""
var _storm_stem_path := ""

var _combat_a: AudioStreamPlayer
var _combat_b: AudioStreamPlayer
var _storm_a: AudioStreamPlayer
var _storm_b: AudioStreamPlayer
var _combat_active_slot := -1
var _storm_active_slot := -1
var _combat_slot_paths: Array = ["", ""]
var _storm_slot_paths: Array = ["", ""]
var _stem_tweens: Dictionary = {}
var _combat_muted := false
var _storm_muted := false

var _music_map: Dictionary = {}
var _music_map_loaded := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_resume_pending_stems()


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
		_pause_offsets[bus_name] = 0.0
		_pause_targets[bus_name] = 0.0
		_pause_speeds[bus_name] = 0.0


func _apply_bus(bus_name: StringName) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var base := float(_base_db.get(bus_name, 0.0))
	var offset := float(_duck_offsets.get(bus_name, 0.0))
	var pause_offset := float(_pause_offsets.get(bus_name, 0.0))
	AudioServer.set_bus_volume_db(idx, base + offset + pause_offset)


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
	return get_base_bus_volume_db(bus_name) + get_bus_duck_offset_db(bus_name) + get_bus_pause_offset_db(bus_name)


func get_bus_duck_offset_db(bus_name: StringName) -> float:
	_ensure_buses()
	return float(_duck_offsets.get(bus_name, 0.0))


func get_bus_pause_offset_db(bus_name: StringName) -> float:
	_ensure_buses()
	return float(_pause_offsets.get(bus_name, 0.0))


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


func is_vo_ducked() -> bool:
	return _ducking


func set_paused_attenuated(active: bool, immediate: bool = false) -> void:
	_ensure_buses()
	_paused_attenuated = active
	_apply_pause_attenuation(active, immediate)


func set_pause_attenuated(active: bool, immediate: bool = false) -> void:
	set_paused_attenuated(active, immediate)


func set_pause_attenuation(active: bool, immediate: bool = false) -> void:
	set_paused_attenuated(active, immediate)


func notify_pause_started(immediate: bool = false) -> void:
	set_paused_attenuated(true, immediate)


func notify_pause_ended(immediate: bool = false) -> void:
	set_paused_attenuated(false, immediate)


func is_paused_attenuated() -> bool:
	if _paused_attenuated:
		return true
	return is_inside_tree() and get_tree() != null and get_tree().paused


func _apply_pause_attenuation(active: bool, immediate: bool) -> void:
	_applied_paused = active
	var target_db := PAUSE_ATTENUATION_DB if active else 0.0
	_set_pause_target(BUS_MUSIC, target_db, immediate)
	_set_pause_target(BUS_AMB, target_db, immediate)


func _set_pause_target(bus_name: StringName, target_db: float, immediate: bool) -> void:
	var cur := float(_pause_offsets.get(bus_name, 0.0))
	_pause_targets[bus_name] = target_db
	if immediate or is_equal_approx(cur, target_db):
		_pause_offsets[bus_name] = target_db
		_pause_speeds[bus_name] = 0.0
		_apply_bus(bus_name)
		return
	var duration := DUCK_FADE_IN if absf(target_db) > absf(cur) else DUCK_FADE_OUT
	_pause_speeds[bus_name] = absf(target_db - cur) / maxf(duration, 0.001)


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
	var want_paused := is_paused_attenuated()
	if want_paused != _applied_paused:
		_apply_pause_attenuation(want_paused, false)
	for bus_name in _DUCK_BUSES:
		_move_bus_offset(bus_name, _duck_offsets, _duck_targets, _duck_speeds, delta)
		_move_bus_offset(bus_name, _pause_offsets, _pause_targets, _pause_speeds, delta)
	_sync_stem_mute_state()


func _move_bus_offset(bus_name: StringName, offsets: Dictionary, targets: Dictionary,
		speeds: Dictionary, delta: float) -> void:
	var cur := float(offsets.get(bus_name, 0.0))
	var target := float(targets.get(bus_name, 0.0))
	if is_equal_approx(cur, target):
		return
	var speed := float(speeds.get(bus_name, 0.0))
	var nxt := move_toward(cur, target, speed * delta)
	offsets[bus_name] = nxt
	_apply_bus(bus_name)
	if is_equal_approx(nxt, target):
		offsets[bus_name] = target
		speeds[bus_name] = 0.0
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


func resolve_combat_layer(level: float) -> Dictionary:
	return _resolve_stem_layer("combat_layers", clampf(level, 0.0, 1.0),
		_COMBAT_LAYER_IDS, _COMBAT_LAYER_FALLBACK)


func resolve_storm_layer(level: float) -> Dictionary:
	return _resolve_stem_layer("storm_layers", clampf(level, 0.0, 1.0),
		_STORM_LAYER_IDS, _STORM_LAYER_FALLBACK)


func _resolve_stem_layer(section: String, level: float, fallback_ids: Array,
		fallback: Dictionary) -> Dictionary:
	var entries := _layer_entries(section, fallback_ids, fallback)
	if entries.is_empty():
		return {"id": "", "path": "", "intensity": level}
	entries.sort_custom(func(a, b) -> bool:
		return float(a["rec"].get("intensity_min", 0.0)) < float(b["rec"].get("intensity_min", 0.0))
	)
	var chosen: Dictionary = entries[0]
	for entry in entries:
		if level + 0.000001 >= float(entry["rec"].get("intensity_min", 0.0)):
			chosen = entry
		else:
			break
	var rec: Dictionary = chosen["rec"]
	var path := str(rec.get("live_path", ""))
	if path == "":
		path = str(rec.get("planned_path", ""))
	return {"id": str(chosen["id"]), "path": path, "intensity": level}


func _layer_entries(section: String, fallback_ids: Array, fallback: Dictionary) -> Array:
	var map := get_music_map()
	var layers: Variant = map.get(section, {})
	var entries: Array = []
	if typeof(layers) == TYPE_DICTIONARY and not (layers as Dictionary).is_empty():
		for id in (layers as Dictionary):
			var rec: Variant = (layers as Dictionary)[id]
			if typeof(rec) == TYPE_DICTIONARY:
				entries.append({"id": str(id), "rec": rec})
	if entries.is_empty():
		for id in fallback_ids:
			var sid := str(id)
			if fallback.has(sid):
				entries.append({"id": sid, "rec": fallback[sid]})
	return entries


func _layer_id_for_path(section: String, path: String, fallback_ids: Array,
		fallback: Dictionary) -> String:
	if path == "":
		return ""
	for entry in _layer_entries(section, fallback_ids, fallback):
		var rec: Dictionary = entry["rec"]
		if str(rec.get("live_path", "")) == path or str(rec.get("planned_path", "")) == path:
			return str(entry["id"])
	return ""


func get_active_combat_layer() -> String:
	return _active_combat_layer


func get_active_storm_layer() -> String:
	return _active_storm_layer


func set_combat_intensity(level: float) -> void:
	_combat_intensity = clampf(level, 0.0, 1.0)
	var layer := resolve_combat_layer(_combat_intensity)
	_active_combat_layer = str(layer.get("id", ""))
	_combat_stem_path = str(layer.get("path", ""))
	_apply_stem_intensity(_combat_stem_path, _combat_intensity)


func set_storm_intensity(level: float) -> void:
	_storm_intensity = clampf(level, 0.0, 1.0)
	var layer := resolve_storm_layer(_storm_intensity)
	_active_storm_layer = str(layer.get("id", ""))
	_storm_stem_path = str(layer.get("path", ""))
	_apply_stem_intensity(_storm_stem_path, _storm_intensity)


func get_combat_intensity() -> float:
	return _combat_intensity


func get_storm_intensity() -> float:
	return _storm_intensity


func clear_combat_stem() -> void:
	_combat_intensity = 0.0
	_active_combat_layer = ""
	_combat_stem_path = ""
	_stop_stem_side(true, true)


func clear_storm_stem() -> void:
	_storm_intensity = 0.0
	_active_storm_layer = ""
	_storm_stem_path = ""
	_stop_stem_side(false, true)


func _apply_stem_intensity(stem_path: String, intensity: float) -> void:
	if stem_path == "":
		return
	var combat_id := _layer_id_for_path("combat_layers", stem_path,
		_COMBAT_LAYER_IDS, _COMBAT_LAYER_FALLBACK)
	var storm_id := _layer_id_for_path("storm_layers", stem_path,
		_STORM_LAYER_IDS, _STORM_LAYER_FALLBACK)
	var is_combat := combat_id != ""
	var is_storm := storm_id != ""
	if not is_combat and not is_storm:
		if _combat_stem_path == stem_path:
			is_combat = true
		elif _storm_stem_path == stem_path:
			is_storm = true
		else:
			return
	if is_combat and is_storm:
		is_storm = false
	if not _can_play_audio():
		return
	if is_combat:
		if _combat_stem_path != stem_path:
			_combat_stem_path = stem_path
			_combat_intensity = clampf(intensity, 0.0, 1.0)
			if combat_id != "":
				_active_combat_layer = combat_id
		_apply_stem_side(true, stem_path, intensity)
	else:
		if _storm_stem_path != stem_path:
			_storm_stem_path = stem_path
			_storm_intensity = clampf(intensity, 0.0, 1.0)
			if storm_id != "":
				_active_storm_layer = storm_id
		_apply_stem_side(false, stem_path, intensity)


func _can_play_audio() -> bool:
	return DisplayServer.get_name() != "headless" and is_inside_tree()


func _resume_pending_stems() -> void:
	if not _can_play_audio():
		return
	if _combat_stem_path != "":
		_apply_stem_intensity(_combat_stem_path, _combat_intensity)
	if _storm_stem_path != "":
		_apply_stem_intensity(_storm_stem_path, _storm_intensity)


func _apply_stem_side(combat: bool, stem_path: String, _intensity: float) -> void:
	var bus_name: StringName = BUS_MUSIC if combat else BUS_AMB
	var muted := _is_stem_muted(bus_name)
	if combat:
		_combat_muted = muted
	else:
		_storm_muted = muted
	if muted:
		_stop_stem_side(combat, false)
		return
	if not ResourceLoader.exists(stem_path):
		_stop_stem_side(combat, true)
		return
	_ensure_stem_players()
	var players := _stem_players(combat)
	if players.size() < 2:
		return
	var active_slot := _combat_active_slot if combat else _storm_active_slot
	var slot_paths: Array = _combat_slot_paths if combat else _storm_slot_paths
	var target_db := STEM_BASE_DB
	if active_slot >= 0 and active_slot < 2:
		var cur_player: AudioStreamPlayer = players[active_slot]
		if cur_player != null and is_instance_valid(cur_player) and cur_player.playing \
				and str(slot_paths[active_slot]) == stem_path:
			cur_player.bus = bus_or_master(bus_name)
			if not _stem_tweens.has(cur_player.get_instance_id()) \
					and not is_equal_approx(cur_player.volume_db, target_db):
				_tween_stem_player_db(cur_player, target_db, STEM_FADE)
			return
	var stream := ResourceLoader.load(stem_path) as AudioStream
	if stream == null:
		_stop_stem_side(combat, true)
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	var new_slot := 0 if active_slot != 0 else 1
	var old_slot := active_slot
	var new_player: AudioStreamPlayer = players[new_slot]
	if new_player == null or not is_instance_valid(new_player):
		_ensure_stem_players()
		players = _stem_players(combat)
		new_player = players[new_slot]
	if new_player == null or not is_instance_valid(new_player):
		return
	_kill_stem_tween(new_player)
	new_player.stop()
	new_player.stream = stream
	new_player.bus = bus_or_master(bus_name)
	new_player.volume_db = STEM_SILENCE_DB
	if old_slot >= 0 and old_slot < 2:
		var old_player: AudioStreamPlayer = players[old_slot]
		if old_player != null and is_instance_valid(old_player):
			if old_player.playing:
				_fade_out_stem_player(old_player, STEM_FADE)
			else:
				old_player.volume_db = STEM_SILENCE_DB
		slot_paths[old_slot] = ""
	slot_paths[new_slot] = stem_path
	new_player.play()
	_tween_stem_player_db(new_player, target_db, STEM_FADE)
	if combat:
		_combat_active_slot = new_slot
		_combat_slot_paths = slot_paths
	else:
		_storm_active_slot = new_slot
		_storm_slot_paths = slot_paths


func _stem_players(combat: bool) -> Array:
	if combat:
		return [_combat_a, _combat_b]
	return [_storm_a, _storm_b]


func _ensure_stem_players() -> void:
	if not _can_play_audio():
		return
	if _combat_a == null or not is_instance_valid(_combat_a):
		_combat_a = _make_stem_player("CombatStemA", BUS_MUSIC)
	if _combat_b == null or not is_instance_valid(_combat_b):
		_combat_b = _make_stem_player("CombatStemB", BUS_MUSIC)
	if _storm_a == null or not is_instance_valid(_storm_a):
		_storm_a = _make_stem_player("StormStemA", BUS_AMB)
	if _storm_b == null or not is_instance_valid(_storm_b):
		_storm_b = _make_stem_player("StormStemB", BUS_AMB)


func _make_stem_player(player_name: String, bus_name: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus_or_master(bus_name)
	player.volume_db = STEM_SILENCE_DB
	add_child(player)
	return player


func _stop_stem_side(combat: bool, clear_stream: bool) -> void:
	var players := _stem_players(combat)
	for player_var in players:
		if player_var is AudioStreamPlayer and is_instance_valid(player_var):
			var player := player_var as AudioStreamPlayer
			_kill_stem_tween(player)
			player.stop()
			player.volume_db = STEM_SILENCE_DB
			if clear_stream:
				player.stream = null
	if combat:
		_combat_active_slot = -1
		_combat_slot_paths = ["", ""]
	else:
		_storm_active_slot = -1
		_storm_slot_paths = ["", ""]


func _tween_stem_player_db(player: AudioStreamPlayer, target_db: float, duration: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_kill_stem_tween(player)
	if not is_inside_tree() or duration <= 0.0:
		player.volume_db = target_db
		return
	var tw := create_tween()
	tw.tween_property(player, "volume_db", target_db, duration)
	var pid := player.get_instance_id()
	_stem_tweens[pid] = tw
	tw.finished.connect(_forget_stem_tween.bind(pid))


func _fade_out_stem_player(player: AudioStreamPlayer, duration: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_kill_stem_tween(player)
	if not is_inside_tree() or duration <= 0.0:
		player.stop()
		player.volume_db = STEM_SILENCE_DB
		return
	var tw := create_tween()
	tw.tween_property(player, "volume_db", STEM_SILENCE_DB, duration)
	tw.tween_callback(_stop_after_stem_fade.bind(player))
	var pid := player.get_instance_id()
	_stem_tweens[pid] = tw
	tw.finished.connect(_forget_stem_tween.bind(pid))


func _stop_after_stem_fade(player: AudioStreamPlayer) -> void:
	if player == null or not is_instance_valid(player):
		return
	player.stop()
	player.volume_db = STEM_SILENCE_DB


func _kill_stem_tween(player: AudioStreamPlayer) -> void:
	if player == null or not is_instance_valid(player):
		return
	var pid := player.get_instance_id()
	if not _stem_tweens.has(pid):
		return
	var tw: Variant = _stem_tweens[pid]
	if tw is Tween and (tw as Tween).is_valid():
		(tw as Tween).kill()
	_stem_tweens.erase(pid)


func _forget_stem_tween(pid: int) -> void:
	_stem_tweens.erase(pid)


func _is_stem_muted(bus_name: StringName) -> bool:
	var master_idx := AudioServer.get_bus_index(BUS_MASTER)
	if master_idx >= 0:
		if AudioServer.is_bus_mute(master_idx):
			return true
		if AudioServer.get_bus_volume_db(master_idx) <= STEM_SILENCE_DB + 0.5:
			return true
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return true
	if AudioServer.is_bus_mute(idx):
		return true
	if AudioServer.get_bus_volume_db(idx) <= STEM_SILENCE_DB + 0.5:
		return true
	var base := float(_base_db.get(bus_name, 0.0))
	if base <= STEM_SILENCE_DB + 0.5:
		return true
	return db_to_linear(get_bus_volume_db(bus_name)) <= 0.0001


func _sync_stem_mute_state() -> void:
	if not _can_play_audio():
		return
	var combat_muted := _is_stem_muted(BUS_MUSIC)
	if combat_muted != _combat_muted:
		_combat_muted = combat_muted
		if _combat_stem_path != "":
			_apply_stem_intensity(_combat_stem_path, _combat_intensity)
		elif combat_muted:
			_stop_stem_side(true, false)
	var storm_muted := _is_stem_muted(BUS_AMB)
	if storm_muted != _storm_muted:
		_storm_muted = storm_muted
		if _storm_stem_path != "":
			_apply_stem_intensity(_storm_stem_path, _storm_intensity)
		elif storm_muted:
			_stop_stem_side(false, false)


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
