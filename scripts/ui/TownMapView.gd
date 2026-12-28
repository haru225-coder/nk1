class_name TownMapView
extends Control
## 泉州鸟瞰坊市独立灰盒/界画视图（M2）。
## 严格零 autoload 与控制器依赖：状态通过数据字典注入，用户操作统一通过 Signal 派发。

const TownRoadGraphScript := preload("res://scripts/town/TownRoadGraph.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const UiThemeRef := preload("res://scripts/core/UiTheme.gd")

signal facility_requested(facility_id: String, landmark_id: String)
signal district_requested(district_id: String, landmark_id: String)
signal npc_requested(npc_id: String, landmark_id: String)
signal special_event_requested(landmark_id: String)
signal return_shore_requested()
signal leave_port_requested()
signal leave_port_3d_requested()
signal wait_day_requested()
signal directory_requested()
signal landmark_selected(landmark_id: String)
signal landmark_arrived(landmark_id: String)
signal brief_closed()
signal calibration_exported(json_text: String)

const _SILK_BG := Color("#E4D3AE")
const _SILK_BORDER_OUTER := Color("#5C4A34")
const _SILK_BORDER_INNER := Color("#8C7352")
const _WATER_FILL := Color("#35607F")
const _WATER_BANK := Color("#234157")
const _WALL_INK := Color("#5C5247")
const _SUBURB_FILL := Color(0.302, 0.451, 0.322, 0.12)
const _SUBURB_LINE := Color("#5E7358")
const _ROAD_OCHRE := Color("#8C5E34")
const _ROAD_ACTIVE := Color("#B0302A")
const _BADGE_BG := Color(0.098, 0.086, 0.071, 0.92)
const _BADGE_BORDER := Color("#C9A14A")
const _BADGE_TEXT := Color("#F6EEDB")
const _SEAL_RED := Color("#B0302A")
const _SEAL_GOLD := Color("#D9AF4A")
const _DEBUG_SAFE := Color(0.690, 0.188, 0.165, 0.85)
const _DEBUG_WP := Color("#1E6F9F")

const _ICON_COLORS := {
	"port": Color("#35607F"),
	"office": Color("#B0302A"),
	"market": Color("#B98A2F"),
	"temple": Color("#8C5E34"),
	"lane": Color("#4A4036"),
	"suburb": Color("#4D7352"),
}

const _ICON_GLYPHS := {
	"port": "港",
	"office": "衙",
	"market": "市",
	"temple": "寺",
	"lane": "坊",
	"suburb": "郊",
}

const _LAYER_BADGE_COLORS := {
	"story_pin": Color("#B0302A"),
	"onboard": Color("#35607F"),
	"resident": Color("#8C5E34"),
	"visitor": Color("#4D7352"),
}

const _MOVE_SPEED_NORM_PER_SEC := 0.65
const _MOVE_MIN_SEC := 0.18
const _MOVE_MAX_SEC := 0.65
const _MAX_VISIBLE_BUBBLES := 2

var map_rect: Rect2 = Rect2()

var _canvas_size: Vector2 = Vector2(1920.0, 1080.0)
var _map_data: Dictionary = {}
var _landmarks: Array = []
var _lm_index: Dictionary = {} # lm_id -> Dictionary
var _schedule_result: Dictionary = {}
var _ctx: Dictionary = {}
var _meta_labels: Dictionary = {}
var _graph = null
var _bg_tex: Texture2D = null
var _ambient_preset: String = ""
var _portrait_cache: Dictionary = {} # npc_id -> Texture2D | null

var _current_landmark: String = ""
var _selected_landmark: String = ""
var _player_norm_pos: Vector2 = Vector2(0.5, 0.5)
var _active_polyline: PackedVector2Array = PackedVector2Array()
var _move_tween: Tween = null
var _moving: bool = false
var _force_animate: bool = false

var _hover_kind: String = "" # "" | "landmark" | "npc"
var _hover_lm_id: String = ""
var _hover_npc_id: String = ""
var _hover_pos: Vector2 = Vector2.ZERO

var _debug_calibration: bool = false
var _dragging_lm_id: String = ""
var _cursor_norm: Vector2 = Vector2.ZERO

var _built: bool = false
var _top_bar: PanelContainer
var _lbl_title: Label
var _lbl_ctx: Label
var _lbl_tokens: Label

var _bottom_bar: PanelContainer
var _lbl_location: Label
var _lbl_debug_hint: Label
var _btn_shore_back: Button
var _btn_directory: Button
var _btn_wait_day: Button
var _btn_leave_port_3d: Button
var _btn_leave_port: Button

var _debug_bar: PanelContainer
var _lbl_debug_cursor: Label
var _btn_export_json: Button

var _brief_panel: PanelContainer
var _brief_title: Label
var _brief_close_btn: Button
var _brief_stamp_row: HBoxContainer
var _brief_stamp_label: Label
var _brief_scroll: ScrollContainer
var _brief_content: VBoxContainer

var _hover_chip: PanelContainer
var _hover_label: Label

# 几何缓存，供绘制、命中检测与探针检查共用。
var _lm_rects: Dictionary = {} # lm_id -> Rect2（圆印 + 墨签）
var _lm_pin_centers: Dictionary = {} # lm_id -> Vector2
var _npc_hit_items: Array = [] # [{landmark_id, npc_id, is_overflow, rect, center, radius, record, overflow_count}]


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_build_hud()
	_built = true
	resized.connect(_on_resized)
	mouse_exited.connect(_clear_hover)
	_on_resized()


func _process(_delta: float) -> void:
	if _moving:
		queue_redraw()


func _on_resized() -> void:
	_update_map_rect()
	_layout_hud()
	_rebuild_geometry()
	queue_redraw()


func _update_map_rect() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _canvas_size.x <= 0.0 or _canvas_size.y <= 0.0:
		map_rect = Rect2(Vector2.ZERO, size)
		return
	var s := minf(size.x / _canvas_size.x, size.y / _canvas_size.y)
	var draw_sz := _canvas_size * s
	map_rect = Rect2((size - draw_sz) * 0.5, draw_sz)


func get_map_rect() -> Rect2:
	return map_rect


func norm_to_map(norm: Vector2) -> Vector2:
	return map_rect.position + Vector2(norm.x * map_rect.size.x, norm.y * map_rect.size.y)


func map_to_norm(pt: Vector2) -> Vector2:
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return Vector2.ZERO
	return Vector2(
		(pt.x - map_rect.position.x) / map_rect.size.x,
		(pt.y - map_rect.position.y) / map_rect.size.y
	)


func _scale_k() -> float:
	if map_rect.size.y <= 0.0:
		return 1.0
	return clampf(map_rect.size.y / 720.0, 0.72, 1.35)


func _get_font() -> Font:
	var f: Font = UiThemeRef.font()
	return f if f != null else ThemeDB.fallback_font


func _get_title_font() -> Font:
	var f: Font = UiThemeRef.title_font()
	return f if f != null else _get_font()


func _vec2_from_arr(raw: Variant) -> Vector2:
	if raw is Vector2:
		return raw
	if raw is Array and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO


func _build_hud() -> void:
	var f := _get_font()
	var tf := _get_title_font()

	# 顶栏
	_top_bar = PanelContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_top_bar.add_theme_stylebox_override("panel", _make_bar_style())
	add_child(_top_bar)
	var top_m := MarginContainer.new()
	top_m.add_theme_constant_override("margin_left", 18)
	top_m.add_theme_constant_override("margin_right", 18)
	top_m.add_theme_constant_override("margin_top", 4)
	top_m.add_theme_constant_override("margin_bottom", 4)
	_top_bar.add_child(top_m)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	top_m.add_child(top_row)

	_lbl_title = Label.new()
	_lbl_title.add_theme_font_override("font", tf)
	_lbl_title.add_theme_font_size_override("font_size", 22)
	_lbl_title.add_theme_color_override("font_color", UiThemeRef.GOLD_HI)
	_lbl_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_row.add_child(_lbl_title)

	_lbl_ctx = Label.new()
	_lbl_ctx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_ctx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_ctx.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_ctx.add_theme_font_override("font", f)
	_lbl_ctx.add_theme_font_size_override("font_size", 15)
	_lbl_ctx.add_theme_color_override("font_color", UiThemeRef.TEXT)
	top_row.add_child(_lbl_ctx)

	_lbl_tokens = Label.new()
	_lbl_tokens.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_tokens.add_theme_font_override("font", f)
	_lbl_tokens.add_theme_font_size_override("font_size", 14)
	_lbl_tokens.add_theme_color_override("font_color", UiThemeRef.TIDE)
	top_row.add_child(_lbl_tokens)

	# 底栏
	_bottom_bar = PanelContainer.new()
	_bottom_bar.name = "BottomBar"
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bottom_bar.add_theme_stylebox_override("panel", _make_bar_style())
	add_child(_bottom_bar)
	var bot_m := MarginContainer.new()
	bot_m.add_theme_constant_override("margin_left", 18)
	bot_m.add_theme_constant_override("margin_right", 18)
	bot_m.add_theme_constant_override("margin_top", 4)
	bot_m.add_theme_constant_override("margin_bottom", 4)
	_bottom_bar.add_child(bot_m)
	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 10)
	bot_m.add_child(bot_row)

	_lbl_location = Label.new()
	_lbl_location.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_location.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_location.add_theme_font_override("font", f)
	_lbl_location.add_theme_font_size_override("font_size", 15)
	_lbl_location.add_theme_color_override("font_color", UiThemeRef.TEXT)
	bot_row.add_child(_lbl_location)

	_lbl_debug_hint = Label.new()
	_lbl_debug_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_debug_hint.add_theme_font_override("font", f)
	_lbl_debug_hint.add_theme_font_size_override("font_size", 13)
	_lbl_debug_hint.add_theme_color_override("font_color", UiThemeRef.TEXT_DIM)
	_lbl_debug_hint.text = "F9 校准"
	_lbl_debug_hint.visible = OS.is_debug_build()
	bot_row.add_child(_lbl_debug_hint)

	_btn_directory = Button.new()
	_btn_directory.name = "BtnDirectory"
	_btn_directory.text = "坊市名录"
	_btn_directory.custom_minimum_size = Vector2(96, 30)
	_style_hud_btn(_btn_directory, false)
	_btn_directory.pressed.connect(func() -> void: directory_requested.emit())
	bot_row.add_child(_btn_directory)

	_btn_shore_back = Button.new()
	_btn_shore_back.name = "BtnReturnShore"
	_btn_shore_back.text = "回岸带"
	_btn_shore_back.custom_minimum_size = Vector2(84, 30)
	_style_hud_btn(_btn_shore_back, false)
	_btn_shore_back.visible = false
	_btn_shore_back.pressed.connect(func() -> void: return_shore_requested.emit())
	bot_row.add_child(_btn_shore_back)

	_btn_wait_day = Button.new()
	_btn_wait_day.name = "BtnWaitDay"
	_btn_wait_day.text = "再候一日"
	_btn_wait_day.custom_minimum_size = Vector2(92, 30)
	_style_hud_btn(_btn_wait_day, false)
	_btn_wait_day.pressed.connect(func() -> void: wait_day_requested.emit())
	bot_row.add_child(_btn_wait_day)

	_btn_leave_port_3d = Button.new()
	_btn_leave_port_3d.name = "BtnLeavePort3D"
	_btn_leave_port_3d.text = "亲航"
	_btn_leave_port_3d.tooltip_text = "亲驾福船直入 3D 开放海疆（途中按 M 可切回传统海图）"
	_btn_leave_port_3d.custom_minimum_size = Vector2(78, 30)
	_style_hud_btn(_btn_leave_port_3d, true)
	_btn_leave_port_3d.pressed.connect(func() -> void: leave_port_3d_requested.emit())
	bot_row.add_child(_btn_leave_port_3d)

	_btn_leave_port = Button.new()
	_btn_leave_port.name = "BtnLeavePort"
	_btn_leave_port.text = "出城"
	_btn_leave_port.custom_minimum_size = Vector2(84, 30)
	_style_hud_btn(_btn_leave_port, true)
	_btn_leave_port.pressed.connect(func() -> void: leave_port_requested.emit())
	bot_row.add_child(_btn_leave_port)

	# F9 校准条（默认隐藏）
	_debug_bar = PanelContainer.new()
	_debug_bar.name = "DebugBar"
	_debug_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_debug_bar.add_theme_stylebox_override("panel", _make_bar_style())
	_debug_bar.visible = false
	add_child(_debug_bar)
	var dbg_m := MarginContainer.new()
	dbg_m.add_theme_constant_override("margin_left", 18)
	dbg_m.add_theme_constant_override("margin_right", 18)
	dbg_m.add_theme_constant_override("margin_top", 2)
	dbg_m.add_theme_constant_override("margin_bottom", 2)
	_debug_bar.add_child(dbg_m)
	var dbg_row := HBoxContainer.new()
	dbg_row.add_theme_constant_override("separation", 12)
	dbg_m.add_child(dbg_row)

	_lbl_debug_cursor = Label.new()
	_lbl_debug_cursor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_debug_cursor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_debug_cursor.add_theme_font_override("font", f)
	_lbl_debug_cursor.add_theme_font_size_override("font_size", 13)
	_lbl_debug_cursor.add_theme_color_override("font_color", UiThemeRef.GOLD_HI)
	dbg_row.add_child(_lbl_debug_cursor)

	_btn_export_json = Button.new()
	_btn_export_json.name = "BtnExportJson"
	_btn_export_json.text = "导出坐标 JSON"
	_btn_export_json.custom_minimum_size = Vector2(128, 26)
	_style_hud_btn(_btn_export_json, true)
	_btn_export_json.pressed.connect(func() -> void: export_calibration_json())
	dbg_row.add_child(_btn_export_json)

	# 地标简签（单层平铺，按左右避让）
	_brief_panel = PanelContainer.new()
	_brief_panel.name = "BriefPanel"
	_brief_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_brief_panel.add_theme_stylebox_override("panel", UiThemeRef.card())
	_brief_panel.visible = false
	add_child(_brief_panel)
	var bm := MarginContainer.new()
	bm.add_theme_constant_override("margin_left", 14)
	bm.add_theme_constant_override("margin_right", 14)
	bm.add_theme_constant_override("margin_top", 12)
	bm.add_theme_constant_override("margin_bottom", 12)
	_brief_panel.add_child(bm)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 8)
	bm.add_child(bv)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 8)
	bv.add_child(head_row)

	_brief_title = Label.new()
	_brief_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brief_title.add_theme_font_override("font", tf)
	_brief_title.add_theme_font_size_override("font_size", 22)
	_brief_title.add_theme_color_override("font_color", UiThemeRef.PAPER_TEXT)
	head_row.add_child(_brief_title)

	_brief_close_btn = Button.new()
	_brief_close_btn.name = "BtnBriefClose"
	_brief_close_btn.text = "×"
	_brief_close_btn.custom_minimum_size = Vector2(30, 28)
	_brief_close_btn.add_theme_stylebox_override("normal", _make_close_box(false))
	_brief_close_btn.add_theme_stylebox_override("hover", _make_close_box(true))
	_brief_close_btn.add_theme_stylebox_override("pressed", _make_close_box(true))
	_brief_close_btn.add_theme_color_override("font_color", UiThemeRef.TEXT)
	_brief_close_btn.pressed.connect(close_brief)
	head_row.add_child(_brief_close_btn)

	_brief_stamp_row = HBoxContainer.new()
	_brief_stamp_row.visible = false
	bv.add_child(_brief_stamp_row)
	_brief_stamp_label = Label.new()
	_brief_stamp_label.add_theme_font_override("font", f)
	_brief_stamp_label.add_theme_font_size_override("font_size", 13)
	_brief_stamp_label.add_theme_color_override("font_color", UiThemeRef.PAPER_CINNABAR)
	_brief_stamp_row.add_child(_brief_stamp_label)

	_brief_scroll = ScrollContainer.new()
	_brief_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_brief_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bv.add_child(_brief_scroll)

	_brief_content = VBoxContainer.new()
	_brief_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brief_content.add_theme_constant_override("separation", 6)
	_brief_scroll.add_child(_brief_content)

	# 轻量悬停浮签
	_hover_chip = PanelContainer.new()
	_hover_chip.name = "HoverTip"
	_hover_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_chip.add_theme_stylebox_override("panel", _make_bar_style())
	_hover_chip.visible = false
	add_child(_hover_chip)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 8)
	hm.add_theme_constant_override("margin_right", 8)
	hm.add_theme_constant_override("margin_top", 4)
	hm.add_theme_constant_override("margin_bottom", 4)
	_hover_chip.add_child(hm)
	_hover_label = Label.new()
	_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_label.add_theme_font_override("font", f)
	_hover_label.add_theme_font_size_override("font_size", 13)
	_hover_label.add_theme_color_override("font_color", UiThemeRef.TEXT)
	hm.add_child(_hover_label)


func _layout_hud() -> void:
	if not _built:
		return
	var pad := 12.0
	var bar_w := maxf(map_rect.size.x - pad * 2.0, 120.0)
	_top_bar.position = Vector2(map_rect.position.x + pad, map_rect.position.y + 8.0)
	_top_bar.size = Vector2(bar_w, 44.0)

	_bottom_bar.position = Vector2(map_rect.position.x + pad, map_rect.end.y - 54.0)
	_bottom_bar.size = Vector2(bar_w, 46.0)

	_debug_bar.position = Vector2(map_rect.position.x + pad, _top_bar.position.y + _top_bar.size.y + 4.0)
	_debug_bar.size = Vector2(bar_w, 34.0)
	_debug_bar.visible = _debug_calibration and OS.is_debug_build()

	if _brief_panel.visible and not _selected_landmark.is_empty():
		_layout_brief_panel(_selected_landmark)


func _make_bar_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.082, 0.071, 0.059, 0.96)
	sb.border_color = UiThemeRef.GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	return sb


func _make_close_box(hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.17, 0.13, 0.96) if hover else Color(0.11, 0.095, 0.08, 0.94)
	sb.border_color = UiThemeRef.GOLD_HI if hover else UiThemeRef.GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	return sb


func _style_hud_btn(btn: Button, accent: bool) -> void:
	var f := _get_font()
	btn.add_theme_font_override("font", f)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", UiThemeRef.SEAL_TEXT if accent else UiThemeRef.TEXT)
	btn.add_theme_color_override("font_hover_color", UiThemeRef.SEAL_TEXT if accent else UiThemeRef.GOLD_HI)
	btn.add_theme_color_override("font_pressed_color", UiThemeRef.SEAL_TEXT if accent else UiThemeRef.GOLD_HI)
	var mk := func(bg: Color, bd: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = bd
		s.set_border_width_all(1)
		s.set_corner_radius_all(2)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 3
		s.content_margin_bottom = 3
		return s
	if accent:
		btn.add_theme_stylebox_override("normal", mk.call(UiThemeRef.SEAL, UiThemeRef.GOLD))
		btn.add_theme_stylebox_override("hover", mk.call(UiThemeRef.SEAL_HI, UiThemeRef.GOLD_HI))
		btn.add_theme_stylebox_override("pressed", mk.call(Color("#8F2520"), UiThemeRef.GOLD))
	else:
		btn.add_theme_stylebox_override("normal", mk.call(Color(0.12, 0.105, 0.09, 0.96), UiThemeRef.GOLD))
		btn.add_theme_stylebox_override("hover", mk.call(Color(0.19, 0.165, 0.135, 0.98), UiThemeRef.GOLD_HI))
		btn.add_theme_stylebox_override("pressed", mk.call(Color(0.08, 0.07, 0.06, 0.98), UiThemeRef.GOLD))


func _style_wait_highlight(btn: Button, glow: bool) -> void:
	if not glow:
		_style_hud_btn(btn, false)
		return
	var f := _get_font()
	btn.add_theme_font_override("font", f)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", UiThemeRef.GOLD_HI)
	btn.add_theme_color_override("font_hover_color", Color("#FFF3CF"))
	btn.add_theme_color_override("font_pressed_color", UiThemeRef.GOLD_HI)
	var mk := func(bg: Color, bd: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = bd
		s.set_border_width_all(2)
		s.set_corner_radius_all(2)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 3
		s.content_margin_bottom = 3
		return s
	btn.add_theme_stylebox_override("normal", mk.call(Color(0.28, 0.21, 0.10, 0.98), UiThemeRef.GOLD_HI))
	btn.add_theme_stylebox_override("hover", mk.call(Color(0.36, 0.27, 0.12, 1.0), Color("#FFF3CF")))
	btn.add_theme_stylebox_override("pressed", mk.call(Color(0.22, 0.16, 0.08, 1.0), UiThemeRef.GOLD))


func setup(
	map_data: Dictionary,
	schedule_result: Dictionary = {},
	ctx: Dictionary = {},
	meta_labels: Dictionary = {}
) -> void:
	_kill_move_tween()
	_map_data = map_data.duplicate(true)
	var cs_raw: Variant = _map_data.get("canvas_size", [1920, 1080])
	if cs_raw is Array and cs_raw.size() >= 2 and float(cs_raw[0]) > 0.0 and float(cs_raw[1]) > 0.0:
		_canvas_size = Vector2(float(cs_raw[0]), float(cs_raw[1]))
	else:
		_canvas_size = Vector2(1920.0, 1080.0)

	_landmarks = _map_data.get("landmarks", [])
	_lm_index.clear()
	for lm in _landmarks:
		if lm is Dictionary and lm.has("id"):
			_lm_index[str(lm["id"])] = lm

	_graph = TownRoadGraphScript.build(_map_data)
	_bg_tex = null
	var bg_path := str(_map_data.get("bg", "")).strip_edges()
	if not bg_path.is_empty():
		_bg_tex = _load_texture_safe(bg_path)

	_schedule_result = schedule_result.duplicate(true)
	_ctx = ctx.duplicate(true)
	_meta_labels = meta_labels.duplicate(true)
	_sync_ambient_from_ctx(_ctx)

	var entry_id := str(_map_data.get("entry_landmark", "houzhu_dock"))
	var init_lm := str(_ctx.get("current_landmark", entry_id))
	if not _lm_index.has(init_lm):
		init_lm = entry_id if _lm_index.has(entry_id) else (str(_lm_index.keys()[0]) if not _lm_index.is_empty() else "")
	_current_landmark = init_lm
	_selected_landmark = ""
	_active_polyline = PackedVector2Array()
	if _lm_index.has(_current_landmark):
		_player_norm_pos = _vec2_from_arr(_lm_index[_current_landmark].get("pos", [0.5, 0.5]))

	if _built:
		_brief_panel.visible = false
		_update_map_rect()
		_refresh_header_footer()
		_layout_hud()
		_rebuild_geometry()
		queue_redraw()


func refresh_state(schedule_result: Dictionary, ctx: Dictionary = {}) -> void:
	_schedule_result = schedule_result.duplicate(true)
	if not ctx.is_empty():
		_ctx = ctx.duplicate(true)
		_sync_ambient_from_ctx(_ctx)
	if _built:
		_refresh_header_footer()
		_rebuild_geometry()
		if _brief_panel.visible and not _selected_landmark.is_empty():
			_populate_brief_panel(_selected_landmark)
			_layout_brief_panel(_selected_landmark)
		queue_redraw()


func _load_texture_safe(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if ResourceLoader.exists(path):
		var loaded := ResourceLoader.load(path) as Texture2D
		if loaded != null:
			return loaded
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 12:
		return null
	var img := Image.new()
	var err: Error = ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = img.load_jpg_from_buffer(bytes)
	elif bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E:
		err = img.load_png_from_buffer(bytes)
	elif bytes[8] == 0x57 and bytes[9] == 0x45 and bytes[10] == 0x42 and bytes[11] == 0x50:
		err = img.load_webp_from_buffer(bytes)
	if err == OK:
		return ImageTexture.create_from_image(img)
	return null


func _sync_ambient_from_ctx(ctx: Dictionary) -> void:
	var preset := str(ctx.get("ambient_preset", "")).strip_edges()
	if preset.is_empty():
		var slot := str(ctx.get("time_slot", "any"))
		if slot == "morning":
			preset = "dawn"
		elif slot == "dusk":
			preset = "dusk"
		else:
			preset = "afternoon"
	_ambient_preset = preset


func set_ambient_preset(preset_id: String) -> void:
	_ambient_preset = preset_id.strip_edges()
	if _ambient_preset.is_empty():
		_ambient_preset = "afternoon"
	queue_redraw()


func get_ambient_preset() -> String:
	return _ambient_preset


func has_bg_texture() -> bool:
	return _bg_tex != null


func set_force_animate(enabled: bool) -> void:
	_force_animate = enabled


func set_current_landmark(landmark_id: String, animate: bool = false) -> void:
	if not _lm_index.has(landmark_id):
		return
	if not animate:
		_kill_move_tween()
		_current_landmark = landmark_id
		_player_norm_pos = _vec2_from_arr(_lm_index[landmark_id].get("pos", [0.5, 0.5]))
		_active_polyline = PackedVector2Array()
		_refresh_header_footer()
		queue_redraw()
		landmark_arrived.emit(landmark_id)
		return
	_move_to_landmark(landmark_id)


func _refresh_header_footer() -> void:
	if not _built:
		return
	_lbl_title.text = str(_map_data.get("title", "城镇坊市"))

	var year := int(_ctx.get("year", 1265))
	var month := int(_ctx.get("month", 1))
	var day := int(_ctx.get("day", 1))
	var monsoon_raw := str(_ctx.get("monsoon", "calm"))
	var monsoon_txt := "东北风" if monsoon_raw == "ne" else ("西南风" if monsoon_raw == "sw" else "平风")
	var war_raw := str(_ctx.get("war_status", "peace"))
	var war_txt := "戒严" if war_raw in ["besieged", "closed"] else ("戒备" if war_raw == "contested" else "太平")
	var slot_raw := str(_ctx.get("time_slot", "any"))
	var parts := ["%d年%d月%d日" % [year, month, day], monsoon_txt, war_txt]
	if slot_raw == "morning":
		parts.append("晨")
	elif slot_raw == "noon":
		parts.append("午")
	elif slot_raw == "dusk":
		parts.append("暮")
	_lbl_ctx.text = " · ".join(parts)

	if _ctx.has("tokens") and _ctx.has("tokens_max"):
		var ap_now := int(_ctx["tokens"])
		var ap_max := int(_ctx["tokens_max"])
		if ap_now <= 0:
			_lbl_tokens.text = "日暮筹尽 · 0/%d" % ap_max
			_lbl_tokens.add_theme_color_override("font_color", UiThemeRef.HONEY)
			_style_wait_highlight(_btn_wait_day, true)
		else:
			_lbl_tokens.text = "今日筹码 %d/%d" % [ap_now, ap_max]
			_lbl_tokens.add_theme_color_override("font_color", UiThemeRef.TIDE)
			_style_wait_highlight(_btn_wait_day, false)
		_lbl_tokens.visible = true
	else:
		_lbl_tokens.text = ""
		_lbl_tokens.visible = false
		_style_wait_highlight(_btn_wait_day, false)

	_btn_shore_back.visible = bool(_ctx.get("show_shore_back", false))

	var cur_name := str(_lm_index[_current_landmark].get("name", _current_landmark)) if _lm_index.has(_current_landmark) else "未停驻"
	var notice := str(_ctx.get("notice", "")).strip_edges()
	_lbl_location.text = ("己印停驻：%s　·　%s" % [cur_name, notice]) if not notice.is_empty() else ("己印停驻：%s" % cur_name)
	_update_debug_label()


func _update_debug_label() -> void:
	if not _built:
		return
	var drag_txt := ("拖拽中：%s" % _dragging_lm_id) if not _dragging_lm_id.is_empty() else "悬停空白读折点｜拖拽地标调位｜Ctrl+C 导出"
	_lbl_debug_cursor.text = "校准模式  cursor=[%.4f, %.4f]  %s" % [_cursor_norm.x, _cursor_norm.y, drag_txt]


func _rebuild_geometry() -> void:
	_lm_rects.clear()
	_lm_pin_centers.clear()
	_npc_hit_items.clear()
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return
	var k := _scale_k()
	var font := _get_font()
	var label_fs := int(round(12.0 * k))
	var pin_r := 14.0 * k
	var br := 11.0 * k

	for lm in _landmarks:
		if not (lm is Dictionary):
			continue
		var lm_id := str(lm.get("id", ""))
		if lm_id.is_empty():
			continue
		var lm_name := str(lm.get("name", lm_id))
		var pos_norm := _vec2_from_arr(lm.get("pos", [0.5, 0.5]))
		var center := norm_to_map(pos_norm)
		_lm_pin_centers[lm_id] = center

		var text_sz := font.get_string_size(lm_name, HORIZONTAL_ALIGNMENT_LEFT, -1, label_fs)
		var tag_w := clampf(text_sz.x + 14.0 * k, 58.0 * k, 138.0 * k)
		var tag_h := 21.0 * k
		var tag_rect := Rect2(center.x - tag_w * 0.5, center.y + pin_r + 2.0 * k, tag_w, tag_h)
		var pin_rect := Rect2(center.x - pin_r, center.y - pin_r, pin_r * 2.0, pin_r * 2.0)
		_lm_rects[lm_id] = pin_rect.merge(tag_rect)

		# 在场 NPC 气泡几何（最多 2 枚圆泡 + +N 徽章，右侧越界时翻至左侧）
		var npcs: Array = _npcs_at(lm_id)
		if npcs.is_empty():
			continue
		var vis_count := mini(npcs.size(), _MAX_VISIBLE_BUBBLES)
		var overflow := npcs.size() - vis_count
		var step := br * 2.0 + 2.0 * k
		var total_w := float(vis_count) * step + (step if overflow > 0 else 0.0)
		var flip_left := (center.x + 16.0 * k + total_w > map_rect.end.x - 8.0)

		for i in range(vis_count):
			var rec: Dictionary = npcs[i]
			var offset_x := (-16.0 * k - float(i) * step) if flip_left else (16.0 * k + float(i) * step)
			var bcenter := center + Vector2(offset_x, -18.0 * k)
			_npc_hit_items.append({
				"landmark_id": lm_id,
				"npc_id": str(rec.get("npc_id", "")),
				"is_overflow": false,
				"overflow_count": 0,
				"center": bcenter,
				"radius": br,
				"rect": Rect2(bcenter.x - br, bcenter.y - br, br * 2.0, br * 2.0),
				"record": rec,
			})
		if overflow > 0:
			var ov_offset_x := (-16.0 * k - float(vis_count) * step) if flip_left else (16.0 * k + float(vis_count) * step)
			var ocenter := center + Vector2(ov_offset_x, -18.0 * k)
			_npc_hit_items.append({
				"landmark_id": lm_id,
				"npc_id": "",
				"is_overflow": true,
				"overflow_count": overflow,
				"center": ocenter,
				"radius": br,
				"rect": Rect2(ocenter.x - br, ocenter.y - br, br * 2.0, br * 2.0),
				"record": {"overflow": overflow, "total": npcs.size()},
			})


func _npcs_at(lm_id: String) -> Array:
	var raw: Variant = _schedule_result.get(lm_id, [])
	if raw is Array:
		return raw
	return []


func _get_portrait_tex(npc_id: String) -> Texture2D:
	if npc_id.is_empty():
		return null
	if _portrait_cache.has(npc_id):
		return _portrait_cache[npc_id]
	var path := "res://assets/portraits/%s.png" % npc_id
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	_portrait_cache[npc_id] = tex
	return tex


func _draw() -> void:
	# 外框暖墨底
	draw_rect(Rect2(Vector2.ZERO, size), UiThemeRef.INK_SOLID, true)
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return
	var k := _scale_k()
	var font := _get_font()

	# 底图：正式界画 or 宋绢本程序灰盒
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, map_rect, false)
		draw_rect(map_rect.grow(-2.0), _SILK_BORDER_OUTER, false, 2.0)
		draw_rect(map_rect.grow(-7.0), Color(_SILK_BORDER_INNER, 0.72), false, 1.0)
	else:
		_draw_greybox_base(k, font)

	# 昼夜与烟雨氛围薄层（仅覆在底图上，绝不压暗路网、印章、气泡与 HUD）
	_draw_ambient_overlay(k)

	# 路网折线
	_draw_roads(k)

	# F9 校准安全区与 waypoints
	if _debug_calibration and OS.is_debug_build():
		_draw_debug_overlay(k, font)

	# 地标图钉与墨签
	_draw_landmarks(k, font)

	# 在场 NPC 气泡
	_draw_npc_bubbles(k, font)

	# 朱砂「己」印
	_draw_player_seal(k, font)


func _draw_dashed_polyline(pts: PackedVector2Array, color: Color, width: float, dash: float, gap: float) -> void:
	if pts.size() < 2:
		return
	var pattern_len := maxf(dash + gap, 1.0)
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := b - a
		var total := seg.length()
		if total <= 0.01:
			continue
		var dir := seg / total
		var d := 0.0
		while d < total:
			var end_d := minf(d + dash, total)
			draw_line(a + dir * d, a + dir * end_d, color, width, true)
			d += pattern_len


func _draw_greybox_base(k: float, font: Font) -> void:
	draw_rect(map_rect, _SILK_BG, true)
	# 双线绢边
	draw_rect(map_rect.grow(-2.0), _SILK_BORDER_OUTER, false, 2.0)
	draw_rect(map_rect.grow(-8.0), _SILK_BORDER_INNER, false, 1.0)

	# 郊区/城墙分区
	var zones: Variant = _map_data.get("greybox_zones", [])
	if zones is Array:
		for z in zones:
			if not (z is Dictionary):
				continue
			var r_arr: Variant = z.get("rect", [])
			if not (r_arr is Array and r_arr.size() >= 4):
				continue
			var tl := norm_to_map(Vector2(float(r_arr[0]), float(r_arr[1])))
			var br := norm_to_map(Vector2(float(r_arr[0]) + float(r_arr[2]), float(r_arr[1]) + float(r_arr[3])))
			var zrect := Rect2(tl, br - tl)
			var kind := str(z.get("kind", "wall"))
			var zlabel := str(z.get("label", ""))
			if kind == "wall":
				draw_rect(zrect, Color(0.88, 0.80, 0.64, 0.55), true)
				draw_rect(zrect, _WALL_INK, false, 2.5 * k)
				draw_rect(zrect.grow(-5.0 * k), _WALL_INK, false, 1.0 * k)
				# 四角城楼强调
				var cs := 10.0 * k
				for corner in [zrect.position, Vector2(zrect.end.x - cs, zrect.position.y), Vector2(zrect.position.x, zrect.end.y - cs), zrect.end - Vector2(cs, cs)]:
					draw_rect(Rect2(corner, Vector2(cs, cs)), _WALL_INK, false, 1.5 * k)
				if not zlabel.is_empty():
					draw_string(font, zrect.position + Vector2(12.0 * k, 20.0 * k), zlabel, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(13.0 * k)), _WALL_INK)
			else:
				draw_rect(zrect, _SUBURB_FILL, true)
				var loop := PackedVector2Array([zrect.position, Vector2(zrect.end.x, zrect.position.y), zrect.end, Vector2(zrect.position.x, zrect.end.y), zrect.position])
				_draw_dashed_polyline(loop, _SUBURB_LINE, 1.4 * k, 8.0 * k, 6.0 * k)
				if not zlabel.is_empty():
					draw_string(font, zrect.position + Vector2(8.0 * k, 18.0 * k), zlabel, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(12.0 * k)), _SUBURB_LINE)

	# 水系
	var waters: Variant = _map_data.get("waterways", [])
	if waters is Array:
		for w in waters:
			if not (w is Dictionary):
				continue
			var pts_raw: Variant = w.get("points", [])
			if not (pts_raw is Array and pts_raw.size() >= 2):
				continue
			var pts := PackedVector2Array()
			for p in pts_raw:
				pts.append(norm_to_map(_vec2_from_arr(p)))
			var wpx := maxf(float(w.get("width", 18.0)) * (map_rect.size.y / 1080.0), 4.0)
			draw_polyline(pts, _WATER_BANK, wpx + 4.0 * k, true)
			draw_polyline(pts, _WATER_FILL, wpx, true)
			var wlabel := str(w.get("label", ""))
			if not wlabel.is_empty():
				var lbl_pos := pts[pts.size() / 2] + Vector2(-36.0 * k, 5.0 * k)
				var lbl_col := Color("#F2E8CF")
				if str(w.get("id", "")) == "luoyangjiang":
					lbl_pos = pts[pts.size() - 1] + Vector2(-58.0 * k, -6.0 * k)
					lbl_col = _WATER_BANK
				draw_string(font, lbl_pos, wlabel, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(13.0 * k)), lbl_col)


func _draw_ambient_overlay(k: float) -> void:
	if _ambient_preset == "" or _ambient_preset == "afternoon":
		return
	match _ambient_preset:
		"dawn":
			draw_rect(map_rect, Color(0.86, 0.89, 0.90, 0.16), true)
			# 晨岚薄雾：上下远山与江面淡纱
			draw_rect(Rect2(map_rect.position, Vector2(map_rect.size.x, map_rect.size.y * 0.22)), Color(0.92, 0.94, 0.92, 0.16), true)
			draw_rect(Rect2(map_rect.position.x, map_rect.end.y - map_rect.size.y * 0.18, map_rect.size.x, map_rect.size.y * 0.18), Color(0.88, 0.92, 0.92, 0.14), true)
		"dusk":
			draw_rect(map_rect, Color(0.68, 0.36, 0.15, 0.22), true)
			draw_rect(Rect2(map_rect.position, Vector2(map_rect.size.x, map_rect.size.y * 0.28)), Color(0.82, 0.48, 0.22, 0.14), true)
			draw_rect(Rect2(map_rect.position.x, map_rect.end.y - map_rect.size.y * 0.24, map_rect.size.x, map_rect.size.y * 0.24), Color(0.18, 0.12, 0.08, 0.18), true)
		"mist_rain":
			draw_rect(map_rect, Color(0.32, 0.40, 0.46, 0.26), true)
			draw_rect(Rect2(map_rect.position, Vector2(map_rect.size.x, map_rect.size.y * 0.24)), Color(0.76, 0.82, 0.84, 0.14), true)
			if DisplayServer.get_name() != "headless":
				var rain_col := Color(0.86, 0.90, 0.92, 0.28)
				var cols := 28
				var rows := 6
				for ri in range(rows):
					for ci in range(cols):
						var rx := map_rect.position.x + map_rect.size.x * ((float(ci) + 0.35 + fmod(float(ri) * 0.29, 0.5)) / float(cols))
						var ry := map_rect.position.y + map_rect.size.y * ((float(ri) + 0.25 + fmod(float(ci) * 0.17, 0.6)) / float(rows))
						var p0 := Vector2(rx, ry)
						var p1 := p0 + Vector2(-9.0 * k, 28.0 * k)
						draw_line(p0, p1, rain_col, maxf(1.0, 1.1 * k), true)


func _draw_roads(k: float) -> void:
	var roads: Variant = _map_data.get("roads", [])
	if roads is Array:
		for edge in roads:
			if not (edge is Dictionary):
				continue
			var u := str(edge.get("from", ""))
			var v := str(edge.get("to", ""))
			if not _lm_index.has(u) or not _lm_index.has(v):
				continue
			var pts := PackedVector2Array()
			pts.append(norm_to_map(_vec2_from_arr(_lm_index[u].get("pos", [0.5, 0.5]))))
			var wps: Variant = edge.get("waypoints", [])
			if wps is Array:
				for wp in wps:
					pts.append(norm_to_map(_vec2_from_arr(wp)))
			pts.append(norm_to_map(_vec2_from_arr(_lm_index[v].get("pos", [0.5, 0.5]))))
			if _bg_tex != null:
				_draw_dashed_polyline(pts, Color(0.96, 0.91, 0.78, 0.78), 4.2 * k, 9.0 * k, 4.5 * k)
				_draw_dashed_polyline(pts, Color("#6E3D1C"), 2.2 * k, 8.0 * k, 5.0 * k)
			else:
				_draw_dashed_polyline(pts, _ROAD_OCHRE, 2.0 * k, 8.0 * k, 5.0 * k)

	if _active_polyline.size() >= 2:
		var mpts := PackedVector2Array()
		for p in _active_polyline:
			mpts.append(norm_to_map(p))
		if _bg_tex != null:
			draw_polyline(mpts, Color(0.98, 0.94, 0.84, 0.82), 5.6 * k, true)
		draw_polyline(mpts, _ROAD_ACTIVE, 3.2 * k, true)


func _draw_debug_overlay(k: float, font: Font) -> void:
	var tl := norm_to_map(Vector2(0.08, 0.12))
	var br := norm_to_map(Vector2(0.92, 0.86))
	var safe_loop := PackedVector2Array([tl, Vector2(br.x, tl.y), br, Vector2(tl.x, br.y), tl])
	_draw_dashed_polyline(safe_loop, _DEBUG_SAFE, 1.8 * k, 10.0 * k, 6.0 * k)
	draw_string(font, tl + Vector2(6.0 * k, -6.0 * k), "HUD 安全区 [0.08..0.92, 0.12..0.86]", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(12.0 * k)), _DEBUG_SAFE)

	# 顶部与底部 HUD 参考线
	var top_line_y := _top_bar.position.y + _top_bar.size.y
	var bot_line_y := _bottom_bar.position.y
	draw_line(Vector2(map_rect.position.x, top_line_y), Vector2(map_rect.end.x, top_line_y), Color(0.69, 0.19, 0.16, 0.45), 1.0, true)
	draw_line(Vector2(map_rect.position.x, bot_line_y), Vector2(map_rect.end.x, bot_line_y), Color(0.69, 0.19, 0.16, 0.45), 1.0, true)

	# 路网 waypoints 菱形标记
	var roads: Variant = _map_data.get("roads", [])
	if roads is Array:
		for edge in roads:
			if not (edge is Dictionary):
				continue
			var wps: Variant = edge.get("waypoints", [])
			if not (wps is Array):
				continue
			for wp in wps:
				var wn := _vec2_from_arr(wp)
				var mp := norm_to_map(wn)
				var ds := 5.5 * k
				var diamond := PackedVector2Array([
					mp + Vector2(0, -ds),
					mp + Vector2(ds, 0),
					mp + Vector2(0, ds),
					mp + Vector2(-ds, 0),
				])
				draw_colored_polygon(diamond, _DEBUG_WP)
				draw_string(font, mp + Vector2(8.0 * k, 4.0 * k), "%.2f,%.2f" % [wn.x, wn.y], HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * k)), _DEBUG_WP)


func _draw_landmarks(k: float, font: Font) -> void:
	var pin_r := 14.0 * k
	var glyph_fs := int(round(14.0 * k))
	var label_fs := int(round(12.0 * k))

	for lm in _landmarks:
		if not (lm is Dictionary):
			continue
		var lm_id := str(lm.get("id", ""))
		if not _lm_pin_centers.has(lm_id):
			continue
		var center: Vector2 = _lm_pin_centers[lm_id]
		var full_rect: Rect2 = _lm_rects[lm_id]
		var icon_kind := str(lm.get("icon_kind", "lane"))
		var fill_col: Color = _ICON_COLORS.get(icon_kind, _ICON_COLORS["lane"])
		var glyph: String = _ICON_GLYPHS.get(icon_kind, "坊")
		var is_sel := (lm_id == _selected_landmark)
		var is_hov := (_hover_kind == "landmark" and _hover_lm_id == lm_id)

		if is_sel or is_hov:
			draw_circle(center, pin_r + 4.5 * k, Color(0.85, 0.69, 0.29, 0.45 if is_sel else 0.30))

		draw_circle(center, pin_r, fill_col)
		draw_arc(center, pin_r, 0.0, TAU, 24, _BADGE_BORDER if is_sel else _BADGE_TEXT, (2.2 if is_sel else 1.5) * k, true)

		var g_sz := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_fs)
		draw_string(font, center + Vector2(-g_sz.x * 0.5, glyph_fs * 0.35), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_fs, _BADGE_TEXT)

		# 特殊坊市 / 战时戒严角点（不撑大包围盒）
		var sp_state: Dictionary = TownNpcSchedulerScript.eval_special_open(lm, _ctx)
		if bool(sp_state.get("siege_closed", false)):
			draw_circle(center + Vector2(-pin_r * 0.72, -pin_r * 0.72), 4.0 * k, _SEAL_RED)
		elif bool(sp_state.get("has_special", false)):
			draw_circle(center + Vector2(-pin_r * 0.72, -pin_r * 0.72), 4.0 * k, _SEAL_GOLD if bool(sp_state.get("open", false)) else Color("#7A7064"))

		# 下方墨签
		var lm_name := str(lm.get("name", lm_id))
		var tag_y := center.y + pin_r + 2.0 * k
		var tag_h := 21.0 * k
		var tag_rect := Rect2(full_rect.position.x, tag_y, full_rect.size.x, tag_h)
		draw_rect(tag_rect, _BADGE_BG, true)
		draw_rect(tag_rect, _BADGE_BORDER if is_sel or is_hov else Color(0.79, 0.63, 0.29, 0.55), false, (1.6 if is_sel else 1.0) * k)
		draw_string(
			font,
			Vector2(tag_rect.position.x, tag_rect.position.y + tag_h * 0.72),
			lm_name,
			HORIZONTAL_ALIGNMENT_CENTER,
			tag_rect.size.x,
			label_fs,
			_BADGE_TEXT
		)


func _draw_npc_bubbles(k: float, font: Font) -> void:
	var fs := int(round(11.0 * k))
	for item in _npc_hit_items:
		var center: Vector2 = item["center"]
		var r: float = float(item["radius"])
		if bool(item["is_overflow"]):
			draw_circle(center, r, Color("#241F19"))
			draw_arc(center, r, 0.0, TAU, 20, _BADGE_BORDER, 1.5 * k, true)
			var ov_txt := "+%d" % int(item["overflow_count"])
			var sz := font.get_string_size(ov_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, center + Vector2(-sz.x * 0.5, fs * 0.36), ov_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _BADGE_BORDER)
			continue

		var rec: Dictionary = item["record"]
		var nid := str(item["npc_id"])
		var layer := str(rec.get("layer", "resident"))
		var pinned := bool(rec.get("pinned", false))
		var ring_col: Color = _SEAL_RED if pinned else _LAYER_BADGE_COLORS.get(layer, _BADGE_BORDER)
		var tex := _get_portrait_tex(nid)

		draw_circle(center, r + 1.0 * k, Color(0.08, 0.07, 0.06, 0.90))
		if tex != null:
			var inner := r * 1.62
			draw_texture_rect(tex, Rect2(center - Vector2(inner * 0.5, inner * 0.5), Vector2(inner, inner)), false)
		else:
			draw_circle(center, r, _LAYER_BADGE_COLORS.get(layer, Color("#5C5247")))
			var nname := str(rec.get("name", nid))
			var ch := nname.substr(0, 1) if not nname.is_empty() else "人"
			var ch_sz := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			draw_string(font, center + Vector2(-ch_sz.x * 0.5, fs * 0.36), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _BADGE_TEXT)

		draw_arc(center, r, 0.0, TAU, 20, ring_col, (2.2 if pinned else 1.6) * k, true)


func _draw_player_seal(k: float, font: Font) -> void:
	if _lm_index.is_empty():
		return
	var base := norm_to_map(_player_norm_pos)
	var draw_pt := base if _moving else (base + Vector2(-20.0 * k, -14.0 * k))
	var half := 10.5 * k
	var rect := Rect2(draw_pt - Vector2(half, half), Vector2(half * 2.0, half * 2.0))
	draw_rect(rect.grow(3.0 * k), Color(0.69, 0.19, 0.16, 0.28), true)
	draw_rect(rect, _SEAL_RED, true)
	draw_rect(rect, _BADGE_TEXT, false, 1.5 * k)
	var fs := int(round(13.0 * k))
	var txt := "己"
	var sz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_string(font, draw_pt + Vector2(-sz.x * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, _BADGE_TEXT)


func _kill_move_tween() -> void:
	if _move_tween != null and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null
	_moving = false


func _nearest_landmark_to(norm_pt: Vector2) -> String:
	var best_id := ""
	var best_d := 999999.0
	for lm_id in _lm_index.keys():
		var p := _vec2_from_arr(_lm_index[lm_id].get("pos", [0.5, 0.5]))
		var d := norm_pt.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best_id = str(lm_id)
	return best_id


func _move_to_landmark(target_id: String) -> void:
	if not _lm_index.has(target_id) or _graph == null:
		return
	var target_pos := _vec2_from_arr(_lm_index[target_id].get("pos", [0.5, 0.5]))
	if not _moving and target_id == _current_landmark:
		_player_norm_pos = target_pos
		_active_polyline = PackedVector2Array()
		queue_redraw()
		landmark_arrived.emit(target_id)
		return

	var was_moving := _moving
	_kill_move_tween()

	var poly := PackedVector2Array()
	if was_moving:
		var nearest := _nearest_landmark_to(_player_norm_pos)
		poly.append(_player_norm_pos)
		if not nearest.is_empty():
			var tail: PackedVector2Array = _graph.find_polyline(nearest, target_id)
			for p in tail:
				if poly[poly.size() - 1].distance_to(p) >= 0.0001:
					poly.append(p)
		else:
			poly.append(target_pos)
	else:
		var start_id := _current_landmark if _lm_index.has(_current_landmark) else _nearest_landmark_to(_player_norm_pos)
		poly = _graph.find_polyline(start_id, target_id)
		if poly.is_empty():
			poly = PackedVector2Array([_player_norm_pos, target_pos])

	_active_polyline = poly

	if DisplayServer.get_name() == "headless" and not _force_animate:
		_player_norm_pos = target_pos
		_current_landmark = target_id
		_moving = false
		_active_polyline = PackedVector2Array()
		_refresh_header_footer()
		queue_redraw()
		landmark_arrived.emit(target_id)
		return

	var total_len := 0.0
	for i in range(poly.size() - 1):
		total_len += poly[i].distance_to(poly[i + 1])
	if total_len < 0.0005:
		_player_norm_pos = target_pos
		_current_landmark = target_id
		_moving = false
		_active_polyline = PackedVector2Array()
		_refresh_header_footer()
		queue_redraw()
		landmark_arrived.emit(target_id)
		return

	var total_dur := clampf(total_len / _MOVE_SPEED_NORM_PER_SEC, _MOVE_MIN_SEC, _MOVE_MAX_SEC)
	_player_norm_pos = poly[0]
	_moving = true
	_move_tween = create_tween()
	_move_tween.set_trans(Tween.TRANS_SINE)
	_move_tween.set_ease(Tween.EASE_IN_OUT)
	for i in range(poly.size() - 1):
		var seg_len := poly[i].distance_to(poly[i + 1])
		if seg_len <= 0.0001:
			continue
		var seg_dur := maxf(total_dur * (seg_len / total_len), 0.01)
		_move_tween.tween_property(self, "_player_norm_pos", poly[i + 1], seg_dur)
	_move_tween.finished.connect(func() -> void:
		_player_norm_pos = target_pos
		_current_landmark = target_id
		_moving = false
		_active_polyline = PackedVector2Array()
		_refresh_header_footer()
		queue_redraw()
		landmark_arrived.emit(target_id)
	)
	queue_redraw()


func select_landmark(lm_id: String, open_brief_panel: bool = true) -> void:
	if not _lm_index.has(lm_id):
		return
	_selected_landmark = lm_id
	landmark_selected.emit(lm_id)
	_move_to_landmark(lm_id)
	if open_brief_panel and _built:
		_populate_brief_panel(lm_id)
		_brief_panel.visible = true
		_layout_brief_panel(lm_id)
	queue_redraw()


func close_brief() -> void:
	if not _built:
		return
	var was_open := _brief_panel.visible
	_brief_panel.visible = false
	_selected_landmark = ""
	queue_redraw()
	if was_open:
		brief_closed.emit()


func _populate_brief_panel(lm_id: String) -> void:
	for c in _brief_content.get_children():
		_brief_content.remove_child(c)
		c.queue_free()

	var lm: Dictionary = _lm_index[lm_id]
	var f := _get_font()
	_brief_title.text = str(lm.get("name", lm_id))

	var sp: Dictionary = TownNpcSchedulerScript.eval_special_open(lm, _ctx)
	var siege_closed := bool(sp.get("siege_closed", false))
	if siege_closed:
		_brief_stamp_row.visible = true
		_brief_stamp_label.text = "【战时戒严】非城防商市暂闭"
		_brief_stamp_label.add_theme_color_override("font_color", UiThemeRef.PAPER_CINNABAR)
	elif bool(sp.get("has_special", false)):
		_brief_stamp_row.visible = true
		if bool(sp.get("open", false)):
			_brief_stamp_label.text = "【当期开放】%s" % str(sp.get("label", ""))
			_brief_stamp_label.add_theme_color_override("font_color", UiThemeRef.PAPER_MOSS)
		else:
			_brief_stamp_label.text = "【%s】%s" % [str(sp.get("stamp", "未逢期")), str(sp.get("label", ""))]
			_brief_stamp_label.add_theme_color_override("font_color", UiThemeRef.PAPER_HONEY)
	else:
		_brief_stamp_row.visible = false

	var fac_labels: Dictionary = _meta_labels.get("facilities", {})
	var dist_labels: Dictionary = _meta_labels.get("districts", {})
	var done_map: Dictionary = _ctx.get("daily_done", {}) if (_ctx.get("daily_done", {}) is Dictionary) else {}
	var has_ap := (not _ctx.has("tokens")) or (int(_ctx.get("tokens", 3)) > 0)

	# 轮开专市（仅当 landmark.special_open 非空，单层一级入口）
	if bool(sp.get("has_special", false)):
		_add_brief_section("轮开专市", f)
		var sp_label := str(sp.get("label", "专市"))
		var sp_btn := Button.new()
		sp_btn.name = "Special_%s" % lm_id
		sp_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sp_btn.custom_minimum_size = Vector2(0, 34)
		sp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sp_done := bool(done_map.get("special_open:" + lm_id, false))
		var sp_disabled := siege_closed or (not bool(sp.get("open", false))) or sp_done or (not has_ap)
		if siege_closed:
			sp_btn.text = "%s（战时戒严）" % sp_label
			sp_btn.tooltip_text = "战时戒严，此市暂闭。"
		elif not bool(sp.get("open", false)):
			sp_btn.text = "%s（%s）" % [sp_label, str(sp.get("stamp", "未逢期"))]
			sp_btn.tooltip_text = "未逢市期，待时而开。"
		elif sp_done:
			sp_btn.text = "%s（今日已赴）" % sp_label
			sp_btn.tooltip_text = "今日已赴此市，明日再来。"
		elif not has_ap:
			sp_btn.text = "%s（日暮筹尽）" % sp_label
			sp_btn.tooltip_text = "日暮筹尽，明日再赴。"
		else:
			sp_btn.text = "%s · 耗 1 筹" % sp_label
			sp_btn.tooltip_text = "赴%s一游（耗 1 筹，每日一次）。" % sp_label
		sp_btn.disabled = sp_disabled
		_style_brief_btn(sp_btn, not sp_disabled, sp_disabled)
		sp_btn.pressed.connect(func() -> void: special_event_requested.emit(lm_id))
		_brief_content.add_child(sp_btn)

	# 设施入口（单层平铺）
	var fac_ids: Array = lm.get("facility_ids", [])
	if not fac_ids.is_empty():
		_add_brief_section("设施入口", f)
		for raw_fid in fac_ids:
			var fid := str(raw_fid)
			var meta: Dictionary = fac_labels.get(fid, {})
			var title := str(meta.get("title", fid))
			var sub := str(meta.get("subtitle", ""))
			var btn := Button.new()
			btn.name = "Fac_%s" % fid
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 34)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if siege_closed:
				btn.text = "%s（戒严闭门）" % title
				btn.disabled = true
			else:
				btn.text = ("%s · %s" % [title, sub]) if not sub.is_empty() else title
			btn.tooltip_text = sub if not sub.is_empty() else title
			_style_brief_btn(btn, false, siege_closed)
			btn.pressed.connect(func() -> void: facility_requested.emit(fid, lm_id))
			_brief_content.add_child(btn)

	# 城区热区（单层平铺）
	var dist_ids: Array = lm.get("district_ids", [])
	if not dist_ids.is_empty():
		_add_brief_section("城区热区", f)
		for raw_did in dist_ids:
			var did := str(raw_did)
			var dmeta: Dictionary = dist_labels.get(did, {})
			var dname := str(dmeta.get("name", did))
			var btn := Button.new()
			btn.name = "Dist_%s" % did
			btn.text = dname
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 34)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.tooltip_text = "进入城区：%s" % dname
			_style_brief_btn(btn, false, false)
			btn.pressed.connect(func() -> void: district_requested.emit(did, lm_id))
			_brief_content.add_child(btn)

	# 在场人物（完整列出全部，不截断）
	var npcs: Array = _npcs_at(lm_id)
	_add_brief_section("在场人物（%d）" % npcs.size(), f)
	if npcs.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "此刻未见熟人驻足。"
		empty_lbl.add_theme_font_override("font", f)
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", UiThemeRef.PAPER_DIM)
		_brief_content.add_child(empty_lbl)
	else:
		for raw_rec in npcs:
			if not (raw_rec is Dictionary):
				continue
			var rec: Dictionary = raw_rec
			var nid := str(rec.get("npc_id", ""))
			var nname := str(rec.get("name", nid))
			var status := str(rec.get("status", ""))
			var badge := str(rec.get("badge", ""))
			var line := ("%s［%s］" % [nname, badge]) if not badge.is_empty() else nname
			if (not bool(rec.get("pinned", false))) and bool(done_map.get("npc_deep:" + nid, false)):
				line += "（今日已叙）"
			if not status.is_empty():
				line += " · %s" % status
			var btn := Button.new()
			btn.name = "Npc_%s" % nid
			btn.text = line
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn.custom_minimum_size = Vector2(0, 34)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.tooltip_text = ("%s：%s" % [nname, status]) if not status.is_empty() else nname
			_style_brief_btn(btn, bool(rec.get("pinned", false)), false)
			btn.pressed.connect(func() -> void: npc_requested.emit(nid, lm_id))
			_brief_content.add_child(btn)


func _add_brief_section(text: String, f: Font) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", f)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", UiThemeRef.PAPER_DIM)
	_brief_content.add_child(lbl)


func _style_brief_btn(btn: Button, accent: bool, is_disabled: bool) -> void:
	var f := _get_font()
	btn.add_theme_font_override("font", f)
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", UiThemeRef.SEAL_TEXT if accent else UiThemeRef.TEXT)
	btn.add_theme_color_override("font_hover_color", UiThemeRef.SEAL_TEXT if accent else UiThemeRef.GOLD_HI)
	btn.add_theme_color_override("font_disabled_color", Color("#9B8E7A"))
	var mk := func(bg: Color, bd: Color) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = bd
		s.set_border_width_all(1)
		s.set_corner_radius_all(2)
		s.content_margin_left = 10
		s.content_margin_right = 10
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		return s
	if is_disabled:
		btn.add_theme_stylebox_override("disabled", mk.call(Color(0.20, 0.18, 0.16, 0.85), Color("#6B6155")))
	elif accent:
		btn.add_theme_stylebox_override("normal", mk.call(UiThemeRef.SEAL, UiThemeRef.GOLD))
		btn.add_theme_stylebox_override("hover", mk.call(UiThemeRef.SEAL_HI, UiThemeRef.GOLD_HI))
		btn.add_theme_stylebox_override("pressed", mk.call(Color("#8F2520"), UiThemeRef.GOLD))
	else:
		btn.add_theme_stylebox_override("normal", mk.call(Color(0.11, 0.095, 0.08, 0.94), Color("#9B7E42")))
		btn.add_theme_stylebox_override("hover", mk.call(Color(0.19, 0.165, 0.13, 0.98), UiThemeRef.GOLD_HI))
		btn.add_theme_stylebox_override("pressed", mk.call(Color(0.08, 0.07, 0.055, 0.98), UiThemeRef.GOLD))


func _layout_brief_panel(lm_id: String) -> void:
	if not _built or not _lm_index.has(lm_id):
		return
	var lm_pos := _vec2_from_arr(_lm_index[lm_id].get("pos", [0.5, 0.5]))
	var pw := clampf(map_rect.size.x * 0.27, 290.0, 356.0)
	var x := (map_rect.position.x + 16.0) if lm_pos.x >= 0.5 else (map_rect.end.x - pw - 16.0)
	var top_edge := _top_bar.position.y + _top_bar.size.y + (40.0 if _debug_bar.visible else 10.0)
	var max_h := maxf(_bottom_bar.position.y - top_edge - 10.0, 140.0)
	var est_h := 112.0 + float(_brief_content.get_child_count()) * 42.0
	if _brief_stamp_row.visible:
		est_h += 24.0
	var ph := clampf(maxf(_brief_panel.get_combined_minimum_size().y, est_h), 180.0, max_h)
	_brief_panel.position = Vector2(x, top_edge)
	_brief_panel.size = Vector2(pw, ph)


func _hit_test_npc(pt: Vector2) -> Dictionary:
	for i in range(_npc_hit_items.size() - 1, -1, -1):
		var item: Dictionary = _npc_hit_items[i]
		var center: Vector2 = item["center"]
		var r: float = float(item["radius"])
		if pt.distance_to(center) <= r + 3.0:
			return item
	return {}


func _hit_test_landmark(pt: Vector2) -> String:
	var best := ""
	for lm in _landmarks:
		if not (lm is Dictionary):
			continue
		var lm_id := str(lm.get("id", ""))
		if _lm_rects.has(lm_id) and (_lm_rects[lm_id] as Rect2).has_point(pt):
			best = lm_id
	return best


func _clear_hover() -> void:
	_hover_kind = ""
	_hover_lm_id = ""
	_hover_npc_id = ""
	if _built:
		_hover_chip.visible = false
	queue_redraw()


func _update_hover(pt: Vector2) -> void:
	var npc_hit := _hit_test_npc(pt)
	if not npc_hit.is_empty():
		var lm_id := str(npc_hit["landmark_id"])
		if bool(npc_hit["is_overflow"]):
			_hover_kind = "landmark"
			_hover_lm_id = lm_id
			_hover_npc_id = ""
			_hover_label.text = "另有 %d 位在场，点击地标查看全部" % int(npc_hit["overflow_count"])
		else:
			var rec: Dictionary = npc_hit["record"]
			_hover_kind = "npc"
			_hover_lm_id = lm_id
			_hover_npc_id = str(npc_hit["npc_id"])
			var status := str(rec.get("status", ""))
			_hover_label.text = ("%s · %s" % [rec.get("name", _hover_npc_id), status]) if not status.is_empty() else str(rec.get("name", _hover_npc_id))
		_place_hover_chip(pt)
		queue_redraw()
		return

	var lm_id := _hit_test_landmark(pt)
	if not lm_id.is_empty():
		_hover_kind = "landmark"
		_hover_lm_id = lm_id
		_hover_npc_id = ""
		var lm: Dictionary = _lm_index[lm_id]
		var npcs := _npcs_at(lm_id)
		_hover_label.text = ("%s（%d 人在场）" % [lm.get("name", lm_id), npcs.size()]) if not npcs.is_empty() else str(lm.get("name", lm_id))
		_place_hover_chip(pt)
		queue_redraw()
		return

	_clear_hover()


func _place_hover_chip(pt: Vector2) -> void:
	_hover_chip.visible = true
	var sz := _hover_chip.get_combined_minimum_size()
	var x := clampf(pt.x + 14.0, map_rect.position.x + 8.0, map_rect.end.x - sz.x - 8.0)
	var y := clampf(pt.y - sz.y - 10.0, map_rect.position.y + 8.0, map_rect.end.y - sz.y - 8.0)
	_hover_chip.position = Vector2(x, y)
	_hover_chip.size = sz


func click_blank_at(pt: Vector2) -> void:
	if _hit_test_npc(pt).is_empty() and _hit_test_landmark(pt).is_empty():
		close_brief()


func set_debug_calibration_enabled(enabled: bool) -> void:
	if not OS.is_debug_build() and enabled:
		return
	_debug_calibration = enabled
	_dragging_lm_id = ""
	if _built:
		_debug_bar.visible = _debug_calibration
		_update_debug_label()
		if _brief_panel.visible and not _selected_landmark.is_empty():
			_layout_brief_panel(_selected_landmark)
	queue_redraw()


func is_debug_calibration_enabled() -> bool:
	return _debug_calibration and OS.is_debug_build()


func drag_landmark_to_map_pos(lm_id: String, map_pt: Vector2) -> Vector2:
	if not _lm_index.has(lm_id):
		return Vector2.ZERO
	var norm := map_to_norm(map_pt)
	var clamped := Vector2(
		snappedf(clampf(norm.x, 0.04, 0.96), 0.0001),
		snappedf(clampf(norm.y, 0.04, 0.96), 0.0001)
	)
	_lm_index[lm_id]["pos"] = [clamped.x, clamped.y]
	if lm_id == _current_landmark and not _moving:
		_player_norm_pos = clamped
	_graph = TownRoadGraphScript.build(_map_data)
	_rebuild_geometry()
	if _brief_panel.visible and _selected_landmark == lm_id:
		_layout_brief_panel(lm_id)
	queue_redraw()
	return clamped


func export_calibration_json() -> String:
	var out_lms: Array = []
	for lm in _landmarks:
		if not (lm is Dictionary):
			continue
		var p := _vec2_from_arr(lm.get("pos", [0.0, 0.0]))
		out_lms.append({
			"id": str(lm.get("id", "")),
			"pos": [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)],
		})
	var payload := {
		"port_id": str(_map_data.get("port_id", "")),
		"canvas_size": [int(_canvas_size.x), int(_canvas_size.y)],
		"coord_space": str(_map_data.get("coord_space", "normalized_texture_local")),
		"landmarks": out_lms,
		"roads": _map_data.get("roads", []),
	}
	var text := JSON.stringify(payload, "  ")
	print(text)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(text)
	calibration_exported.emit(text)
	return text


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			close_brief()
			accept_event()
			return
		if ke.keycode == KEY_F9 and OS.is_debug_build():
			set_debug_calibration_enabled(not _debug_calibration)
			accept_event()
			return
		if ke.keycode == KEY_C and ke.ctrl_pressed and _debug_calibration and OS.is_debug_build():
			export_calibration_json()
			accept_event()
			return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_hover_pos = mm.position
		_cursor_norm = map_to_norm(mm.position)
		if _debug_calibration and not _dragging_lm_id.is_empty():
			drag_landmark_to_map_pos(_dragging_lm_id, mm.position)
			_update_debug_label()
			accept_event()
			return
		if _debug_calibration:
			_update_debug_label()
		_update_hover(mm.position)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if not mb.pressed:
			if not _dragging_lm_id.is_empty():
				_dragging_lm_id = ""
				_update_debug_label()
				accept_event()
			return

		if _debug_calibration and OS.is_debug_build():
			var drag_hit := _hit_test_landmark(mb.position)
			if not drag_hit.is_empty():
				_dragging_lm_id = drag_hit
				_update_debug_label()
				accept_event()
				return

		var npc_hit := _hit_test_npc(mb.position)
		if not npc_hit.is_empty():
			if bool(npc_hit["is_overflow"]):
				select_landmark(str(npc_hit["landmark_id"]), true)
			else:
				npc_requested.emit(str(npc_hit["npc_id"]), str(npc_hit["landmark_id"]))
			accept_event()
			return

		var lm_hit := _hit_test_landmark(mb.position)
		if not lm_hit.is_empty():
			select_landmark(lm_hit, true)
			accept_event()
			return

		click_blank_at(mb.position)
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE and _brief_panel.visible:
			close_brief()
			get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_F9 and OS.is_debug_build():
			set_debug_calibration_enabled(not _debug_calibration)
			get_viewport().set_input_as_handled()


# --- 只读测试与布局辅助接口 ---

func get_top_bar_rect() -> Rect2:
	return Rect2(_top_bar.position, _top_bar.size) if _built else Rect2()


func get_bottom_bar_rect() -> Rect2:
	return Rect2(_bottom_bar.position, _bottom_bar.size) if _built else Rect2()


func get_brief_rect() -> Rect2:
	return Rect2(_brief_panel.position, _brief_panel.size) if (_built and _brief_panel.visible) else Rect2()


func get_landmark_rect(lm_id: String) -> Rect2:
	return _lm_rects.get(lm_id, Rect2())


func get_all_landmark_rects() -> Dictionary:
	return _lm_rects.duplicate(true)


func get_npc_bubble_rects() -> Array:
	var out: Array = []
	for item in _npc_hit_items:
		out.append({
			"landmark_id": str(item["landmark_id"]),
			"npc_id": str(item["npc_id"]),
			"is_overflow": bool(item["is_overflow"]),
			"overflow_count": int(item["overflow_count"]),
			"rect": item["rect"],
		})
	return out


func get_landmark_norm_pos(lm_id: String) -> Vector2:
	if not _lm_index.has(lm_id):
		return Vector2.ZERO
	return _vec2_from_arr(_lm_index[lm_id].get("pos", [0.0, 0.0]))


func get_player_norm_pos() -> Vector2:
	return _player_norm_pos


func get_player_map_pos() -> Vector2:
	return norm_to_map(_player_norm_pos)


func is_moving() -> bool:
	return _moving


func is_brief_open() -> bool:
	return _built and _brief_panel.visible


func get_selected_landmark() -> String:
	return _selected_landmark


func get_brief_panel_node() -> Control:
	return _brief_panel
