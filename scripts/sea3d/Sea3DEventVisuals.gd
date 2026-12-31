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
	_anchor = _anchor_for(_active_event, ship_state)
	root.position = _anchor
	root.visible = true
	_bob_t = 0.0
	_flash_alpha = 0.0
	if _highlight != null:
		_highlight.visible = _is_interactive(kind)
		_highlight.position = _anchor + Vector3(0.0, 0.25, 0.0)
		_highlight.rotation.y = 0.0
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


func tick(dt: float, ship_state: Dictionary = {}, event: Dictionary = {}) -> void:
	if _active_root == null:
		return
	_active_event = event.duplicate(true)
	var a := _anchor_for(_active_event, ship_state)
	_anchor = a
	_active_root.position = a
	if _highlight != null:
		_highlight.position = a + Vector3(0.0, 0.25, 0.0)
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


func _anchor_for(ev: Dictionary, ship_state: Dictionary) -> Vector3:
	if ev.has("anchor_world") and ev["anchor_world"] is Vector3:
		return ev["anchor_world"]
	if ev.has("world_pos") and ev["world_pos"] is Vector3:
		return ev["world_pos"]
	var base := Vector3.ZERO
	for k in ["world_pos", "position", "pos", "ship_pos"]:
		var v = ship_state.get(k)
		if v is Vector3:
			base = v
			break
		if v is Vector2:
			base = Vector3(v.x, 0.0, v.y)
			break
	var off = ev.get("visual_offset", Vector2.ZERO)
	if off is Vector2:
		base += Vector3(off.x, 0.0, off.y)
	elif off is Vector3:
		base += off
	return base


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
			_build_ship(root, "PirateShip", UiTheme.CINNABAR, UiTheme.INK_SOFT, 1, 1.1)
			_add_smoke(root, Vector3(0, 4.0, 0))
		KIND_MERCHANT:
			var a := _build_ship(root, "Merchant_A", UiTheme.TEXT, UiTheme.MOSS, 1, 1.0)
			a.position = Vector3(-13, 0, 4)
			var b := _build_ship(root, "Merchant_B", UiTheme.TEXT, UiTheme.MOSS, 1, 0.92)
			b.position = Vector3(14, 0, -8)
		KIND_DISCOVERY:
			_build_discovery(root)
		KIND_TREASURE:
			_build_treasure(root)
		KIND_MUTINY:
			_build_mutiny(root)
		KIND_YUAN_PATROL:
			_build_ship(root, "Patrol_Main", UiTheme.INK_SOFT, UiTheme.CINNABAR, 1, 1.15)
			for i in range(2):
				var wing := _build_ship(root, "Patrol_Wing_%d" % i, UiTheme.INK_SOFT, UiTheme.CINNABAR, 1, 0.9)
				wing.position = Vector3(-11.0 + 22.0 * float(i), 0, 6.0)
		KIND_REFUGEE:
			_build_sampan(root, true)
			_add_smoke(root, Vector3(0, 3.4, 0))
		KIND_REQUISITION:
			_build_ship(root, "OfficialShip", UiTheme.MOSS, UiTheme.SEAL, 1, 1.05)
			_cyl(root, "Drum", 0.65, 0.65, 0.9, Vector3(2.6, 2.0, -1.0), UiTheme.CINNABAR, 1.0, Vector3(0, 0, PI * 0.5))
		KIND_BLOCKADE:
			for i in range(3):
				var ship := _build_ship(root, "Blockade_%d" % i, UiTheme.CINNABAR, UiTheme.CINNABAR, 1, 1.05)
				ship.position = Vector3(-22.0 + 22.0 * float(i), 0, 0)
		_:
			_build_marker(root, UiTheme.GOLD)
	return root


func _build_storm(root: Node3D) -> void:
	_box(root, "WaveWall", Vector3(90, 10, 3), Vector3(0, 4.5, -30), UiTheme.VEIL, 0.82)
	_box(root, "WaveCrest", Vector3(90, 2.2, 4), Vector3(0, 9.6, -30), UiTheme.TEXT, 0.76)
	for i in range(4):
		_box(root, "RainWall_%d" % i, Vector3(2.0, 16, 2.0), Vector3(-18.0 + 12.0 * float(i), 8, -18.0 - 3.0 * float(i)), UiTheme.TIDE, 0.35)
	if not _headless:
		_add_rain(root)


func _build_shoal(root: Node3D) -> void:
	_box(root, "MuddyWater", Vector3(46, 0.25, 28), Vector3(0, 0.15, 0), UiTheme.HONEY, 0.72)
	for i in range(5):
		var r := _prism(root, "Reef_%d" % i, Vector3(2.2 + float(i), 2.8 + float(i) * 0.4, 2.0), Vector3(-12.0 + 6.0 * float(i), 0.8, -6.0 + 2.0 * float((i * 3) % 5)), UiTheme.MOSS, 1.0, Vector3(0, float(i) * 0.7, 0))
		_mark_bob(r, 0.08, 1.4, float(i))
	_cyl(root, "WarningPost", 0.18, 0.18, 4.0, Vector3(0, 2.0, 0), UiTheme.GOLD)
	_box(root, "WarningFlag", Vector3(2.2, 1.2, 0.1), Vector3(1.0, 3.4, 0), UiTheme.CINNABAR)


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


func _build_mutiny(root: Node3D) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 3.0
	ring.outer_radius = 3.5
	ring.rings = 20
	ring.ring_segments = 6
	_mesh_node(root, "DeckAlarmRing", ring, Vector3(0, 0.4, 0), Vector3(PI * 0.5, 0, 0), Vector3.ONE, UiTheme.CINNABAR, 0.9)
	for i in range(3):
		_cyl(root, "DeckLantern_%d" % i, 0.35, 0.35, 0.8, Vector3(-3.0 + 3.0 * float(i), 2.2, -2.0), UiTheme.CINNABAR, 1.0)
	_box(root, "OarRail", Vector3(7.0, 0.35, 0.35), Vector3(0, 1.2, 1.5), UiTheme.HONEY)


func _build_marker(root: Node3D, token: Color) -> void:
	_cyl(root, "MarkerPost", 0.22, 0.28, 5.0, Vector3(0, 2.5, 0), token)
	var ring := TorusMesh.new()
	ring.inner_radius = 5.0
	ring.outer_radius = 5.35
	ring.rings = 28
	ring.ring_segments = 6
	_mesh_node(root, "MarkerRing", ring, Vector3(0, 0.35, 0), Vector3(PI * 0.5, 0, 0), Vector3.ONE, token, 0.85, true)
	_box(root, "MarkerPennant", Vector3(2.0, 1.1, 0.12), Vector3(1.0, 4.4, 0), token)


func _build_ship(root: Node3D, node_name: String, sail_token: Color, flag_token: Color, count: int, scl: float) -> Node3D:
	var ship := Node3D.new()
	ship.name = node_name
	ship.scale = Vector3.ONE * scl
	root.add_child(ship)
	_box(ship, "Hull", Vector3(4.2, 1.7, 12.0), Vector3(0, 0.8, 0), UiTheme.INK_SOFT)
	_prism(ship, "Bow", Vector3(4.2, 1.7, 3.0), Vector3(0, 0.8, -7.2), UiTheme.INK_SOFT, 1.0, Vector3(PI * 0.5, PI, 0))
	_box(ship, "Deck", Vector3(4.0, 0.25, 9.0), Vector3(0, 1.75, 1.0), UiTheme.HONEY)
	_box(ship, "SternCastle", Vector3(3.6, 1.8, 2.2), Vector3(0, 2.6, 4.6), UiTheme.INK)
	_cyl(ship, "Mast", 0.18, 0.26, 8.4, Vector3(0, 6.0, -0.6), UiTheme.INK_SOFT)
	var sail := _box(ship, "BattenSail", Vector3(4.6, 5.0, 0.12), Vector3(0, 6.0, -0.6), sail_token, 0.96)
	sail.rotation.y = 0.06
	for i in range(5):
		_box(ship, "Batten_%d" % i, Vector3(4.7, 0.1, 0.2), Vector3(0, 4.0 + 1.0 * float(i), -0.55), UiTheme.HONEY)
	_box(ship, "MastFlag", Vector3(1.8, 1.0, 0.1), Vector3(1.0, 9.2, -0.6), flag_token)
	_cyl(ship, "Rudder", 0.15, 0.15, 2.4, Vector3(0.8, 1.0, 5.8), UiTheme.INK_SOFT)
	_mark_bob(ship, 0.3, 1.1, float(count))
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
	p.amount = 80
	p.lifetime = 1.1
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(36, 8, 24)
	p.direction = Vector3(0.18, -1.0, 0.1)
	p.spread = 6.0
	p.initial_velocity_min = 22.0
	p.initial_velocity_max = 30.0
	p.gravity = Vector3(0.0, -18.0, 0.0)
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 1.2)
	qm.material = _mat(UiTheme.VEIL, 0.55, true)
	p.mesh = qm
	p.position = Vector3(0, 12, -8)
	root.add_child(p)


func _add_smoke(root: Node3D, pos: Vector3) -> void:
	if _headless:
		return
	var p := CPUParticles3D.new()
	p.name = "SmokeFx"
	p.amount = 14
	p.lifetime = 2.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3(0, 1, 0)
	p.spread = 18.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0.25, 0.4, 0)
	var qm := QuadMesh.new()
	qm.size = Vector2(1.1, 1.1)
	qm.material = _mat(UiTheme.TEXT_DIM, 0.5, true)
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
