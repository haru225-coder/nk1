extends RefCounted
## 人物台词配音。与 SfxCues / AudioHooks 分开：长句对白不走音效槽，也不改那两份共用文件。
## 静音与总音量跟 AudioHooks.enabled / volume_db；headless 与带脚本的 -s 工具进程不建播放器。
## 目录见 res://assets/audio/vo/catalog.json（VoxCPM2，Apache-2.0）。

const Hooks := preload("res://scripts/audio/AudioHooks.gd")
const CATALOG_PATH := "res://assets/audio/vo/catalog.json"

static var _catalog: Dictionary = {}
static var _by_text: Dictionary = {}
static var _player: AudioStreamPlayer = null
static var _queue: PackedStringArray = PackedStringArray()
static var _host_id := 0


static func _ensure_catalog() -> void:
	if not _by_text.is_empty():
		return
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var raw := FileAccess.get_file_as_string(CATALOG_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_catalog = parsed
	for rec in _catalog.get("clips", []):
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		var text := str(rec.get("text", ""))
		var path := str(rec.get("path", ""))
		if text != "" and path != "":
			_by_text[text] = path
	var aliases: Dictionary = _catalog.get("aliases", {})
	for alias in aliases:
		var clip_id := str(aliases[alias])
		var path := _path_by_id(clip_id)
		if path != "":
			_by_text[str(alias)] = path


static func _path_by_id(clip_id: String) -> String:
	for rec in _catalog.get("clips", []):
		if typeof(rec) == TYPE_DICTIONARY and str(rec.get("id", "")) == clip_id:
			return str(rec.get("path", ""))
	return ""


## 台上这句话对应的 ogg。对不上就空串，不硬播别人的声音。
static func path_for(text: String) -> String:
	_ensure_catalog()
	var t := text.strip_edges()
	if t.begins_with("「") and t.ends_with("」") and t.length() >= 2:
		t = t.substr(1, t.length() - 2)
	if _by_text.has(t):
		return str(_by_text[t])
	var Art: GDScript = load("res://scripts/ui/CharacterArt.gd") as GDScript
	if Art != null:
		var hero := str(Art.call("hero_name"))
		if hero != "" and hero != "陈文龙" and t.contains(hero):
			var alt := t.replace(hero, "陈文龙")
			if _by_text.has(alt):
				return str(_by_text[alt])
	return ""


static func has_line(text: String) -> bool:
	return path_for(text) != ""


## 从一段更长的上屏文字里找出已录的台词（取最长的一句）。
static func path_in_text(blob: String) -> String:
	_ensure_catalog()
	var best := ""
	var best_len := 0
	for t in _by_text.keys():
		var s := str(t)
		if s.length() > best_len and blob.find(s) >= 0:
			best = str(_by_text[t])
			best_len = s.length()
	return best


static func _director() -> Node:
	var ml := Engine.get_main_loop()
	if ml == null or not (ml is SceneTree):
		return null
	var tree := ml as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(^"AudioDirector")


static func _voice_bus() -> StringName:
	var d := _director()
	if d != null and d.has_method("bus_or_master"):
		return d.call("bus_or_master", &"VO")
	return &"VO" if AudioServer.get_bus_index(&"VO") >= 0 else &"Master"


static func _notify_vo_started() -> void:
	var d := _director()
	if d != null and d.has_method("notify_vo_started"):
		d.call("notify_vo_started")


static func _notify_vo_ended() -> void:
	var d := _director()
	if d != null and d.has_method("notify_vo_ended"):
		d.call("notify_vo_ended")


static func stop() -> void:
	var had_vo := _host_id != 0 or (_player != null and is_instance_valid(_player))
	_queue = PackedStringArray()
	_host_id = 0
	if _player != null and is_instance_valid(_player):
		_player.autoplay = false
		_player.stop()
		_player.queue_free()
	_player = null
	if had_vo:
		_notify_vo_ended()


static func play_text(host: Node, text: String) -> void:
	stop()
	var path := path_for(text)
	if path == "":
		return
	_start(host, path)


static func select_pu_shougeng_id(flags: Dictionary = {}) -> String:
	for key in ["pu_betrayed", "sided_zhang", "quanzhou_standoff_zhang", "pu_hostile"]:
		if bool(flags.get(key, false)):
			return "pu_shougeng_01b"
	return "pu_shougeng_01"


static func play_id(host: Node, voice_id: String) -> bool:
	stop()
	if not _can_play(host):
		return false
	_ensure_catalog()
	var path := _path_by_id(voice_id)
	if path == "":
		return false
	_start(host, path)
	return _host_id != 0


static func play_for_npc(host: Node, npc_id: String, text: String, flags: Dictionary = {}) -> bool:
	if str(npc_id) == "pu_shougeng":
		if play_id(host, select_pu_shougeng_id(flags)):
			return true
	try_play_from_text(host, text)
	return _host_id != 0


static func _can_play(host: Node) -> bool:
	if not Hooks.enabled:
		return false
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return false
	return _makes_players()


static func play_sequence(host: Node, texts: PackedStringArray) -> void:
	stop()
	var q := PackedStringArray()
	for t in texts:
		var path := path_for(str(t))
		if path != "":
			q.append(path)
	if q.is_empty():
		return
	_queue = q
	_advance(host)


static func try_play_from_text(host: Node, blob: String) -> void:
	stop()
	var path := path_in_text(blob)
	if path == "":
		return
	_start(host, path)


static func _makes_players() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var ml := Engine.get_main_loop()
	return Hooks.players_in_tools or ml == null or ml.get_script() == null


static func _start(host: Node, path: String) -> void:
	if not Hooks.enabled:
		return
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	if not _makes_players():
		return
	var stream := ResourceLoader.load(path, "AudioStream") as AudioStream
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.name = "Nk1VoiceLine"
	player.stream = stream
	player.bus = _voice_bus()
	player.volume_db = Hooks.volume_db
	player.autoplay = true
	_player = player
	_host_id = host.get_instance_id()
	player.finished.connect(_on_finished.bind(host.get_instance_id()))
	host.get_tree().root.add_child.call_deferred(player)
	_notify_vo_started()


static func _on_finished(host_id: int) -> void:
	if host_id != _host_id:
		return
	_notify_vo_ended()
	_host_id = 0
	if _player != null and is_instance_valid(_player):
		_player.queue_free()
	_player = null
	var host := instance_from_id(host_id) as Node
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		_queue = PackedStringArray()
		return
	_advance(host)


static func _advance(host: Node) -> void:
	if _queue.is_empty():
		return
	var path := _queue[0]
	_queue.remove_at(0)
	_start(host, path)
