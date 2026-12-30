class_name SeaCamera3D
extends Node3D
## 2026 真 3D 航海透视镜头：船尾低斜追尾 + 鼠标右键 360° 自由环视 + 滚轮缩放升降俯角。
## 相机始终保持在实时波高 + 1.8m 以上，绝不穿水。

const MIN_DIST := 14.0
const MAX_DIST := 260.0
const MIN_PITCH_DEG := -62.0
const MAX_PITCH_DEG := -4.0

var cam: Camera3D = null
var target: Node3D = null
var _wave_field = null
var _ocean_t: float = 0.0

var yaw_offset_deg: float = 0.0
var pitch_deg: float = -10.5
var dist: float = 29.0
var target_yaw_offset_deg: float = 0.0
var target_pitch_deg: float = -10.5
var target_dist: float = 29.0
var _dragging: bool = false
var _manual_pitch: bool = false
var _shake_amp: float = 0.0
var _shake_left: float = 0.0
var _shake_dur: float = 0.0
var _shake_phase: float = 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "SeaCam3D"
	cam.fov = 52.0
	cam.near = 0.45
	cam.far = 16000.0
	add_child(cam)
	cam.make_current()


func setup(p_target: Node3D, wf) -> void:
	target = p_target
	_wave_field = wf
	update_pose(0.0, true)


func set_ocean_time(t: float) -> void:
	_ocean_t = t


func trigger_shake(amp: float = 0.35, dur: float = 0.16) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_shake_amp = maxf(_shake_amp, amp)
	_shake_dur = maxf(dur, 0.05)
	_shake_left = _shake_dur


func set_orbit(p_yaw_offset_deg: float, p_pitch_deg: float, p_dist: float, snap: bool = false) -> void:
	target_yaw_offset_deg = p_yaw_offset_deg
	target_pitch_deg = clampf(p_pitch_deg, MIN_PITCH_DEG, MAX_PITCH_DEG)
	target_dist = clampf(p_dist, MIN_DIST, MAX_DIST)
	_manual_pitch = true
	if snap:
		yaw_offset_deg = target_yaw_offset_deg
		pitch_deg = target_pitch_deg
		dist = target_dist
		update_pose(0.0, true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_dist = clampf(target_dist * 0.88, MIN_DIST, MAX_DIST)
			_manual_pitch = false
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_dist = clampf(target_dist * 1.14, MIN_DIST, MAX_DIST)
			_manual_pitch = false
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		target_yaw_offset_deg -= mm.relative.x * 0.28
		target_pitch_deg = clampf(target_pitch_deg - mm.relative.y * 0.20, MIN_PITCH_DEG, MAX_PITCH_DEG)
		_manual_pitch = true


func update_pose(delta: float, instant: bool = false) -> void:
	if cam == null or target == null or not is_instance_valid(target):
		return
	if not _manual_pitch:
		var dt_k := clampf((target_dist - MIN_DIST) / (MAX_DIST - MIN_DIST), 0.0, 1.0)
		target_pitch_deg = lerpf(-9.0, -42.0, pow(dt_k, 0.85))
	if instant:
		yaw_offset_deg = target_yaw_offset_deg
		pitch_deg = target_pitch_deg
		dist = target_dist
	else:
		var k := clampf(delta * 7.5, 0.0, 1.0)
		yaw_offset_deg = lerpf(yaw_offset_deg, target_yaw_offset_deg, k)
		pitch_deg = lerpf(pitch_deg, target_pitch_deg, k)
		dist = lerpf(dist, target_dist, k)

	var ship_heading := float(target.get("heading_rad")) if target.get("heading_rad") != null else 0.0
	var look_yaw := ship_heading + deg_to_rad(yaw_offset_deg)
	var pitch := deg_to_rad(pitch_deg)
	# 注视点略高于船腹，让真实地平线落在画面上三分之一处
	var look_pt := target.global_position + Vector3(0.0, 2.8, 0.0)
	var back_dir := Vector3(-sin(look_yaw) * cos(pitch), -sin(pitch), cos(look_yaw) * cos(pitch))
	var cam_pos := look_pt + back_dir * dist

	# 相机防穿水保护
	var min_y := 1.9
	if _wave_field != null:
		min_y = float(_wave_field.sample_surface_y(cam_pos.x, cam_pos.z, _ocean_t, 1.0)) + 1.85
	cam_pos.y = maxf(cam_pos.y, min_y)

	if not instant and _shake_left > 0.0:
		_shake_left = maxf(_shake_left - maxf(delta, 0.0), 0.0)
		var falloff := (_shake_left / maxf(_shake_dur, 0.05))
		_shake_phase += maxf(delta, 0.0) * 46.0
		var right_axis := Vector3(cos(look_yaw), 0.0, sin(look_yaw))
		var shake_off := right_axis * (sin(_shake_phase) * _shake_amp * falloff) + Vector3.UP * (cos(_shake_phase * 1.37) * _shake_amp * 0.6 * falloff)
		look_pt += shake_off
		if _shake_left <= 0.0:
			_shake_amp = 0.0

	cam.look_at_from_position(cam_pos, look_pt, Vector3.UP)


func _process(delta: float) -> void:
	update_pose(delta, false)


func get_camera_state() -> Dictionary:
	return {
		"pos": cam.global_position if cam != null else Vector3.ZERO,
		"yaw_offset_deg": yaw_offset_deg,
		"pitch_deg": pitch_deg,
		"dist": dist,
	}
