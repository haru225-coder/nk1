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

const ORIGIN_LON := 118.78
const ORIGIN_LAT := 24.78
const GEO_SCALE := 20.0
const TIME_SCALES := [1.0, 4.0, 12.0]
const LI_METERS := 576.0
const DAY_SECONDS_AT_1X := 180.0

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
var _beacon_overlay: Control = null
var _map_overlay: Control = null
var _font_res: Font = null

var time_scale_idx: int = 0
var time_scale: float = 1.0
var day_hour: float = 9.5
var auto_day_cycle: bool = true
var target_port_id: String = "xinghua_harbor"
var nearby_port: Dictionary = {"ok": false}
var nearby_merchant: Dictionary = {}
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


func _ready() -> void:
	_font_res = load("res://assets/fonts/LXGWWenKai-Medium.ttf") as Font
	_build_world()
	_build_hud()
	_initialized = true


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
	var start_xz: Vector2 = streamer.get("rolling_geo").call("find_open_water_near", dock_xz.x + 180.0, dock_xz.y + 120.0, -280.0, 2200.0)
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
	title.text = "东南沿海 · 真 3D 开放海疆（1:20）"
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

	# 顶部居中短注条（商船海讯 / 战报提示）
	_notice_bar = PanelContainer.new()
	_notice_bar.anchor_left = 0.5
	_notice_bar.anchor_right = 0.5
	_notice_bar.offset_left = -220
	_notice_bar.offset_right = 220
	_notice_bar.offset_top = 18
	_notice_bar.visible = false
	_notice_bar.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.11, 0.09, 0.07, 0.86), Color(0.86, 0.74, 0.44, 0.82), 1))
	_hud_layer.add_child(_notice_bar)
	_notice_lbl = Label.new()
	_notice_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
			_hail_merchant()
	)
	dh.add_child(dock_btn)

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
	_enc_panel.add_theme_stylebox_override("panel", _make_panel_sb(Color(0.11, 0.08, 0.06, 0.92), Color(0.86, 0.42, 0.28, 0.90), 2))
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

	# 左下极简操控提示
	var hint := Label.new()
	hint.text = "W/S 帆档 · A/D 操舵 · 右键环视 · Tab 倍率 · T 日夜 · M 舆图 · E 入港 · F 海讯 · 1-4 天气"
	hint.position = Vector2(18, 686)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.96, 0.94, 0.88, 0.95))
	hint.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.06, 0.86))
	hint.add_theme_constant_override("outline_size", 3)
	_apply_font(hint)
	_hud_layer.add_child(hint)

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
	_sync_monsoon_from_calendar()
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


func _show_notice(msg: String, dur: float = 4.2) -> void:
	if _notice_lbl == null or _notice_bar == null:
		return
	_notice_lbl.text = msg
	_notice_bar.visible = true
	_notice_timer = dur


func _hail_merchant() -> void:
	if nearby_merchant.is_empty():
		return
	var cal := get_node_or_null("/root/Calendar")
	var m_desc := str(cal.call("get_monsoon_desc")) if cal != null and cal.has_method("get_monsoon_desc") else "海风平缓"
	var tp: Dictionary = streamer.call("get_port", target_port_id) if streamer != null else {}
	var p_nm := str(tp.get("name", "近港"))
	_show_notice("「%s」传讯：%s，往%s航道清净。" % [str(nearby_merchant["name"]), m_desc, p_nm], 5.0)


func _refresh_hud() -> void:
	if _hud_info == null or ship == null or streamer == null:
		return
	var rg = streamer.get("rolling_geo")
	var bs: Dictionary = ship.call("get_buoyancy_state")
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
	_hud_info.text = "东经 %.2f° 北纬 %.2f° | 航向 %03d° 帆 %d/2 速 %.1f | %dx | 目标：%s (%.0f 里) | 块(%d,%d)%s" % [
		ll.x, ll.y,
		int(round(float(bs["heading_deg"]))) % 360,
		int(bs["sail_gear"]),
		float(bs["speed"]),
		int(round(time_scale)),
		t_name, t_li,
		cc.x, cc.y, warn,
	]

	if _enc_panel != null:
		var has_enc := (not active_encounter.is_empty()) and (not _in_battle) and (not bool(_map_overlay.visible))
		_enc_panel.visible = has_enc
		if has_enc:
			_enc_title.text = "海上遇敌 · %s" % str(active_encounter.get("name", "不明船影"))
			_enc_body.text = "%s海域迎面撞见%s（%d 艘）。是否即刻接战？" % [
				_sea_name_for_ll(ll), str(active_encounter.get("name", "敌船")), int(active_encounter.get("count", 1)),
			]

	if _dock_bar != null:
		var near_p := bool(nearby_port.get("ok", false))
		var near_m := (not near_p) and (not nearby_merchant.is_empty())
		_dock_bar.visible = (near_p or near_m) and active_encounter.is_empty() and (not _in_battle) and (not bool(_map_overlay.visible))
		if near_p and _dock_label != null:
			_dock_label.text = "已近「%s」泊位（%.0fm）" % [str(nearby_port["name"]), float(nearby_port["dist_m"])]
		elif near_m and _dock_label != null:
			_dock_label.text = "近旁「%s」（按 F 互通海讯）" % str(nearby_merchant["name"])

	if _map_overlay != null and _map_overlay.visible:
		_map_overlay.call("set_state", streamer.call("get_ports_info"), trail_ll, ll, float(ship.get("heading_rad")), target_port_id)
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
	if _in_battle:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if not active_encounter.is_empty():
			if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE:
				engage_encounter()
				return
			elif event.keycode == KEY_ESCAPE:
				evade_encounter()
				return
		match event.keycode:
			KEY_M:
				toggle_map_overlay(not bool(_map_overlay.visible))
			KEY_TAB:
				time_scale_idx = (time_scale_idx + 1) % TIME_SCALES.size()
				set_time_scale(float(TIME_SCALES[time_scale_idx]))
			KEY_T:
				auto_day_cycle = not auto_day_cycle
				_show_notice("日夜流转：%s" % ("开启" if auto_day_cycle else "锁定当前天色"), 2.4)
			KEY_E:
				if bool(nearby_port.get("ok", false)):
					trigger_dock(true)
			KEY_F:
				if not nearby_merchant.is_empty():
					_hail_merchant()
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


func _on_classic_chart_requested() -> void:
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
		sky.call("apply_time_of_day", day_hour)
	if ocean != null and sky != null:
		ocean.call("sync_sky", sky)
	for _i in range(days):
		_advance_one_sea_day()
	_refresh_hud()
	return days


func set_time_scale(mult: float) -> void:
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
	if traffic != null and cid != "":
		traffic.call("set_contact_cooldown", cid, 30.0)
	active_encounter = {}
	if ship != null:
		ship.set("manual_control", not bool(_map_overlay.visible))
	_show_notice("转舵抢风，甩开了来船。", 3.2)
	_refresh_hud()


func engage_encounter() -> bool:
	if _in_battle or active_encounter.is_empty():
		return false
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
	_battle_serial += 1
	var is_patrol := str(active_encounter.get("faction", "pirate")) == "patrol"
	var foe_type := str(active_encounter.get("type_id", "pirate_boat"))
	var foe_cnt := int(active_encounter.get("count", 1))
	var entry := {"type": foe_type, "count": foe_cnt}
	if is_patrol:
		entry["sprite"] = "yuan_patrol"

	var cal := get_node_or_null("/root/Calendar")
	var wb := float(cal.call("get_wind_bearing")) if cal != null and cal.has_method("get_wind_bearing") else 225.0
	if wb < 0.0:
		wb = 140.0
	gm.set("pending_battle", {
		"battle": true,
		"power": 280.0,
		"player_power": 400.0,
		"enemy": [entry],
		"sea_name": sea_name,
		"sea_seed": 1260 + _battle_serial,
		"wind_bearing": wb,
		"wind_strength": 74.0,
		"source": {"scene": "open_sea_3d", "event": "yuan_patrol" if is_patrol else "pirate", "contact_id": str(active_encounter.get("id", ""))},
	})

	_saved_3d_switch = _Switches.on("combat_3d_stage")
	_Switches.set_on("combat_3d_stage", true)
	_in_battle = true
	_set_world_visible(false)

	var wm_scene := load("res://scenes/WorldMap.tscn") as PackedScene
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


func _on_encounter_battle_finished(outcome: String, _data: Dictionary) -> void:
	_restore_after_battle(outcome, _data)


func _restore_after_battle(outcome: String, _data: Dictionary) -> void:
	var cid := str(active_encounter.get("id", ""))
	_Switches.set_on("combat_3d_stage", _saved_3d_switch)
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.set("pending_battle", {})
	if _battle_node != null and is_instance_valid(_battle_node):
		remove_child(_battle_node)
		_battle_node.queue_free()
	_battle_node = null

	if outcome == "win" and traffic != null and cid != "":
		traffic.call("remove_contact", cid)
		var gs := get_node_or_null("/root/GameState")
		if gs != null:
			gs.set("money", int(gs.get("money")) + 180)
		_show_notice("海战得胜！缴获赏银 180 钱，原地续航。", 4.5)
	elif outcome == "flee" and traffic != null and cid != "":
		traffic.call("set_contact_cooldown", cid, 30.0)
		_show_notice("脱战收帆，已甩开敌艘。", 3.5)
	elif outcome == "lose":
		teleport_near_port("quanzhou", Vector2(80.0, 80.0))
		_show_notice("船队受创，暂退回泉州外口整修。", 4.5)

	active_encounter = {}
	_in_battle = false
	_set_world_visible(true)
	if rig_cam != null and rig_cam.get("cam") is Camera3D:
		(rig_cam.get("cam") as Camera3D).make_current()
	if ship != null:
		ship.set("manual_control", not bool(_map_overlay.visible))
	_refresh_hud()
	encounter_resolved.emit(outcome, cid)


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
			ship.call("step_physics", sub_dt, 0.0, _ocean_t)
		var sxz := Vector2(ship.global_position.x, ship.global_position.z)
		streamer.call("update_stream", sxz)
		ship.set("_geo", streamer.get("rolling_geo"))
		_record_trail(false)
		nearby_port = streamer.call("get_nearby_dock_port", sxz, target_port_id)
		if traffic != null:
			traffic.call("step_traffic", dt, _ocean_t, sxz, time_scale)


func _process(delta: float) -> void:
	if not _initialized or _in_battle:
		return
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0 and _notice_bar != null:
			_notice_bar.visible = false

	_ocean_t = float(ocean.call("get_ocean_time")) if ocean != null else (_ocean_t + delta)

	if auto_day_cycle and not bool(_map_overlay.visible) and active_encounter.is_empty():
		var dh := (delta * time_scale / DAY_SECONDS_AT_1X) * 24.0
		step_day_advance(dh)

	if ship != null:
		ship.call("set_ocean_time", _ocean_t)
		if time_scale > 1.0 and bool(ship.get("manual_control")):
			var extra_n := int(round(time_scale - 1.0))
			var steer := 0.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				steer += 1.0
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				steer -= 1.0
			for _i in range(extra_n):
				ship.call("step_physics", delta, steer, _ocean_t)
		var sxz := Vector2(ship.global_position.x, ship.global_position.z)
		if streamer != null:
			streamer.call("update_stream", sxz)
			ship.set("_geo", streamer.get("rolling_geo"))
			nearby_port = streamer.call("get_nearby_dock_port", sxz, target_port_id)
		if traffic != null and not bool(_map_overlay.visible) and active_encounter.is_empty():
			traffic.call("step_traffic", delta, _ocean_t, sxz, time_scale)
			var foe: Dictionary = traffic.call("get_nearest_hostile", sxz, 148.0)
			if not foe.is_empty():
				active_encounter = foe
				ship.set("manual_control", false)
				ship.set("speed", 0.0)
				encounter_triggered.emit(foe)
				_refresh_hud()
			nearby_merchant = traffic.call("get_nearest_merchant", sxz, 175.0)
		_record_trail(false)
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
	}
