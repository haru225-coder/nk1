class_name OpenSea3D
extends Node3D
## C1+C2 线东南沿海 2026 真 3D 流式开放海疆主场景（Milestone 3D-3 & 3D-4）。
## 整合 SeaWaveField / SeaSky3D / SeaOcean3D / SeaChunkStreamer3D / OpenSeaTraffic3D / SeaShip3D / SeaCamera3D / OpenSeaMapOverlay，
## 支持连续日夜与季风/日历/水粮联动、1x/4x/12x 倍率、远海帆影生态、商船互通海讯、靠港入城与原地无缝遇敌转 B 线 3D 海战。
## 零修改既有追踪文件、零编译期强依赖 autoload 符号、零全局随机流污染。

signal port_docked(port_id: String)
signal encounter_triggered(info: Dictionary)
signal encounter_resolved(outcome: String, contact_id: String)
signal day_advanced(days: int)

const _WaveField := preload("res://scripts/sea3d/SeaWaveField.gd")
const _Sky := preload("res://scripts/sea3d/SeaSky3D.gd")
const _Ocean := preload("res://scripts/sea3d/SeaOcean3D.gd")
const _Streamer := preload("res://scripts/sea3d/SeaChunkStreamer3D.gd")
const _Traffic := preload("res://scripts/sea3d/OpenSeaTraffic3D.gd")
const _Ship := preload("res://scripts/sea3d/SeaShip3D.gd")
const _Cam := preload("res://scripts/sea3d/SeaCamera3D.gd")
const _MapOverlay := preload("res://scripts/sea3d/OpenSeaMapOverlay.gd")
const _Switches := preload("res://scripts/combat/CombatSwitches.gd")
const _Compass := preload("res://scripts/ui/CompassWidget.gd")
const _EventDirector := preload("res://scripts/sea3d/Sea3DEventDirector.gd")
const _EventVisuals := preload("res://scripts/sea3d/Sea3DEventVisuals.gd")
const _DepthWidget := preload("res://scripts/ui/DepthSoundingWidget.gd")
const _MoraleWidget := preload("res://scripts/ui/CrewMoraleWidget.gd")
const _Bridge := preload("res://scripts/combat/SeaBattleBridge.gd")
const _Letterbox := preload("res://scripts/ui/CombatLetterbox.gd")

const ORIGIN_LON := 118.78
const ORIGIN_LAT := 24.78
const GEO_SCALE := 20.0
const TIME_SCALES := [1.0, 4.0, 12.0]
const LI_METERS := 576.0
const DAY_SECONDS_AT_1X := 180.0
const COMBAT_PRELOAD_PATHS := [
	"res://scenes/WorldMap.tscn",
	"res://scenes/SeaChart.tscn",
	"res://scripts/sea3d/CombatStage3D.gd",
	"res://scripts/combat/CombatNoteWatch.gd",
	"res://assets/map/ChartPost.gdshader",
]
const COMBAT_PRELOAD_WARMUP_FRAMES := 2

var wave_field = null
var sky: Node3D = null
var ocean: Node3D = null
var streamer: Node3D = null
var traffic: Node3D = null
var ship: Node3D = null
var rig_cam: Node3D = null

var _hud_layer: CanvasLayer = null
var _hud_info: Label = null
var _hud_env: Label = null
var _notice_bar: PanelContainer = null
var _notice_lbl: Label = null
var _dock_bar: PanelContainer = null
var _dock_label: Label = null
var _enc_panel: PanelContainer = null
var _enc_title: Label = null
var _enc_body: Label = null
var _merchant_panel: PanelContainer = null
var _merchant_title: Label = null
var _merchant_body: Label = null
var _merchant_btn_nav: Button = null
var _merchant_btn_supply: Button = null
var _beacon_overlay: Control = null
var _map_overlay: Control = null
var _compass: Control = null
var _compass_nav_lbl: Label = null
var _font_res: Font = null
var _log_lines: PackedStringArray = PackedStringArray()
var _log_folds: Dictionary = {}
var _log_fold_open: String = ""
var _notice_run: int = 0
var _notice_when: Array = []
var _latest_note: String = ""
var _departure_note_for_chart: String = ""

var time_scale_idx: int = 0
var time_scale: float = 1.0
var day_hour: float = 9.5
var auto_day_cycle: bool = true
var autopilot_enabled: bool = false
var target_port_id: String = "xinghua_harbor"
var nearby_port: Dictionary = {"ok": false}
var nearby_merchant: Dictionary = {}
var _active_merchant: Dictionary = {}
var _active_merchant_tip: Dictionary = {}
var _resupplied_merchants: Dictionary = {}
var active_encounter: Dictionary = {}
var trail_ll: Array = []

var _in_battle: bool = false
var _battle_node: Node = null
var _saved_3d_switch: bool = false
var _battle_serial: int = 0
var _notice_timer: float = 0.0
var _last_trail_xz: Vector2 = Vector2(1e9, 1e9)
var _ocean_t: float = 0.0
var _hud_t: float = 0.0
var _initialized: bool = false

var event_director: Sea3DEventDirector = null
var event_visuals: Sea3DEventVisuals = null
var _depth_widget: DepthSoundingWidget = null
var _morale_widget: CrewMoraleWidget = null
var _enc_combat_row: HBoxContainer = null
var _event_btn_row: HBoxContainer = null
var _event_btn_sig: String = ""
var _last_event_result: Dictionary = {}
var _pending_event_battle: Dictionary = {}
var _after_action_pending: bool = false
var _after_action_cid: String = ""
var _after_action_outcome: String = ""
var _after_action_result: Dictionary = {}
var _after_action_choices: Array = []
var _after_action_data: Dictionary = {}
var _after_action_source: Dictionary = {}
var _after_action_sea_here: String = ""
var _battle_source: Dictionary = {}
var _battle_sea_here: String = ""
var _battle_result: Dictionary = {}
var _storm_host_active: bool = false
var _storm_host_tier: int = 0
var _weather_saved_preset: String = ""
var _weather_saved_hour: float = 9.5
var _weather_saved_auto: bool = true
var _weather_host_mode: String = ""
var _preload_ready: Dictionary = {}
var _preload_inflight: Array = []
var _preload_next: int = 0
var _preload_warmup: int = COMBAT_PRELOAD_WARMUP_FRAMES


func _ready() -> void:
	_font_res = load("res://assets/fonts/LXGWWenKai-Medium.ttf") as Font
	_build_world()
	_build_hud()
	_log_departure()
	_setup_event_director()
	_initialized = true


func _setup_event_director() -> void:
	var ctx := {
		"ship": ship,
		"wave_field": wave_field,
		"sky": sky,
		"ocean": ocean,
		"host": self,
		"rng_seed": 1260,
		"auto_process": false,
		"time_scale": time_scale,
		"nearby_port": nearby_port,
		"nearby_merchant": nearby_merchant,
	}
	event_visuals = _EventVisuals.new()
	event_visuals.name = "Sea3DEventVisuals"
	add_child(event_visuals)
	event_visuals.setup({"ocean": ocean})
	if ocean != null and ocean.has_method("set_shoal_params"):
		ocean.call("set_shoal_params", Color(0.62, 0.55, 0.30), 0.8, 2.8, 0.50)
	ctx["visuals"] = event_visuals
	event_director = _EventDirector.new()
	event_director.name = "Sea3DEventDirector"
	add_child(event_director)
	event_director.setup(ctx)
	event_director.set_process(false)
	event_director.set_process_unhandled_input(false)
	event_director.event_started.connect(_on_event_started)
	event_director.event_settled.connect(_on_event_settled)
	event_director.event_missed.connect(_on_event_missed)
	event_director.battle_requested.connect(_on_battle_requested)
	event_director.dock_opened.connect(_on_dock_opened)
	event_director.notice.connect(_on_event_notice)
	if ship != null and ship.has_method("set_process_unhandled_input"):
		ship.set_process_unhandled_input(false)


func _director_active() -> bool:
	return event_director != null and event_director.has_active_event()


func _sync_director_ctx() -> void:
	if event_director == null:
		return
	var c: Dictionary = event_director.ctx
	c["ship"] = ship
	c["wave_field"] = wave_field
	c["sky"] = sky
	c["ocean"] = ocean
	c["host"] = self
	c["nearby_port"] = nearby_port
	c["nearby_merchant"] = nearby_merchant
	if event_director.visuals != null:
		c["visuals"] = event_director.visuals
	event_director.time_scale = time_scale


func _director_state() -> Dictionary:
	if ship == null:
		return {}
	var bs: Dictionary = ship.call("get_buoyancy_state")
	var pos: Vector3 = ship.global_position
	var gear := int(bs.get("sail_gear", ship.get("sail_gear")))
	var heading := float(bs.get("heading_deg", 0.0))
	var st := {
		"gear": gear,
		"heading_rad": float(ship.get("heading_rad")),
		"heading_deg": heading,
		"speed": float(bs.get("speed", ship.get("speed"))),
		"sdf": float(bs.get("sdf_m", 0.0)),
		"depth": float(bs.get("depth_m", 0.0)),
		"pos": pos,
		"world_pos": pos,
		"position": pos,
		"ship_pos": pos,
		"in_current_band": true,
		"wind_angle": _wind_angle_rad(),
		"storm_aligned": _is_storm_aligned(),
		"compass_bearing": _bearing_to_target_deg(),
	}
	if _director_active():
		var ev: Dictionary = event_director.get_active_event()
		var anchor_v = ev.get("world_pos", ev.get("anchor_world", null))
		if anchor_v is Vector3:
			var d := pos.distance_to(anchor_v as Vector3)
			st["event_distance"] = d
			st["distance"] = d
	return st


func _wind_angle_rad() -> float:
	if wave_field != null:
		var wd: Vector2 = wave_field.wind_dir
		if wd.length_squared() > 0.0001:
			return atan2(-wd.x, wd.y)
	var cal := get_node_or_null("/root/Calendar")
	if cal != null and cal.has_method("get_wind_bearing"):
		var wb := float(cal.call("get_wind_bearing"))
		if wb < 0.0:
			wb = 140.0
		return deg_to_rad(fposmod(wb - 180.0, 360.0))
	return deg_to_rad(320.0)


func _is_storm_aligned() -> bool:
	if ship == null or wave_field == null:
		return true
	var wd: Vector2 = wave_field.wind_dir
	if wd.length_squared() <= 0.0001:
		return true
	var upwind := atan2(-wd.x, wd.y)
	var heading := float(ship.get("heading_rad"))
	return absf(angle_difference(heading, upwind)) <= deg_to_rad(35.0)


func _bearing_to_target_deg() -> float:
	if streamer == null or ship == null:
		return 0.0
	var pid := str(active_encounter.get("target_port_id", target_port_id)) if not active_encounter.is_empty() else target_port_id
	var p: Dictionary = streamer.call("get_port", pid if pid != "" else target_port_id)
	if p.is_empty():
		return 0.0
	var dxz: Vector2 = p.get("dock_xz", p.get("world_xz", Vector2.ZERO))
	var delta := dxz - Vector2(ship.global_position.x, ship.global_position.z)
	if delta.length_squared() <= 0.001:
		return 0.0
	return fposmod(rad_to_deg(atan2(delta.x, -delta.y)), 360.0)


func _event_options(kind: int) -> Array:
	match kind:
		_EventDirector.K_PIRATE:
			return [{"label": "接战", "choice": "fight"}, {"label": "抢风避让", "choice": "wrong"}]
		_EventDirector.K_MERCHANT:
			return [{"label": "问行情", "choice": "rumor"}, {"label": "补水粮", "choice": "supply"}, {"label": "辞别", "choice": "miss"}]
		_EventDirector.K_DISCOVERY:
			return [{"label": "放艇勘察", "choice": "correct"}, {"label": "绕过", "choice": "miss"}]
		_EventDirector.K_TREASURE:
			return [{"label": "寻访", "choice": "correct"}, {"label": "离开", "choice": "miss"}]
		_EventDirector.K_MUTINY:
			return [{"label": "散钱", "choice": "bribe"}, {"label": "放人", "choice": "dismiss"}, {"label": "镇压", "choice": "suppress"}]
		_EventDirector.K_REQUISITION:
			return [{"label": "散钱", "choice": "bribe"}, {"label": "交船", "choice": "surrender"}, {"label": "转舵避开", "choice": "flee"}]
		_EventDirector.K_YUAN_PATROL:
			return [{"label": "停船受检", "choice": "submit"}, {"label": "转舵脱身", "choice": "flee"}, {"label": "接战", "choice": "fight"}]
		_EventDirector.K_REFUGEE:
			return [{"label": "收留", "choice": "take"}, {"label": "分粮", "choice": "share"}, {"label": "不睬", "choice": "pass"}]
		_EventDirector.K_BLOCKADE:
			return [{"label": "硬闯", "choice": "battle"}, {"label": "掉头", "choice": "yield"}]
	return []


func _sync_event_buttons(kind: int) -> void:
	if _event_btn_row == null:
		return
	var opts := _event_options(kind)
	var sig := str(kind) if not opts.is_empty() else ""
	if sig == _event_btn_sig:
		return
	_event_btn_sig = sig
	for ch in _event_btn_row.get_children():
		_event_btn_row.remove_child(ch)
		ch.queue_free()
	for item in opts:
		var btn := Button.new()
		btn.text = str(item.get("label", ""))
		btn.custom_minimum_size = Vector2(112, 30)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_color_override("font_color", Color(0.98, 0.88, 0.68))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.82))
		_apply_font(btn)
		var choice := str(item.get("choice", ""))
		btn.pressed.connect(func() -> void: resolve_event_choice(choice))
		_event_btn_row.add_child(btn)


func resolve_event_choice(choice: String) -> Dictionary:
	if event_director == null:
		return {}
	var res: Dictionary = {}
	if event_director.has_method("resolve_choice"):
		var r = event_director.call("resolve_choice", choice)
		if r is Dictionary:
			res = r
	else:
		var r2 = event_director.call("resolve", choice, {})
		if r2 is Dictionary:
			res = r2
	if not res.is_empty():
		_last_event_result = res
	_refresh_hud()
	return res


func _on_event_started(ev: Dictionary) -> void:
	active_encounter = {}
	_last_event_result = {}
	_pending_event_battle = {}
	_begin_host_weather(ev)
	_refresh_hud()


func _on_event_settled(_ev: Dictionary, result: Dictionary) -> void:
	_last_event_result = result
	if result.get("battle_request") is Dictionary:
		var br: Dictionary = result.get("battle_request")
		if not br.is_empty() and _pending_event_battle.is_empty():
			_pending_event_battle = br.duplicate(true)
	_end_host_weather()
	_refresh_hud()
	if not _pending_event_battle.is_empty():
		call_deferred("_launch_pending_event_battle")


func _on_event_missed(_ev: Dictionary, result: Dictionary) -> void:
	_last_event_result = result
	_end_host_weather()
	_refresh_hud()


func _on_event_notice(text: String) -> void:
	if text.strip_edges() == "":
		return
	if _director_active():
		var ev: Dictionary = event_director.call("get_active_event")
		var short_title := str(ev.get("title", "")).strip_edges()
		if short_title == "" or short_title == text.strip_edges():
			short_title = "事端"
		_show_notice("海途事端・%s" % short_title, 4.0)
		return
	_show_notice(text, 5.0)


func _on_battle_requested(request: Dictionary) -> void:
	if request.is_empty():
		return
	_pending_event_battle = request.duplicate(true)


func _on_dock_opened(_port_id: String) -> void:
	_refresh_hud()


func _launch_pending_event_battle() -> void:
	if _pending_event_battle.is_empty() or _in_battle or _after_action_pending:
		return
	if _director_active():
		call_deferred("_launch_pending_event_battle")
		return
	var req := _pending_event_battle
	_pending_event_battle = {}
	var tag := str(req.get("event", ""))
	if tag == "":
		var k := int(req.get("kind", 0))
		if k == _EventDirector.K_YUAN_PATROL:
			tag = "yuan_patrol"
		elif k == _EventDirector.K_BLOCKADE:
			tag = "blockade"
		else:
			tag = "pirate"
	var src: Dictionary = req.get("source", {}) if req.get("source") is Dictionary else {}
	var cid := str(src.get("contact_id", ""))
	var contact := {
		"id": cid,
		"event": tag,
		"kind": tag,
		"faction": "patrol" if tag == "yuan_patrol" else ("blockade" if tag == "blockade" else "pirate"),
		"name": "元军哨船" if tag == "yuan_patrol" else ("拦港船队" if tag == "blockade" else "海寇快船"),
		"count": 3,
	}
	_begin_seamless_battle(contact, src)


func _begin_host_weather(ev: Dictionary) -> void:
	if sky == null:
		return
	var kind := int(ev.get("kind", 0))
	if kind not in [_EventDirector.K_STORM, _EventDirector.K_CALM, _EventDirector.K_LOST]:
		return
	if _weather_host_mode == "":
		_weather_saved_preset = str(sky.get("current_preset"))
		_weather_saved_hour = day_hour
		_weather_saved_auto = auto_day_cycle
	if kind == _EventDirector.K_STORM:
		_weather_host_mode = "storm"
		var sev := float(ev.get("severity", 0.72))
		var tier := 1
		if sev >= 0.78:
			tier = 3
		elif sev >= 0.45:
			tier = 2
		_storm_host_active = true
		_storm_host_tier = tier
		if sky.has_method("set_storm_tier"):
			sky.call("set_storm_tier", tier, 1.0)
		if ocean != null and ocean.has_method("set_storm_tier"):
			ocean.call("set_storm_tier", tier, 1.0)
	else:
		_weather_host_mode = "fog"
		_storm_host_active = false
		_storm_host_tier = 0
		if sky.has_method("set_storm_tier"):
			sky.call("set_storm_tier", 0, 0.0)
		if sky.has_method("apply_preset"):
			sky.call("apply_preset", "yashan_fog")
		if ocean != null and ocean.has_method("set_storm_tier"):
			ocean.call("set_storm_tier", 0, 0.0)
	if ocean != null and sky != null and ocean.has_method("sync_sky"):
		ocean.call("sync_sky", sky)


func _end_host_weather() -> void:
	if _weather_host_mode == "":
		return
	var mode := _weather_host_mode
	_weather_host_mode = ""
	_storm_host_active = false
	_storm_host_tier = 0
	if sky != null:
		if sky.has_method("set_storm_tier"):
			sky.call("set_storm_tier", 0, 0.0)
		if mode == "storm":
			if ocean != null and wave_field != null:
				ocean.call("bind_wave_field", wave_field)
		sky.call("apply_time_of_day", day_hour)
	if ocean != null:
		if ocean.has_method("set_storm_tier"):
			ocean.call("set_storm_tier", 0, 0.0)
		if sky != null and ocean.has_method("sync_sky"):
			ocean.call("sync_sky", sky)
	_weather_saved_preset = ""
	_weather_saved_hour = day_hour
	auto_day_cycle = _weather_saved_auto


func _nearest_port_info() -> Dictionary:
	if streamer == null or ship == null:
		return {"id": "", "dist": 0.0}
	var sxz := Vector2(ship.global_position.x, ship.global_position.z)
	var best_id := ""
	var best_d := INF
	var ports: Array = streamer.call("get_ports_info")
	for p in ports:
		if not (p is Dictionary):
			continue
		var pid := str((p as Dictionary).get("id", ""))
		if pid == "":
			continue
		var dxz = (p as Dictionary).get("dock_xz", (p as Dictionary).get("world_xz", null))
		if dxz is Vector2:
			var d := sxz.distance_to(dxz as Vector2)
			if d < best_d:
				best_d = d
				best_id = pid
	if best_id == "":
		return {"id": str(nearby_port.get("id", "")), "dist": 0.0}
	return {"id": best_id, "dist": best_d}


func _current_sea_here() -> String:
	var np := _nearest_port_info()
	var id := str(np.get("id", ""))
	if id != "":
		return id
	var eco := get_node_or_null("/root/Economy")
	if eco != null and str(eco.get("sea_here")) != "":
		return str(eco.get("sea_here"))
	var gs := get_node_or_null("/root/GameState")
	if gs != null and str(gs.get("last_port")) != "":
		return str(gs.get("last_port"))
	return "quanzhou"


func _director_step_day() -> void:
	if event_director == null:
		return
	_sync_director_ctx()
	var np := _nearest_port_info()
	var near_id := str(np.get("id", ""))
	if near_id != "":
		var eco := get_node_or_null("/root/Economy")
		if eco != null:
			eco.set("sea_here", near_id)
	var td := 0.0
	if streamer != null and ship != null and target_port_id != "":
		var tp: Dictionary = streamer.call("get_port", target_port_id)
		if not tp.is_empty():
			var dxz: Vector2 = tp.get("dock_xz", tp.get("world_xz", Vector2.ZERO))
			td = Vector2(ship.global_position.x, ship.global_position.z).distance_to(dxz)
	var c := {
		"days": 1,
		"port_distance": float(np.get("dist", 0.0)),
		"target_port_distance": td,
		"from_id": near_id,
		"to_id": target_port_id,
		"sea_id": near_id,
	}
	var ev: Dictionary = _director_daily_roll(c)
	if not ev.is_empty():
		_last_event_result = {}
	_refresh_hud()


func _director_daily_roll(c: Dictionary) -> Dictionary:
	if event_director == null:
		return {}
	event_director.call("advance_day", 1)
	if int(event_director.call("get_active_kind")) != 0:
		return {}
	if not bool(event_director.call("_check_autoloads")):
		return {}
	var fl := get_node_or_null("/root/Fleet")
	if fl == null or not bool(fl.get("at_sea")):
		return {}
	var port_dist := float(c.get("port_distance", 9999.0))
	if port_dist < 350.0:
		return {}
	var merged: Dictionary = event_director.call("_merge_context", c)
	var from_id := str(merged.get("from_id", ""))
	var to_id := str(merged.get("to_id", ""))
	var sea_id := str(merged.get("sea_id", ""))
	if sea_id != "":
		var eco0 := get_node_or_null("/root/Economy")
		if eco0 != null:
			eco0.set("sea_here", sea_id)
	if fl.has_method("mutiny_ready") and bool(fl.call("mutiny_ready")):
		if bool(event_director.call("can_trigger", _EventDirector.K_MUTINY, merged)):
			return event_director.call("start_event", _EventDirector.K_MUTINY, {}, merged)
	var drng := event_director.get("_rng") as RandomNumberGenerator
	if to_id != "":
		var used_b: Dictionary = event_director.get("_blockade_used")
		if not bool(used_b.get(to_id, false)):
			var st_port := str(event_director.call("_war_status", to_id))
			if st_port == "besieged" and int(fl.call("cargo_qty", "grain", -1)) > 0:
				if port_dist >= 350.0 and port_dist <= 700.0:
					var bopts := merged.duplicate(true)
					bopts["port_id"] = to_id
					var b_chance := float(merged.get("blockade_chance", 0.4))
					var b_force := bool(merged.get("force_blockade", false))
					if (b_force or (drng != null and drng.randf() < b_chance)) and bool(event_director.call("can_trigger", _EventDirector.K_BLOCKADE, bopts)):
						return event_director.call("start_event", _EventDirector.K_BLOCKADE, {}, bopts)
	var war_ev: Dictionary = event_director.call("_roll_war_event", from_id, to_id, merged)
	if not war_ev.is_empty() and int(war_ev.get("kind", 0)) != 0:
		var wk := int(war_ev.get("kind", 0))
		if bool(event_director.call("can_trigger", wk, merged)):
			return event_director.call("start_event", wk, war_ev, merged)
	var reg_ev: Dictionary = _director_safe_regular_roll(from_id, to_id, merged)
	if not reg_ev.is_empty() and int(reg_ev.get("kind", 0)) != 0:
		var rk := int(reg_ev.get("kind", 0))
		if bool(event_director.call("can_trigger", rk, merged)):
			return event_director.call("start_event", rk, reg_ev, merged)
	return {}


func _director_safe_regular_roll(from_id: String, to_id: String, merged: Dictionary) -> Dictionary:
	var voy := get_node_or_null("/root/Voyage")
	if voy == null:
		return {}
	var cal := get_node_or_null("/root/Calendar")
	var known := false
	if from_id != "" and to_id != "":
		known = bool(voy.call("is_known_route", from_id, to_id))
	var monsoon := 0.5
	if cal != null and cal.has_method("get_monsoon_strength"):
		monsoon = float(cal.call("get_monsoon_strength"))
	var open_disc := false
	if from_id != "" or to_id != "":
		var pool_d: Array = voy.call("_discovery_candidates", from_id, to_id)
		var pool_t: Array = voy.call("_treasure_candidates", from_id, to_id)
		open_disc = not pool_d.is_empty() or not pool_t.is_empty()
	else:
		open_disc = true
	var order := int(merged.get("order", 0))
	var w: Dictionary = voy.call("event_weights", order, monsoon, known, open_disc)
	var drng := event_director.get("_rng") as RandomNumberGenerator
	if drng == null:
		return {}
	var probe := RandomNumberGenerator.new()
	probe.state = drng.state
	var r := probe.randf()
	var acc := 0.0
	var branch := ""
	for key in ["storm", "pirate", "calm", "current", "merchant"]:
		acc += float(w.get(key, 0.0))
		if r < acc:
			branch = str(key)
			break
	if branch == "":
		acc += float(w.get("discovery", 0.0))
		if r < acc:
			branch = "discovery"
		else:
			acc += float(w.get("shoal", 0.0))
			if r < acc:
				branch = "shoal"
			else:
				acc += float(w.get("lost", 0.0))
				if r < acc:
					branch = "lost"
	if branch in ["storm", "pirate", "calm", "current", "shoal", "lost"]:
		return event_director.call("_roll_regular_event", from_id, to_id, merged)
	if branch == "merchant":
		drng.randf()
		return _director_safe_merchant_event(drng)
	if branch == "discovery":
		drng.randf()
		if from_id == "" and to_id == "":
			return {}
		return _director_safe_discovery_event(voy, from_id, to_id, drng)
	return {}


func _director_safe_merchant_event(drng: RandomNumberGenerator) -> Dictionary:
	var gm := get_node_or_null("/root/GameManager")
	var eco := get_node_or_null("/root/Economy")
	var rumor := {}
	if gm != null and eco != null:
		var sea: Array = []
		for p in gm.call("unlocked_ports"):
			if not (p is Dictionary):
				continue
			var pid := str((p as Dictionary).get("id", ""))
			if pid == "" or int((p as Dictionary).get("depth", 0)) <= 0:
				continue
			if not bool(eco.call("is_market_open", pid)) or not bool(eco.call("is_port_reachable", pid)):
				continue
			sea.append(p)
		if not sea.is_empty():
			var pp: Dictionary = sea[drng.randi_range(0, sea.size() - 1)]
			var pid2 := str(pp.get("id", ""))
			var goods: Array = eco.call("goods_at", pid2)
			if not goods.is_empty():
				var gid := str(goods[drng.randi_range(0, goods.size() - 1)])
				var base_rate := float(eco.call("get_rate", pid2, gid))
				var rate := clampf(base_rate * drng.randf_range(0.92, 1.08), 0.05, 9.99)
				rumor = {"port": pid2, "good": gid, "rate": rate}
	return {
		"kind": _EventDirector.K_MERCHANT,
		"title": "海上相逢",
		"offer": "rumor",
		"rumor_port": str(rumor.get("port", "")),
		"rumor_good": str(rumor.get("good", "")),
		"rumor_rate": float(rumor.get("rate", 1.0)),
	}


func _director_safe_discovery_event(voy: Node, from_id: String, to_id: String, drng: RandomNumberGenerator) -> Dictionary:
	var seen_raw: Variant = voy.get("_shore_seen_this_voyage")
	var seen: Dictionary = seen_raw if seen_raw is Dictionary else {}
	var tpool: Array = voy.call("_treasure_candidates", from_id, to_id)
	var tpool2: Array = tpool.filter(func(x) -> bool: return not seen.has("treasure:" + str((x as Dictionary).get("id", ""))))
	if not tpool2.is_empty():
		var tr: Dictionary = tpool2[drng.randi_range(0, tpool2.size() - 1)]
		var tid := str(tr.get("id", ""))
		seen["treasure:" + tid] = true
		return {
			"kind": _EventDirector.K_TREASURE,
			"title": "寻访",
			"treasure_id": tid,
			"text": "按酒馆里问来的线索，船绕到近岸。%s\n水手放下小艇，说值得去找一找。" % str(tr.get("hint", "")),
		}
	var dpool: Array = voy.call("_discovery_candidates", from_id, to_id)
	var dpool2: Array = dpool.filter(func(x) -> bool: return not seen.has("discovery:" + str((x as Dictionary).get("id", ""))))
	if not dpool2.is_empty():
		var d: Dictionary = dpool2[drng.randi_range(0, dpool2.size() - 1)]
		var did := str(d.get("id", ""))
		seen["discovery:" + did] = true
		return {
			"kind": _EventDirector.K_DISCOVERY,
			"title": "发现",
			"discovery_id": did,
			"text": "左舷远处露出一线陆影，海图上此处应是空白。舵工眯眼看了半晌，说那多半就是老辈人讲的%s。" % str(d.get("name", "旧泊地")),
		}
	return {}


func _sync_widgets(bs: Dictionary) -> void:
	if _depth_widget != null:
		var depth := float(bs.get("depth_m", 0.0))
		var sdf := float(bs.get("sdf_m", 0.0))
		var shoal := sdf > -16.0 or bool(bs.get("grounded_warning", false))
		_depth_widget.call("update_depth", maxf(depth, 0.0), shoal)
	if _morale_widget != null:
		var fl := get_node_or_null("/root/Fleet")
		var morale := int(fl.get("morale")) if fl != null else 72
		var ready := false
		if fl != null and fl.has_method("mutiny_ready"):
			ready = bool(fl.call("mutiny_ready"))
		var active_mutiny := _director_active() and int(event_director.get_active_kind()) == _EventDirector.K_MUTINY
		_morale_widget.call("update_morale", morale, ready, active_mutiny)


func _build_world() -> void:
	wave_field = _WaveField.new()
	_sync_monsoon_from_calendar()

	sky = _Sky.new()
	sky.name = "SeaSky3D"
	add_child(sky)

	ocean = _Ocean.new()
	ocean.name = "SeaOcean3D"
	add_child(ocean)
	ocean.bind_wave_field(wave_field)

	sky.call("apply_time_of_day", day_hour)
	ocean.call("sync_sky", sky)

	streamer = _Streamer.new()
	streamer.name = "SeaChunkStreamer3D"
	add_child(streamer)
	streamer.call("setup", ocean, ORIGIN_LON, ORIGIN_LAT, GEO_SCALE)

	ship = _Ship.new()
	ship.name = "SeaShip3D"
	add_child(ship)
	ship.call("setup", wave_field, streamer.get("rolling_geo"))
	var fl_ship := get_node_or_null("/root/Fleet")
	if fl_ship != null and fl_ship.has_method("flagship"):
		var fs: Variant = fl_ship.call("flagship")
		if fs is Dictionary:
			ship.call("set_ship_type_scale", str((fs as Dictionary).get("type", "fu_ship_medium")))

	var start_port := "quanzhou"
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		var lp: Variant = gs.get("last_port")
		if lp != null and str(lp) != "":
			var test_p: Dictionary = streamer.call("get_port", str(lp))
			if not test_p.is_empty():
				start_port = str(lp)
	if start_port == target_port_id:
		target_port_id = "quanzhou" if start_port != "quanzhou" else "xinghua_harbor"

	var sp: Dictionary = streamer.call("get_port", start_port)
	var sp_xz: Vector2 = sp.get("world_xz", Vector2.ZERO)
	streamer.call("update_stream", sp_xz)
	sp = streamer.call("get_port", start_port)
	var dock_xz: Vector2 = sp.get("dock_xz", sp_xz + Vector2(240.0, 200.0))
	var start_off_x := 180.0
	var start_off_z := 120.0
	var start_xz: Vector2 = streamer.get("rolling_geo").call("find_open_water_near", dock_xz.x + start_off_x, dock_xz.y + start_off_z, -278.0, 2200.0)
	ship.global_position = Vector3(start_xz.x, 0.0, start_xz.y)
	streamer.call("update_stream", start_xz)

	_aim_toward_port(target_port_id, 0.0)
	ship.call("set_gear", 1)
	ship.set("speed", 4.8)
	ship.call("step_physics", 0.016, 0.0, 0.0)
	_record_trail(true)

	traffic = _Traffic.new()
	traffic.name = "OpenSeaTraffic3D"
	add_child(traffic)
	traffic.call("setup", wave_field, streamer, start_xz)

	ocean.follow_target = ship
	ocean.sync_ship(ship.global_position, ship.call("get_forward_xz"), float(ship.get("speed")))

	rig_cam = _Cam.new()
	rig_cam.name = "SeaCamera3D"
	add_child(rig_cam)
	rig_cam.call("setup", ship, wave_field)
	rig_cam.call("set_orbit", 0.0, -10.5, 31.0, true)

	nearby_port = streamer.call("get_nearby_dock_port", start_xz, target_port_id)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "OpenSeaHUD"
	_hud_layer.layer = 5
	add_child(_hud_layer)

	_beacon_overlay = Control.new()
	_beacon_overlay.name = "PortBeaconsOverlay"
	_beacon_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_beacon_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beacon_overlay.draw.connect(_draw_port_beacons)
	_hud_layer.add_child(_beacon_overlay)

	# 左上极简航海信息板（含历法 / 时辰 / 季风 / 水粮）
	var top_box := PanelContainer.new()
	top_box.position = Vector2(18, 16)
	top_box.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.07, 0.10, 0.12, 0.68), Color(0.79, 0.69, 0.45, 0.54), 1))
	_hud_layer.add_child(top_box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	top_box.add_child(vb)

	var title := Label.new()
	title.text = "东南沿海・真 3D 开放海疆（1:20）"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.95, 0.87, 0.68))
	_apply_font(title)
	vb.add_child(title)

	_hud_env = Label.new()
	_hud_env.add_theme_font_size_override("font_size", 13)
	_hud_env.add_theme_color_override("font_color", Color(0.94, 0.88, 0.72))
	_apply_font(_hud_env)
	vb.add_child(_hud_env)

	_hud_info = Label.new()
	_hud_info.add_theme_font_size_override("font_size", 12)
	_hud_info.add_theme_color_override("font_color", Color(0.86, 0.90, 0.86))
	_apply_font(_hud_info)
	vb.add_child(_hud_info)

	_morale_widget = _MoraleWidget.new()
	_morale_widget.name = "CrewMoraleWidget"
	vb.add_child(_morale_widget)

	# 顶部居中短注条（商船海讯 / 战报提示，下移避开左上航海信息板）
	_notice_bar = PanelContainer.new()
	_notice_bar.anchor_left = 0.5
	_notice_bar.anchor_right = 0.5
	_notice_bar.offset_left = -220
	_notice_bar.offset_right = 220
	_notice_bar.offset_top = 104
	_notice_bar.visible = false
	_notice_bar.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.11, 0.09, 0.07, 0.86), Color(0.86, 0.74, 0.44, 0.82), 1))
	_hud_layer.add_child(_notice_bar)
	_notice_lbl = Label.new()
	_notice_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_lbl.add_theme_font_size_override("font_size", 13)
	_notice_lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.78))
	_apply_font(_notice_lbl)
	_notice_bar.add_child(_notice_lbl)

	# 中下方靠港入城 / 商船海讯提示条
	_dock_bar = PanelContainer.new()
	_dock_bar.name = "DockPrompt"
	_dock_bar.anchor_left = 0.5
	_dock_bar.anchor_right = 0.5
	_dock_bar.anchor_top = 1.0
	_dock_bar.anchor_bottom = 1.0
	_dock_bar.offset_left = -215
	_dock_bar.offset_right = 215
	_dock_bar.offset_top = -98
	_dock_bar.offset_bottom = -48
	_dock_bar.visible = false
	_dock_bar.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.11, 0.09, 0.07, 0.88), Color(0.88, 0.74, 0.44, 0.85), 2))
	_hud_layer.add_child(_dock_bar)

	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 12)
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	_dock_bar.add_child(dh)

	_dock_label = Label.new()
	_dock_label.add_theme_font_size_override("font_size", 14)
	_dock_label.add_theme_color_override("font_color", Color(0.97, 0.89, 0.66))
	_apply_font(_dock_label)
	dh.add_child(_dock_label)

	var dock_btn := Button.new()
	dock_btn.text = "入港 / 传讯"
	dock_btn.custom_minimum_size = Vector2(108, 30)
	_apply_font(dock_btn)
	dock_btn.pressed.connect(func() -> void:
		if bool(nearby_port.get("ok", false)):
			trigger_dock(true)
		elif not nearby_merchant.is_empty():
			_hail_merchant(true)
	)
	dh.add_child(dock_btn)

	# 商船会船互动卡（真实高价行情一键导航 + 平价补水粮）
	_merchant_panel = PanelContainer.new()
	_merchant_panel.name = "MerchantCard"
	_merchant_panel.anchor_left = 0.5
	_merchant_panel.anchor_right = 0.5
	_merchant_panel.anchor_top = 0.5
	_merchant_panel.anchor_bottom = 0.5
	_merchant_panel.offset_left = -238
	_merchant_panel.offset_right = 238
	_merchant_panel.offset_top = 42
	_merchant_panel.offset_bottom = 196
	_merchant_panel.visible = false
	_merchant_panel.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.09, 0.10, 0.08, 0.94), Color(0.84, 0.72, 0.44, 0.90), 2))
	_hud_layer.add_child(_merchant_panel)

	var mvb := VBoxContainer.new()
	mvb.add_theme_constant_override("separation", 10)
	_merchant_panel.add_child(mvb)

	_merchant_title = Label.new()
	_merchant_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_merchant_title.add_theme_font_size_override("font_size", 17)
	_merchant_title.add_theme_color_override("font_color", Color(0.95, 0.87, 0.62))
	_apply_font(_merchant_title)
	mvb.add_child(_merchant_title)

	_merchant_body = Label.new()
	_merchant_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_merchant_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_merchant_body.add_theme_font_size_override("font_size", 13)
	_merchant_body.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
	_apply_font(_merchant_body)
	mvb.add_child(_merchant_body)

	var mhb := HBoxContainer.new()
	mhb.alignment = BoxContainer.ALIGNMENT_CENTER
	mhb.add_theme_constant_override("separation", 10)
	mvb.add_child(mhb)

	_merchant_btn_nav = Button.new()
	_merchant_btn_nav.text = "航向高价港"
	_merchant_btn_nav.custom_minimum_size = Vector2(124, 32)
	_merchant_btn_nav.add_theme_color_override("font_disabled_color", Color(0.76, 0.72, 0.62, 0.90))
	_apply_font(_merchant_btn_nav)
	_merchant_btn_nav.pressed.connect(func() -> void:
		var tip_pid := str(_active_merchant_tip.get("port_id", ""))
		if not tip_pid.is_empty():
			set_target_port(tip_pid)
			_show_notice("已将导航目标切至「%s」" % str(_active_merchant_tip.get("port_name", tip_pid)), 3.2)
		close_merchant_dialog()
	)
	mhb.add_child(_merchant_btn_nav)

	_merchant_btn_supply = Button.new()
	_merchant_btn_supply.text = "补水粮 120钱"
	_merchant_btn_supply.custom_minimum_size = Vector2(128, 32)
	_merchant_btn_supply.add_theme_color_override("font_disabled_color", Color(0.76, 0.72, 0.62, 0.90))
	_apply_font(_merchant_btn_supply)
	_merchant_btn_supply.pressed.connect(func() -> void: buy_merchant_supplies())
	mhb.add_child(_merchant_btn_supply)

	var m_btn_close := Button.new()
	m_btn_close.text = "拱手辞别"
	m_btn_close.custom_minimum_size = Vector2(102, 32)
	_apply_font(m_btn_close)
	m_btn_close.pressed.connect(func() -> void: close_merchant_dialog())
	mhb.add_child(m_btn_close)

	# 原地无缝遇敌对峙卡（背景保持 3D 实景海面对峙）
	_enc_panel = PanelContainer.new()
	_enc_panel.name = "EncounterCard"
	_enc_panel.anchor_left = 0.5
	_enc_panel.anchor_right = 0.5
	_enc_panel.anchor_top = 0.5
	_enc_panel.anchor_bottom = 0.5
	_enc_panel.offset_left = -215
	_enc_panel.offset_right = 215
	_enc_panel.offset_top = 56
	_enc_panel.offset_bottom = 174
	_enc_panel.visible = false
	_enc_panel.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.11, 0.08, 0.06, 0.92), Color(0.69, 0.19, 0.16, 0.90), 2))
	_hud_layer.add_child(_enc_panel)

	var evb := VBoxContainer.new()
	evb.add_theme_constant_override("separation", 10)
	_enc_panel.add_child(evb)

	_enc_title = Label.new()
	_enc_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enc_title.add_theme_font_size_override("font_size", 18)
	_enc_title.add_theme_color_override("font_color", Color(0.98, 0.78, 0.52))
	_apply_font(_enc_title)
	evb.add_child(_enc_title)

	_enc_body = Label.new()
	_enc_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enc_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enc_body.add_theme_font_size_override("font_size", 13)
	_enc_body.add_theme_color_override("font_color", Color(0.92, 0.89, 0.84))
	_apply_font(_enc_body)
	evb.add_child(_enc_body)

	var ehb := HBoxContainer.new()
	ehb.alignment = BoxContainer.ALIGNMENT_CENTER
	ehb.add_theme_constant_override("separation", 18)
	evb.add_child(ehb)
	_enc_combat_row = ehb

	var btn_fight := Button.new()
	btn_fight.text = "即刻接战 (Enter)"
	btn_fight.custom_minimum_size = Vector2(142, 34)
	_apply_font(btn_fight)
	btn_fight.pressed.connect(func() -> void: engage_encounter())
	ehb.add_child(btn_fight)

	var btn_evade := Button.new()
	btn_evade.text = "抢风避让 (Esc)"
	btn_evade.custom_minimum_size = Vector2(132, 34)
	_apply_font(btn_evade)
	btn_evade.pressed.connect(func() -> void: evade_encounter())
	ehb.add_child(btn_evade)

	_event_btn_row = HBoxContainer.new()
	_event_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_event_btn_row.add_theme_constant_override("separation", 8)
	_event_btn_row.visible = false
	evb.add_child(_event_btn_row)

	# 右上角宋式水罗盘与目标港舵向提示
	var comp_box := VBoxContainer.new()
	comp_box.name = "CompassBox"
	comp_box.anchor_left = 1.0
	comp_box.anchor_right = 1.0
	comp_box.offset_left = -204
	comp_box.offset_right = -14
	comp_box.offset_top = 14
	comp_box.add_theme_constant_override("separation", 2)
	comp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(comp_box)

	var comp_center := CenterContainer.new()
	comp_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comp_box.add_child(comp_center)

	_compass = _Compass.new()
	_compass.call("set_fonts", _font_res)
	_compass.call("set_orders_visible", false)
	_compass.call("set_sailing", true)
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	comp_center.add_child(_compass)

	_compass_nav_lbl = Label.new()
	_compass_nav_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_nav_lbl.add_theme_font_size_override("font_size", 12)
	_compass_nav_lbl.add_theme_color_override("font_color", Color(0.96, 0.91, 0.74))
	_compass_nav_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.06, 0.90))
	_compass_nav_lbl.add_theme_constant_override("outline_size", 3)
	_apply_font(_compass_nav_lbl)
	comp_box.add_child(_compass_nav_lbl)

	_depth_widget = _DepthWidget.new()
	_depth_widget.name = "DepthSoundingWidget"
	_depth_widget.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	comp_box.add_child(_depth_widget)

	# 左下极简操控提示（深色托底提升海面/夜航可读性）
	var hint_bar := PanelContainer.new()
	hint_bar.name = "ControlHintBar"
	hint_bar.position = Vector2(18, 680)
	hint_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_bar.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.035, 0.05, 0.065, 0.94), Color(0.76, 0.65, 0.40, 0.78), 1))
	_hud_layer.add_child(hint_bar)
	var hint := Label.new()
	hint.text = "W/S 帆档・A/D 操舵・G 定针巡航・右键环视・Tab 倍率・T 日夜・M 舆图/切海图・E 入港/察事・F 海讯・1-4 天气"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92, 1.0))
	hint.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.03, 1.0))
	hint.add_theme_constant_override("outline_size", 4)
	_apply_font(hint)
	hint_bar.add_child(hint)

	_map_overlay = _MapOverlay.new()
	_map_overlay.name = "OpenSeaMapOverlay"
	_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.visible = false
	_map_overlay.connect("target_port_selected", func(pid: String) -> void: set_target_port(pid))
	_map_overlay.connect("close_requested", func() -> void: toggle_map_overlay(false))
	_map_overlay.connect("classic_chart_requested", _on_classic_chart_requested)
	_hud_layer.add_child(_map_overlay)

	_refresh_hud()


func _make_panel_sb(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _apply_font(ctrl: Control) -> void:
	if _font_res != null:
		ctrl.add_theme_font_override("font", _font_res)


func _sync_monsoon_from_calendar() -> void:
	if wave_field == null:
		return
	var cal := get_node_or_null("/root/Calendar")
	var bearing := 225.0
	var strength := 0.56
	if cal != null:
		if cal.has_method("get_wind_bearing"):
			var b := float(cal.call("get_wind_bearing"))
			if b >= 0.0:
				bearing = b
			else:
				bearing = 140.0
		if cal.has_method("get_monsoon_strength"):
			strength = clampf(float(cal.call("get_monsoon_strength")) * 0.72, 0.25, 0.92)
	var rad := deg_to_rad(bearing)
	wave_field.configure(Vector2(sin(rad), -cos(rad)).normalized(), strength)
	if ocean != null:
		ocean.bind_wave_field(wave_field)


func _advance_one_sea_day() -> void:
	var fl := get_node_or_null("/root/Fleet")
	if fl != null:
		fl.set("at_sea", true)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("advance_days"):
		gm.call("advance_days", 1)
	if _weather_host_mode != "storm":
		_sync_monsoon_from_calendar()
	if fl != null and fl.has_method("supply_days"):
		var sd := int(fl.call("supply_days"))
		if sd <= 0:
			_show_notice("【水粮断绝】舟众疲惫、航速受阻，请速归近港补给！", 5.5)
		elif sd <= 2:
			_show_notice("【水粮告急】仅余约 %d 日水粮，请速往近港补给！" % sd, 4.8)
	_director_step_day()
	day_advanced.emit(1)


func _sea_name_for_ll(ll: Vector2) -> String:
	if ll.y < 23.0 and ll.x < 116.0:
		return "崖山海面"
	if ll.x >= 119.1 and ll.y >= 23.0 and ll.y <= 24.3:
		return "澎湖外海"
	if ll.y >= 27.0:
		return "明州外海"
	if ll.x >= 117.0 and ll.x <= 121.0 and ll.y >= 23.8 and ll.y <= 27.0:
		return "泉州外海"
	return "博多外海"


func _aim_toward_port(port_id: String, yaw_bias_deg: float = 0.0) -> void:
	if streamer == null or ship == null:
		return
	var p: Dictionary = streamer.call("get_port", port_id)
	if p.is_empty():
		return
	var dxz: Vector2 = p.get("dock_xz", p["world_xz"])
	var s_xz := Vector2(ship.global_position.x, ship.global_position.z)
	var d := dxz - s_xz
	if d.length_squared() > 1.0:
		ship.set("heading_rad", atan2(d.x, -d.y) + deg_to_rad(yaw_bias_deg))


func _record_trail(force: bool = false) -> void:
	if ship == null or streamer == null:
		return
	var sxz := Vector2(ship.global_position.x, ship.global_position.z)
	if not force and sxz.distance_to(_last_trail_xz) < 85.0:
		return
	_last_trail_xz = sxz
	var ll: Vector2 = streamer.get("rolling_geo").call("world_to_lonlat", sxz.x, sxz.y)
	trail_ll.append(ll)
	if trail_ll.size() > 600:
		trail_ll.pop_front()


func _dist_li_to(port_id: String) -> float:
	if streamer == null or ship == null:
		return 0.0
	var p: Dictionary = streamer.call("get_port", port_id)
	if p.is_empty():
		return 0.0
	var dxz: Vector2 = p.get("dock_xz", p["world_xz"])
	return Vector2(ship.global_position.x, ship.global_position.z).distance_to(dxz) * GEO_SCALE / LI_METERS


func _plain_note(text: String) -> String:
	var rx := RegEx.new()
	rx.compile("\\[[^\\]]*\\]")
	var plain := rx.sub(text, "", true)
	return plain.get_slice("\n", 0).strip_edges()


func _log_departure() -> void:
	var note := str(GameManager.depart_note)
	GameManager.depart_note = ""
	_departure_note_for_chart = note
	var origin := str(GameState.last_port).strip_edges()
	if origin == "":
		origin = "quanzhou"
	var anchor := "自 %s 起锚。%s。" % [GameManager.get_port_name(origin), Calendar.get_monsoon_desc()]
	if note != "":
		LogFold.push_line(self, UiTheme.plain_log(note), 0)
	LogFold.push_line(self, UiTheme.plain_log(anchor), 0)
	if note != "":
		_latest_note = _plain_note(note)
	else:
		_latest_note = _plain_note(anchor)
	_show_notice(_latest_note, 8.0)


func _show_notice(msg: String, dur: float = 4.2) -> void:
	if _notice_lbl == null or _notice_bar == null:
		return
	_notice_lbl.text = msg
	_notice_bar.visible = true
	_notice_timer = dur


func _find_best_market_tip() -> Dictionary:
	var gm := get_node_or_null("/root/GameManager")
	var eco := get_node_or_null("/root/Economy")
	var best_ratio := 1.08
	var best: Dictionary = {}
	if gm != null and eco != null and gm.get("ports_data") is Dictionary:
		var ports_arr: Variant = (gm.get("ports_data") as Dictionary).get("ports", [])
		var goods_by_id: Dictionary = {}
		if gm.get("goods_data") is Dictionary:
			for gd in (gm.get("goods_data") as Dictionary).get("goods", []):
				if gd is Dictionary and gd.has("id"):
					goods_by_id[str(gd["id"])] = gd
		if ports_arr is Array:
			for pr in ports_arr:
				if not (pr is Dictionary):
					continue
				var pid := str(pr.get("id", ""))
				if pid == "":
					continue
				var ws := str(eco.call("war_status", pid)) if eco.has_method("war_status") else "loyal"
				if ws in ["besieged", "closed"]:
					continue
				var mkt: Variant = pr.get("market", {})
				if not (mkt is Dictionary):
					continue
				for gid_v in (mkt as Dictionary).keys():
					var gid := str(gid_v)
					var ginfo: Dictionary = goods_by_id.get(gid, {})
					var base_p := float(ginfo.get("base_price", 0))
					if base_p <= 0.0 or not eco.has_method("sell_price"):
						continue
					var sp_p := float(eco.call("sell_price", pid, gid))
					var ratio := sp_p / base_p
					if ratio > best_ratio:
						best_ratio = ratio
						var gname := str(ginfo.get("name", gid))
						var pr_name := str(pr.get("name", pid))
						best = {
							"port_id": pid,
							"port_name": pr_name,
							"good_name": gname,
							"price": int(round(sp_p)),
							"text": "听闻%s的%s行情走俏（约 %d 钱）" % [pr_name, gname, int(round(sp_p))],
						}
	return best


func _hail_merchant(open_dialog: bool = false) -> void:
	if nearby_merchant.is_empty():
		return
	var cal := get_node_or_null("/root/Calendar")
	var m_desc := str(cal.call("get_monsoon_desc")) if cal != null and cal.has_method("get_monsoon_desc") else "海风平缓"
	var tp: Dictionary = streamer.call("get_port", target_port_id) if streamer != null else {}
	var p_nm := str(tp.get("name", "近港"))
	var tip := _find_best_market_tip()
	var msg := ""
	if not tip.is_empty():
		msg = "「%s」传讯：%s，%s，往%s航道清净。" % [str(nearby_merchant["name"]), str(tip["text"]), m_desc, p_nm]
		_show_notice(msg, 5.5)
	else:
		msg = "「%s」传讯：%s，往%s航道清净。" % [str(nearby_merchant["name"]), m_desc, p_nm]
		_show_notice(msg, 5.0)
	if open_dialog and _merchant_panel != null:
		_active_merchant = nearby_merchant.duplicate(true)
		_active_merchant_tip = tip
		_merchant_title.text = "海上会船・%s" % str(_active_merchant.get("name", "商舶"))
		_merchant_body.text = msg
		var has_tip := not tip.is_empty() and not str(tip.get("port_id", "")).is_empty()
		_merchant_btn_nav.disabled = not has_tip
		_merchant_btn_nav.text = ("航向%s" % str(tip.get("port_name", "高价港"))) if has_tip else "暂无高价风闻"
		var mid := str(_active_merchant.get("id", ""))
		var done_sup := bool(_resupplied_merchants.get(mid, false))
		_merchant_btn_supply.disabled = done_sup
		_merchant_btn_supply.text = "已补给水粮" if done_sup else "补水粮 120钱"
		_merchant_panel.visible = true
		if ship != null:
			ship.set("manual_control", false)
			ship.set("speed", 0.0)


func buy_merchant_supplies() -> bool:
	var mid := str(_active_merchant.get("id", ""))
	if mid.is_empty() or bool(_resupplied_merchants.get(mid, false)):
		return false
	var gs := get_node_or_null("/root/GameState")
	var fl := get_node_or_null("/root/Fleet")
	if gs == null or fl == null:
		return false
	var cost := 120
	if int(gs.get("money")) < cost:
		_show_notice("囊中不足 120 钱，不便向商船买水粮。", 3.2)
		return false
	if gs.has_method("spend_money"):
		if not bool(gs.call("spend_money", cost)):
			return false
	else:
		gs.set("money", int(gs.get("money")) - cost)
	fl.set("water", int(fl.get("water")) + 80)
	fl.set("food", int(fl.get("food")) + 80)
	_resupplied_merchants[mid] = true
	if _merchant_btn_supply != null:
		_merchant_btn_supply.disabled = true
		_merchant_btn_supply.text = "已补给水粮"
	_show_notice("自「%s」购得淡水干粮各 80 份（费 120 钱）。" % str(_active_merchant.get("name", "商舶")), 4.0)
	_refresh_hud()
	return true


func close_merchant_dialog() -> void:
	if _merchant_panel != null:
		_merchant_panel.visible = false
	_active_merchant = {}
	if ship != null:
		ship.set("manual_control", (not bool(_map_overlay.visible)) and active_encounter.is_empty() and (not _in_battle))
	_refresh_hud()


func set_autopilot(on: bool) -> void:
	autopilot_enabled = on
	if on and ship != null and int(ship.get("sail_gear")) == 0:
		ship.call("set_gear", 1)
	_show_notice("针路定舵：%s" % ("已开启（手按 A/D 或 G 可接管）" if on else "已关闭"), 2.4)
	_refresh_hud()


func compute_autopilot_steer() -> float:
	if streamer == null or ship == null:
		return 0.0
	var tp: Dictionary = streamer.call("get_port", target_port_id)
	if tp.is_empty():
		return 0.0
	var dxz: Vector2 = tp.get("dock_xz", tp.get("world_xz", Vector2.ZERO))
	var pxz := Vector2(ship.global_position.x, ship.global_position.z)
	var to_t := dxz - pxz
	if to_t.length_squared() < 1.0:
		return 0.0
	var cur_h := float(ship.get("heading_rad"))
	var want_h := atan2(to_t.x, -to_t.y)
	var rg = streamer.get("rolling_geo")
	if rg != null and bool(rg.is_baked):
		var fwd := Vector2(sin(cur_h), -cos(cur_h)).normalized()
		var p_mid: Dictionary = rg.call("sample_terrain", pxz.x + fwd.x * 240.0, pxz.y + fwd.y * 240.0)
		if float(p_mid["sdf_m"]) > -110.0:
			var ang_l := cur_h - deg_to_rad(32.0)
			var ang_r := cur_h + deg_to_rad(32.0)
			var p_l: Dictionary = rg.call("sample_terrain", pxz.x + sin(ang_l) * 240.0, pxz.y - cos(ang_l) * 240.0)
			var p_r: Dictionary = rg.call("sample_terrain", pxz.x + sin(ang_r) * 240.0, pxz.y - cos(ang_r) * 240.0)
			return -1.0 if float(p_l["sdf_m"]) < float(p_r["sdf_m"]) else 1.0
	var diff := angle_difference(cur_h, want_h)
	return clampf(diff * 2.1, -1.0, 1.0)


func _wind_relation_tag(m_code: String) -> String:
	if m_code == "calm" or wave_field == null or ship == null:
		return "平风"
	var fwd_xz: Vector2 = ship.call("get_forward_xz")
	var dot_w := fwd_xz.dot(wave_field.wind_dir)
	if dot_w >= 0.45:
		return "顺风"
	if dot_w <= -0.45:
		return "顶风"
	return "横风"


func _refresh_hud() -> void:
	if _hud_info == null or ship == null or streamer == null:
		return
	var rg = streamer.get("rolling_geo")
	var bs: Dictionary = ship.call("get_buoyancy_state")
	_sync_widgets(bs)
	var ll: Vector2 = rg.call("world_to_lonlat", ship.global_position.x, ship.global_position.z)
	var tp: Dictionary = streamer.call("get_port", target_port_id)
	var t_name := str(tp.get("name", "未选"))
	var t_li := _dist_li_to(target_port_id)
	var st: Dictionary = streamer.call("get_stats")
	var cc: Vector2i = st["current_chunk"]
	var warn := " 【浅滩】" if bool(bs["grounded_warning"]) else ""

	var cal := get_node_or_null("/root/Calendar")
	var date_s := str(cal.call("get_date_string")) if cal != null and cal.has_method("get_date_string") else "景定元年 三月初一"
	var monsoon_s := str(cal.call("get_monsoon_desc")) if cal != null and cal.has_method("get_monsoon_desc") else "东北季风"
	var fl := get_node_or_null("/root/Fleet")
	var sup_days := int(fl.call("supply_days")) if fl != null and fl.has_method("supply_days") else 30
	if sup_days > 900:
		sup_days = 99
	var pd: Dictionary = sky.call("get_preset_data") if sky != null else {}
	var phase_s := str(pd.get("label", "午时晴日"))

	if _hud_env != null:
		_hud_env.text = "%s  %02d:%02d（%s）  |  %s  |  水粮约 %d 日" % [
			date_s, int(floor(day_hour)), int(floor(fmod(day_hour, 1.0) * 60.0)), phase_s, monsoon_s, sup_days,
		]
	_hud_info.text = "东经 %.2f° 北纬 %.2f° | 航向 %03d° 帆 %d/2 速 %.1f | %dx | 目标：%s（%.0f 里）%s | 块（%d,%d）%s" % [
		ll.x, ll.y,
		int(round(float(bs["heading_deg"]))) % 360,
		int(bs["sail_gear"]),
		float(bs["speed"]),
		int(round(time_scale)),
		t_name, t_li,
		" | 定针：开" if autopilot_enabled else "",
		cc.x, cc.y, warn,
	]

	var m_code := "calm"
	var w_bearing := -1.0
	var w_strength := 0.3
	if cal != null:
		if cal.has_method("get_monsoon"):
			var mv := int(cal.call("get_monsoon"))
			m_code = "ne" if mv == 0 else ("sw" if mv == 1 else "calm")
		if cal.has_method("get_wind_bearing"):
			w_bearing = float(cal.call("get_wind_bearing"))
		if cal.has_method("get_monsoon_strength"):
			w_strength = clampf(float(cal.call("get_monsoon_strength")), 0.0, 1.0)
	var wind_txt := _wind_relation_tag(m_code)

	if _compass != null:
		var heading_deg := fposmod(float(bs["heading_deg"]), 360.0)
		_compass.call("set_monsoon", m_code, w_bearing, w_strength)
		_compass.call("set_course", heading_deg, true)
		if _compass_nav_lbl != null:
			var steer_txt := "目标 %s" % t_name
			if not tp.is_empty():
				var dxz: Vector2 = tp.get("dock_xz", tp.get("world_xz", Vector2.ZERO))
				var delta_xz := dxz - Vector2(ship.global_position.x, ship.global_position.z)
				if delta_xz.length_squared() > 1.0:
					var target_brg := fposmod(rad_to_deg(atan2(delta_xz.x, -delta_xz.y)), 360.0)
					var rel_deg := rad_to_deg(angle_difference(deg_to_rad(heading_deg), deg_to_rad(target_brg)))
					if absf(rel_deg) <= 8.0:
						steer_txt = "直指 %s" % t_name
					elif rel_deg < 0.0:
						steer_txt = "%s・左舵 %d°" % [t_name, int(round(absf(rel_deg)))]
					else:
						steer_txt = "%s・右舵 %d°" % [t_name, int(round(rel_deg))]
			_compass_nav_lbl.text = "%s・%s" % [wind_txt, steer_txt]

	var merch_open := (_merchant_panel != null and _merchant_panel.visible)
	if _enc_panel != null:
		var map_open := bool(_map_overlay.visible) if _map_overlay != null else false
		var ev_active := _director_active() and (not _in_battle) and (not map_open)
		var has_enc := (not active_encounter.is_empty()) and (not _in_battle) and (not map_open) and (not _director_active())
		_enc_panel.visible = ev_active or has_enc
		if ev_active:
			var ev: Dictionary = event_director.get_active_event()
			var kind := int(ev.get("kind", event_director.get_active_kind()))
			var etitle := str(ev.get("title", ""))
			if etitle == "":
				etitle = str(_EventDirector.KIND_NAMES.get(kind, "海途事端"))
			var body := str(ev.get("text", ""))
			if body == "":
				body = str(ev.get("appear_text", ""))
			if body == "":
				body = str((_EventDirector.COPY.get(kind, {}) as Dictionary).get("appear", ""))
			_enc_title.text = "海途事端・%s" % etitle
			_enc_body.text = body
			if _enc_combat_row != null:
				_enc_combat_row.visible = false
			if _event_btn_row != null:
				_sync_event_buttons(kind)
				var opts := _event_options(kind)
				_event_btn_row.visible = not opts.is_empty()
			_enc_panel.offset_bottom = 232.0 if (_event_btn_row != null and _event_btn_row.visible) else 174.0
		elif has_enc:
			var wind_note := "风位有利，抢风避让可稳妥脱身。" if (wind_txt == "顺风" or float(bs["speed"]) >= 5.0) else ("风位不利，强行避让将耗损些许水粮与士气。" if wind_txt == "顶风" else "风向斜吹，避让须看准舵机。")
			_enc_title.text = "海上遇敌・%s" % str(active_encounter.get("name", "不明船影"))
			_enc_body.text = "%s海域迎面撞见%s（%d 艘）。%s" % [
				_sea_name_for_ll(ll), str(active_encounter.get("name", "敌船")), int(active_encounter.get("count", 1)), wind_note,
			]
			if _enc_combat_row != null:
				_enc_combat_row.visible = true
			if _event_btn_row != null:
				_event_btn_row.visible = false
			_enc_panel.offset_bottom = 174.0

	if _dock_bar != null:
		var near_p := bool(nearby_port.get("ok", false))
		var near_m := (not near_p) and (not nearby_merchant.is_empty())
		_dock_bar.visible = (near_p or near_m) and active_encounter.is_empty() and (not merch_open) and (not _in_battle) and (not bool(_map_overlay.visible))
		if near_p and _dock_label != null:
			_dock_label.text = "已近「%s」泊位（%.0fm）" % [str(nearby_port["name"]), float(nearby_port["dist_m"])]
		elif near_m and _dock_label != null:
			_dock_label.text = "近旁「%s」（按 F 会船传讯）" % str(nearby_merchant["name"])

	if _map_overlay != null and _map_overlay.visible:
		var ports_info: Array = streamer.call("get_ports_info")
		_map_overlay.call("set_state", ports_info, trail_ll, ll, float(ship.get("heading_rad")), target_port_id)
		var eco_n := get_node_or_null("/root/Economy")
		var port_wars: Dictionary = {}
		if eco_n != null and eco_n.has_method("war_status"):
			for p_it in ports_info:
				var pid_w := str(p_it.get("id", ""))
				if not pid_w.is_empty():
					port_wars[pid_w] = str(eco_n.call("war_status", pid_w))
		_map_overlay.call("set_env_info", m_code, w_bearing, port_wars)
		if traffic != null:
			_map_overlay.call("set_contacts", traffic.call("get_contacts", Vector2(ship.global_position.x, ship.global_position.z)))


func _draw_port_beacons() -> void:
	if _beacon_overlay == null or rig_cam == null or streamer == null or _in_battle or (_map_overlay != null and _map_overlay.visible):
		return
	var cam: Camera3D = rig_cam.get("cam") as Camera3D
	if cam == null:
		return
	var s_xz := Vector2(ship.global_position.x, ship.global_position.z)
	var items: Array = []
	for p in streamer.call("get_ports_info"):
		var pid := str(p["id"])
		var is_target := (pid == target_port_id)
		var bp: Vector3 = p.get("beacon_pos", Vector3.ZERO)
		var d_m := s_xz.distance_to(Vector2(bp.x, bp.z))
		if not is_target and d_m > 9000.0:
			continue
		var mark_w := Vector3(bp.x, maxf(bp.y, 12.0) + 34.0, bp.z)
		if cam.is_position_behind(mark_w):
			continue
		var pt := cam.unproject_position(mark_w)
		pt.x = clampf(pt.x, 76.0, _beacon_overlay.size.x - 76.0)
		pt.y = clampf(pt.y, 108.0, _beacon_overlay.size.y - 122.0)
		var li := d_m * GEO_SCALE / LI_METERS
		items.append({
			"priority": 0 if is_target else 1,
			"d_m": d_m, "pt": pt,
			"txt": "%s%s  %.0f里" % ["◈ " if is_target else "", str(p["name"]), li],
			"col": Color(1.0, 0.88, 0.48) if is_target else Color(0.92, 0.90, 0.84, 0.86),
		})
	if traffic != null:
		for c in traffic.call("get_contacts", s_xz):
			var d_m := float(c["dist_m"])
			if d_m > 1200.0:
				continue
			var pos3: Vector3 = c["pos_3d"]
			var mark_w := pos3 + Vector3(0.0, 8.8, 0.0)
			if cam.is_position_behind(mark_w):
				continue
			var pt := cam.unproject_position(mark_w)
			if pt.x < 40.0 or pt.x > _beacon_overlay.size.x - 40.0 or pt.y < 100.0 or pt.y > _beacon_overlay.size.y - 110.0:
				continue
			var hostile := bool(c["hostile"])
			items.append({
				"priority": 2,
				"d_m": d_m, "pt": pt,
				"txt": "%s  %.0f里" % [str(c["name"]), maxf(1.0, d_m * GEO_SCALE / LI_METERS)],
				"col": Color(0.96, 0.46, 0.36) if hostile else Color(0.68, 0.90, 0.78),
			})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["priority"]) != int(b["priority"]):
			return int(a["priority"]) < int(b["priority"])
		return float(a["d_m"]) < float(b["d_m"])
	)
	var placed: Array[Rect2] = []
	var drawn := 0
	for it in items:
		if drawn >= 7 and int(it["priority"]) > 0:
			continue
		if _font_res == null:
			continue
		var txt := str(it["txt"])
		var pt: Vector2 = it["pt"]
		var tsz := _font_res.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
		var rect := Rect2(pt.x - tsz.x * 0.5 - 4.0, pt.y - 14.0, tsz.x + 8.0, 18.0)
		var guard := 0
		while guard < 8:
			var hit := false
			for pr in placed:
				if rect.intersects(pr):
					rect.position.y += 20.0
					hit = true
					break
			if not hit:
				break
			guard += 1
		placed.append(rect)
		var dp := Vector2(rect.position.x + 4.0, rect.position.y + 14.0)
		_beacon_overlay.draw_string_outline(_font_res, dp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.03, 0.04, 0.05, 0.90))
		_beacon_overlay.draw_string(_font_res, dp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, it["col"])
		drawn += 1


func _unhandled_input(event: InputEvent) -> void:
	if _in_battle or _after_action_pending:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if not active_encounter.is_empty():
			if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				engage_encounter()
				return
			elif key == KEY_ESCAPE:
				evade_encounter()
				return
		if event.keycode == KEY_ESCAPE:
			if _merchant_panel != null and _merchant_panel.visible:
				close_merchant_dialog()
				return
			elif _map_overlay != null and _map_overlay.visible:
				toggle_map_overlay(false)
				return
		if _director_active():
			if key in [KEY_W, KEY_S, KEY_A, KEY_D]:
				event_director.handle_key(key, _director_state(), {})
				_refresh_hud()
				return
			if key == KEY_E:
				_context_interact()
				return
			if key == KEY_F:
				_hail_context()
				return
			if key == KEY_TAB:
				return
			if key in [KEY_1, KEY_2, KEY_3, KEY_4]:
				return
		match key:
			KEY_W, KEY_S:
				if ship != null and bool(ship.get("manual_control")):
					if ship.has_method("_unhandled_input"):
						ship.call("_unhandled_input", event)
					_refresh_hud()
			KEY_A, KEY_D:
				if ship != null and not bool(ship.get("manual_control")):
					pass
			KEY_M:
				toggle_map_overlay(not bool(_map_overlay.visible))
			KEY_G:
				set_autopilot(not autopilot_enabled)
			KEY_TAB:
				if not (event_director != null and event_director.get_time_scale_locked()):
					time_scale_idx = (time_scale_idx + 1) % TIME_SCALES.size()
					set_time_scale(float(TIME_SCALES[time_scale_idx]))
			KEY_T:
				auto_day_cycle = not auto_day_cycle
				_show_notice("日夜流转：%s" % ("开启" if auto_day_cycle else "锁定当前天色"), 2.4)
			KEY_E:
				_context_interact()
			KEY_F:
				_hail_context()
			KEY_1:
				auto_day_cycle = false
				set_weather_preset("morning")
			KEY_2:
				auto_day_cycle = false
				set_weather_preset("clear")
			KEY_3:
				auto_day_cycle = false
				set_weather_preset("dusk")
			KEY_4:
				auto_day_cycle = false
				set_weather_preset("yashan_fog")


func _context_interact() -> void:
	if _director_active():
		if bool(nearby_port.get("ok", false)):
			_sync_director_ctx()
			var rd: Dictionary = event_director.handle_key(KEY_E, _director_state(), {})
			if not bool(rd.get("handled", false)):
				trigger_dock(true)
			_refresh_hud()
			return
		if ship != null:
			ship.call("set_gear", 0)
			ship.set("speed", 0.0)
		_sync_director_ctx()
		var r: Dictionary = event_director.handle_key(KEY_E, _director_state(), {})
		if not bool(r.get("handled", false)):
			_show_notice("此刻并无近旁事端可应，专心掌舵。", 2.6)
		_refresh_hud()
		return
	if bool(nearby_port.get("ok", false)):
		trigger_dock(true)
		return
	if event_director != null:
		_sync_director_ctx()
		var r2: Dictionary = event_director.handle_key(KEY_E, _director_state(), {})
		if bool(r2.get("handled", false)):
			_refresh_hud()


func _hail_context() -> void:
	if event_director != null:
		_sync_director_ctx()
		var r: Dictionary = event_director.handle_key(KEY_F, _director_state(), {})
		if bool(r.get("handled", false)):
			_refresh_hud()
			return
	if not nearby_merchant.is_empty():
		_hail_merchant(true)


func _on_classic_chart_requested() -> void:
	_ensure_combat_preloads()
	if _departure_note_for_chart != "" and str(GameManager.depart_note) == "":
		GameManager.depart_note = _departure_note_for_chart
	_departure_note_for_chart = ""
	var chart_scene := get_preloaded_resource("res://scenes/SeaChart.tscn") as PackedScene
	if chart_scene != null:
		get_tree().change_scene_to_packed(chart_scene)
	else:
		get_tree().change_scene_to_file("res://scenes/SeaChart.tscn")


func set_day_hour(h: float) -> Dictionary:
	day_hour = fposmod(h, 24.0)
	auto_day_cycle = false
	var d: Dictionary = sky.call("apply_time_of_day", day_hour) if sky != null else {}
	if ocean != null and sky != null:
		ocean.call("sync_sky", sky)
	_refresh_hud()
	return d


func step_day_advance(hours: float) -> int:
	var total := day_hour + maxf(hours, 0.0)
	var days := int(floor(total / 24.0))
	day_hour = fposmod(total, 24.0)
	if sky != null:
		if _weather_host_mode != "fog":
			sky.call("apply_time_of_day", day_hour)
	if ocean != null and sky != null:
		ocean.call("sync_sky", sky)
	for _i in range(days):
		_advance_one_sea_day()
	_refresh_hud()
	return days


func set_time_scale(mult: float) -> void:
	if event_director != null and event_director.get_time_scale_locked() and mult > 1.0:
		time_scale = 1.0
		_refresh_hud()
		return
	time_scale = clampf(mult, 1.0, 12.0)
	_refresh_hud()


func set_target_port(port_id: String) -> void:
	if streamer == null:
		return
	var p: Dictionary = streamer.call("get_port", port_id)
	if p.is_empty():
		return
	target_port_id = port_id
	_refresh_hud()


func toggle_map_overlay(open: bool) -> void:
	if _map_overlay == null:
		return
	_map_overlay.visible = open
	if ship != null:
		ship.set("manual_control", not open and active_encounter.is_empty() and not _in_battle)
	_refresh_hud()


func set_weather_preset(preset_id: String) -> Dictionary:
	if sky == null:
		return {}
	var p: Dictionary = sky.call("apply_preset", preset_id)
	if ocean != null:
		ocean.call("sync_sky", sky)
	_refresh_hud()
	return p


func set_camera_orbit(yaw_deg: float, pitch_deg: float, dist: float, snap: bool = true) -> void:
	if rig_cam != null:
		rig_cam.call("set_orbit", yaw_deg, pitch_deg, dist, snap)


func teleport_near_port(port_id: String, offset_xz: Vector2 = Vector2.ZERO) -> bool:
	if streamer == null or ship == null:
		return false
	var p: Dictionary = streamer.call("get_port", port_id)
	if p.is_empty():
		return false
	var base_xz: Vector2 = p.get("dock_xz", p["world_xz"])
	streamer.call("update_stream", base_xz)
	p = streamer.call("get_port", port_id)
	base_xz = p.get("dock_xz", p["world_xz"])
	var dest: Vector2 = base_xz + offset_xz
	if offset_xz.length_squared() > 1.0:
		dest = streamer.get("rolling_geo").call("find_open_water_near", dest.x, dest.y, -110.0, 900.0)
	ship.global_position = Vector3(dest.x, 0.0, dest.y)
	ship.set("speed", 0.0)
	ship.call("set_gear", 0)
	streamer.call("update_stream", dest)
	nearby_port = streamer.call("get_nearby_dock_port", dest, target_port_id)
	_record_trail(true)
	if rig_cam != null:
		rig_cam.call("update_pose", 0.0, true)
	_refresh_hud()
	return true


func trigger_dock(allow_scene_change: bool = true) -> String:
	if not bool(nearby_port.get("ok", false)):
		return ""
	var pid := str(nearby_port["id"])
	port_docked.emit(pid)
	if allow_scene_change:
		var gs := get_node_or_null("/root/GameState")
		if gs != null:
			gs.set("last_port", pid)
			if gs.has_method("set_flag"):
				gs.call("set_flag", "return_to_port")
		var fl := get_node_or_null("/root/Fleet")
		if fl != null:
			fl.set("at_sea", false)
		get_tree().change_scene_to_file("res://scenes/Main.tscn")
	return pid


func trigger_test_encounter_near_player(contact_id: String = "pirate_01") -> Dictionary:
	if traffic == null or ship == null:
		return {}
	var fwd: Vector2 = ship.call("get_forward_xz")
	var pxz := Vector2(ship.global_position.x, ship.global_position.z)
	var foe_xz := pxz + fwd * 48.0
	var foe_h := atan2(-fwd.x, fwd.y)
	traffic.call("place_contact_near", contact_id, foe_xz, foe_h)
	var hit: Dictionary = traffic.call("get_nearest_hostile", pxz, 160.0)
	if not hit.is_empty():
		active_encounter = hit
		ship.set("manual_control", false)
		ship.set("speed", 0.0)
		encounter_triggered.emit(hit)
		_refresh_hud()
	return hit


func evade_encounter() -> void:
	if active_encounter.is_empty():
		return
	var cid := str(active_encounter.get("id", ""))
	var cal := get_node_or_null("/root/Calendar")
	var m_code := "calm"
	if cal != null and cal.has_method("get_monsoon"):
		var mv := int(cal.call("get_monsoon"))
		m_code = "ne" if mv == 0 else ("sw" if mv == 1 else "calm")
	var wtag := _wind_relation_tag(m_code)
	var spd := float(ship.get("speed")) if ship != null else 0.0
	var flee_ok := not (wtag == "顶风" and spd < 4.5)
	var sea_here := _current_sea_here()
	var fac := str(active_encounter.get("faction", "pirate"))
	var ev_name := "yuan_patrol" if fac == "patrol" else ("blockade" if fac == "blockade" else "pirate")
	var src := {"scene": "open_sea_3d", "event": ev_name, "contact_id": cid, "port": sea_here}
	var res: Dictionary = _Bridge.resolve_flee({"flee_ok": flee_ok}, {"source": src, "sea_here": sea_here})
	_battle_result = res
	if cid != "":
		_push_contact_away(cid, 350.0)
		if traffic != null:
			traffic.call("set_contact_cooldown", cid, 45.0)
	_summarize_battle_result(res, "flee")
	active_encounter = {}
	if ship != null:
		ship.set("manual_control", not bool(_map_overlay.visible))
	_refresh_hud()
	encounter_resolved.emit("flee", cid)


func _begin_seamless_battle(contact: Dictionary, source_override: Dictionary = {}) -> bool:
	if _in_battle or contact.is_empty():
		return false
	_ensure_combat_preloads()
	var gm := get_node_or_null("/root/GameManager")
	var fl := get_node_or_null("/root/Fleet")
	if gm == null:
		return false
	if fl != null and fl.get("ships") is Array and (fl.get("ships") as Array).is_empty():
		fl.set("ships", [{"type": "fu_ship_medium", "name": "福船", "crew": 80,
			"sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 240, "max_durability": 240}])
		fl.set("water", 600)
		fl.set("food", 600)
		fl.set("morale", 72)

	var ll: Vector2 = streamer.get("rolling_geo").call("world_to_lonlat", ship.global_position.x, ship.global_position.z)
	var sea_name := _sea_name_for_ll(ll)
	var sea_here := _current_sea_here()
	_battle_serial += 1

	var cal := get_node_or_null("/root/Calendar")
	var wb := float(cal.call("get_wind_bearing")) if cal != null and cal.has_method("get_wind_bearing") else 225.0
	if wb < 0.0:
		wb = 140.0
	var pending: Dictionary = _Bridge.build_pending_battle(contact, sea_here, sea_name, wb, _battle_serial)
	pending["wind_strength"] = 74.0
	var src: Dictionary = (pending.get("source", {}) as Dictionary).duplicate(true)
	if not source_override.is_empty():
		for k in source_override.keys():
			src[k] = source_override[k]
	if not src.has("contact_id") or str(src.get("contact_id", "")) == "":
		src["contact_id"] = str(contact.get("id", contact.get("contact_id", "")))
	if not src.has("port"):
		src["port"] = sea_here
	pending["source"] = src
	gm.set("pending_battle", pending)
	_battle_source = src.duplicate(true)
	_battle_sea_here = sea_here
	active_encounter = contact

	_saved_3d_switch = _Switches.on("combat_3d_stage")
	_Switches.set_on("combat_3d_stage", true)
	_in_battle = true
	_after_action_pending = false
	_set_world_visible(false)

	var wm_scene := get_preloaded_resource("res://scenes/WorldMap.tscn") as PackedScene
	if wm_scene == null:
		_restore_after_battle("flee", {})
		return false
	var wm := wm_scene.instantiate()
	wm.name = "SeamlessBattleWorldMap"
	_battle_node = wm
	add_child(wm)
	if wm.has_signal("battle_finished"):
		wm.connect("battle_finished", _on_encounter_battle_finished)
	return true


func engage_encounter() -> bool:
	if _in_battle or active_encounter.is_empty():
		return false
	return _begin_seamless_battle(active_encounter.duplicate(true))


func _on_encounter_battle_finished(outcome: String, _data: Dictionary) -> void:
	_restore_after_battle(outcome, _data)


func _push_contact_away(cid: String, dist: float) -> void:
	if traffic == null or ship == null or cid == "":
		return
	var sxz := Vector2(ship.global_position.x, ship.global_position.z)
	var dir := Vector2(1.0, 0.0)
	var rows: Array = traffic.call("get_contacts", sxz)
	for row in rows:
		if row is Dictionary and str((row as Dictionary).get("id", "")) == cid:
			var exz = (row as Dictionary).get("pos_xz", null)
			if exz is Vector2:
				var delta: Vector2 = (exz as Vector2) - sxz
				if delta.length_squared() > 0.01:
					dir = delta.normalized()
			break
	var ex_h := atan2(-dir.x, dir.y)
	traffic.call("place_contact_near", cid, sxz + dir * dist, ex_h)
	traffic.call("set_contact_cooldown", cid, 45.0)


func _summarize_battle_result(result: Dictionary, outcome: String) -> void:
	var txt := ""
	var lines = result.get("summary_lines", [])
	if lines is Array and not (lines as Array).is_empty():
		txt = str((lines as Array)[0])
	if txt == "":
		txt = str(result.get("note", ""))
	if txt == "":
		if outcome == "win":
			txt = "海战得胜，原地续航。"
		elif outcome == "lose":
			txt = "船队受创，暂泊整修。"
		else:
			txt = "脱战收帆，已甩开敌艘。"
	result["notice"] = txt
	_show_notice(txt, 5.5)


func _refresh_flagship_visual() -> void:
	if ship == null:
		return
	var fl := get_node_or_null("/root/Fleet")
	if fl != null and fl.has_method("flagship"):
		var fs = fl.call("flagship")
		if fs is Dictionary:
			ship.call("set_ship_type_scale", str((fs as Dictionary).get("type", "fu_ship_medium")))


func _finish_battle_cleanup(outcome: String, cid: String) -> void:
	active_encounter = {}
	_battle_result_cleanup()
	_in_battle = false
	_after_action_pending = false
	_set_world_visible(true)
	if rig_cam != null and rig_cam.get("cam") is Camera3D:
		(rig_cam.get("cam") as Camera3D).make_current()
	if ship != null:
		ship.set("manual_control", not bool(_map_overlay.visible))
	_refresh_hud()
	encounter_resolved.emit(outcome, cid)


func _battle_result_cleanup() -> void:
	_battle_source = {}
	_battle_sea_here = ""


func _on_after_action_card_chosen(chosen: Dictionary) -> void:
	if not _after_action_pending:
		return
	var res := _after_action_result
	var choices := _after_action_choices
	var after: Dictionary = {}
	if not choices.is_empty():
		var chosen_map: Dictionary = chosen if chosen is Dictionary else {}
		after = _Bridge.apply_after_action(chosen_map, choices, _after_action_data, {
			"source": _after_action_source,
			"sea_here": _after_action_sea_here,
		})
		res["after_action"] = after
		var lines = res.get("summary_lines", [])
		if lines is Array and str(after.get("note", "")) != "":
			(lines as Array).append(str(after.get("note", "")))
	_after_action_result = res
	_battle_result = res
	_summarize_battle_result(res, "win")
	var oc := _after_action_outcome
	var cid := _after_action_cid
	_after_action_result = {}
	_after_action_choices = []
	_after_action_data = {}
	_after_action_source = {}
	_after_action_sea_here = ""
	_finish_battle_cleanup(oc, cid)


func _restore_after_battle(outcome: String, data: Dictionary) -> void:
	var cid := str(active_encounter.get("id", ""))
	var src := _battle_source.duplicate(true)
	var sea_here := _battle_sea_here if _battle_sea_here != "" else _current_sea_here()
	_Switches.set_on("combat_3d_stage", _saved_3d_switch)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		var pb = gm.get("pending_battle")
		if pb is Dictionary and src.is_empty():
			var raw_src = (pb as Dictionary).get("source", {})
			if raw_src is Dictionary:
				src = (raw_src as Dictionary).duplicate(true)
		gm.set("pending_battle", {})
	if _battle_node != null and is_instance_valid(_battle_node):
		remove_child(_battle_node)
		_battle_node.queue_free()
	_battle_node = null

	if outcome == "win":
		var res: Dictionary = _Bridge.resolve_victory(data, {
			"source": src,
			"sea_here": sea_here,
			"defer_choices": true,
		})
		_battle_result = res
		if traffic != null and cid != "":
			traffic.call("remove_contact", cid)
		var choices = res.get("choices", [])
		if choices is Array and not (choices as Array).is_empty():
			var card = _Letterbox.attach_after_action(self, choices, _on_after_action_card_chosen)
			if card != null:
				_after_action_pending = true
				_after_action_result = res
				_after_action_choices = (choices as Array).duplicate(true)
				_after_action_data = data.duplicate(true)
				_after_action_source = src.duplicate(true)
				_after_action_sea_here = sea_here
				_after_action_outcome = outcome
				_after_action_cid = cid
				active_encounter = {}
				_in_battle = false
				_set_world_visible(true)
				if rig_cam != null and rig_cam.get("cam") is Camera3D:
					(rig_cam.get("cam") as Camera3D).make_current()
				if ship != null:
					ship.set("manual_control", false)
				_refresh_hud()
				return
			var chosen_map: Dictionary = _Bridge._default_choice_map(choices)
			res["after_action"] = _Bridge.apply_after_action(chosen_map, choices, data, {
				"source": src,
				"sea_here": sea_here,
			})
			_battle_result = res
		_summarize_battle_result(res, "win")
		_battle_result = res
		_finish_battle_cleanup(outcome, cid)
		_battle_result_cleanup()
		return
	if outcome == "lose":
		var res_l: Dictionary = _Bridge.resolve_defeat(data, {"source": src, "sea_here": sea_here})
		_battle_result = res_l
		if bool(res_l.get("flagship_replaced", false)):
			_refresh_flagship_visual()
		if bool(res_l.get("need_teleport", false)):
			var pid := str(res_l.get("nearest_port", res_l.get("port", "")))
			if pid == "" or streamer == null or streamer.call("get_port", pid).is_empty():
				pid = "quanzhou"
			teleport_near_port(pid, Vector2(80.0, 80.0))
		_summarize_battle_result(res_l, "lose")
		_battle_result = res_l
		_finish_battle_cleanup(outcome, cid)
		_battle_result_cleanup()
		return

	var res_f: Dictionary = _Bridge.resolve_flee(data, {"source": src, "sea_here": sea_here})
	_battle_result = res_f
	if cid != "":
		_push_contact_away(cid, float(res_f.get("push_away", 350.0)))
		if traffic != null:
			traffic.call("set_contact_cooldown", cid, float(res_f.get("cooldown", 45.0)))
	_summarize_battle_result(res_f, "flee")
	_battle_result = res_f
	_finish_battle_cleanup(outcome, cid)
	_battle_result_cleanup()


func _set_world_visible(vis: bool) -> void:
	for n in [sky, ocean, streamer, traffic, ship]:
		if n != null and is_instance_valid(n):
			n.visible = vis
	if _hud_layer != null:
		_hud_layer.visible = vis


func get_active_battle() -> Node:
	return _battle_node


func step_cruise_sim(dt: float, steps: int) -> void:
	if ship == null or streamer == null:
		return
	var sub_n := maxi(1, int(ceil(time_scale)))
	var sub_dt := dt * time_scale / float(sub_n)
	for _s in range(steps):
		_ocean_t += dt
		for _sub in range(sub_n):
			var ap_steer := compute_autopilot_steer() if autopilot_enabled else 0.0
			ship.call("step_physics", sub_dt, ap_steer, _ocean_t)
		var sxz := Vector2(ship.global_position.x, ship.global_position.z)
		streamer.call("update_stream", sxz)
		ship.set("_geo", streamer.get("rolling_geo"))
		_record_trail(false)
		nearby_port = streamer.call("get_nearby_dock_port", sxz, target_port_id)
		if autopilot_enabled and bool(nearby_port.get("ok", false)) and str(nearby_port.get("id", "")) == target_port_id:
			ship.call("set_gear", 0)
			autopilot_enabled = false
		if traffic != null:
			traffic.call("step_traffic", dt, _ocean_t, sxz, time_scale)


func _process(delta: float) -> void:
	if not _initialized or _in_battle:
		return
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0 and _notice_bar != null:
			_notice_bar.visible = false
	_tick_combat_preload()
	if _after_action_pending:
		return

	_ocean_t = float(ocean.call("get_ocean_time")) if ocean != null else (_ocean_t + delta)

	if event_director != null:
		_sync_director_ctx()
		event_director.tick(delta, _director_state())
	if ship != null:
		_sync_widgets(ship.call("get_buoyancy_state"))

	if auto_day_cycle and not bool(_map_overlay.visible) and active_encounter.is_empty() and _pending_event_battle.is_empty():
		var dh := (delta * time_scale / DAY_SECONDS_AT_1X) * 24.0
		step_day_advance(dh)

	if ship != null:
		ship.call("set_ocean_time", _ocean_t)
		var manual_steer := 0.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			manual_steer += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			manual_steer -= 1.0
		if autopilot_enabled and absf(manual_steer) > 0.01 and bool(ship.get("manual_control")):
			autopilot_enabled = false
			_show_notice("已切回手动操舵", 2.0)
		var use_ap := autopilot_enabled and bool(ship.get("manual_control"))
		if use_ap:
			var tp_ap: Dictionary = streamer.call("get_port", target_port_id) if streamer != null else {}
			var near_tgt := bool(nearby_port.get("ok", false)) and str(nearby_port.get("id", "")) == target_port_id
			var dist_tgt: float = Vector2(ship.global_position.x, ship.global_position.z).distance_to(tp_ap.get("dock_xz", Vector2(1e9, 1e9))) if not tp_ap.is_empty() else 1e9
			if near_tgt or dist_tgt < 240.0:
				ship.call("set_gear", 0)
				autopilot_enabled = false
				_show_notice("已抵目标港外泊位，按 E 入港", 4.0)
			else:
				if int(ship.get("sail_gear")) == 0:
					ship.call("set_gear", 1)
				var ap_s := compute_autopilot_steer()
				var step_cnt := maxi(1, int(round(time_scale)))
				for _i in range(step_cnt):
					ship.call("step_physics", delta, ap_s, _ocean_t)
		elif time_scale > 1.0 and bool(ship.get("manual_control")):
			var extra_n := int(round(time_scale - 1.0))
			for _i in range(extra_n):
				ship.call("step_physics", delta, manual_steer, _ocean_t)
		var sxz := Vector2(ship.global_position.x, ship.global_position.z)
		if streamer != null:
			streamer.call("update_stream", sxz)
			ship.set("_geo", streamer.get("rolling_geo"))
			nearby_port = streamer.call("get_nearby_dock_port", sxz, target_port_id)
		if traffic != null and not bool(_map_overlay.visible):
			if active_encounter.is_empty():
				traffic.call("step_traffic", delta, _ocean_t, sxz, time_scale)
			nearby_merchant = traffic.call("get_nearest_merchant", sxz, 175.0)
			if active_encounter.is_empty() and not _director_active() and _pending_event_battle.is_empty():
				var foe: Dictionary = traffic.call("get_nearest_hostile", sxz, 148.0)
				if not foe.is_empty():
					active_encounter = foe
					ship.set("manual_control", false)
					ship.set("speed", 0.0)
					encounter_triggered.emit(foe)
					_refresh_hud()
		_record_trail(false)
		var fl_spd := get_node_or_null("/root/Fleet")
		if fl_spd != null and fl_spd.has_method("supply_days") and int(fl_spd.call("supply_days")) <= 0:
			if float(ship.get("speed")) > 3.2:
				ship.set("speed", 3.2)
		if ocean != null:
			ocean.call("sync_ship", ship.global_position, ship.call("get_forward_xz"), float(ship.get("speed")))

	if rig_cam != null:
		rig_cam.call("set_ocean_time", _ocean_t)
	if _beacon_overlay != null:
		_beacon_overlay.queue_redraw()
	_hud_t += delta
	if _hud_t >= 0.14:
		_hud_t = 0.0
		_refresh_hud()


func _tick_combat_preload() -> void:
	if _preload_warmup > 0:
		_preload_warmup -= 1
		return
	for path in _preload_inflight.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res := ResourceLoader.load_threaded_get(path)
			if res != null:
				_preload_ready[path] = res
			_preload_inflight.erase(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_preload_inflight.erase(path)
	if not _preload_inflight.is_empty():
		return
	if _preload_next < COMBAT_PRELOAD_PATHS.size():
		var next_path: String = COMBAT_PRELOAD_PATHS[_preload_next]
		_preload_next += 1
		if not _preload_ready.has(next_path):
			var err := ResourceLoader.load_threaded_request(next_path)
			if err == OK:
				_preload_inflight.append(next_path)


func _ensure_combat_preloads() -> void:
	for path in COMBAT_PRELOAD_PATHS:
		get_preloaded_resource(path)


func get_preloaded_resource(path: String) -> Resource:
	if _preload_ready.has(path):
		return _preload_ready[path] as Resource
	if _preload_inflight.has(path):
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var res := ResourceLoader.load_threaded_get(path)
			_preload_inflight.erase(path)
			if res != null:
				_preload_ready[path] = res
			return res as Resource
		_preload_inflight.erase(path)
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Resource


func get_diagnostics() -> Dictionary:
	var s_xz := Vector2(ship.global_position.x, ship.global_position.z) if ship != null else Vector2.ZERO
	return {
		"initialized": _initialized,
		"in_battle": _in_battle,
		"day_hour": day_hour,
		"ship_pos": ship.global_position if ship != null else Vector3.ZERO,
		"ship": ship.call("get_buoyancy_state") if ship != null else {},
		"streamer": streamer.call("get_stats") if streamer != null else {},
		"contacts": traffic.call("get_contacts", s_xz) if traffic != null else [],
		"active_encounter": active_encounter,
		"target_port_id": target_port_id,
		"target_dist_li": _dist_li_to(target_port_id),
		"nearby_port": nearby_port,
		"trail_count": trail_ll.size(),
		"time_scale": time_scale,
		"map_open": bool(_map_overlay.visible) if _map_overlay != null else false,
		"compass_mounted": _compass != null,
		"autopilot": autopilot_enabled,
		"merchant_dialog_open": bool(_merchant_panel.visible) if _merchant_panel != null else false,
		"event_director": event_director != null,
		"event_visuals": event_visuals != null,
		"event_active": _director_active(),
		"event_kind": int(event_director.get_active_kind()) if event_director != null else 0,
		"event_time_locked": event_director.get_time_scale_locked() if event_director != null else false,
		"after_action_pending": _after_action_pending,
		"pending_event_battle": _pending_event_battle,
		"last_event_result": _last_event_result,
		"battle_result": _battle_result,
		"depth_widget": _depth_widget != null,
		"morale_widget": _morale_widget != null,
		"weather_host_mode": _weather_host_mode,
		"storm_host_tier": _storm_host_tier,
		"combat_preload_ready": _preload_ready.keys(),
		"combat_preload_inflight": _preload_inflight.duplicate(),
	}
