class_name CompassWidget
extends Control
## 宋式二十四山向动态水罗盘（针盘）及紧贴下缘的航法三策拨签。
## 纯表现层、零 autoload 依赖，可脱离主场景独立实例化与单跑。
## 外部通过数据注入接口喂入航向、季风、航法与航行状态；切换拨签仅发 signal，不写入任何全局状态。

signal course_order_selected(order: int)

## 与 Voyage.CourseOrder 数值精确对齐（不直接引用 autoload）
const ORDER_RUMB := 0
const ORDER_OFFSHORE := 1
const ORDER_COAST := 2

## 自正北顺时针每 15° 一向（宋元二十四山向）
const COMPASS_24 := [
	"子", "癸", "丑", "艮", "寅", "甲", "卯", "乙",
	"辰", "巽", "巳", "丙", "午", "丁", "未", "坤",
	"申", "庚", "酉", "辛", "戌", "乾", "亥", "壬",
]

const WIDGET_SIZE := Vector2(180.0, 232.0)
const DIAL_CENTER := Vector2(90.0, 88.0)
const DIAL_RADIUS := 74.0
const INNER_RIM_RADIUS := 71.2
const RING_OUTER_INNER := 56.5
const RING_MID_INNER := 41.0
const POOL_RADIUS := 24.5
const WIND_ARC_RADIUS := 80.0
const WIND_ARC_OUTER := 82.8
const CAPTION_BASELINE_Y := 190.0
const ORDER_ROW_POS := Vector2(3.0, 199.0)
const ORDER_ROW_SIZE := Vector2(174.0, 28.0)

## 宋画矿物色系（克制低饱和，严禁高饱和红绿灯色）
const COL_INK := Color(0.155, 0.133, 0.106, 1.0)
const COL_INK_DIM := Color(0.24, 0.21, 0.17, 0.72)
const COL_SILK := Color(0.914, 0.855, 0.725, 0.95)
const COL_SILK_EDGE := Color(0.835, 0.765, 0.620, 0.96)
const COL_CINNABAR := Color(0.643, 0.196, 0.161, 1.0)
const COL_AZURITE := Color(0.184, 0.380, 0.498, 1.0)
const COL_BRONZE := Color(0.32, 0.27, 0.20, 1.0)

## 顺 / 横 / 顶 / 无定风克制宋画色阶（饱和度均低于 0.72）
const COL_WIND_FAIR := Color(0.18, 0.45, 0.40, 1.0)
const COL_WIND_BEAM := Color(0.66, 0.49, 0.20, 1.0)
const COL_WIND_FOUL := Color(0.62, 0.22, 0.18, 1.0)
const COL_WIND_CALM := Color(0.45, 0.41, 0.35, 1.0)

## 三策刻度带高亮色
const COL_BAND_COAST := Color(0.22, 0.45, 0.38, 1.0)
const COL_BAND_RUMB := Color(0.68, 0.50, 0.22, 1.0)
const COL_BAND_OFFSHORE := Color(0.16, 0.35, 0.49, 1.0)

const ORDER_SPECS := [
	[ORDER_COAST, "傍岸"],
	[ORDER_RUMB, "针路"],
	[ORDER_OFFSHORE, "外洋"],
]

const _BODY_FONT_PATH := "res://assets/fonts/LXGWWenKai-Medium.ttf"

var _body_font: Font
var _title_font: Font
var _has_course: bool = false
var _target_bearing: float = 0.0
var _base_bearing: float = 0.0
var _display_bearing: float = 0.0
var _vel_deg: float = 0.0
var _wobble_t: float = 0.0
var _wobble_amp: float = 0.0
var _force_wobble: bool = false
var _monsoon_state: String = "calm"
var _wind_bearing_deg: float = -1.0
var _monsoon_strength: float = 0.3
var _is_sailing: bool = false
var _course_order: int = ORDER_RUMB
var _orders_disabled: bool = false

var _order_row: HBoxContainer
var _order_buttons: Array[Button] = []
var _order_tooltips: Dictionary = {}


func _init() -> void:
	name = "CompassWidget"
	custom_minimum_size = WIDGET_SIZE
	size = WIDGET_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_order_row()


func _ready() -> void:
	_ensure_order_row()
	_sync_order_ui()
	queue_redraw()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	if not _wobble_enabled():
		return
	step_motion(delta)


## 注入正文与标题字体；未注入时自动懒加载文楷并回落 ThemeDB 默认字体
func set_fonts(body_font: Font, title_font: Font = null) -> void:
	_body_font = body_font
	_title_font = title_font if title_font != null else body_font
	_apply_button_fonts()
	queue_redraw()


## 设置目标航向角（度，正北 0° 顺时针）；headless 且未开 force_wobble、或首次设航向时瞬时对齐
func set_course(bearing_deg: float, has_course: bool = true) -> void:
	var norm := fposmod(bearing_deg, 360.0)
	var was_has_course := _has_course
	var changed := (was_has_course != has_course) or (absf(rad_to_deg(angle_difference(deg_to_rad(_target_bearing), deg_to_rad(norm)))) > 0.01)
	_has_course = has_course
	_target_bearing = norm
	if not has_course or not was_has_course or not _wobble_enabled():
		_base_bearing = norm
		_display_bearing = norm
		_vel_deg = 0.0
		_wobble_amp = 0.0
	if changed:
		queue_redraw()


## 设置当前季风状态："ne" / "sw" / "calm"；wind_bearing_deg 为风吹向的方位角（NE=225°, SW=45°, 无风=-1°）
func set_monsoon(state: String, wind_bearing_deg: float, strength: float = 0.8) -> void:
	var s := state
	if s != "ne" and s != "sw":
		s = "calm"
	var clamped_strength := clampf(strength, 0.0, 1.0)
	var wb := wind_bearing_deg if s != "calm" else -1.0
	var changed := (_monsoon_state != s) or (absf(_wind_bearing_deg - wb) > 0.01) or (absf(_monsoon_strength - clamped_strength) > 0.01)
	_monsoon_state = s
	_wind_bearing_deg = wb
	_monsoon_strength = clamped_strength
	if changed:
		queue_redraw()


## 设置行船状态：行船时在有窗口或显式 force_wobble 下启用轻柔水波微颤
func set_sailing(is_sailing: bool) -> void:
	if _is_sailing == is_sailing:
		return
	_is_sailing = is_sailing
	if not _wobble_enabled():
		_base_bearing = _target_bearing
		_display_bearing = _target_bearing
		_vel_deg = 0.0
		_wobble_amp = 0.0
	queue_redraw()


## 设置当前航法（0=针路, 1=外洋, 2=傍岸）并同步拨签与刻度带高亮
func set_course_order(order: int) -> void:
	var valid := order if (order == ORDER_RUMB or order == ORDER_OFFSHORE or order == ORDER_COAST) else ORDER_RUMB
	if _course_order != valid:
		_course_order = valid
		queue_redraw()
	_sync_order_ui()


## 锁定或解锁三策拨签
func set_orders_disabled(disabled: bool) -> void:
	_orders_disabled = disabled
	_sync_order_ui()


## 显示或隐藏下缘航法三策拨签（供 3D 开放海疆等无需三策拨签的场景复用罗盘）
func set_orders_visible(vis: bool) -> void:
	_ensure_order_row()
	_order_row.visible = vis
	var target_sz := WIDGET_SIZE if vis else Vector2(WIDGET_SIZE.x, 196.0)
	custom_minimum_size = target_sz
	size = target_sz
	queue_redraw()


## 按航法枚举值注入拨签悬停提示
func set_order_tooltips(tooltips: Dictionary) -> void:
	_order_tooltips = tooltips.duplicate()
	for b in _order_buttons:
		var order_val := int(b.get_meta("course_order", ORDER_RUMB))
		if _order_tooltips.has(order_val):
			b.tooltip_text = str(_order_tooltips[order_val])


## 显式开启/关闭微颤（headless 默认关闭，供探针核验阻尼微颤时开启）
func set_force_wobble(enabled: bool) -> void:
	_force_wobble = enabled
	if not _wobble_enabled():
		_base_bearing = _target_bearing
		_display_bearing = _target_bearing
		_vel_deg = 0.0
		_wobble_amp = 0.0
	queue_redraw()


## 立即将浮针基准角与显示角对齐目标角（供切换场景或测试隔离阻尼微颤）
func snap_to_target() -> void:
	_base_bearing = _target_bearing
	_display_bearing = _target_bearing
	_vel_deg = 0.0
	_wobble_amp = 0.0
	queue_redraw()


## 推进浮针阻尼与行船水波微颤（供 _process 及探针调用）
func step_motion(delta: float) -> void:
	if delta <= 0.0:
		return
	if not _wobble_enabled():
		_base_bearing = _target_bearing
		_display_bearing = _target_bearing
		_vel_deg = 0.0
		_wobble_amp = 0.0
		return
	var dt := minf(delta, 0.1)
	var prev_display := _display_bearing
	var prev_t := _wobble_t

	# 二阶阻尼平滑逼近目标航向（按最短角差旋转，跨 359°↔0° 不绕远圈）
	var diff_deg := rad_to_deg(angle_difference(deg_to_rad(_base_bearing), deg_to_rad(_target_bearing)))
	var stiffness := 56.0
	var damping := 13.5
	var accel := diff_deg * stiffness - _vel_deg * damping
	_vel_deg += accel * dt
	_base_bearing = fposmod(_base_bearing + _vel_deg * dt, 360.0)
	if absf(diff_deg) < 0.02 and absf(_vel_deg) < 0.05:
		_base_bearing = _target_bearing
		_vel_deg = 0.0

	var amp_target := 1.0 if (_is_sailing and _has_course) else 0.0
	_wobble_amp = lerpf(_wobble_amp, amp_target, 1.0 - exp(-dt * 4.2))
	var wobble_deg := 0.0
	if _wobble_amp > 0.01:
		_wobble_t += dt
		var strength_gain := 0.8 + 0.35 * _monsoon_strength
		wobble_deg = (sin(_wobble_t * 2.4) * 1.35 + sin(_wobble_t * 5.3 + 0.9) * 0.55) * _wobble_amp * strength_gain
	else:
		_wobble_amp = 0.0

	_display_bearing = fposmod(_base_bearing + wobble_deg, 360.0)
	var moved := absf(rad_to_deg(angle_difference(deg_to_rad(prev_display), deg_to_rad(_display_bearing)))) > 0.01
	var rippled := _is_sailing and absf(_wobble_t - prev_t) > 0.001
	if moved or rippled:
		queue_redraw()


## 二十四山向针位读法（每 7.5° 一刻：正位「X针」，缝针「XY针」）
static func needle_name(bearing: float) -> String:
	var k := int(round(fposmod(bearing, 360.0) / 7.5)) % 48
	if k % 2 == 0:
		return "%s针" % str(COMPASS_24[k / 2])
	var a := str(COMPASS_24[(k - 1) / 2])
	var b := str(COMPASS_24[((k + 1) / 2) % 24])
	return "%s%s针" % [a, b]


## 季风来向角（wind_bearing_deg 为吹向角：东北风吹向 225° 则来向为 45°）
static func wind_from_bearing(wind_bearing_deg: float, monsoon_state: String) -> float:
	if monsoon_state == "calm" or wind_bearing_deg < 0.0:
		return -1.0
	return fposmod(wind_bearing_deg + 180.0, 360.0)


## 航向与风向夹角关系及克制宋画色阶
static func wind_relation(course_deg: float, wind_bearing_deg: float, monsoon_state: String) -> Dictionary:
	if monsoon_state == "calm" or wind_bearing_deg < 0.0:
		return {
			"code": "calm",
			"label": "无定风",
			"angle_deg": -1.0,
			"color": COL_WIND_CALM,
		}
	var diff_deg := absf(rad_to_deg(angle_difference(deg_to_rad(course_deg), deg_to_rad(wind_bearing_deg))))
	if diff_deg <= 60.0:
		return {
			"code": "fair",
			"label": "顺风",
			"angle_deg": diff_deg,
			"color": COL_WIND_FAIR,
		}
	if diff_deg < 120.0:
		return {
			"code": "beam",
			"label": "横风",
			"angle_deg": diff_deg,
			"color": COL_WIND_BEAM,
		}
	return {
		"code": "foul",
		"label": "顶风",
		"angle_deg": diff_deg,
		"color": COL_WIND_FOUL,
	}


func get_display_bearing() -> float:
	return _display_bearing


func get_target_bearing() -> float:
	return _target_bearing


func get_wind_relation() -> Dictionary:
	return wind_relation(_target_bearing, _wind_bearing_deg, _monsoon_state)


func get_course_order() -> int:
	return _course_order


func get_order_row() -> HBoxContainer:
	_ensure_order_row()
	return _order_row


func get_order_buttons() -> Array[Button]:
	_ensure_order_row()
	var out: Array[Button] = []
	for b in _order_buttons:
		out.append(b)
	return out


func get_dial_rect() -> Rect2:
	return Rect2(DIAL_CENTER - Vector2(DIAL_RADIUS, DIAL_RADIUS), Vector2(DIAL_RADIUS * 2.0, DIAL_RADIUS * 2.0))


func _wobble_enabled() -> bool:
	return _force_wobble or DisplayServer.get_name() != "headless"


func _resolve_body_font() -> Font:
	if _body_font != null:
		return _body_font
	if ResourceLoader.exists(_BODY_FONT_PATH):
		var loaded := load(_BODY_FONT_PATH) as Font
		if loaded != null:
			_body_font = loaded
			return _body_font
	_body_font = ThemeDB.fallback_font
	return _body_font


func _band_color(order_val: int) -> Color:
	if order_val == ORDER_COAST:
		return COL_BAND_COAST
	if order_val == ORDER_OFFSHORE:
		return COL_BAND_OFFSHORE
	return COL_BAND_RUMB


func _ensure_order_row() -> void:
	if _order_row != null:
		return
	var row := HBoxContainer.new()
	row.name = "OrderRow"
	row.position = ORDER_ROW_POS
	row.size = ORDER_ROW_SIZE
	row.custom_minimum_size = ORDER_ROW_SIZE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_order_row = row
	_order_buttons.clear()
	for spec in ORDER_SPECS:
		var order_val := int(spec[0])
		var label_text := str(spec[1])
		var b := Button.new()
		b.name = "OrderBtn_%d" % order_val
		b.text = label_text
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(54.0, 26.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.set_meta("course_order", order_val)
		b.pressed.connect(_on_order_btn_pressed.bind(order_val))
		row.add_child(b)
		_order_buttons.append(b)
	_apply_button_fonts()
	_sync_order_ui()


func _apply_button_fonts() -> void:
	var f := _resolve_body_font()
	for b in _order_buttons:
		if f != null:
			b.add_theme_font_override("font", f)
		b.add_theme_font_size_override("font_size", 12)


func _on_order_btn_pressed(order_val: int) -> void:
	if _orders_disabled:
		_sync_order_ui()
		return
	_course_order = order_val
	_sync_order_ui()
	queue_redraw()
	course_order_selected.emit(order_val)


func _make_tag_box(bg: Color, border: Color, top_accent: Color, top_width: int = 1, border_width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	if top_width > border_width:
		sb.border_width_top = top_width
		sb.border_color = top_accent
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 4.0
	sb.content_margin_right = 4.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb


func _sync_order_ui() -> void:
	if _order_buttons.is_empty():
		return
	for b in _order_buttons:
		var order_val := int(b.get_meta("course_order", ORDER_RUMB))
		var selected := (order_val == _course_order)
		var accent := _band_color(order_val)
		b.set_pressed_no_signal(selected)
		b.disabled = _orders_disabled

		var normal_sb := _make_tag_box(
			Color(COL_SILK.r, COL_SILK.g, COL_SILK.b, 0.90),
			Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.50),
			accent, 1, 1
		)
		var hover_sb := _make_tag_box(
			Color(0.95, 0.90, 0.78, 0.98),
			Color(accent.r, accent.g, accent.b, 0.85),
			accent, 2, 1
		)
		var pressed_sb := _make_tag_box(
			Color(accent.r, accent.g, accent.b, 0.19).blend(Color(0.94, 0.89, 0.77, 1.0)),
			accent,
			accent, 2, 1
		)
		pressed_sb.bg_color = Color(COL_SILK.r, COL_SILK.g, COL_SILK.b, 0.98).lerp(accent, 0.22)
		pressed_sb.border_color = Color(accent.r, accent.g, accent.b, 0.92)
		pressed_sb.border_width_top = 3

		var disabled_sb := _make_tag_box(
			Color(0.84, 0.79, 0.69, 0.65),
			Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.28),
			accent, 1, 1
		)
		if selected:
			disabled_sb.bg_color = Color(0.86, 0.81, 0.71, 0.78).lerp(accent, 0.15)
			disabled_sb.border_width_top = 2
			disabled_sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)

		var focus_sb := StyleBoxFlat.new()
		focus_sb.draw_center = false
		focus_sb.border_color = Color(0.76, 0.55, 0.19, 0.95)
		focus_sb.set_border_width_all(2)
		focus_sb.set_corner_radius_all(4)

		b.add_theme_stylebox_override("normal", pressed_sb if selected else normal_sb)
		b.add_theme_stylebox_override("hover", pressed_sb if selected else hover_sb)
		b.add_theme_stylebox_override("pressed", pressed_sb)
		b.add_theme_stylebox_override("hover_pressed", pressed_sb)
		b.add_theme_stylebox_override("disabled", disabled_sb)
		b.add_theme_stylebox_override("focus", focus_sb)

		var txt_col := COL_INK if selected else Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.82)
		b.add_theme_color_override("font_color", txt_col)
		b.add_theme_color_override("font_hover_color", COL_INK)
		b.add_theme_color_override("font_pressed_color", COL_INK)
		b.add_theme_color_override("font_hover_pressed_color", COL_INK)
		b.add_theme_color_override("font_disabled_color", Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.45))


func _draw() -> void:
	var font := _resolve_body_font()
	var c := DIAL_CENTER
	var r := DIAL_RADIUS

	# 1. 外盘柔影 + 宋绢暖米底圆 + 外墨双圈
	draw_circle(c + Vector2(0.0, 2.0), r + 2.5, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.20))
	draw_circle(c, r, COL_SILK)
	draw_arc(c, r - 1.2, 0.0, TAU, 96, Color(COL_SILK_EDGE.r, COL_SILK_EDGE.g, COL_SILK_EDGE.b, 0.72), 2.4, true)
	draw_arc(c, r, 0.0, TAU, 96, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.86), 1.6, true)
	draw_arc(c, INNER_RIM_RADIUS, 0.0, TAU, 96, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.40), 1.0, true)

	# 2. 航法三策对应刻度带轻高亮环
	_draw_order_band(c, _course_order)

	# 3. 三环分界细墨圈 + 48 缝针外缘细刻度
	draw_arc(c, RING_OUTER_INNER, 0.0, TAU, 96, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.34), 1.0, true)
	draw_arc(c, RING_MID_INNER, 0.0, TAU, 96, Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.30), 1.0, true)
	for i in range(48):
		var ang := deg_to_rad(float(i) * 7.5) - PI * 0.5
		var dir := Vector2(cos(ang), sin(ang))
		var is_single := (i % 2 == 0)
		var is_major := (i % 12 == 0)
		var tick_len := 4.4 if is_major else (3.0 if is_single else 1.8)
		var tick_w := 1.4 if is_major else 1.0
		var tick_alpha := 0.88 if is_major else (0.72 if is_single else 0.42)
		draw_line(c + dir * INNER_RIM_RADIUS, c + dir * (INNER_RIM_RADIUS - tick_len), Color(COL_INK.r, COL_INK.g, COL_INK.b, tick_alpha), tick_w, true)

	# 4. 外圈石青色季风来向箭弧
	_draw_wind_arc(c)

	# 5. 二十四山向三环文字（八干外 / 十二支中 / 四维内）
	for i in range(24):
		var ang := deg_to_rad(float(i) * 15.0) - PI * 0.5
		var dir := Vector2(cos(ang), sin(ang))
		var ch: String = str(COMPASS_24[i])
		var is_branch := (i % 2 == 0)
		var is_corner := ch in ["乾", "坤", "艮", "巽"]
		var ring_r := 49.0 if is_branch else 62.4
		var col := COL_INK if is_branch else COL_INK_DIM
		var fs := 11 if is_branch else 10
		if is_corner:
			ring_r = 33.4
			col = COL_CINNABAR
			fs = 11
		var tw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := c + dir * ring_r
		draw_string(font, tp + Vector2(-tw * 0.5, float(fs) * 0.36), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	# 6. 中央浮针水池 + 季风微矢 + 顺/横/顶风克制宋画利钝环
	var rel := get_wind_relation()
	draw_circle(c, POOL_RADIUS, Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, 0.16))
	draw_arc(c, POOL_RADIUS * 0.62, 0.0, TAU, 48, Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, 0.22), 0.9, true)
	if _is_sailing and _wobble_enabled():
		var ripple_r := POOL_RADIUS * (0.28 + fmod(_wobble_t * 0.26, 0.68))
		var ripple_a := (1.0 - (ripple_r / POOL_RADIUS)) * 0.32
		draw_arc(c, ripple_r, 0.0, TAU, 48, Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, ripple_a), 1.0, true)

	if _has_course:
		var rel_col: Color = rel["color"]
		draw_arc(c, POOL_RADIUS, 0.0, TAU, 64, Color(rel_col.r, rel_col.g, rel_col.b, 0.86), 2.3, true)
	else:
		draw_arc(c, POOL_RADIUS, 0.0, TAU, 64, Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, 0.50), 1.2, true)

	if _monsoon_state != "calm" and _wind_bearing_deg >= 0.0:
		var wd := Vector2(sin(deg_to_rad(_wind_bearing_deg)), -cos(deg_to_rad(_wind_bearing_deg)))
		var wperp := Vector2(-wd.y, wd.x)
		var wa := c - wd * (POOL_RADIUS * 0.72)
		var wb := c + wd * (POOL_RADIUS * 0.72)
		var wcol := Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, 0.66 + 0.20 * _monsoon_strength)
		draw_line(wa, wb, wcol, 1.8, true)
		draw_line(wb, wb - wd * 5.2 + wperp * 3.0, wcol, 1.6, true)
		draw_line(wb, wb - wd * 5.2 - wperp * 3.0, wcol, 1.6, true)

	# 7. 指南浮针
	if _has_course:
		var nd := Vector2(sin(deg_to_rad(_display_bearing)), -cos(deg_to_rad(_display_bearing)))
		var nperp := Vector2(-nd.y, nd.x)
		var tip := c + nd * (r * 0.69)
		var tail := c - nd * (r * 0.25)
		var rel_col2: Color = rel["color"]
		draw_colored_polygon(PackedVector2Array([tip + Vector2(0.5, 1.0), c + nperp * 3.2 + Vector2(0.5, 1.0), tail + Vector2(0.5, 1.0), c - nperp * 3.2 + Vector2(0.5, 1.0)]), Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.18))
		draw_colored_polygon(PackedVector2Array([tip, c + nperp * 3.1, c, c - nperp * 3.1]), COL_CINNABAR)
		draw_colored_polygon(PackedVector2Array([tail, c - nperp * 2.4, c, c + nperp * 2.4]), COL_BRONZE)
		draw_circle(c + nd * (INNER_RIM_RADIUS - 1.5), 2.4, rel_col2)

	draw_circle(c, 3.0, COL_INK)
	draw_circle(c, 1.4, Color(0.84, 0.72, 0.44, 1.0))

	# 8. 盘下宋画风针位铭文与风向短注
	_draw_caption(font, rel)


func _draw_order_band(c: Vector2, order_val: int) -> void:
	var r_in := RING_MID_INNER
	var r_out := RING_OUTER_INNER
	var col := _band_color(order_val)
	var fill_a := 0.19
	if order_val == ORDER_COAST:
		r_in = POOL_RADIUS + 0.5
		r_out = RING_MID_INNER
		fill_a = 0.18
	elif order_val == ORDER_OFFSHORE:
		r_in = RING_OUTER_INNER
		r_out = INNER_RIM_RADIUS
		fill_a = 0.20
	var r_mid := (r_in + r_out) * 0.5
	var band_w := r_out - r_in
	draw_arc(c, r_mid, 0.0, TAU, 96, Color(col.r, col.g, col.b, fill_a), band_w, true)
	draw_arc(c, r_in, 0.0, TAU, 96, Color(col.r, col.g, col.b, 0.62), 1.3, true)
	draw_arc(c, r_out, 0.0, TAU, 96, Color(col.r, col.g, col.b, 0.65), 1.3, true)


func _draw_wind_arc(c: Vector2) -> void:
	var wind_from := wind_from_bearing(_wind_bearing_deg, _monsoon_state)
	if wind_from < 0.0:
		for k in range(6):
			var a0 := deg_to_rad(float(k) * 60.0 + 12.0) - PI * 0.5
			var a1 := a0 + deg_to_rad(28.0)
			draw_arc(c, WIND_ARC_RADIUS, a0, a1, 12, Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, 0.30), 1.6, true)
		return
	var center_rad := deg_to_rad(wind_from) - PI * 0.5
	var half_span := deg_to_rad(36.0)
	var arc_alpha := 0.68 + 0.22 * _monsoon_strength
	var main_col := Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, arc_alpha)
	var sub_col := Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, arc_alpha * 0.52)
	draw_arc(c, WIND_ARC_RADIUS, center_rad - half_span, center_rad + half_span, 28, main_col, 2.5, true)
	draw_arc(c, WIND_ARC_OUTER, center_rad - half_span * 0.72, center_rad + half_span * 0.72, 22, sub_col, 1.0, true)

	# 弧中点内指石青箭镞（表示季风从此方吹入盘心）
	var radial := Vector2(cos(center_rad), sin(center_rad))
	var tangent := Vector2(-radial.y, radial.x)
	var tip := c + radial * (DIAL_RADIUS + 1.0)
	var base := c + radial * (WIND_ARC_RADIUS + 1.6)
	draw_colored_polygon(PackedVector2Array([
		tip,
		base + tangent * 4.2,
		base - tangent * 4.2,
	]), main_col)

	# 两翼弧端细点收笔
	draw_circle(c + Vector2(cos(center_rad - half_span), sin(center_rad - half_span)) * WIND_ARC_RADIUS, 1.5, main_col)
	draw_circle(c + Vector2(cos(center_rad + half_span), sin(center_rad + half_span)) * WIND_ARC_RADIUS, 1.5, main_col)


func _draw_caption(font: Font, rel: Dictionary) -> void:
	var fs := 12
	var y := CAPTION_BASELINE_Y
	var tag_h := 18.0
	var tag_top := y - 13.5
	var tag_bg := Color(COL_SILK.r, COL_SILK.g, COL_SILK.b, 0.88)
	var tag_border := Color(COL_INK.r, COL_INK.g, COL_INK.b, 0.35)
	if not _has_course:
		var msg := "风微多变"
		if _monsoon_state == "ne":
			msg = "东北季风"
		elif _monsoon_state == "sw":
			msg = "西南季风"
		var mw := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tag_w := mw + 16.0
		var tag_rect := Rect2(DIAL_CENTER.x - tag_w * 0.5, tag_top, tag_w, tag_h)
		draw_rect(tag_rect, tag_bg, true)
		draw_rect(tag_rect, tag_border, false, 1.0)
		var mp := Vector2(DIAL_CENTER.x - mw * 0.5, y)
		draw_string(font, mp, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(COL_AZURITE.r, COL_AZURITE.g, COL_AZURITE.b, 0.94))
		return

	var n_str := needle_name(_target_bearing)
	var sep_str := "・"
	var r_str := str(rel["label"])
	var r_col: Color = rel["color"]
	var nw := font.get_string_size(n_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sw := font.get_string_size(sep_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var rw := font.get_string_size(r_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var total_w := nw + sw + rw
	var tag_w2 := total_w + 16.0
	var tag_rect2 := Rect2(DIAL_CENTER.x - tag_w2 * 0.5, tag_top, tag_w2, tag_h)
	draw_rect(tag_rect2, tag_bg, true)
	draw_rect(tag_rect2, tag_border, false, 1.0)
	var x := DIAL_CENTER.x - total_w * 0.5

	draw_string(font, Vector2(x, y), n_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_CINNABAR)
	draw_string(font, Vector2(x + nw, y), sep_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, COL_INK_DIM)
	draw_string(font, Vector2(x + nw + sw, y), r_str, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, r_col)
