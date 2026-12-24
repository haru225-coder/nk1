## 背景音乐（lane music）：跟环境底声 SfxBed 并排挂在树根下，由 SfxBank._install 一起装，只在真机存在。
## 每半秒问 pick() 该放哪一首，换曲时两路交叉淡入淡出。音量与开关自成一套，不跟音效走：
## MusicBed.enabled（或启动时 NK1_MUSIC=0）关掉，MusicBed.volume_db 整体加减。
## 曲目出处与许可见 assets/audio/LICENSE-MUSIC.md。
extends Node

## 曲目 id → 路径
const TRACKS := {
	"bgm_title": "res://assets/audio/music/bgm_title.ogg",
	"bgm_quanzhou": "res://assets/audio/music/bgm_quanzhou.ogg",
	"bgm_minzhe": "res://assets/audio/music/bgm_minzhe.ogg",
	"bgm_guangzhou": "res://assets/audio/music/bgm_guangzhou.ogg",
	"bgm_hakata": "res://assets/audio/music/bgm_hakata.ogg",
	"bgm_isles": "res://assets/audio/music/bgm_isles.ogg",
	"bgm_sea": "res://assets/audio/music/bgm_sea.ogg",
	"bgm_naval": "res://assets/audio/music/bgm_naval.ogg",
	"bgm_siege": "res://assets/audio/music/bgm_siege.ogg",
	"bgm_tavern": "res://assets/audio/music/bgm_tavern.ogg",
	"bgm_story": "res://assets/audio/music/bgm_story.ogg",
	"bgm_yashan": "res://assets/audio/music/bgm_yashan.ogg",
	"bgm_ending": "res://assets/audio/music/bgm_ending.ogg",
}
## 港 → 港口曲（表外的港用闽浙那首）
const PORT_TRACK := {
	"quanzhou": "bgm_quanzhou",
	"guangzhou": "bgm_guangzhou", "champa": "bgm_guangzhou",
	"hakata": "bgm_hakata", "kagoshima": "bgm_hakata",
	"jeju": "bgm_isles", "ryukyu": "bgm_isles",
}
const PORT_DEFAULT := "bgm_minzhe"
## 音乐比一声声样低多少（dB）；文件已归一到约 -18 LUFS
const MUSIC_DB := -10.0
const FADE := 2.0
const _STORY_GROUP := &"nk1_music_story"
const _YASHAN_META := &"nk1_music_yashan"

static var enabled := OS.get_environment("NK1_MUSIC") != "0"
static var volume_db := 0.0

const MUSIC_MAP_PATH := "res://data/audio_music_map.json"
static var _map_loaded := false
static var _map: Dictionary = {}

var _a: AudioStreamPlayer
var _b: AudioStreamPlayer
var _cur := ""
var _t := 0.0
var _cache: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p in [_a, _b]:
		p.volume_db = -60.0
		p.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
		add_child(p)
	get_tree().node_added.connect(_mark)
	_mark_tree(get_tree().root)


## 过场与章节卡进树时记一笔，免得每半秒满树找
func _mark(n: Node) -> void:
	if n is CutscenePlayer or n is ChapterCard:
		n.add_to_group(_STORY_GROUP)


func _mark_tree(n: Node) -> void:
	_mark(n)
	for c in n.get_children():
		_mark_tree(c)


func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5:
		return
	_t = 0.0
	var want := pick(get_tree()) if enabled else ""
	var level := MUSIC_DB + volume_db
	if want == _cur:
		if _a.playing:
			_a.volume_db = move_toward(_a.volume_db, level, 3.0)
		return
	_cur = want
	var old := _a
	_a = _b
	_b = old
	if _b.playing:
		var tw_out := create_tween()
		tw_out.tween_property(_b, "volume_db", -60.0, FADE)
		tw_out.tween_callback(_b.stop)
	var st := _stream(want)
	if st != null:
		_a.stream = st
		_a.volume_db = -60.0
		_a.play()
		create_tween().tween_property(_a, "volume_db", level, FADE)


## 该放哪一首（"" = 不放）。先后：终局 → 海战（崖山另一首）→ 过场 / 章节 → 海图 → 主页面（标题、围城、酒馆、各港）
static func pick(tree: SceneTree) -> String:
	if tree == null or tree.current_scene == null:
		return ""
	var gs := tree.root.get_node_or_null(^"GameState")
	if gs != null and gs.has_method("is_ended") and bool(gs.call("is_ended")):
		return "bgm_ending"
	for wm in tree.get_nodes_in_group(&"nk1_worldmap"):
		if is_instance_valid(wm) and (wm as Node).is_inside_tree():
			return "bgm_yashan" if _is_yashan(wm as Node, tree) else "bgm_naval"
	if not tree.get_nodes_in_group(_STORY_GROUP).is_empty():
		return "bgm_story"
	var cs := tree.current_scene
	var path := ""
	if cs.get_script() != null:
		path = (cs.get_script() as Script).resource_path
	if path == "res://scripts/SeaChart.gd":
		return "bgm_sea"
	if path != "res://scripts/Main.gd":
		return ""
	var tm: Variant = cs.get("title_mode")
	if tm is CanvasItem and (tm as CanvasItem).visible:
		return "bgm_title"
	var sid := str(cs.get("current_scene_id"))
	if sid.begins_with("xinghua") and gs != null and gs.has_method("siege_open") and bool(gs.call("siege_open")):
		return "bgm_siege"
	if sid.ends_with("_tavern") or sid == "city_tavern":
		return "bgm_tavern"
	var port := str(gs.get("last_port")) if gs != null else ""
	return _resolve_port_track(port)


## 崖山那一场：海战一开就认（pending_battle 打完会清空），认过记在节点上
static func _is_yashan(wm: Node, tree: SceneTree) -> bool:
	if not wm.has_meta(_YASHAN_META):
		var gm := tree.root.get_node_or_null(^"GameManager")
		var pb: Variant = gm.get("pending_battle") if gm != null else null
		wm.set_meta(_YASHAN_META, pb is Dictionary and wm.has_method("is_yashan_battle") and bool(wm.call("is_yashan_battle", pb)))
	return bool(wm.get_meta(_YASHAN_META))


static func _music_map() -> Dictionary:
	if not _map_loaded:
		_map_loaded = true
		if FileAccess.file_exists(MUSIC_MAP_PATH):
			var raw := FileAccess.get_file_as_string(MUSIC_MAP_PATH)
			var parsed: Variant = JSON.parse_string(raw)
			if typeof(parsed) == TYPE_DICTIONARY:
				_map = parsed
	return _map


static func _resolve_port_track(port: String) -> String:
	var map := _music_map()
	var ports: Variant = map.get("ports", {})
	if typeof(ports) == TYPE_DICTIONARY:
		var rec: Variant = (ports as Dictionary).get(port, null)
		if typeof(rec) == TYPE_DICTIONARY:
			var track := str((rec as Dictionary).get("playback_track", ""))
			if track != "":
				return track
	if PORT_TRACK.has(port):
		return str(PORT_TRACK[port])
	var def := str(map.get("default_port_track", ""))
	if def != "":
		return def
	return PORT_DEFAULT


static func _track_path(id: String) -> String:
	var map := _music_map()
	var tracks: Variant = map.get("tracks", {})
	if typeof(tracks) == TYPE_DICTIONARY:
		var mp := str((tracks as Dictionary).get(id, ""))
		if mp != "":
			return mp
	if TRACKS.has(id):
		return str(TRACKS[id])
	return ""


func _stream(id: String) -> AudioStream:
	var p := _track_path(id)
	if p == "":
		return null
	if not _cache.has(id):
		var st: AudioStream = load(p) as AudioStream if ResourceLoader.exists(p) else null
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = true
		_cache[id] = st
	return _cache[id]
