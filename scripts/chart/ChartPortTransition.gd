class_name ChartPortTransition
extends Node
## S4 进出港 0.4s 镜头过渡控制器（零 autoload 依赖）。
## 仅作用于海图视觉壳层 _map_stage 的变换（scale / pivot_offset），绝不修改 ChartProjection 或 MapView.camera。
## headless 及 -s 自动化探针模式下默认 0 秒瞬切归零；过渡结束必精准复位并调用热区刷新回调。

signal transition_finished(kind: String)

const DURATION := 0.40
const DEPART_START_SCALE := 1.10
const ARRIVE_TARGET_SCALE := 1.12
const VEIL_MAX_ALPHA := 0.28

var _stage: Control = null
var _veil: ColorRect = null
var _on_reset: Callable = Callable()
var _tween: Tween = null
var _force_enabled: bool = false
var _active: bool = false
var _kind: String = ""
var _last_kind: String = ""
var _last_duration: float = 0.0
var _reset_count: int = 0


func attach(stage: Control, veil: ColorRect = null, on_reset: Callable = Callable()) -> void:
	_stage = stage
	_veil = veil
	_on_reset = on_reset
	if _veil != null:
		_veil.visible = false
		_veil.modulate.a = 0.0


func set_force_enabled(on: bool) -> void:
	_force_enabled = on


func should_instant() -> bool:
	if _force_enabled:
		return false
	if DisplayServer.get_name() == "headless":
		return true
	var ml := Engine.get_main_loop()
	return ml != null and ml.get_script() != null


func is_active() -> bool:
	return _active


func get_state() -> Dictionary:
	return {
		"active": _active,
		"kind": _kind,
		"last_kind": _last_kind,
		"last_duration": _last_duration,
		"duration": DURATION,
		"scale": _stage.scale if _stage != null else Vector2.ONE,
		"pivot": _stage.pivot_offset if _stage != null else Vector2.ZERO,
		"position": _stage.position if _stage != null else Vector2.ZERO,
		"reset_count": _reset_count,
	}


## 出航离港：0.40s 从 DEPART_START_SCALE 平滑微拉远至 1.00，展开海路与季风全貌
func play_depart(anchor_screen: Vector2) -> void:
	_last_kind = "depart"
	if _stage == null or should_instant():
		_last_duration = 0.0
		reset_transform()
		transition_finished.emit("depart")
		return
	_kill_tween()
	_active = true
	_kind = "depart"
	_last_duration = DURATION
	_stage.pivot_offset = _clamp_anchor(anchor_screen)
	_stage.position = Vector2.ZERO
	_stage.scale = Vector2(DEPART_START_SCALE, DEPART_START_SCALE)
	if _veil != null:
		_veil.visible = true
		var c := _veil.color
		_veil.color = Color(c.r, c.g, c.b, 0.14)
		_veil.modulate.a = 1.0
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_stage, "scale", Vector2.ONE, DURATION)
	if _veil != null:
		_tween.tween_property(_veil, "modulate:a", 0.0, DURATION)
	_tween.set_parallel(false)
	_tween.tween_callback(func() -> void:
		reset_transform()
		transition_finished.emit("depart")
	)


## 抵港入城：0.40s 从 1.00 平滑向目标港微推近至 ARRIVE_TARGET_SCALE，结束后精准复位
func play_arrive(anchor_screen: Vector2, keep_veil_until_reset: bool = false) -> void:
	_last_kind = "arrive"
	if _stage == null or should_instant():
		_last_duration = 0.0
		reset_transform()
		transition_finished.emit("arrive")
		return
	_kill_tween()
	_active = true
	_kind = "arrive"
	_last_duration = DURATION
	_stage.pivot_offset = _clamp_anchor(anchor_screen)
	_stage.position = Vector2.ZERO
	_stage.scale = Vector2.ONE
	if _veil != null:
		_veil.visible = true
		var c := _veil.color
		_veil.color = Color(c.r, c.g, c.b, VEIL_MAX_ALPHA)
		_veil.modulate.a = 0.0
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_stage, "scale", Vector2(ARRIVE_TARGET_SCALE, ARRIVE_TARGET_SCALE), DURATION)
	if _veil != null:
		_tween.tween_property(_veil, "modulate:a", 1.0, DURATION)
	_tween.set_parallel(false)
	_tween.tween_callback(func() -> void:
		var saved_veil_vis := (_veil != null and _veil.visible and keep_veil_until_reset)
		var saved_veil_a := (_veil.modulate.a if _veil != null else 0.0)
		reset_transform()
		if saved_veil_vis and _veil != null:
			_veil.visible = true
			_veil.modulate.a = saved_veil_a
		transition_finished.emit("arrive")
	)


## 供终验截图探针定格过渡相位（t ∈ [0, 1]），截图后须调 reset_transform()
func set_preview_progress(kind: String, anchor_screen: Vector2, progress_01: float) -> void:
	if _stage == null:
		return
	_kill_tween()
	var t := clampf(progress_01, 0.0, 1.0)
	_active = false
	_kind = kind
	_stage.pivot_offset = _clamp_anchor(anchor_screen)
	_stage.position = Vector2.ZERO
	if kind == "depart":
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var sc := lerpf(DEPART_START_SCALE, 1.0, eased)
		_stage.scale = Vector2(sc, sc)
		if _veil != null:
			_veil.visible = (1.0 - eased) > 0.01
			var c := _veil.color
			_veil.color = Color(c.r, c.g, c.b, 0.14)
			_veil.modulate.a = 1.0 - eased
	elif kind == "arrive":
		var sc2 := lerpf(1.0, ARRIVE_TARGET_SCALE, t)
		_stage.scale = Vector2(sc2, sc2)
		if _veil != null:
			_veil.visible = t > 0.01
			var c2 := _veil.color
			_veil.color = Color(c2.r, c2.g, c2.b, VEIL_MAX_ALPHA)
			_veil.modulate.a = t


func reset_transform() -> void:
	_kill_tween()
	_active = false
	_kind = ""
	if _stage != null and is_instance_valid(_stage):
		_stage.scale = Vector2.ONE
		_stage.pivot_offset = Vector2.ZERO
		_stage.position = Vector2.ZERO
	if _veil != null and is_instance_valid(_veil):
		_veil.visible = false
		_veil.modulate.a = 0.0
	_reset_count += 1
	if _on_reset.is_valid():
		_on_reset.call()


func _clamp_anchor(anchor_screen: Vector2) -> Vector2:
	if _stage == null:
		return anchor_screen
	var sz := _stage.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return anchor_screen
	return Vector2(clampf(anchor_screen.x, 0.0, sz.x), clampf(anchor_screen.y, 0.0, sz.y))


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


func _exit_tree() -> void:
	_kill_tween()
	if _stage != null and is_instance_valid(_stage):
		_stage.scale = Vector2.ONE
		_stage.pivot_offset = Vector2.ZERO
		_stage.position = Vector2.ZERO
	if _veil != null and is_instance_valid(_veil):
		_veil.visible = false
		_veil.modulate.a = 0.0
