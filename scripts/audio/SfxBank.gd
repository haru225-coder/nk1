## 实录声样（lane sfx-rec）：真机上给 SfxCues 的挂点换成 assets/audio 下的 ogg，再加界面、交易、陆战几处新挂点与四样环境底声。
##
## 只在真出声的游戏里起作用（不是 headless、也不是 -s 工具脚本）：探针与无头检查仍走 SfxSynth 八样，发声账一字不差。
## 表里有声样的挂点：放声样一层，合成的那几层不再叠；没有声样的照旧走合成。
## 声样出处与许可见 assets/audio/LICENSE-SFX.md（Stable Audio Open 1.0 生成 + 本机程序合成），响度已统一归一。
## 静音、总音量与 SfxCues 同一套：AudioHooks.enabled / NK1_SFX=0 / AudioHooks.volume_db。
extends RefCounted

const _AUDIO := preload("res://scripts/audio/AudioHooks.gd")

## 由 tools 生成：挂点 → {files, db, gap_ms, jitter}
const SAMPLES := {
	&"chart_arrive": {"files": ["res://assets/audio/chart_arrive_1.ogg", "res://assets/audio/chart_arrive_2.ogg"], "db": -6.0, "gap_ms": 1500},
	&"chart_depart": {"files": ["res://assets/audio/chart_depart_1.ogg", "res://assets/audio/chart_depart_2.ogg"], "db": -11.0, "gap_ms": 1000},
	&"chart_shoal": {"files": ["res://assets/audio/chart_shoal_1.ogg", "res://assets/audio/chart_shoal_2.ogg"], "db": -6.0, "gap_ms": 1500},
	&"chart_sink": {"files": ["res://assets/audio/chart_sink_1.ogg", "res://assets/audio/chart_sink_2.ogg"], "db": -3.0, "gap_ms": 1500},
	&"chart_storm": {"files": ["res://assets/audio/chart_storm_1.ogg", "res://assets/audio/chart_storm_2.ogg"], "db": -3.0, "gap_ms": 1500},
	&"cs_chapter": {"files": ["res://assets/audio/cs_chapter_1.ogg", "res://assets/audio/cs_chapter_2.ogg"], "db": -6.0, "gap_ms": 1500},
	&"cs_seal": {"files": ["res://assets/audio/cs_seal_1.ogg", "res://assets/audio/cs_seal_2.ogg"], "db": -14.0, "gap_ms": 120, "jitter": 0.03},
	&"dist_air": {"files": ["res://assets/audio/dist_air.ogg"], "db": -18.0, "gap_ms": 800},
	&"dist_bell": {"files": ["res://assets/audio/dist_bell_1.ogg", "res://assets/audio/dist_bell_2.ogg"], "db": -14.0, "gap_ms": 800},
	&"dist_door": {"files": ["res://assets/audio/dist_door_1.ogg", "res://assets/audio/dist_door_2.ogg"], "db": -16.0, "gap_ms": 800, "jitter": 0.04},
	&"dist_water": {"files": ["res://assets/audio/dist_water_1.ogg", "res://assets/audio/dist_water_2.ogg"], "db": -14.0, "gap_ms": 800},
	&"landing_lose": {"files": ["res://assets/audio/landing_lose_1.ogg", "res://assets/audio/landing_lose_2.ogg"], "db": -5.0, "gap_ms": 1500},
	&"landing_win": {"files": ["res://assets/audio/landing_win.ogg"], "db": -5.0, "gap_ms": 1500},
	&"melee_bow": {"files": ["res://assets/audio/melee_bow_1.ogg", "res://assets/audio/melee_bow_2.ogg"], "db": -8.0, "gap_ms": 180, "jitter": 0.04},
	&"melee_clash": {"files": ["res://assets/audio/melee_clash_1.ogg", "res://assets/audio/melee_clash_2.ogg"], "db": -6.0, "gap_ms": 180, "jitter": 0.05},
	&"melee_foot": {"files": ["res://assets/audio/melee_foot_1.ogg", "res://assets/audio/melee_foot_2.ogg"], "db": -10.0, "gap_ms": 180, "jitter": 0.05},
	&"melee_shield": {"files": ["res://assets/audio/melee_shield_1.ogg", "res://assets/audio/melee_shield_2.ogg"], "db": -6.0, "gap_ms": 180, "jitter": 0.04},
	&"melee_shout": {"files": ["res://assets/audio/melee_shout_1.ogg", "res://assets/audio/melee_shout_2.ogg"], "db": -7.0, "gap_ms": 400, "jitter": 0.04},
	&"sea_blast": {"files": ["res://assets/audio/sea_blast_1.ogg", "res://assets/audio/sea_blast_2.ogg"], "db": -1.0, "gap_ms": 400},
	&"sea_board": {"files": ["res://assets/audio/sea_board_1.ogg", "res://assets/audio/sea_board_2.ogg"], "db": -4.0, "gap_ms": 0},
	&"sea_escort_board": {"files": ["res://assets/audio/sea_escort_board_1.ogg", "res://assets/audio/sea_escort_board_2.ogg"], "db": -10.0, "gap_ms": 400},
	&"sea_fire": {"files": ["res://assets/audio/sea_fire_1.ogg", "res://assets/audio/sea_fire_2.ogg"], "db": -7.0, "gap_ms": 90, "jitter": 0.04},
	&"sea_fire_own": {"files": ["res://assets/audio/sea_fire_own_1.ogg", "res://assets/audio/sea_fire_own_2.ogg"], "db": -7.0, "gap_ms": 90, "jitter": 0.03},
	&"sea_fire_ship": {"files": ["res://assets/audio/sea_fire_ship_1.ogg", "res://assets/audio/sea_fire_ship_2.ogg"], "db": -3.0, "gap_ms": 150},
	&"sea_flee": {"files": ["res://assets/audio/sea_flee_1.ogg", "res://assets/audio/sea_flee_2.ogg"], "db": -4.0, "gap_ms": 0},
	&"sea_hit": {"files": ["res://assets/audio/sea_hit_1.ogg", "res://assets/audio/sea_hit_2.ogg"], "db": -8.0, "gap_ms": 60, "jitter": 0.05},
	&"sea_hook_miss": {"files": ["res://assets/audio/sea_hook_miss_1.ogg", "res://assets/audio/sea_hook_miss_2.ogg"], "db": -15.0, "gap_ms": 400},
	&"sea_ignite": {"files": ["res://assets/audio/sea_ignite_1.ogg", "res://assets/audio/sea_ignite_2.ogg"], "db": -10.0, "gap_ms": 1200},
	&"sea_lose": {"files": ["res://assets/audio/sea_lose_1.ogg", "res://assets/audio/sea_lose_2.ogg"], "db": -4.0, "gap_ms": 0},
	&"sea_mast": {"files": ["res://assets/audio/sea_mast_1.ogg", "res://assets/audio/sea_mast_2.ogg"], "db": -4.0, "gap_ms": 600},
	&"sea_order": {"files": ["res://assets/audio/sea_order_1.ogg", "res://assets/audio/sea_order_2.ogg"], "db": -13.0, "gap_ms": 800},
	&"sea_sink": {"files": ["res://assets/audio/sea_sink_1.ogg", "res://assets/audio/sea_sink_2.ogg"], "db": -5.0, "gap_ms": 250},
	&"sea_splash": {"files": ["res://assets/audio/sea_splash_1.ogg", "res://assets/audio/sea_splash_2.ogg"], "db": -17.0, "gap_ms": 150, "jitter": 0.06},
	&"sea_start": {"files": ["res://assets/audio/sea_start_1.ogg", "res://assets/audio/sea_start_2.ogg"], "db": -4.0, "gap_ms": 0},
	&"sea_strike": {"files": ["res://assets/audio/sea_strike.ogg"], "db": -12.0, "gap_ms": 400},
	&"sea_win": {"files": ["res://assets/audio/sea_win_1.ogg", "res://assets/audio/sea_win_2.ogg"], "db": -4.0, "gap_ms": 0},
	&"siege_fall": {"files": ["res://assets/audio/siege_fall_1.ogg", "res://assets/audio/siege_fall_2.ogg"], "db": -3.0, "gap_ms": 3000},
	&"siege_gate": {"files": ["res://assets/audio/siege_gate_1.ogg", "res://assets/audio/siege_gate_2.ogg"], "db": -5.0, "gap_ms": 1500},
	&"siege_lose": {"files": ["res://assets/audio/siege_lose_1.ogg", "res://assets/audio/siege_lose_2.ogg"], "db": -4.0, "gap_ms": 1500},
	&"siege_timber": {"files": ["res://assets/audio/siege_timber_1.ogg", "res://assets/audio/siege_timber_2.ogg"], "db": -7.0, "gap_ms": 1500},
	&"siege_win": {"files": ["res://assets/audio/siege_win_1.ogg", "res://assets/audio/siege_win_2.ogg"], "db": -4.0, "gap_ms": 1500},
	&"trade_buy": {"files": ["res://assets/audio/trade_buy_1.ogg", "res://assets/audio/trade_buy_2.ogg"], "db": -8.0, "gap_ms": 200, "jitter": 0.03},
	&"trade_sell": {"files": ["res://assets/audio/trade_sell_1.ogg", "res://assets/audio/trade_sell_2.ogg"], "db": -8.0, "gap_ms": 200, "jitter": 0.03},
	&"transition": {"files": ["res://assets/audio/transition_1.ogg", "res://assets/audio/transition_2.ogg"], "db": -5.0, "gap_ms": 0},
	&"ui_cancel": {"files": ["res://assets/audio/ui_cancel_1.ogg", "res://assets/audio/ui_cancel_2.ogg"], "db": -11.0, "gap_ms": 200, "jitter": 0.03},
	&"ui_click": {"files": ["res://assets/audio/ui_click_1.ogg", "res://assets/audio/ui_click_2.ogg"], "db": -10.0, "gap_ms": 40, "jitter": 0.04},
	&"ui_hover": {"files": ["res://assets/audio/ui_hover_1.ogg", "res://assets/audio/ui_hover_2.ogg"], "db": -16.0, "gap_ms": 70, "jitter": 0.05},
	&"ui_no_money": {"files": ["res://assets/audio/ui_no_money_1.ogg", "res://assets/audio/ui_no_money_2.ogg"], "db": -9.0, "gap_ms": 250},
	&"ui_page": {"files": ["res://assets/audio/ui_page_1.ogg", "res://assets/audio/ui_page_2.ogg"], "db": -12.0, "gap_ms": 200},
	&"ui_scroll": {"files": ["res://assets/audio/ui_scroll_1.ogg", "res://assets/audio/ui_scroll_2.ogg"], "db": -12.0, "gap_ms": 400},
}
## 环境底声 id → 路径
const BEDS := {
	"amb_sea": "res://assets/audio/amb_sea.ogg",
	"amb_title": "res://assets/audio/amb_title.ogg",
	"amb_port": "res://assets/audio/amb_port.ogg",
	"amb_siege": "res://assets/audio/amb_siege.ogg",
	"amb_yard": "res://assets/audio/amb_yard.ogg",
	"amb_tavern": "res://assets/audio/amb_tavern.ogg",
	"amb_rain": "res://assets/audio/amb_rain.ogg",
	"amb_fog": "res://assets/audio/amb_fog.ogg",
}

## 环境底声相对一声声样再低多少（dB）
const BED_DB := -13.0
const BED_FADE := 1.6
const _BED_NODE := &"NK1AmbienceBed"
const _MUSIC_NODE := &"NK1MusicBed"  # 背景音乐（MusicBed.gd，音量开关独立）
## 翻开这几样册页时一声纸响
const PAGE_SCRIPTS := ["res://scripts/ui/LedgerPage.gd", "res://scripts/ui/SaveSheet.gd",
	"res://scripts/ui/CharacterCodex.gd", "res://scripts/ui/ChapterSheet.gd", "res://scripts/ui/TavernNewsWall.gd",
	"res://scripts/ui/CompanionDeckPage.gd"]
const CANCEL_WORDS := ["返回", "取消", "关上", "收起", "作罢", "不去了", "不理会", "离开", "回港", "算了"]


static var _cache: Dictionary = {}
static var _rng := RandomNumberGenerator.new()
static var _installed := false


## 真机（非无头、非 -s 探针）才用实录。windowed 探针即使用 players_in_tools 也不换声样，免得声长和上限对不上。
static func _in_game() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var ml := Engine.get_main_loop()
	return ml == null or ml.get_script() == null


## Main._ready / SfxCues.play 调：有树就装按钮声与底声
static func prepare(host: Node) -> void:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	if not _in_game():
		return
	_install(host.get_tree())


## SfxCues.play 调：有声样且在真机就放声样，返回 true（合成的几层不再放）
static func take(host: Node, hook: StringName, row := {}) -> bool:
	if not SAMPLES.has(hook) or not _in_game():
		return false
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return false
	_install(host.get_tree())
	var s: Dictionary = SAMPLES[hook]
	var files: Array = s["files"]
	if files.is_empty():
		return false
	var stream := _load(str(files[_rng.randi() % files.size()]))
	if stream == null:
		return false
	var opts := {"hook": hook, "stream": stream, "gap_key": StringName("rec_%s" % hook), "gap_ms": int(s.get("gap_ms", 0))}
	if row.has("group"):
		opts["group"] = row["group"]
	var jit := float(s.get("jitter", 0.0))
	if jit > 0.0:
		opts["pitch"] = 1.0 + _rng.randf_range(-jit, jit)
	_AUDIO.play_cue(host, StringName("rec_%s" % hook), float(s.get("db", -6.0)), opts)
	return true


static func _load(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var st: AudioStream = null
	if ResourceLoader.exists(path):
		st = load(path) as AudioStream
	_cache[path] = st
	return st


static func _install(tree: SceneTree) -> void:
	if _installed or tree == null:
		return
	_installed = true
	_rng.randomize()
	tree.node_added.connect(_on_node_added)
	_hook_tree(tree.root)
	if tree.root.get_node_or_null(NodePath(_BED_NODE)) == null:
		var bed := Node.new()
		bed.name = _BED_NODE
		bed.set_script(load("res://scripts/audio/SfxBed.gd"))
		tree.root.add_child.call_deferred(bed)
	if tree.root.get_node_or_null(NodePath(_MUSIC_NODE)) == null:
		var music := Node.new()
		music.name = _MUSIC_NODE
		music.set_script(load("res://scripts/audio/MusicBed.gd"))
		tree.root.add_child.call_deferred(music)


static func _hook_tree(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children():
		_hook_tree(c)


static func _on_node_added(n: Node) -> void:
	var sc: Script = n.get_script() as Script
	if sc != null and sc.resource_path == "res://scripts/WorldMap.gd":
		n.add_to_group(&"nk1_worldmap")
	if n is BaseButton and not n.has_meta(&"nk1_click"):
		n.set_meta(&"nk1_click", true)
		var ref: WeakRef = weakref(n)
		(n as BaseButton).pressed.connect(func() -> void:
			var b = ref.get_ref()
			if b != null:
				take(b, &"ui_cancel" if _is_cancel(b) else &"ui_click"))
		(n as BaseButton).mouse_entered.connect(func() -> void:
			var b = ref.get_ref()
			if b != null and b is BaseButton and not (b as BaseButton).disabled and (b as BaseButton).visible:
				take(b, &"ui_hover"))
	if sc != null and sc.resource_path in PAGE_SCRIPTS:
		if n.is_node_ready():
			take(n, &"ui_page")
		else:
			n.ready.connect(func() -> void: take(n, &"ui_page"), CONNECT_ONE_SHOT)


static func _is_cancel(b: Node) -> bool:
	var t := str((b as BaseButton).text) if b is BaseButton else ""
	for w in CANCEL_WORDS:
		if t.contains(str(w)):
			return true
	return false


## 环境底声：SfxBed 每半秒问一次该铺哪一样（"" = 不铺）
static func bed_for(tree: SceneTree) -> String:
	if tree == null:
		return ""
	var cs := tree.current_scene
	if cs == null:
		return ""
	for wm in tree.get_nodes_in_group(&"nk1_worldmap"):
		if is_instance_valid(wm) and (wm as Node).is_inside_tree():
			return "amb_sea"
	var path := ""
	if cs.get_script() != null:
		path = (cs.get_script() as Script).resource_path
	if path == "res://scripts/SeaChart.gd":
		return _chart_bed(cs)
	if path != "res://scripts/Main.gd":
		return ""
	var tm: Variant = cs.get("title_mode")
	if tm is CanvasItem and (tm as CanvasItem).visible:
		return "amb_title"
	var sid := str(cs.get("current_scene_id"))
	var gs := tree.root.get_node_or_null(^"GameState")
	if sid.begins_with("xinghua") and gs != null and gs.has_method("siege_open") and bool(gs.call("siege_open")):
		return "amb_siege"
	if sid.ends_with("_shipyard") or sid == "city_shipyard":
		return "amb_yard"
	if sid.ends_with("_tavern") or sid == "city_tavern":
		return "amb_tavern"
	return "amb_port"


## 海图事件开着时：风涛铺雨，迷航铺雾；面板收起后仍是海上底声
static func _chart_bed(cs: Node) -> String:
	var panel: Variant = cs.get("event_panel")
	var ev: Variant = cs.get("pending_event")
	if panel is CanvasItem and (panel as CanvasItem).visible and ev is Dictionary:
		var title := str((ev as Dictionary).get("title", ""))
		if title == "风涛":
			return "amb_rain"
		if title == "迷航":
			return "amb_fog"
	return "amb_sea"


static func bed_stream(id: String) -> AudioStream:
	if not BEDS.has(id):
		return null
	var st := _load(str(BEDS[id]))
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	return st
