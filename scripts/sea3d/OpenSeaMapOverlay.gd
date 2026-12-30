class_name OpenSeaMapOverlay
extends Control
## 开放海疆 M 键宋绢战略导航海图浮层（纯独立信号解耦，复用 terrain_4096.png 与 ChartProjection）。
## 显示 14 港真实地理、累计朱砂航迹、当前船位与航向箭、淡金目标导航线；支持点击选港。

signal target_port_selected(port_id: String)
signal classic_chart_requested()
signal close_requested()

const _ChartProj := preload("res://scripts/chart/ChartProjection.gd")
const _Compass := preload("res://scripts/ui/CompassWidget.gd")
const TERRAIN_TEX_PATH := "res://assets/map/terrain_4096.png"
const PROJ_PATH := "res://data/chart_projection.json"
const FONT_PATH := "res://assets/fonts/LXGWWenKai-Medium.ttf"

## 东南沿海重点视窗（归一化底图 UV 矩形，聚焦福建—浙东—台湾—广东—南岛—日本南西）
const VIEW_UV_MIN := Vector2(0.24, 0.20)
const VIEW_UV_MAX := Vector2(0.84, 0.72)

var _proj = null
var _terrain_tex: Texture2D = null
var _font: Font = null
var _map_rect: Rect2 = Rect2()

var _ports: Array = []
var _trail_ll: Array = []
var _ship_ll: Vector2 = Vector2(118.78, 24.78)
var _ship_heading: float = 0.0
var _target_port_id: String = ""
var _hover_port_id: String = ""
var _monsoon_code: String = "calm"
var _wind_bearing: float = -1.0
var _port_wars: Dictionary = {}
var _contacts_ll: Array = []
var _canvas: Control = null
var _status_lbl: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_proj = _ChartProj.from_json(PROJ_PATH)
	if ResourceLoader.exists(TERRAIN_TEX_PATH):
		_terrain_tex = load(TERRAIN_TEX_PATH) as Texture2D
	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_build_ui()


func _build_ui() -> void:
	# 半透明暗墨遮罩
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.05, 0.68)
	add_child(dim)

	var frame := PanelContainer.new()
	frame.name = "MapFrame"
	frame.anchor_left = 0.09
	frame.anchor_top = 0.08
	frame.anchor_right = 0.91
	frame.anchor_bottom = 0.92
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.09, 0.07, 0.96)
	sb.border_color = Color(0.82, 0.70, 0.44, 0.78)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	frame.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := Label.new()
	title.text = "东南海道战略舆图（点选港口设定导航）"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.95, 0.87, 0.68))
	if _font != null:
		title.add_theme_font_override("font", _font)
	head.add_child(title)

	_status_lbl = Label.new()
	_status_lbl.text = ""
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.88, 0.82))
	if _font != null:
		_status_lbl.add_theme_font_override("font", _font)
	head.add_child(_status_lbl)

	_canvas = Control.new()
	_canvas.name = "ChartCanvas"
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(640, 360)
	_canvas.draw.connect(_draw_chart)
	_canvas.gui_input.connect(_on_canvas_input)
	vb.add_child(_canvas)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(foot)

	var btn_classic := Button.new()
	btn_classic.text = "切往旧海图快航"
	btn_classic.custom_minimum_size = Vector2(148, 34)
	if _font != null:
		btn_classic.add_theme_font_override("font", _font)
	btn_classic.pressed.connect(func() -> void: classic_chart_requested.emit())
	foot.add_child(btn_classic)

	var btn_close := Button.new()
	btn_close.text = "关闭海图（M）"
	btn_close.custom_minimum_size = Vector2(138, 34)
	if _font != null:
		btn_close.add_theme_font_override("font", _font)
	btn_close.pressed.connect(func() -> void: close_requested.emit())
	foot.add_child(btn_close)


func set_state(p_ports: Array, p_trail_ll: Array, p_ship_ll: Vector2, p_heading: float, p_target_id: String) -> void:
	_ports = p_ports
	_trail_ll = p_trail_ll
	_ship_ll = p_ship_ll
	_ship_heading = p_heading
	_target_port_id = p_target_id
	_refresh_status()
	if _canvas != null:
		_canvas.queue_redraw()


func set_contacts(p_contacts: Array) -> void:
	_contacts_ll = p_contacts
	if _canvas != null:
		_canvas.queue_redraw()


func set_env_info(monsoon_code: String, wind_bearing: float, port_wars: Dictionary) -> void:
	_monsoon_code = monsoon_code
	_wind_bearing = wind_bearing
	_port_wars = port_wars.duplicate()
	if _canvas != null:
		_canvas.queue_redraw()


func _refresh_status() -> void:
	if _status_lbl == null:
		return
	var target_name := "未选"
	for p in _ports:
		if str(p.get("id", "")) == _target_port_id:
			target_name = str(p.get("name", _target_port_id))
			break
	_status_lbl.text = "东经 %.2f° 北纬 %.2f°  |  导航：%s" % [_ship_ll.x, _ship_ll.y, target_name]


func select_target_port(port_id: String) -> bool:
	for p in _ports:
		if str(p.get("id", "")) == port_id:
			_target_port_id = port_id
			_refresh_status()
			if _canvas != null:
				_canvas.queue_redraw()
			target_port_selected.emit(port_id)
			return true
	return false


func _ll_to_canvas(lon: float, lat: float) -> Vector2:
	if _proj == null or not bool(_proj.loaded) or _map_rect.size.x <= 1.0:
		return Vector2.ZERO
	var px: Vector2 = _proj.to_px(lon, lat)
	var u := px.x / float(_proj.canvas_w)
	var v := px.y / float(_proj.canvas_h)
	var rx := (u - VIEW_UV_MIN.x) / (VIEW_UV_MAX.x - VIEW_UV_MIN.x)
	var ry := (v - VIEW_UV_MIN.y) / (VIEW_UV_MAX.y - VIEW_UV_MIN.y)
	return _map_rect.position + Vector2(rx * _map_rect.size.x, ry * _map_rect.size.y)


func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mpos: Vector2 = (event as InputEventMouseMotion).position
		var h_id := ""
		var h_d := 28.0
		for p in _ports:
			var pt := _ll_to_canvas(float(p["lon"]), float(p["lat"]))
			var d := mpos.distance_to(pt)
			if d < h_d:
				h_d = d
				h_id = str(p["id"])
		if h_id != _hover_port_id:
			_hover_port_id = h_id
			if _canvas != null:
				_canvas.queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = (event as InputEventMouseButton).position
		var best_id := ""
		var best_d := 28.0
		for p in _ports:
			var pt := _ll_to_canvas(float(p["lon"]), float(p["lat"]))
			var d := pos.distance_to(pt)
			if d < best_d:
				best_d = d
				best_id = str(p["id"])
		if best_id != "":
			select_target_port(best_id)


func _draw_chart() -> void:
	if _canvas == null:
		return
	var sz := _canvas.size
	_map_rect = Rect2(Vector2.ZERO, sz)
	_canvas.draw_rect(_map_rect, Color(0.18, 0.25, 0.30))

	if _terrain_tex != null:
		var tw := float(_terrain_tex.get_width())
		var th := float(_terrain_tex.get_height())
		var src := Rect2(VIEW_UV_MIN * Vector2(tw, th), (VIEW_UV_MAX - VIEW_UV_MIN) * Vector2(tw, th))
		_canvas.draw_texture_rect_region(_terrain_tex, _map_rect, src, Color(0.95, 0.90, 0.80, 1.0))

	_canvas.draw_rect(_map_rect, Color(0.76, 0.65, 0.42, 0.6), false, 1.5)

	var ship_pt := _ll_to_canvas(_ship_ll.x, _ship_ll.y)

	# 1. 目标港导航虚线
	var target_pt := Vector2.ZERO
	var has_target := false
	for p in _ports:
		if str(p["id"]) == _target_port_id:
			target_pt = _ll_to_canvas(float(p["lon"]), float(p["lat"]))
			has_target = true
			break
	if has_target:
		_canvas.draw_dashed_line(ship_pt, target_pt, Color(0.96, 0.82, 0.38, 0.92), 2.2, 8.0, true)

	# 2. 累计朱砂航迹折线
	if _trail_ll.size() >= 2:
		var pts := PackedVector2Array()
		for ll in _trail_ll:
			var v := ll as Vector2
			pts.append(_ll_to_canvas(v.x, v.y))
		_canvas.draw_polyline(pts, Color(0.78, 0.18, 0.15, 0.90), 2.6, true)

	# 3. 14 港点位与中文名（战乱戒严港绘朱砂警示环）
	for p in _ports:
		var pid := str(p["id"])
		var pt := _ll_to_canvas(float(p["lon"]), float(p["lat"]))
		if not _map_rect.grow(-8.0).has_point(pt):
			continue
		var is_t := (pid == _target_port_id)
		var is_h := (pid == _hover_port_id)
		var wstat := str(_port_wars.get(pid, "loyal"))
		var r := 6.5 if is_t else (5.5 if is_h else 4.5)
		if wstat in ["contested", "besieged", "closed"]:
			_canvas.draw_arc(pt, r + 4.2, 0.0, TAU, 24, Color(0.86, 0.22, 0.16, 0.90), 2.0, true)
		_canvas.draw_circle(pt, r + 1.5, Color(0.10, 0.08, 0.06, 0.9))
		_canvas.draw_circle(pt, r, Color(0.96, 0.78, 0.28) if is_t else (Color(1.0, 0.94, 0.76) if is_h else Color(0.94, 0.88, 0.76)))
		if _font != null:
			var nm := str(p["name"])
			var off := Vector2(9.0, 5.0)
			if pid == "xinghua":
				off = Vector2(-42.0, -8.0)
			elif pid == "xinghua_harbor":
				off = Vector2(10.0, 10.0)
			elif pid == "fuzhou":
				off = Vector2(10.0, -6.0)
			elif pid == "quanzhou":
				off = Vector2(10.0, 12.0)
			elif pid == "zhangzhou":
				off = Vector2(-42.0, 12.0)
			_canvas.draw_string_outline(_font, pt + off, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0.06, 0.05, 0.04, 0.92))
			_canvas.draw_string(_font, pt + off, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.90, 0.56) if is_t else Color(0.96, 0.94, 0.88))

	# 悬停港浮签（距离宋里、罗盘针位、战况）
	if not _hover_port_id.is_empty() and _font != null:
		for p in _ports:
			if str(p["id"]) != _hover_port_id:
				continue
			var pll := Vector2(float(p["lon"]), float(p["lat"]))
			var d_km := Vector2((pll.x - _ship_ll.x) * 111.32 * cos(deg_to_rad(_ship_ll.y)), (pll.y - _ship_ll.y) * 110.57).length()
			var d_li := int(round(d_km / 0.576))
			var brg := fposmod(rad_to_deg(atan2((pll.x - _ship_ll.x) * cos(deg_to_rad(_ship_ll.y)), pll.y - _ship_ll.y)), 360.0)
			var wraw := str(_port_wars.get(_hover_port_id, "loyal"))
			var wtxt := "戒严" if wraw in ["besieged", "closed"] else ("对峙" if wraw == "contested" else "太平")
			var tip_txt := "%s · 约 %d 里 · %s · %s" % [str(p["name"]), d_li, _Compass.needle_name(brg), wtxt]
			var tsz := _font.get_string_size(tip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			var pt_h := _ll_to_canvas(pll.x, pll.y)
			var box_sz := Vector2(tsz.x + 18.0, 26.0)
			var bx := clampf(pt_h.x + 14.0, _map_rect.position.x + 8.0, _map_rect.end.x - box_sz.x - 8.0)
			var by := clampf(pt_h.y - box_sz.y - 22.0, _map_rect.position.y + 8.0, _map_rect.end.y - box_sz.y - 8.0)
			_canvas.draw_rect(Rect2(Vector2(bx, by), box_sz), Color(0.08, 0.07, 0.055, 0.96), true)
			_canvas.draw_rect(Rect2(Vector2(bx, by), box_sz), Color(0.86, 0.72, 0.40, 0.92), false, 1.2)
			_canvas.draw_string(_font, Vector2(bx + 9.0, by + 18.0), tip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.97, 0.91, 0.72))
			break

	# 右上角图例框与当前季风示意（高不透明底，避免透出底图地名）
	var leg_sz := Vector2(182.0, 88.0)
	var leg_pos := Vector2(_map_rect.end.x - leg_sz.x - 12.0, _map_rect.position.y + 12.0)
	_canvas.draw_rect(Rect2(leg_pos, leg_sz), Color(0.08, 0.07, 0.055, 0.97), true)
	_canvas.draw_rect(Rect2(leg_pos, leg_sz), Color(0.79, 0.68, 0.42, 0.85), false, 1.2)
	if _font != null:
		var wind_name := "东北季风" if _monsoon_code == "ne" else ("西南季风" if _monsoon_code == "sw" else "风信平缓")
		_canvas.draw_string(_font, leg_pos + Vector2(10.0, 20.0), "风信：%s" % wind_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.94, 0.87, 0.66))
		if _monsoon_code != "calm" and _wind_bearing >= 0.0:
			var wc := leg_pos + Vector2(leg_sz.x - 24.0, 16.0)
			var wd := Vector2(sin(deg_to_rad(_wind_bearing)), -cos(deg_to_rad(_wind_bearing))).normalized()
			var wp := Vector2(-wd.y, wd.x)
			_canvas.draw_line(wc - wd * 9.0, wc + wd * 9.0, Color(0.42, 0.74, 0.88), 2.0, true)
			_canvas.draw_line(wc + wd * 9.0, wc + wd * 4.0 + wp * 3.5, Color(0.42, 0.74, 0.88), 1.6, true)
			_canvas.draw_line(wc + wd * 9.0, wc + wd * 4.0 - wp * 3.5, Color(0.42, 0.74, 0.88), 1.6, true)
		_canvas.draw_circle(leg_pos + Vector2(18.0, 39.0), 4.5, Color(0.96, 0.78, 0.28))
		_canvas.draw_string(_font, leg_pos + Vector2(28.0, 43.0), "目标港", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.89, 0.82))
		_canvas.draw_circle(leg_pos + Vector2(100.0, 39.0), 4.0, Color(0.86, 0.22, 0.16))
		_canvas.draw_string(_font, leg_pos + Vector2(110.0, 43.0), "敌帆", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.89, 0.82))
		_canvas.draw_arc(leg_pos + Vector2(18.0, 62.0), 5.0, 0.0, TAU, 16, Color(0.86, 0.22, 0.16), 1.8, true)
		_canvas.draw_string(_font, leg_pos + Vector2(28.0, 66.0), "戒严港", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.89, 0.82))
		var ld_c := leg_pos + Vector2(100.0, 62.0)
		_canvas.draw_colored_polygon(PackedVector2Array([ld_c + Vector2(0, -4.5), ld_c + Vector2(4.5, 0), ld_c + Vector2(0, 4.5), ld_c + Vector2(-4.5, 0)]), Color(0.92, 0.90, 0.82))
		_canvas.draw_string(_font, leg_pos + Vector2(110.0, 66.0), "商舶", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.92, 0.89, 0.82))

	# 4. 远海帆影态势点位（敌方朱点、商舶素菱）
	for c in _contacts_ll:
		var ll_v: Vector2 = c.get("lonlat", Vector2.ZERO)
		var cpt := _ll_to_canvas(ll_v.x, ll_v.y)
		if not _map_rect.grow(-8.0).has_point(cpt):
			continue
		if bool(c.get("hostile", false)):
			_canvas.draw_circle(cpt, 4.0, Color(0.86, 0.22, 0.16, 0.92))
		else:
			var dm := PackedVector2Array([
				cpt + Vector2(0, -4.2), cpt + Vector2(4.2, 0),
				cpt + Vector2(0, 4.2), cpt + Vector2(-4.2, 0),
			])
			_canvas.draw_colored_polygon(dm, Color(0.86, 0.94, 0.88, 0.88))

	# 5. 朱砂船位「己」印与航向箭
	var fwd2 := Vector2(sin(_ship_heading), -cos(_ship_heading)).normalized()
	_canvas.draw_line(ship_pt, ship_pt + fwd2 * 18.0, Color(0.84, 0.16, 0.12), 2.6, true)
	_canvas.draw_circle(ship_pt, 8.5, Color(0.80, 0.15, 0.12, 0.95))
	_canvas.draw_arc(ship_pt, 9.5, 0.0, TAU, 20, Color(0.98, 0.92, 0.80), 1.4, true)
	if _font != null:
		var gz := _font.get_string_size("己", HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
		_canvas.draw_string(_font, ship_pt + Vector2(-gz.x * 0.5, 4.0), "己", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.99, 0.95, 0.86))
