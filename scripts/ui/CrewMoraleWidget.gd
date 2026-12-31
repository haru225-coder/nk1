class_name CrewMoraleWidget
extends Control
## 人心组件：32×32 四态人形图标 + 132×8 状态条（18% 闹舱刻线）+ 右侧菱形预警牌。
## 不依赖缺失贴图，全部用 UiTheme 令牌绘制；headless 下不闪烁。

const WIDGET_SIZE := Vector2(180.0, 36.0)
const ICON_RECT := Rect2(2.0, 2.0, 32.0, 32.0)
const BAR_RECT := Rect2(40.0, 14.0, 132.0, 8.0)
const MUTINY_LINE_PCT := 0.18
const MORALE_STEADY := 60
const MORALE_UNEASY := 40
const MORALE_UNREST := 19
const STATE_STEADY := 0
const STATE_UNEASY := 1
const STATE_UNREST := 2
const STATE_MUTINY := 3
const PHASE_NONE := "none"
const PHASE_WARNING := "warning"
const PHASE_CRITICAL := "critical"
const PHASE_BURST := "burst"

var _morale: int = 70
var _mutiny_ready: bool = false
var _active_mutiny: bool = false
var _phase: String = PHASE_NONE
var _is_headless: bool = false
var _reduce_flicker: bool = false
var _pulse_t: float = 0.0


func _init() -> void:
	custom_minimum_size = WIDGET_SIZE
	size = WIDGET_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_headless = (DisplayServer.get_name() == "headless")
	_phase = _resolve_phase()
	_apply_process()


func _tok(c: Color, a: float) -> Color:
	var out := c
	out.a = a
	return out


static func morale_state_for(morale: int) -> String:
	if morale >= MORALE_STEADY:
		return "steady"
	if morale >= MORALE_UNEASY:
		return "uneasy"
	if morale >= MORALE_UNREST:
		return "unrest"
	return "mutiny"


static func morale_tier_for(morale: int) -> int:
	match morale_state_for(morale):
		"steady":
			return STATE_STEADY
		"uneasy":
			return STATE_UNEASY
		"unrest":
			return STATE_UNREST
		_:
			return STATE_MUTINY


func update_morale(morale: int, mutiny_ready: bool, active_mutiny: bool) -> void:
	_morale = clampi(morale, 0, 100)
	_mutiny_ready = mutiny_ready
	_active_mutiny = active_mutiny
	_phase = _resolve_phase()
	_apply_process()
	queue_redraw()


func get_morale() -> int:
	return _morale


func get_morale_state() -> String:
	return morale_state_for(_morale)


func get_morale_tier() -> int:
	return morale_tier_for(_morale)


func get_warning_phase() -> String:
	return _phase


func get_badge_alpha() -> float:
	if _phase == PHASE_NONE:
		return 0.0
	if _phase == PHASE_WARNING:
		return 0.88
	if _phase == PHASE_BURST and not _is_headless and not _reduce_flicker:
		return lerpf(0.88, 1.0, 0.5 + 0.5 * sin(_pulse_t * TAU * 0.9))
	return 1.0


func set_reduce_flicker(on: bool) -> void:
	_reduce_flicker = on
	_apply_process()
	queue_redraw()


func _resolve_phase() -> String:
	if _active_mutiny:
		return PHASE_BURST
	if _mutiny_ready or _morale <= 18:
		return PHASE_CRITICAL
	if _morale >= 19 and _morale < 30:
		return PHASE_WARNING
	return PHASE_NONE


func _apply_process() -> void:
	set_process(_phase == PHASE_BURST and not _is_headless and not _reduce_flicker)


func _process(delta: float) -> void:
	if _is_headless or _reduce_flicker:
		return
	_pulse_t += delta
	queue_redraw()


func _state_color(st: int) -> Color:
	match st:
		STATE_STEADY:
			return UiTheme.GOLD
		STATE_UNEASY:
			return UiTheme.TEXT_DIM
		STATE_UNREST:
			return UiTheme.GOLD.lerp(UiTheme.SEAL, 0.35)
		_:
			return UiTheme.SEAL


func _draw_person(cx: float, base_y: float, col: Color, outline: Color, raised: bool = false) -> void:
	var head := Vector2(cx, base_y - 17.0)
	var shoulder := Vector2(cx, base_y - 11.0)
	var foot := Vector2(cx, base_y)
	draw_line(shoulder, foot, outline, 4.2)
	draw_line(shoulder, foot, col, 2.4)
	var arm_l := Vector2(cx - 5.0, base_y - 7.0)
	var arm_r := Vector2(cx + 5.0, base_y - 7.0)
	if raised:
		arm_l = Vector2(cx - 4.0, base_y - 20.0)
		arm_r = Vector2(cx + 6.0, base_y - 15.0)
	draw_line(shoulder, arm_l, outline, 3.4)
	draw_line(shoulder, arm_l, col, 1.8)
	draw_line(shoulder, arm_r, outline, 3.4)
	draw_line(shoulder, arm_r, col, 1.8)
	draw_circle(head, 4.4, outline)
	draw_circle(head, 3.1, col)


func _draw_icon() -> void:
	var st := get_morale_tier()
	var outline := _tok(UiTheme.INK_SOLID, 1.0)
	var col := _state_color(st)
	var cx := ICON_RECT.position.x + ICON_RECT.size.x * 0.5
	var cy := ICON_RECT.position.y + ICON_RECT.size.y * 0.5
	if st == STATE_STEADY:
		# 三人并立
		_draw_person(cx - 9.0, cy + 12.0, col, outline)
		_draw_person(cx, cy + 12.0, col, outline)
		_draw_person(cx + 9.0, cy + 12.0, col, outline)
	elif st == STATE_UNEASY:
		# 一人转暗
		_draw_person(cx - 9.0, cy + 12.0, col, outline)
		_draw_person(cx, cy + 12.0, UiTheme.TEXT_DIM, outline)
		_draw_person(cx + 9.0, cy + 12.0, col, outline)
	elif st == STATE_UNREST:
		# 举臂横桨 + 上缘朱弧
		_draw_person(cx, cy + 13.0, col, outline, true)
		draw_line(Vector2(cx - 13.0, cy + 2.0), Vector2(cx + 13.0, cy + 2.0), outline, 4.0)
		draw_line(Vector2(cx - 13.0, cy + 2.0), Vector2(cx + 13.0, cy + 2.0), col, 2.2)
		draw_arc(Vector2(cx, cy + 1.0), 14.0, -PI * 0.86, -PI * 0.14, 10, UiTheme.SEAL, 2.0)
	else:
		# 朱砂外圈 + 举臂
		draw_circle(Vector2(cx, cy), 15.0, _tok(UiTheme.INK_SOLID, 0.96))
		draw_arc(Vector2(cx, cy), 14.5, 0.0, TAU, 20, UiTheme.SEAL, 2.0)
		draw_arc(Vector2(cx, cy), 12.0, 0.0, TAU, 20, _tok(UiTheme.GOLD_HI, 1.0), 1.0)
		_draw_person(cx, cy + 11.0, UiTheme.GOLD_HI, outline, true)


func _draw_warning_badge(alpha: float) -> void:
	if _phase == PHASE_NONE or alpha <= 0.0:
		return
	var c := Vector2(173.0, 18.0)
	var r := 9.0
	var diamond := PackedVector2Array([
		Vector2(c.x, c.y - r),
		Vector2(c.x + r, c.y),
		Vector2(c.x, c.y + r),
		Vector2(c.x - r, c.y),
	])
	var a := clampf(alpha, 0.88, 1.0)
	var ink := _tok(UiTheme.INK_SOLID, 0.97 * a)
	draw_colored_polygon(diamond, ink)
	var outer_col := UiTheme.SEAL if _phase != PHASE_WARNING else UiTheme.GOLD
	var outer := PackedVector2Array([
		Vector2(c.x, c.y - r),
		Vector2(c.x + r, c.y),
		Vector2(c.x, c.y + r),
		Vector2(c.x - r, c.y),
		Vector2(c.x, c.y - r),
	])
	draw_polyline(outer, _tok(outer_col, a), 2.0 if _phase != PHASE_BURST else 3.0)
	var inner := PackedVector2Array([
		Vector2(c.x, c.y - r + 2.5),
		Vector2(c.x + r - 2.5, c.y),
		Vector2(c.x, c.y + r - 2.5),
		Vector2(c.x - r + 2.5, c.y),
		Vector2(c.x, c.y - r + 2.5),
	])
	draw_polyline(inner, _tok(UiTheme.GOLD_HI, a), 1.0)
	# 桅与松帆、横桨
	var wood := _tok(UiTheme.TEXT_DIM, a)
	var mast_top := Vector2(c.x - 1.0, c.y - 5.5)
	var mast_bot := Vector2(c.x - 1.0, c.y + 5.0)
	draw_line(mast_top, mast_bot, wood, 1.4)
	var sail := PackedVector2Array([
		Vector2(c.x, c.y - 5.0),
		Vector2(c.x + 4.6, c.y - 1.5),
		Vector2(c.x, c.y + 1.5),
	])
	draw_colored_polygon(sail, _tok(UiTheme.GOLD_HI, a))
	draw_line(Vector2(c.x - 6.0, c.y + 4.2), Vector2(c.x + 6.0, c.y + 4.2), _tok(UiTheme.CINNABAR, a), 1.4)


func _draw() -> void:
	var panel := Rect2(Vector2.ZERO, WIDGET_SIZE)
	var st := get_morale_tier()
	var state_col := _state_color(st)
	draw_rect(panel, _tok(UiTheme.INK_SOLID, 0.88), true)
	var border_col := UiTheme.SEAL if st == STATE_MUTINY else UiTheme.GOLD
	draw_rect(panel, _tok(border_col, 0.90), false, 1.0)

	_draw_icon()

	# 状态条
	var br := BAR_RECT
	draw_rect(br, _tok(UiTheme.INK_SOLID, 0.88), true)
	var frac := clampf(float(_morale) / 100.0, 0.0, 1.0)
	if frac > 0.0:
		draw_rect(Rect2(br.position.x, br.position.y, br.size.x * frac, br.size.y), state_col, true)
	draw_rect(br, _tok(UiTheme.GOLD, 0.90), false, 1.0)
	if st == STATE_MUTINY:
		draw_rect(br.grow(-1.0), UiTheme.GOLD_HI, false, 1.0)

	# 18% 闹舱刻线
	var tick_x := br.position.x + br.size.x * MUTINY_LINE_PCT
	draw_line(Vector2(tick_x, br.position.y - 2.0), Vector2(tick_x, br.end.y + 2.0), UiTheme.SEAL, 1.0)

	_draw_warning_badge(get_badge_alpha())
