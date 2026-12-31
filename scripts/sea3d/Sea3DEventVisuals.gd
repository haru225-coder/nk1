class_name Sea3DEventVisuals
extends Node3D

const KIND_STORM := 3
const KIND_SHOAL := 8
const KIND_CALM := 1
const KIND_CURRENT := 2
const KIND_LOST := 9
const KIND_PIRATE := 4
const KIND_MERCHANT := 5
const KIND_DISCOVERY := 6
const KIND_TREASURE := 14
const KIND_MUTINY := 7
const KIND_YUAN_PATROL := 11
const KIND_REFUGEE := 12
const KIND_REQUISITION := 10
const KIND_BLOCKADE := 13

const KIND_NAMES := {
	1: "CALM",
	2: "CURRENT",
	3: "STORM",
	4: "PIRATE",
	5: "MERCHANT",
	6: "DISCOVERY",
	7: "MUTINY",
	8: "SHOAL",
	9: "LOST",
	10: "REQUISITION",
	11: "YUAN_PATROL",
	12: "REFUGEE",
	13: "BLOCKADE",
	14: "TREASURE",
}

const SHIP_GLB := "res://assets/ships/song_quanzhou.glb"
const SAIL_SHADER := "res://assets/shaders/song_sail.gdshader"
const MIN_SHIP_CLEARANCE := 24.0

var _headless := false
var _ctx: Dictionary = {}
var _root: Node3D = null
var _stage: Node3D = null
var _highlight: MeshInstance3D = null
var _active_kind := 0
var _last_kind := 0
var _active_event: Dictionary = {}
var _active_root: Node3D = null
var _pool: Dictionary = {}
var _mats: Dictionary = {}
var _anchor := Vector3.ZERO
var _bob_t := 0.0
var _flash_alpha := 0.0
var _last_state: Dictionary = {}


func setup(ctx: Dictionary = {}) -> void:
	_ctx = ctx
	_headless = bool(ctx.get("headless", DisplayServer.get_name() == "headless"))
	if _root == null:
		_root = Node3D.new()
		_root.name = "EventStage"
		add_child(_root)
		_stage = Node3D.new()
		_stage.name = "Entities"
		_root.add_child(_stage)
		_highlight = _make_highlight()
		_root.add_child(_highlight)
		_highlight.visible = false


func _ready() -> void:
	if _root == null:
		var h := DisplayServer.get_name() == "headless"
		var c := _ctx.duplicate()
		c["headless"] = bool(_ctx.get("headless", h))
		setup(c)


func is_headless() -> bool:
	return _headless


func get_active_visual() -> Node3D:
	return _active_root


func get_active_kind() -> int:
	return _active_kind


func get_pooled_count(kind: int = -1) -> int:
	if kind >= 0:
		return (_pool.get(kind, []) as Array).size()
	var n := 0
	for k in _pool.keys():
		n += (_pool[k] as Array).size()
	return n


func get_visual_state() -> Dictionary:
	var names: Array = []
	if _active_root != null:
		for c in _active_root.get_children():
			names.append(str(c.name))
	return {
		"headless": _headless,
		"kind": _active_kind,
		"last_kind": _last_kind,
		"kind_name": str(KIND_NAMES.get(_active_kind, "")),
		"node_name": str(_active_root.name) if _active_root != null else "",
		"active": _active_root != null,
		"entity_count": _stage.get_child_count() if _stage != null else 0,
		"pooled_count": get_pooled_count(),
		"has_highlight": _highlight != null and _highlight.visible,
		"highlight_node": str(_highlight.name) if _highlight != null else "",
		"has_sampan": _find_meta(_active_root, "song_sampan") != null,
		"children": names,
		"particles": _active_root != null and _has_particle_node(_active_root),
		"bobbing": (not _headless) and _active_root != null,
		"flash": _flash_alpha,
		"anchor": _anchor,
		"event_title": str(_active_event.get("title", "")),
		"last_state": _last_state,
	}


func show_event(kind: int, ev: Dictionary = {}, ship_state: Dictionary = {}) -> Node3D:
	if _root == null:
		setup({})
	_clear_active()
	_active_kind = kind
	_last_kind = kind
	_active_event = ev.duplicate(true)
	var root: Node3D = null
	var pool: Array = _pool.get(kind, [])
	if not pool.is_empty():
		root = pool.pop_back() as Node3D
		root.visible = true
	else:
		root = _build_root(kind)
		_stage.add_child(root)
	if root.get_parent() != _stage:
		if root.get_parent() != null:
			root.reparent(_stage)
		else:
			_stage.add_child(root)
	_active_root = root
	_anchor = _anchor_for_kind(kind, _active_event, ship_state)
	root.position = _anchor
	_orient_root(kind, root, ship_state)
	root.visible = true
	_bob_t = 0.0
	_flash_alpha = 0.0
	if _highlight != null:
		_highlight.visible = _is_interactive(kind) and kind != KIND_MUTINY and kind != KIND_SHOAL
		_highlight.position = _anchor + Vector3(0.0, 0.18, 0.0)
		_highlight.rotation.y = 0.0
	_sync_ocean_shoal(kind == KIND_SHOAL)
	_sync_state()
	return root


func clear_event() -> void:
	_clear_active()
	_sync_state()


func _clear_active() -> void:
	if _active_root != null and is_instance_valid(_active_root):
		_active_root.visible = false
		var arr: Array = _pool.get(_active_kind, [])
		if _active_root.get_parent() == _stage:
			_stage.remove_child(_active_root)
		arr.append(_active_root)
		_pool[_active_kind] = arr
	_active_root = null
	_active_kind = 0
	_active_event = {}
	if _highlight != null:
		_highlight.visible = false
	_sync_ocean_shoal(false)


func tick(dt: float, ship_state: Dictionary = {}, event: Dictionary = {}) -> void:
	if _active_root == null:
		return
	_active_event = event.duplicate(true)
	var a := _anchor_for_kind(_active_kind, _active_event, ship_state)
	_anchor = a
	_active_root.position = a
	if _highlight != null:
		_highlight.position = a + Vector3(0.0, 0.18, 0.0)
		_highlight.rotation.y += dt * 0.6
	if not _headless:
		_bob_t += dt
		for c in _active_root.get_children():
			if c.has_meta("bob_amp"):
				var base := c.get_meta("bob_base", c.position) as Vector3
				var amp := float(c.get_meta("bob_amp", 0.0))
				var spd := float(c.get_meta("bob_speed", 1.0))
				var ph := float(c.get_meta("bob_phase", 0.0))
				c.position = Vector3(base.x, base.y + sin(_bob_t * spd + ph) * amp, base.z)
				c.rotation.z = sin(_bob_t * spd * 0.7 + ph) * 0.035
			if c.has_meta("pulse_spin"):
				c.rotation.y += dt * float(c.get_meta("pulse_spin", 1.4))
			if c.has_meta("pulse_scale"):
				var bs := c.get_meta("pulse_base_scale", Vector3.ONE) as Vector3
				var pk := 1.0 + sin(_bob_t * 4.2) * float(c.get_meta("pulse_scale", 0.12))
				c.scale = bs * pk
		_flash_alpha = maxf(0.0, _flash_alpha - dt * 2.5)
	_sync_state()


func flash(strength: float = 1.0) -> void:
	if _headless:
		_flash_alpha = 0.0
		_sync_state()
		return
	_flash_alpha = clampf(strength, 0.0, 1.0)


func set_highlight(visible: bool) -> void:
	if _highlight != null:
		_highlight.visible = visible
	_sync_state()


func _sync_state() -> void:
	_last_state = {
		"headless": _headless,
		"kind": _active_kind,
		"last_kind": _last_kind,
		"kind_name": str(KIND_NAMES.get(_active_kind, "")),
		"node_name": str(_active_root.name) if _active_root != null else "",
		"active": _active_root != null,
		"entity_count": _stage.get_child_count() if _stage != null else 0,
		"pooled_count": get_pooled_count(),
		"has_highlight": _highlight != null and _highlight.visible,
		"has_sampan": _find_meta(_active_root, "song_sampan") != null,
		"particles": _active_root != null and _has_particle_node(_active_root),
		"bobbing": (not _headless) and _active_root != null,
		"flash": _flash_alpha,
		"anchor": _anchor,
		"title": str(_active_event.get("title", "")),
	}


func _ship_pos_from_state(ship_state: Dictionary) -> Vector3:
	for k in ["world_pos", "position", "pos", "ship_pos"]:
		var v = ship_state.get(k)
		if v is Vector3:
			return v
		if v is Vector2:
			return Vector3(v.x, 0.0, v.y)
	return Vector3.ZERO


func _ship_basis_xz(ship_state: Dictionary) -> Dictionary:
	var h := float(ship_state.get("heading_rad", 0.0))
	var fwd := Vector3(sin(h), 0.0, -cos(h)).normalized()
	var right := Vector3(cos(h), 0.0, sin(h)).normalized()
	return {"fwd": fwd, "right": right, "heading": h}


func _anchor_for(ev: Dictionary, ship_state: Dictionary) -> Vector3:
	return _anchor_for_kind(_active_kind, ev, ship_state)


func _anchor_for_kind(kind: int, ev: Dictionary, ship_state: Dictionary) -> Vector3:
	var ship_pos := _ship_pos_from_state(ship_state)
	var b := _ship_basis_xz(ship_state)
	var fwd: Vector3 = b["fwd"]
	var right: Vector3 = b["right"]
	var has_explicit := false
	var base := ship_pos
	if ev.has("anchor_world") and ev["anchor_world"] is Vector3:
		base = ev["anchor_world"]
		has_explicit = true
	elif ev.has("world_pos") and ev["world_pos"] is Vector3:
		base = ev["world_pos"]
		has_explicit = true
	else:
		var off = ev.get("visual_offset", Vector2.ZERO)
		if off is Vector2 and (off as Vector2).length_squared() > 0.01:
			base += Vector3(off.x, 0.0, off.y)
			has_explicit = true
		elif off is Vector3 and (off as Vector3).length_squared() > 0.01:
			base += off
			has_explicit = true

	# 闹舱发生在玩家船上，直接锚定在玩家船位
	if kind == KIND_MUTINY:
		return Vector3(ship_pos.x, 0.0, ship_pos.z)

	# 其余事件（敌船/商船/浅滩/风暴/漂流物）绝不能叠在玩家船上，保持最小安全间距并摆入前方视野
	var min_clear := 0.0
	var default_fwd := 30.0
	var default_side := 0.0
	match kind:
		KIND_PIRATE:
			min_clear = MIN_SHIP_CLEARANCE
			default_fwd = 28.0
			default_side = 9.0
		KIND_YUAN_PATROL:
			min_clear = MIN_SHIP_CLEARANCE + 4.0
			default_fwd = 34.0
			default_side = 0.0
		KIND_MERCHANT, KIND_REQUISITION, KIND_BLOCKADE:
			min_clear = MIN_SHIP_CLEARANCE
			default_fwd = 32.0
			default_side = -8.0
		KIND_REFUGEE, KIND_DISCOVERY, KIND_TREASURE:
			min_clear = 18.0
			default_fwd = 24.0
			default_side = 6.0
		KIND_SHOAL:
			min_clear = 20.0
			default_fwd = 26.0
			default_side = 0.0
		KIND_STORM:
			min_clear = 26.0
			default_fwd = 38.0
			default_side = 0.0

	if not has_explicit and min_clear > 0.0:
		base = ship_pos + fwd * default_fwd + right * default_side
	elif min_clear > 0.0:
		var delta := Vector3(base.x - ship_pos.x, 0.0, base.z - ship_pos.z)
		var dist := delta.length()
		if dist < min_clear:
			var push_dir := delta.normalized() if dist > 0.1 else (fwd + right * 0.25).normalized()
			base = ship_pos + push_dir * min_clear
	return Vector3(base.x, 0.0, base.z)


func _orient_root(kind: int, root: Node3D, ship_state: Dictionary) -> void:
	var h := float(ship_state.get("heading_rad", 0.0))
	match kind:
		KIND_PIRATE:
			# 略呈斜横拦截姿态，让玩家一眼看清船体与血红硬帆轮廓
			root.rotation.y = -h + deg_to_rad(52.0)
		KIND_YUAN_PATROL, KIND_BLOCKADE:
			# 横列迎面巡弋，展示旗舰与双翼编队
			root.rotation.y = -h + deg_to_rad(18.0)
		KIND_MERCHANT, KIND_REQUISITION:
			root.rotation.y = -h + deg_to_rad(-38.0)
		KIND_STORM:
			# 浪墙正对航向迎面压来
			root.rotation.y = -h
		KIND_SHOAL:
			root.rotation.y = -h
		KIND_MUTINY:
			root.rotation.y = -h
		_:
			root.rotation.y = 0.0


func _is_interactive(kind: int) -> bool:
	return kind in [KIND_PIRATE, KIND_MERCHANT, KIND_DISCOVERY, KIND_TREASURE, KIND_YUAN_PATROL, KIND_REFUGEE, KIND_REQUISITION, KIND_BLOCKADE, KIND_MUTINY, KIND_SHOAL, KIND_CURRENT]


func _make_highlight() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "InteractRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 7.2
	tm.outer_radius = 7.7
	tm.rings = 32
	tm.ring_segments = 8
	mi.mesh = tm
	mi.material_override = _mat(UiTheme.GOLD_HI, 0.88, true)
	mi.rotation.x = PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _mat(token: Color, alpha: float = 1.0, unshaded: bool = false) -> StandardMaterial3D:
	var key := "%d|%.2f|%s" % [token.to_rgba32(), alpha, str(unshaded)]
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(token.r, token.g, token.b, alpha)
	m.roughness = 0.86
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func _mesh_node(parent: Node3D, node_name: String, mesh: Mesh, pos: Vector3, rot: Vector3, scl: Vector3, token: Color, alpha: float = 1.0, unshaded: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	mi.material_override = _mat(token, alpha, unshaded)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, token: Color, alpha: float = 1.0, rot: Vector3 = Vector3.ZERO, unshaded: bool = false) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh_node(parent, node_name, bm, pos, rot, Vector3.ONE, token, alpha, unshaded)


func _cyl(parent: Node3D, node_name: String, radius_top: float, radius_bottom: float, height: float, pos: Vector3, token: Color, alpha: float = 1.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius_top
	cm.bottom_radius = radius_bottom
	cm.height = height
	cm.radial_segments = 10
	return _mesh_node(parent, node_name, cm, pos, rot, Vector3.ONE, token, alpha)


func _prism(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, token: Color, alpha: float = 1.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var pm := PrismMesh.new()
	pm.size = size
	return _mesh_node(parent, node_name, pm, pos, rot, Vector3.ONE, token, alpha)


func _mark_bob(node: Node3D, amp: float = 0.25, speed: float = 1.1, phase: float = 0.0) -> void:
	node.set_meta("bob_amp", amp)
	node.set_meta("bob_speed", speed)
	node.set_meta("bob_phase", phase)
	node.set_meta("bob_base", node.position)


func _build_root(kind: int) -> Node3D:
	var root := Node3D.new()
	root.name = "EventVisual_" + str(KIND_NAMES.get(kind, str(kind)))
	root.set_meta("kind", kind)
	if kind == KIND_DISCOVERY or kind == KIND_TREASURE or kind == KIND_REFUGEE:
		root.set_meta("drift_owner", str(KIND_NAMES.get(kind, "")))
	match kind:
		KIND_STORM:
			_build_storm(root)
		KIND_SHOAL:
			_build_shoal(root)
		KIND_CALM:
			_build_calm(root)
		KIND_CURRENT:
			_build_current(root)
		KIND_LOST:
			_build_lost(root)
		KIND_PIRATE:
			_build_ship(root, "PirateShip", Color(0.56, 0.11, 0.09), Color(0.11, 0.11, 0.12), 1, 0.96, Color(0.28, 0.22, 0.18))
			_add_smoke(root, Vector3(0, 4.6, 2.2))
		KIND_MERCHANT:
			var a := _build_ship(root, "Merchant_A", Color(0.84, 0.78, 0.64), Color(0.22, 0.36, 0.26), 1, 0.96, Color(0.42, 0.32, 0.22))
			a.position = Vector3(-15.0, 0.0, 5.0)
			var b := _build_ship(root, "Merchant_B", Color(0.80, 0.74, 0.60), Color(0.22, 0.36, 0.26), 2, 0.88, Color(0.40, 0.30, 0.21))
			b.position = Vector3(16.0, 0.0, -9.0)
		KIND_DISCOVERY:
			_build_discovery(root)
		KIND_TREASURE:
			_build_treasure(root)
		KIND_MUTINY:
			_build_mutiny(root)
		KIND_YUAN_PATROL:
			_build_ship(root, "Patrol_Main", Color(0.18, 0.21, 0.26), Color(0.76, 0.16, 0.12), 1, 1.12, Color(0.20, 0.21, 0.23))
			for i in range(2):
				var wing := _build_ship(root, "Patrol_Wing_%d" % i, Color(0.20, 0.23, 0.28), Color(0.76, 0.16, 0.12), i + 2, 0.86, Color(0.22, 0.22, 0.24))
				wing.position = Vector3(-19.0 + 38.0 * float(i), 0.0, -8.0)
		KIND_REFUGEE:
			_build_sampan(root, true)
			_add_smoke(root, Vector3(0, 3.4, 0))
		KIND_REQUISITION:
			_build_ship(root, "OfficialShip", Color(0.32, 0.38, 0.28), Color(0.72, 0.56, 0.24), 1, 1.02, Color(0.34, 0.26, 0.18))
		KIND_BLOCKADE:
			for i in range(3):
				var ship := _build_ship(root, "Blockade_%d" % i, Color(0.24, 0.18, 0.20), Color(0.76, 0.16, 0.12), i + 1, 1.02, Color(0.20, 0.20, 0.22))
				ship.position = Vector3(-26.0 + 26.0 * float(i), 0.0, -4.0 if i == 1 else 2.0)
		_:
			_build_marker(root, UiTheme.GOLD)
	return root


func _build_wave_wall_mesh(width: float, max_h: float, thickness: float, is_crest: bool) -> ArrayMesh:
	var nx := 36
	var nz := 10
	var verts := PackedVector3Array()
	verts.resize((nx + 1) * (nz + 1))

	for ix in range(nx + 1):
		var u := float(ix) / float(nx)
		var x := (u - 0.5) * width
		# 两端自然收低融入海面，杜绝硬切矩形端面
		var end_taper := pow(sin(u * PI), 0.72)
		var ridge := 0.78 + 0.24 * sin(u * TAU * 2.5 + 0.6) + 0.14 * cos(u * TAU * 5.2 - 1.1)
		var local_h := max_h * end_taper * ridge
		var arc_z := -pow((u - 0.5) * 2.0, 2.0) * 10.0

		for iz in range(nz + 1):
			var v := float(iz) / float(nz) # 0 = 迎面陡坡前脚, 1 = 背后缓坡尾脚
			var prof_y := 0.0
			var prof_z := 0.0
			if not is_crest:
				# 厚实卷涌剖面：前坡陡峭微前倾卷曲、浪背宽厚缓降
				var curl := sin(v * PI)
				var steep := pow(clampf(v / 0.32, 0.0, 1.0), 0.65) if v < 0.32 else pow(clampf((1.0 - v) / 0.68, 0.0, 1.0), 1.25)
				prof_y = -1.6 + (local_h + 1.6) * steep
				prof_z = (v - 0.30) * thickness - curl * 2.2 * end_taper
			else:
				# 浪顶翻卷厚白沫带（完整包裹卷顶前缘，略抬高前移消除与浪体穿插锯齿）
				var crest_arch := sin(v * PI)
				prof_y = local_h * 0.92 + crest_arch * (1.75 * end_taper) - 0.6 * (1.0 - end_taper)
				prof_z = (v - 0.38) * (thickness * 0.32) - 2.4 * end_taper
			var jitter := sin(x * 0.22 + float(iz) * 1.1) * 0.35 * end_taper
			verts[ix * (nz + 1) + iz] = Vector3(x, prof_y + jitter, arc_z + prof_z)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in range(nx):
		for iz in range(nz):
			var a := ix * (nz + 1) + iz
			var b := (ix + 1) * (nz + 1) + iz
			var c := (ix + 1) * (nz + 1) + (iz + 1)
			var d := ix * (nz + 1) + (iz + 1)
			for tri in [[a, c, b], [a, d, c]]:
				var v0 := verts[tri[0]]
				var v1 := verts[tri[1]]
				var v2 := verts[tri[2]]
				var n := (v1 - v0).cross(v2 - v0).normalized()
				if n.length_squared() < 1e-4:
					n = Vector3.UP
				st.set_normal(n); st.add_vertex(v0)
				st.set_normal(n); st.add_vertex(v1)
				st.set_normal(n); st.add_vertex(v2)
	return st.commit()


func _build_storm(root: Node3D) -> void:
	# 1. 厚实前浪墙（深暗墨青涌浪体 + 卷顶碎白沫，彻底移除竖向矩形 RainWall 盒）
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.09, 0.21, 0.26, 1.0)
	wall_mat.emission_enabled = true
	wall_mat.emission = Color(0.04, 0.11, 0.14)
	wall_mat.emission_energy_multiplier = 0.55
	wall_mat.roughness = 0.22
	wall_mat.specular = 0.72
	wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var crest_mat := StandardMaterial3D.new()
	crest_mat.albedo_color = Color(0.82, 0.86, 0.85, 0.94)
	crest_mat.roughness = 0.72
	crest_mat.specular = 0.18
	crest_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crest_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "WaveWall"
	wall_mi.mesh = _build_wave_wall_mesh(118.0, 10.8, 24.0, false)
	wall_mi.position = Vector3(0.0, 0.0, -14.0)
	wall_mi.material_override = wall_mat
	wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wall_mi)
	_mark_bob(wall_mi, 0.55, 1.35, 0.0)

	var crest_mi := MeshInstance3D.new()
	crest_mi.name = "WaveCrest"
	crest_mi.mesh = _build_wave_wall_mesh(114.0, 10.8, 24.0, true)
	crest_mi.position = Vector3(0.0, 0.0, -14.0)
	crest_mi.material_override = crest_mat
	crest_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crest_mi)
	_mark_bob(crest_mi, 0.55, 1.35, 0.0)

	# 2. 次层后涌（增强纵深厚重感）
	var back_mi := MeshInstance3D.new()
	back_mi.name = "WaveWallBack"
	back_mi.mesh = _build_wave_wall_mesh(140.0, 13.5, 30.0, false)
	back_mi.position = Vector3(6.0, 0.0, -34.0)
	back_mi.material_override = wall_mat
	back_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(back_mi)
	_mark_bob(back_mi, 0.65, 1.10, 1.4)

	if not _headless:
		_add_rain(root)
		# 浪顶狂风吹散水雾粒子
		var spray := CPUParticles3D.new()
		spray.name = "WaveSprayFx"
		spray.amount = 44
		spray.lifetime = 1.9
		spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		spray.emission_box_extents = Vector3(38.0, 1.2, 2.5)
		spray.direction = Vector3(0.15, 0.35, 1.0).normalized()
		spray.spread = 22.0
		spray.initial_velocity_min = 4.0
		spray.initial_velocity_max = 8.5
		spray.gravity = Vector3(0.0, -1.6, 1.2)
		spray.scale_amount_min = 1.8
		spray.scale_amount_max = 4.2
		var sm := QuadMesh.new()
		sm.size = Vector2(2.6, 2.0)
		sm.material = _fx_billboard_mat("res://assets/fx/mist_puff.png", Color(0.76, 0.81, 0.82, 0.32), false)
		spray.mesh = sm
		spray.position = Vector3(0.0, 9.2, -14.0)
		root.add_child(spray)


func _build_reef_rock_mesh(radius_xz: float, height: float, seed_val: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4100 + seed_val * 97
	var rings := 7
	var segs := 12
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()

	# 底部与顶部锚点
	var base_y := -1.8
	for ir in range(rings + 1):
		var t := float(ir) / float(rings) # 0 = 海底基座, 1 = 礁顶
		var y := lerpf(base_y, height, pow(t, 0.88))
		var r_profile := sin(clampf(t * 0.92 + 0.08, 0.0, 1.0) * PI * 0.5)
		r_profile = lerpf(1.22, 0.16, pow(t, 1.35)) * (0.75 + 0.25 * r_profile)
		for ia in range(segs):
			var ang := TAU * float(ia) / float(segs)
			var crag := 0.74 + 0.34 * sin(ang * 3.0 + float(seed_val) * 1.7 + t * 2.5) * cos(ang * 2.0 - t * 3.2)
			var jag := rng.randf_range(0.84, 1.18)
			var rx := radius_xz * r_profile * crag * jag
			var rz := radius_xz * r_profile * crag * (0.82 + 0.36 * cos(ang * 2.0 + float(seed_val))) * jag
			var y_jit := rng.randf_range(-0.18, 0.22) * (1.0 - t * 0.4)
			verts.append(Vector3(cos(ang) * rx, y + y_jit, sin(ang) * rz))

	var top_idx := verts.size()
	verts.append(Vector3(rng.randf_range(-0.25, 0.25), height + 0.35, rng.randf_range(-0.25, 0.25)))

	for ir in range(rings):
		var r0 := ir * segs
		var r1 := (ir + 1) * segs
		for ia in range(segs):
			var ia1 := (ia + 1) % segs
			var a := r0 + ia
			var b := r0 + ia1
			var c := r1 + ia1
			var d := r1 + ia
			indices.append(a); indices.append(c); indices.append(b)
			indices.append(a); indices.append(d); indices.append(c)

	var top_row := rings * segs
	for ia in range(segs):
		var ia1 := (ia + 1) % segs
		indices.append(top_row + ia)
		indices.append(top_idx)
		indices.append(top_row + ia1)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, indices.size(), 3):
		var v0 := verts[indices[i]]
		var v1 := verts[indices[i + 1]]
		var v2 := verts[indices[i + 2]]
		var n := (v1 - v0).cross(v2 - v0).normalized()
		if n.length_squared() < 1e-4:
			n = Vector3.UP
		st.set_normal(n); st.add_vertex(v0)
		st.set_normal(n); st.add_vertex(v1)
		st.set_normal(n); st.add_vertex(v2)
	return st.commit()


func _reef_rock_mat(dark_moss: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.24, 0.19, 1.0) if dark_moss else Color(0.26, 0.23, 0.20, 1.0)
	m.roughness = 0.72
	m.metallic = 0.04
	m.specular = 0.35
	return m


func _sync_ocean_shoal(active: bool) -> void:
	var ocean = _ctx.get("ocean", null)
	if ocean == null or not is_instance_valid(ocean):
		return
	if active and _active_root != null and is_instance_valid(_active_root):
		if ocean.has_method("set_shoal_params"):
			# 宋末暗调浑黄浅滩水色（贴合「水色发黄」文案）
			ocean.call("set_shoal_params", Color(0.64, 0.56, 0.30), 1.6, 6.8, 0.84)
		if ocean.has_method("set_reef_points"):
			var pts: Array = []
			var local_pts: Array = _active_root.get_meta("reef_local_pts", [])
			for item in local_pts:
				if item is Vector4:
					var lp: Vector4 = item
					var wp := _active_root.to_global(Vector3(lp.x, 0.0, lp.y))
					pts.append(Vector4(wp.x, wp.z, lp.z, lp.w))
			ocean.call("set_reef_points", pts)
	else:
		if ocean.has_method("set_reef_points"):
			ocean.call("set_reef_points", [])
		if ocean.has_method("set_shoal_params"):
			# 恢复近岸自然浅滩泛黄（仅在极浅水 1.4~5.5m 生效，深海不受影响）
			ocean.call("set_shoal_params", Color(0.62, 0.55, 0.30), 0.8, 2.8, 0.50)


func _build_shoal(root: Node3D) -> void:
	# 7 组实心、不透明、高低错落的暗黑玄武岩礁石群（扎根海底、不漂浮，周围由海面 shader 绘出泛黄浅水与拍礁白沫）
	var specs := [
		{"pos": Vector3(-11.5, 0.0, -4.5), "r": 2.9, "h": 2.6, "moss": false},
		{"pos": Vector3(-5.2, 0.0, 2.8), "r": 2.4, "h": 1.9, "moss": true},
		{"pos": Vector3(0.4, 0.0, -1.8), "r": 3.6, "h": 3.4, "moss": false},
		{"pos": Vector3(6.8, 0.0, 3.4), "r": 2.7, "h": 2.3, "moss": true},
		{"pos": Vector3(12.2, 0.0, -3.2), "r": 3.1, "h": 2.9, "moss": false},
		{"pos": Vector3(-2.6, 0.0, -8.4), "r": 2.1, "h": 1.5, "moss": true},
		{"pos": Vector3(4.5, 0.0, -7.2), "r": 2.2, "h": 1.7, "moss": false},
	]
	var local_pts: Array = []
	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var r_xz := float(sp["r"])
		var h := float(sp["h"])
		var p: Vector3 = sp["pos"]
		var mi := MeshInstance3D.new()
		mi.name = "Reef_%d" % i
		mi.mesh = _build_reef_rock_mesh(r_xz, h, i + 1)
		mi.position = p
		mi.rotation.y = float(i) * 1.15
		mi.material_override = _reef_rock_mat(bool(sp["moss"]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)
		local_pts.append(Vector4(p.x, p.z, r_xz * 1.45, 0.95))
	root.set_meta("reef_local_pts", local_pts)


func _build_calm(root: Node3D) -> void:
	_box(root, "MirrorSea", Vector3(70, 0.12, 60), Vector3(0, 0.1, 0), UiTheme.TIDE, 0.42)
	var band := _box(root, "WindBand", Vector3(22, 0.2, 90), Vector3(-24, 0.22, -40), UiTheme.TIDE, 0.62)
	band.rotation.y = 0.25
	for i in range(6):
		var c := _cyl(root, "Ripple_%d" % i, 1.6, 2.2, 0.1, Vector3(-30.0 + 2.0 * float(i), 0.3, -12.0 - 9.0 * float(i)), UiTheme.VEIL, 0.5)
		c.rotation.x = PI * 0.5


func _build_current(root: Node3D) -> void:
	var band := _box(root, "CurrentBand", Vector3(18, 0.15, 100), Vector3(-14, 0.18, -20), UiTheme.TIDE, 0.64)
	band.rotation.y = 0.18
	for i in range(10):
		var x := -18.0 + 6.0 * float(i % 5)
		var z := -42.0 + 18.0 * float(i / 5) + float(i % 3) * 3.0
		var kelp := _box(root, "Kelp_%d" % i, Vector3(0.5, 0.25, 2.0), Vector3(x, 0.28, z), UiTheme.MOSS, 0.92)
		kelp.rotation.y = 0.2
		_mark_bob(kelp, 0.1, 1.7, float(i))
	for i in range(3):
		_box(root, "FlowMark_%d" % i, Vector3(0.3, 0.22, 4.0), Vector3(-10.0, 0.3, -20.0 - 22.0 * float(i)), UiTheme.TEXT, 0.75)


func _build_lost(root: Node3D) -> void:
	_cyl(root, "CompassBeacon", 0.5, 0.5, 6.0, Vector3(0, 3.0, 0), UiTheme.GOLD_HI, 0.9, Vector3.ZERO)
	_box(root, "CompassFlash", Vector3(2.4, 0.5, 0.5), Vector3(0, 6.2, 0), UiTheme.GOLD_HI, 1.0, Vector3.ZERO, true)
	for i in range(4):
		var fog := _cyl(root, "FogBank_%d" % i, 4.0 + float(i), 5.0 + float(i), 0.2, Vector3(-16.0 + 10.0 * float(i), 1.0, -10.0 - 4.0 * float(i)), UiTheme.VEIL, 0.5)
		fog.rotation.x = PI * 0.5


func _build_discovery(root: Node3D) -> void:
	_build_marker(root, UiTheme.GOLD)
	_cyl(root, "PagodaBase", 3.2, 4.0, 3.0, Vector3(-6, 1.5, -6), UiTheme.TEXT_DIM)
	_cyl(root, "Pagoda_Mid", 2.2, 3.0, 3.6, Vector3(-6, 4.8, -6), UiTheme.TEXT)
	_prism(root, "PagodaRoof", Vector3(6.0, 2.0, 6.0), Vector3(-6, 7.6, -6), UiTheme.SEAL)
	_cyl(root, "PagodaTop", 0.22, 0.22, 2.2, Vector3(-6, 9.6, -6), UiTheme.GOLD_HI)
	for i in range(4):
		var gull := _box(root, "Gull_%d" % i, Vector3(0.7, 0.12, 0.24), Vector3(-10.0 + 4.0 * float(i), 7.0 + float(i % 2) * 1.4, -12.0 - 1.2 * float(i)), UiTheme.TEXT, 0.95)
		gull.rotation.y = 0.4
		_mark_bob(gull, 0.4, 2.2, float(i))
	var drift := _build_ship(root, "DriftShip", UiTheme.TEXT_DIM, UiTheme.MOSS, 1, 0.62)
	drift.position = Vector3(-10, 0, 5)
	drift.rotation.z = deg_to_rad(8.0)
	drift.set_meta("drift_owner", "DISCOVERY")
	drift.set_meta("drift_role", "drifting_ship")


func _build_treasure(root: Node3D) -> void:
	_build_marker(root, UiTheme.CINNABAR)
	_cyl(root, "BuoyPole", 0.22, 0.3, 4.2, Vector3(0, 2.1, 0), UiTheme.INK_SOFT)
	_box(root, "BuoyRedCloth", Vector3(1.8, 1.4, 0.12), Vector3(0.9, 3.6, 0), UiTheme.CINNABAR)
	_cyl(root, "BuoyBase", 1.2, 1.5, 0.8, Vector3(0, 0.5, 0), UiTheme.HONEY)
	var mast := _cyl(root, "WreckMast", 0.28, 0.42, 7.0, Vector3(-8, 2.6, -6), UiTheme.INK_SOFT)
	mast.rotation.z = 0.28
	_box(root, "WreckBeam", Vector3(5.2, 0.35, 0.4), Vector3(-7.2, 4.6, -6), UiTheme.INK)
	_box(root, "WreckHull", Vector3(5.0, 1.2, 2.2), Vector3(-10.5, 0.5, -8.0), UiTheme.INK_SOFT, 1.0, Vector3(0, 0.5, 0.18))
	for i in range(3):
		var crate := _box(root, "CargoCrate_%d" % i, Vector3(1.1, 0.9, 1.1), Vector3(-12.6 + 2.1 * float(i % 2), 0.5, -3.2 - 1.5 * float(i)), UiTheme.HONEY)
		crate.rotation.y = 0.3 * float(i)
		crate.set_meta("drift_owner", "TREASURE")
		crate.set_meta("drift_role", "cargo_crate")
	var wreck := root.get_node_or_null("WreckHull")
	if wreck != null:
		wreck.set_meta("drift_owner", "TREASURE")
		wreck.set_meta("drift_role", "wreckage")


func _build_diamond_mesh(radius: float, half_h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, half_h, 0.0)
	var bot := Vector3(0.0, -half_h, 0.0)
	var pts: Array[Vector3] = [
		Vector3(radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius),
		Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, -radius),
	]
	for i in range(4):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % 4]
		var n_up := (b - top).cross(a - top).normalized()
		for v in [top, b, a]:
			st.set_normal(n_up)
			st.add_vertex(v)
		var n_dn := (a - bot).cross(b - bot).normalized()
		for v in [bot, a, b]:
			st.set_normal(n_dn)
			st.add_vertex(v)
	return st.commit()


func _emissive_mat(col: Color, emit_col: Color, emit_energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.emission_enabled = true
	m.emission = emit_col
	m.emission_energy_multiplier = emit_energy
	m.roughness = 0.42
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _build_mutiny(root: Node3D) -> void:
	# 1. 船身贴合朱砂红脉冲光环（紧裹玩家船体吃水线与甲板边缘，无文字）
	var ring := TorusMesh.new()
	ring.inner_radius = 3.7
	ring.outer_radius = 4.15
	ring.rings = 36
	ring.ring_segments = 10
	var deck_ring := MeshInstance3D.new()
	deck_ring.name = "DeckAlarmRing"
	deck_ring.mesh = ring
	deck_ring.position = Vector3(0.0, 0.45, 0.0)
	deck_ring.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	deck_ring.scale = Vector3(0.56, 1.32, 1.0)
	deck_ring.material_override = _emissive_mat(Color(0.72, 0.07, 0.05), Color(0.95, 0.12, 0.06), 1.6, 0.86)
	deck_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	deck_ring.set_meta("pulse_scale", 0.08)
	deck_ring.set_meta("pulse_base_scale", deck_ring.scale)
	root.add_child(deck_ring)

	# 2. 船上空悬浮朱砂警示菱形信标（主桅顶上方，醒目剪影 + 暗青铜外框，零文字）
	var beacon := Node3D.new()
	beacon.name = "MutinyBeacon"
	beacon.position = Vector3(0.0, 7.6, -0.2)
	beacon.scale = Vector3.ONE * 0.72
	root.add_child(beacon)
	_mark_bob(beacon, 0.28, 2.4, 0.0)
	beacon.set_meta("pulse_spin", 1.35)
	beacon.set_meta("pulse_scale", 0.09)
	beacon.set_meta("pulse_base_scale", beacon.scale)

	var core_mi := MeshInstance3D.new()
	core_mi.name = "MutinyDiamondCore"
	core_mi.mesh = _build_diamond_mesh(1.15, 2.10)
	core_mi.material_override = _emissive_mat(Color(0.82, 0.09, 0.06), Color(0.96, 0.15, 0.07), 1.85, 1.0)
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(core_mi)

	var halo := TorusMesh.new()
	halo.inner_radius = 1.65
	halo.outer_radius = 1.92
	halo.rings = 24
	halo.ring_segments = 8
	var halo_mi := MeshInstance3D.new()
	halo_mi.name = "MutinyDiamondFrame"
	halo_mi.mesh = halo
	halo_mi.rotation = Vector3(0.0, 0.0, PI * 0.25)
	halo_mi.material_override = _emissive_mat(Color(0.18, 0.12, 0.10), Color(0.85, 0.22, 0.08), 1.4, 0.95)
	halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(halo_mi)

	# 两侧暗金朱砂火炬警示角标（对称斜翼，强化「哗变危机」剪影辨识度）
	for side in [-1.0, 1.0]:
		var wing := MeshInstance3D.new()
		wing.name = "MutinyChevron_%s" % ("L" if side < 0.0 else "R")
		wing.mesh = _build_diamond_mesh(0.42, 0.95)
		wing.position = Vector3(side * 2.15, 0.0, 0.0)
		wing.rotation = Vector3(0.0, 0.0, side * -0.45)
		wing.material_override = _emissive_mat(Color(0.88, 0.24, 0.10), Color(1.0, 0.36, 0.12), 2.2, 1.0)
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.add_child(wing)

	# 3. 桅顶浓烟与火把火星粒子（无头模式下自动跳过）
	if not _headless:
		_add_smoke(root, Vector3(0.0, 5.4, -0.2))
		var embers := CPUParticles3D.new()
		embers.name = "MutinyEmbersFx"
		embers.amount = 36
		embers.lifetime = 1.6
		embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		embers.emission_sphere_radius = 1.1
		embers.direction = Vector3(0.18, 1.0, 0.12).normalized()
		embers.spread = 32.0
		embers.initial_velocity_min = 1.8
		embers.initial_velocity_max = 4.2
		embers.gravity = Vector3(0.25, 0.6, 0.0)
		embers.scale_amount_min = 0.45
		embers.scale_amount_max = 1.15
		var em_q := QuadMesh.new()
		em_q.size = Vector2(0.55, 0.55)
		em_q.material = _fx_billboard_mat("res://assets/fx/ember.png", Color(1.0, 0.36, 0.12, 0.95), true)
		embers.mesh = em_q
		embers.position = Vector3(0.0, 5.2, -0.2)
		root.add_child(embers)


func _build_marker(root: Node3D, token: Color) -> void:
	_cyl(root, "MarkerPost", 0.22, 0.28, 5.0, Vector3(0, 2.5, 0), token)
	var ring := TorusMesh.new()
	ring.inner_radius = 5.0
	ring.outer_radius = 5.35
	ring.rings = 28
	ring.ring_segments = 6
	_mesh_node(root, "MarkerRing", ring, Vector3(0, 0.35, 0), Vector3(PI * 0.5, 0, 0), Vector3.ONE, token, 0.85, true)
	_box(root, "MarkerPennant", Vector3(2.0, 1.1, 0.12), Vector3(1.0, 4.4, 0), token)


func _style_glb_ship(node: Node, sail_col: Color, hull_tint: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat == null:
					continue
				if str(mat.resource_name) == "Sail" or node.name == "Sails":
					var sh := load(SAIL_SHADER) as Shader
					if sh != null:
						var sm := ShaderMaterial.new()
						sm.shader = sh
						sm.set_shader_parameter("sail_color", Color(sail_col.r, sail_col.g, sail_col.b, 1.0))
						mi.set_surface_override_material(i, sm)
					else:
						mi.set_surface_override_material(i, _mat(sail_col, 1.0, false))
				elif mat is StandardMaterial3D:
					var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.albedo_color = dup.albedo_color.lerp(hull_tint, 0.45)
					dup.roughness = maxf(dup.roughness, 0.72)
					mi.set_surface_override_material(i, dup)
	for c in node.get_children():
		_style_glb_ship(c, sail_col, hull_tint)


func _build_pennant_mesh(length: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p0 := Vector3(0.0, height * 0.5, 0.0)
	var p1 := Vector3(0.0, -height * 0.5, 0.0)
	var p2 := Vector3(length * 0.55, height * 0.16, 0.18)
	var p3 := Vector3(length * 0.55, -height * 0.22, 0.18)
	var p4 := Vector3(length, -height * 0.06, -0.10)
	for tri in [[p0, p1, p2], [p2, p1, p3], [p2, p3, p4], [p0, p2, p1], [p2, p3, p1], [p2, p4, p3]]:
		var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
		for v in tri:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()


func _build_ship(root: Node3D, node_name: String, sail_token: Color, flag_token: Color, count: int, scl: float, hull_tint: Color = Color(0.30, 0.24, 0.19)) -> Node3D:
	var ship := Node3D.new()
	ship.name = node_name
	ship.scale = Vector3.ONE * scl
	root.add_child(ship)

	var packed := load(SHIP_GLB) as PackedScene
	if packed != null:
		var rig := packed.instantiate() as Node3D
		if rig != null:
			rig.name = "Model"
			rig.rotation.y = PI
			rig.position.y = -0.28
			ship.add_child(rig)
			var baked_sh := rig.get_node_or_null("Shadow") as Node3D
			if baked_sh != null:
				baked_sh.visible = false
			_style_glb_ship(rig, sail_token, hull_tint)
			# 桅顶素色燕尾战旗（无文字，远距一眼分辨敌我）
			var pen_mesh := _build_pennant_mesh(1.75, 0.62)
			_mesh_node(ship, "MastFlag", pen_mesh, Vector3(0.0, 6.15, -0.25), Vector3(0.0, 0.15, 0.0), Vector3.ONE, flag_token, 1.0, false)
	else:
		_box(ship, "Hull", Vector3(3.6, 1.5, 11.0), Vector3(0, 0.7, 0), hull_tint)
		_cyl(ship, "Mast", 0.16, 0.22, 8.0, Vector3(0, 5.5, -0.4), hull_tint)
		_box(ship, "BattenSail", Vector3(4.0, 4.6, 0.12), Vector3(0, 5.6, -0.4), sail_token, 1.0)
		_box(ship, "MastFlag", Vector3(1.8, 0.9, 0.1), Vector3(1.0, 9.0, -0.4), flag_token)

	_mark_bob(ship, 0.26, 1.05, float(count) * 1.3)
	ship.set_meta("kind", "ship")
	return ship


func _build_sampan(root: Node3D, with_cloth: bool) -> Node3D:
	var sampan := Node3D.new()
	sampan.name = "RefugeeSampan"
	sampan.set_meta("song_sampan", true)
	sampan.set_meta("drift_owner", "REFUGEE")
	sampan.set_meta("drift_role", "refugee_sampan")
	root.add_child(sampan)
	_box(sampan, "LowHull", Vector3(3.1, 0.75, 8.0), Vector3(0, 0.38, 0), UiTheme.HONEY)
	_prism(sampan, "BowSlope", Vector3(3.0, 0.75, 2.0), Vector3(0, 0.38, -4.8), UiTheme.HONEY, 1.0, Vector3(PI * 0.5, 0, 0))
	_box(sampan, "Deck", Vector3(2.8, 0.16, 6.0), Vector3(0, 0.78, 0.5), UiTheme.TEXT_DIM)
	_cyl(sampan, "Mast", 0.12, 0.18, 5.8, Vector3(0, 3.4, -1.0), UiTheme.INK_SOFT)
	var sail := _box(sampan, "HardSail", Vector3(3.1, 3.4, 0.1), Vector3(0, 3.8, -1.0), UiTheme.TEXT, 0.94)
	sail.rotation.z = 0.04
	for i in range(4):
		_box(sampan, "SailBatten_%d" % i, Vector3(3.25, 0.09, 0.16), Vector3(0, 2.3 + 1.0 * float(i), -0.95), UiTheme.HONEY)
	_box(sampan, "Rudder", Vector3(0.18, 1.4, 0.5), Vector3(0.7, 0.55, 4.2), UiTheme.INK_SOFT)
	for i in range(4):
		_box(sampan, "OverloadCrate_%d" % i, Vector3(0.8, 0.7, 0.8), Vector3(-0.7 + 0.65 * float(i), 1.15, 0.8 + 0.9 * float(i % 2)), UiTheme.HONEY)
	if with_cloth:
		_cyl(sampan, "ClothPole", 0.07, 0.07, 2.2, Vector3(1.15, 2.1, -2.0), UiTheme.INK_SOFT)
		_box(sampan, "WhiteCloth", Vector3(1.8, 1.3, 0.08), Vector3(2.05, 2.9, -2.0), UiTheme.TEXT, 0.96)
	_mark_bob(sampan, 0.34, 1.35, 0.7)
	return sampan


func _add_rain(root: Node3D) -> void:
	if _headless:
		return
	var p := CPUParticles3D.new()
	p.name = "RainFx"
	p.amount = 140
	p.lifetime = 0.95
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(32, 6, 22)
	p.direction = Vector3(0.22, -1.0, 0.12).normalized()
	p.spread = 5.0
	p.initial_velocity_min = 24.0
	p.initial_velocity_max = 32.0
	p.gravity = Vector3(0.0, -16.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.045, 1.45)
	var rmat := _fx_billboard_mat("res://assets/fx/rain_streak.png", Color(0.76, 0.81, 0.85, 0.34), false)
	rmat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	qm.material = rmat
	p.mesh = qm
	p.position = Vector3(0, 14, -6)
	root.add_child(p)


func _fx_billboard_mat(tex_path: String, tint: Color, additive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var tex := load(tex_path) as Texture2D
	if tex != null:
		m.albedo_texture = tex
	return m


func _add_smoke(root: Node3D, pos: Vector3) -> void:
	if _headless:
		return
	var p := CPUParticles3D.new()
	p.name = "SmokeFx"
	p.amount = 18
	p.lifetime = 2.4
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.55
	p.direction = Vector3(0.25, 1.0, 0.15).normalized()
	p.spread = 22.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0.4, 0.35, 0.1)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 2.2
	var qm := QuadMesh.new()
	qm.size = Vector2(1.5, 1.5)
	qm.material = _fx_billboard_mat("res://assets/fx/smoke_puff.png", Color(0.16, 0.14, 0.13, 0.58), false)
	p.mesh = qm
	p.position = pos
	root.add_child(p)


func _has_particle_node(n: Node) -> bool:
	if n == null:
		return false
	if n is CPUParticles3D or n is GPUParticles3D:
		return true
	for c in n.get_children():
		if _has_particle_node(c):
			return true
	return false


func _find_meta(n: Node, key: String) -> Node:
	if n == null:
		return null
	if n.has_meta(key):
		return n
	for c in n.get_children():
		var r := _find_meta(c, key)
		if r != null:
			return r
	return null
