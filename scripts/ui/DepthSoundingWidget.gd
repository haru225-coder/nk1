class_name DepthSoundingWidget
extends Control
## 测深铅锤组件：竖条色带 + 铅锤指针，随水深与浅滩预警变色；不依赖缺失贴图，采用 UiTheme 令牌绘制。

const WIDGET_SIZE := Vector2(64.0, 176.0)
const STRIP_RECT := Rect2(30.0, 18.0, 20.0, 120.0)
const DEPTH_FULL := 8.0
const DEPTH_DEEP := 6.0
const DEPTH_GRAD := 3.0
const DEPTH_SHALLOW := 1.8
const STATE_DEEP := 0
const STATE_GRADUAL := 1
const STATE_SHALLOW := 2
const STATE_DANGER := 3
const METERS_PER_TO := 1.83
const DEPTH_LABEL_FONT_SIZE := 15
const DEPTH_LABEL_RECT := Rect2(0.0, 140.0, 64.0, 28.0)

var _depth_m: float = 12.0
var _is_shoal: bool = false
var _is_headless: bool = false
var _reduce_flicker: bool = false
var _pulse_t: float = 0.0
var _depth_label: Label = null


func _init() -> void:
	custom_minimum_size = WIDGET_SIZE
	size = WIDGET_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_is_headless = (DisplayServer.get_name() == "headless")
	_depth_label = Label.new()
	_depth_label.name = "DepthLabel"
	_depth_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_depth_label.position = DEPTH_LABEL_RECT.position
	_depth_label.size = DEPTH_LABEL_RECT.size
	_depth_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_depth_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_depth_label.add_theme_font_size_override("font_size", DEPTH_LABEL_FONT_SIZE)
	_depth_label.add_theme_color_override("font_outline_color", UiTheme.INK_SOLID)
	_depth_label.add_theme_constant_override("outline_size", 2)
	add_child(_depth_label)
	_apply_label()
	_apply_process()


func _tok(c: Color, a: float) -> Color:
	var out := c
	out.a = a
	return out


static func depth_state_for(depth_m: float, is_shoal: bool = false) -> String:
	if is_shoal or depth_m < DEPTH_SHALLOW:
		return "danger"
	if depth_m < DEPTH_GRAD:
		return "shallow"
	if depth_m < DEPTH_DEEP:
		return "gradual"
	return "deep"


static func depth_tier_for(depth_m: float, is_shoal: bool = false) -> int:
	match depth_state_for(depth_m, is_shoal):
		"danger":
			return STATE_DANGER
		"shallow":
			return STATE_SHALLOW
		"gradual":
			return STATE_GRADUAL
		_:
			return STATE_DEEP


static func depth_text_for(depth_m: float, is_shoal: bool = false) -> String:
	var to := maxf(depth_m, 0.0) / METERS_PER_TO
	var num := "%.1f" % to
	if to >= 10.0:
		num = "%.0f" % to
	if is_shoal or depth_m < DEPTH_SHALLOW:
		return "浅 %s拓" % num
	return "%s拓" % num


func update_depth(depth_m: float, is_shoal: bool) -> void:
	_depth_m = maxf(depth_m, 0.0)
	_is_shoal = is_shoal
	_apply_label()
	_apply_process()
	queue_redraw()


func get_depth_text() -> String:
	return depth_text_for(_depth_m, _is_shoal)


func get_depth_color() -> Color:
	if is_shoal_warning():
		return UiTheme.SEAL
	var st := get_depth_tier()
	if st == STATE_SHALLOW:
		return UiTheme.HONEY
	if st == STATE_GRADUAL:
		return UiTheme.TIDE
	return UiTheme.TEXT


func get_frame_color() -> Color:
	return _frame_color()


func get_depth_label() -> Label:
	return _depth_label


func _apply_label() -> void:
	if _depth_label == null:
		return
	_depth_label.text = get_depth_text()
	_depth_label.add_theme_color_override("font_color", get_depth_color())


func get_depth_m() -> float:
	return _depth_m


func get_depth_state() -> String:
	return depth_state_for(_depth_m, _is_shoal)


func get_depth_tier() -> int:
	return depth_tier_for(_depth_m, _is_shoal)


func is_shoal_warning() -> bool:
	return _is_shoal or _depth_m < DEPTH_SHALLOW


func set_reduce_flicker(on: bool) -> void:
	_reduce_flicker = on
	_apply_process()
	queue_redraw()


func _apply_process() -> void:
	set_process(not _is_headless and not _reduce_flicker and is_shoal_warning())


func _process(delta: float) -> void:
	if _is_headless or _reduce_flicker:
		return
	_pulse_t += delta
	queue_redraw()


func _strip_color_at(d: float) -> Color:
	if d >= DEPTH_DEEP:
		return UiTheme.PAPER_TIDE
	if d >= DEPTH_GRAD:
		return UiTheme.PAPER_TIDE.lerp(UiTheme.TIDE, 0.62)
	if d >= DEPTH_SHALLOW:
		return UiTheme.TIDE.lerp(UiTheme.MOSS, 0.65)
	var k := clampf((DEPTH_SHALLOW - d) / DEPTH_SHALLOW, 0.0, 1.0)
	return UiTheme.MOSS.lerp(UiTheme.HONEY, k)


func _frame_color() -> Color:
	var st := get_depth_tier()
	if st == STATE_DANGER:
		if _is_headless or _reduce_flicker:
			return UiTheme.SEAL
		var p := 0.5 + 0.5 * sin(_pulse_t * TAU * 0.6)
		return UiTheme.SEAL.lerp(UiTheme.SEAL_HI, p)
	if st == STATE_SHALLOW:
		return UiTheme.HONEY
	if st == STATE_GRADUAL:
		return UiTheme.TIDE
	return _tok(UiTheme.GOLD, 0.90)


func _draw() -> void:
	var panel := Rect2(Vector2.ZERO, WIDGET_SIZE)
	draw_rect(panel, _tok(UiTheme.INK_SOLID, 0.88), true)
	var frame := _frame_color()
	draw_rect(panel, frame, false, 1.0)

	# 色带：上深下浅，分段插值
	var sr := STRIP_RECT
	draw_rect(sr.grow(2.0), _tok(UiTheme.INK_SOLID, 0.97), true)
	draw_rect(sr, _tok(UiTheme.INK_SOLID, 0.90), true)
	var slices := 24
	for i in range(slices):
		var t0 := float(i) / float(slices)
		var t1 := float(i + 1) / float(slices)
		var d_mid := ((t0 + t1) * 0.5) * DEPTH_FULL
		var y1 := sr.end.y - t0 * sr.size.y
		var y0 := sr.end.y - t1 * sr.size.y
		draw_rect(Rect2(sr.position.x, y0, sr.size.x, y1 - y0 + 0.5), _strip_color_at(d_mid), true)

	# 浅滩沙底斜纹（朱砂警示，不只靠颜色：配合底纹与指针下沉）
	if _is_shoal or _depth_m < DEPTH_SHALLOW:
		var shoal_top := sr.end.y - (DEPTH_SHALLOW / DEPTH_FULL) * sr.size.y
		var hatch_col := _tok(UiTheme.SEAL, 0.96)
		for k in range(-2, 6):
			var x0 := sr.position.x + float(k) * 7.0
			var y0 := sr.end.y
			var x1 := x0 + (sr.end.y - shoal_top)
			var y1 := shoal_top
			draw_line(Vector2(clampf(x0, sr.position.x, sr.end.x), y0), Vector2(clampf(x1, sr.position.x, sr.end.x), y1), hatch_col, 1.0)

	# 刻度
	for k in range(0, 7):
		var d := float(k)
		var ty := sr.end.y - (d / DEPTH_FULL) * sr.size.y
		var long_tick := k == 0 or k == 3 or k == 6
		var tick_len := 8.0 if long_tick else 5.0
		draw_line(Vector2(sr.position.x - tick_len - 1.0, ty), Vector2(sr.position.x - 1.0, ty), _tok(UiTheme.GOLD_HI, 0.90), 1.0)
	var shoal_y := sr.end.y - (DEPTH_SHALLOW / DEPTH_FULL) * sr.size.y
	draw_line(Vector2(sr.position.x - 9.0, shoal_y), Vector2(sr.position.x - 1.0, shoal_y), _tok(UiTheme.SEAL, 0.96), 1.0)

	# 色带外框
	draw_rect(sr, _tok(UiTheme.GOLD, 0.90), false, 1.0)

	# 铅锤指针
	var dt := clampf(_depth_m / DEPTH_FULL, 0.0, 1.0)
	var py := sr.end.y - dt * sr.size.y
	var rope_col := _tok(UiTheme.TEXT_DIM, 0.90)
	draw_line(Vector2(11.0, 8.0), Vector2(11.0, py), rope_col, 1.0)
	var bob_col := frame
	if get_depth_tier() == STATE_DEEP:
		bob_col = UiTheme.GOLD_HI
	elif get_depth_tier() == STATE_GRADUAL:
		bob_col = UiTheme.TIDE
	elif get_depth_tier() == STATE_SHALLOW:
		bob_col = UiTheme.HONEY
	else:
		bob_col = UiTheme.SEAL
	var tri := PackedVector2Array([
		Vector2(7.0, py - 6.0),
		Vector2(7.0, py + 6.0),
		Vector2(23.0, py),
	])
	var tri_out := PackedVector2Array([
		Vector2(5.5, py - 7.5),
		Vector2(5.5, py + 7.5),
		Vector2(25.0, py),
	])
	draw_colored_polygon(tri_out, _tok(UiTheme.INK_SOLID, 0.96))
	draw_colored_polygon(tri, bob_col)
	draw_circle(Vector2(11.0, py), 3.2, _tok(UiTheme.INK_SOLID, 1.0))
	draw_circle(Vector2(11.0, py), 2.0, bob_col)

	# 底部小底座
	var base_y := sr.end.y + 32.0
	draw_line(Vector2(18.0, base_y), Vector2(62.0 - 18.0, base_y), _tok(UiTheme.GOLD, 0.90), 1.0)
	draw_line(Vector2(28.0, base_y + 4.0), Vector2(52.0, base_y + 4.0), _tok(UiTheme.TIDE, 0.90), 1.0)
