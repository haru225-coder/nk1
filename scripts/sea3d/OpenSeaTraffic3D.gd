class_name OpenSeaTraffic3D
extends Node3D
## C2 线 3D 开放海疆远海帆影生态实体管理器（Milestone 3D-4）。
## 维护周遭开阔海域的海寇快船、元军哨船与沿海商舶（全部复用 SeaShip3D 真 3D 船模，敌红商白），
## 使用局部 RandomNumberGenerator 严格确定性生成，零全局随机流污染；自动避岸巡航、远离回收重刷。

const _Ship := preload("res://scripts/sea3d/SeaShip3D.gd")

const CONTACT_SPECS := [
	{"id": "pirate_01", "faction": "pirate", "name": "海寇快船", "type_id": "pirate_boat", "count": 2, "scale": 0.88, "speed": 3.4, "hostile": true, "crimson": true},
	{"id": "pirate_02", "faction": "pirate", "name": "闽海贼艘", "type_id": "pirate_boat", "count": 1, "scale": 0.85, "speed": 3.1, "hostile": true, "crimson": true},
	{"id": "patrol_01", "faction": "patrol", "name": "元军哨船", "type_id": "sea_falcon", "count": 3, "scale": 1.04, "speed": 3.8, "hostile": true, "crimson": true},
	{"id": "merchant_01", "faction": "merchant", "name": "过往商舶", "type_id": "keel_boat", "count": 1, "scale": 0.95, "speed": 3.0, "hostile": false, "crimson": false},
	{"id": "merchant_02", "faction": "merchant", "name": "浙闽运船", "type_id": "fu_ship_medium", "count": 1, "scale": 0.98, "speed": 2.8, "hostile": false, "crimson": false},
]

const SPAWN_MIN := 360.0
const SPAWN_MAX := 1450.0
const DESPAWN_DIST := 2600.0
const AGGRO_DIST := 420.0

var _wave_field = null
var _streamer = null
var _rng := RandomNumberGenerator.new()
## id -> {spec, ship3d, pos_xz, heading, cooldown, y, pitch, roll, alive}
var _contacts: Dictionary = {}


func setup(wf, p_streamer, player_xz: Vector2) -> void:
	_wave_field = wf
	_streamer = p_streamer
	_rng.seed = 12604
	for c in _contacts.values():
		var s: Node3D = c["ship3d"]
		if s != null and is_instance_valid(s):
			s.queue_free()
	_contacts.clear()
	for spec in CONTACT_SPECS:
		_spawn_contact(spec, player_xz)


func _spawn_contact(spec: Dictionary, player_xz: Vector2) -> void:
	var cid := str(spec["id"])
	var rg = _streamer.get("rolling_geo") if _streamer != null else null
	var spawn_xz := player_xz + Vector2(680.0, -420.0)
	var found := false
	for _try in range(18):
		var ang := _rng.randf() * TAU
		var d := _rng.randf_range(SPAWN_MIN, SPAWN_MAX)
		var cand := player_xz + Vector2(cos(ang), sin(ang)) * d
		if rg != null and bool(rg.is_baked):
			var safe: Vector2 = rg.call("find_open_water_near", cand.x, cand.y, -150.0, 900.0)
			var ti: Dictionary = rg.call("sample_terrain", safe.x, safe.y)
			if float(ti["sdf_m"]) <= -100.0 and safe.distance_to(player_xz) >= 260.0:
				spawn_xz = safe
				found = true
				break
		else:
			spawn_xz = cand
			found = true
			break
	if not found and rg != null and bool(rg.is_baked):
		spawn_xz = rg.call("find_open_water_near", player_xz.x + 520.0, player_xz.y - 320.0, -140.0, 1200.0)

	var s3d: Node3D = _Ship.new()
	s3d.name = "Traffic_%s" % cid
	s3d.set("manual_control", false)
	add_child(s3d)
	s3d.call("setup", _wave_field, rg, _Ship.DEFAULT_MESH, bool(spec["crimson"]))
	s3d.scale = Vector3.ONE * float(spec["scale"])
	var heading := _rng.randf_range(-PI, PI)

	var entry := {
		"spec": spec.duplicate(true),
		"ship3d": s3d,
		"pos_xz": spawn_xz,
		"heading": heading,
		"cooldown": 0.0,
		"y": 0.0,
		"pitch": 0.0,
		"roll": 0.0,
		"alive": true,
	}
	_contacts[cid] = entry
	_apply_pose(entry, 0.0, 0.0)


func step_traffic(delta: float, ocean_t: float, player_xz: Vector2, time_scale: float = 1.0) -> void:
	var dt := maxf(delta, 0.0)
	var move_dt := dt * clampf(time_scale, 1.0, 4.0)
	var rg = _streamer.get("rolling_geo") if _streamer != null else null
	for cid in _contacts.keys():
		var e: Dictionary = _contacts[cid]
		if not bool(e["alive"]):
			continue
		var s3d: Node3D = e["ship3d"]
		if s3d == null or not is_instance_valid(s3d):
			continue
		e["cooldown"] = maxf(0.0, float(e["cooldown"]) - dt)
		var spec: Dictionary = e["spec"]
		var pos_xz: Vector2 = e["pos_xz"]
		var heading := float(e["heading"])
		var spd := float(spec["speed"])

		# 远离玩家则回收重刷至周遭深水
		if pos_xz.distance_to(player_xz) > DESPAWN_DIST:
			s3d.queue_free()
			_spawn_contact(spec, player_xz)
			continue

		# 敌方在警戒距内缓慢转向靠近玩家
		if bool(spec["hostile"]) and float(e["cooldown"]) <= 0.0:
			var to_p := player_xz - pos_xz
			if to_p.length() < AGGRO_DIST and to_p.length() > 80.0:
				var want_h := atan2(to_p.x, -to_p.y)
				heading = lerp_angle(heading, want_h, clampf(dt * 0.45, 0.0, 1.0))

		# 前瞻避岸（不穿陆）
		var fwd := Vector2(sin(heading), -cos(heading)).normalized()
		if rg != null and bool(rg.is_baked):
			var ahead: Dictionary = rg.call("sample_terrain", pos_xz.x + fwd.x * 200.0, pos_xz.y + fwd.y * 200.0)
			if float(ahead["sdf_m"]) > -95.0:
				heading = wrapf(heading + dt * 1.15, -PI, PI)
				fwd = Vector2(sin(heading), -cos(heading)).normalized()
		var next_xz := pos_xz + fwd * spd * move_dt
		if rg != null and bool(rg.is_baked):
			var nt: Dictionary = rg.call("sample_terrain", next_xz.x, next_xz.y)
			if float(nt["sdf_m"]) > -42.0:
				heading = wrapf(heading + 0.9, -PI, PI)
				next_xz = pos_xz
		e["pos_xz"] = next_xz
		e["heading"] = heading
		_apply_pose(e, ocean_t, dt)


func _apply_pose(e: Dictionary, ocean_t: float, delta: float) -> void:
	var s3d: Node3D = e["ship3d"]
	var xz: Vector2 = e["pos_xz"]
	var heading := float(e["heading"])
	var sc := float((e["spec"] as Dictionary)["scale"])
	var y_cur := float(e["y"])
	var pitch_cur := float(e["pitch"])
	var roll_cur := float(e["roll"])
	if _wave_field != null:
		var fwd3 := Vector3(sin(heading), 0.0, -cos(heading)).normalized()
		var right3 := Vector3(-fwd3.z, 0.0, fwd3.x)
		var yb: float = _wave_field.sample_surface_y(xz.x + fwd3.x * 3.8 * sc, xz.y + fwd3.z * 3.8 * sc, ocean_t, 1.0)
		var ys: float = _wave_field.sample_surface_y(xz.x - fwd3.x * 3.8 * sc, xz.y - fwd3.z * 3.8 * sc, ocean_t, 1.0)
		var yp: float = _wave_field.sample_surface_y(xz.x - right3.x * 1.5 * sc, xz.y - right3.z * 1.5 * sc, ocean_t, 1.0)
		var yt: float = _wave_field.sample_surface_y(xz.x + right3.x * 1.5 * sc, xz.y + right3.z * 1.5 * sc, ocean_t, 1.0)
		var kf := 1.0 if delta <= 0.0 else clampf(delta * 4.5, 0.0, 1.0)
		y_cur = lerpf(y_cur, (yb + ys + yp + yt) * 0.25, kf)
		pitch_cur = lerpf(pitch_cur, atan2(yb - ys, 7.6 * sc) * 0.65, kf)
		roll_cur = lerpf(roll_cur, atan2(yp - yt, 3.0 * sc) * 0.55, kf)
	e["y"] = y_cur
	e["pitch"] = pitch_cur
	e["roll"] = roll_cur
	s3d.global_position = Vector3(xz.x, 0.0, xz.y)
	var hull_yaw := s3d.get_node_or_null("HullYaw") as Node3D
	var hull_float := hull_yaw.get_node_or_null("HullFloat") as Node3D if hull_yaw != null else null
	if hull_yaw != null:
		hull_yaw.rotation.y = -heading
	if hull_float != null:
		hull_float.position.y = y_cur
		hull_float.rotation.x = pitch_cur
		hull_float.rotation.z = roll_cur


func get_contacts(player_xz: Vector2) -> Array:
	var out: Array = []
	var rg = _streamer.get("rolling_geo") if _streamer != null else null
	for cid in _contacts.keys():
		var e: Dictionary = _contacts[cid]
		if not bool(e["alive"]):
			continue
		var spec: Dictionary = e["spec"]
		var xz: Vector2 = e["pos_xz"]
		var ll := Vector2(118.78, 24.78)
		if rg != null and bool(rg.is_baked):
			ll = rg.call("world_to_lonlat", xz.x, xz.y)
		out.append({
			"id": str(cid),
			"faction": str(spec["faction"]),
			"name": str(spec["name"]),
			"type_id": str(spec["type_id"]),
			"count": int(spec["count"]),
			"hostile": bool(spec["hostile"]),
			"pos_xz": xz,
			"pos_3d": Vector3(xz.x, float(e["y"]), xz.y),
			"dist_m": player_xz.distance_to(xz),
			"heading_rad": float(e["heading"]),
			"cooldown": float(e["cooldown"]),
			"lonlat": ll,
		})
	return out


func get_nearest_hostile(player_xz: Vector2, max_dist: float = 148.0) -> Dictionary:
	var best_d := max_dist + 1.0
	var best: Dictionary = {}
	for c in get_contacts(player_xz):
		if not bool(c["hostile"]) or float(c["cooldown"]) > 0.0:
			continue
		var d := float(c["dist_m"])
		if d <= max_dist and d < best_d:
			best_d = d
			best = c
	return best


func get_nearest_merchant(player_xz: Vector2, max_dist: float = 175.0) -> Dictionary:
	var best_d := max_dist + 1.0
	var best: Dictionary = {}
	for c in get_contacts(player_xz):
		if bool(c["hostile"]):
			continue
		var d := float(c["dist_m"])
		if d <= max_dist and d < best_d:
			best_d = d
			best = c
	return best


func remove_contact(contact_id: String) -> bool:
	if not _contacts.has(contact_id):
		return false
	var e: Dictionary = _contacts[contact_id]
	e["alive"] = false
	var s3d: Node3D = e["ship3d"]
	if s3d != null and is_instance_valid(s3d):
		s3d.queue_free()
	_contacts.erase(contact_id)
	return true


func set_contact_cooldown(contact_id: String, sec: float) -> void:
	if _contacts.has(contact_id):
		_contacts[contact_id]["cooldown"] = maxf(0.0, sec)


func place_contact_near(contact_id: String, pos_xz: Vector2, heading: float = 0.0) -> bool:
	if not _contacts.has(contact_id):
		return false
	var e: Dictionary = _contacts[contact_id]
	e["pos_xz"] = pos_xz
	e["heading"] = heading
	e["cooldown"] = 0.0
	_apply_pose(e, 0.0, 0.0)
	return true
