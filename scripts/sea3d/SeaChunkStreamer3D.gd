class_name SeaChunkStreamer3D
extends Node3D
## C1 线东南沿海真 3D 流式地形分块器（Milestone 3D-3）。
## 以 CHUNK_SIZE=3200m 划分全球 1:20 坐标网格；每块烘焙外扩 PAD_M=400m 计算 Chamfer 双向 SDF，
## 确保相邻 Chunk 公共边界上的高度与法线 100% 连续无接缝。纯海块零三角形跳过。
## 同时维护随船滚动的 rolling_geo（驱动海洋 Shader 浅滩/拍岸浪与 CPU 海岸碰撞）及全部 14 港锚点。

const _GeoHeight := preload("res://scripts/sea3d/SeaGeoHeight.gd")
const _CoastShaderPath := "res://assets/shaders/sea3d/coast_terrain_2026.gdshader"
const _PortsJsonPath := "res://data/ports.json"

const CHUNK_SIZE := 3200.0
const PAD_M := 400.0
const STEP_M := 50.0
const ACTIVE_RADIUS := 1 # 3x3 = 9 块活跃窗口，覆盖 9.6km x 9.6km 直达物理地平线
const DOCK_RADIUS := 220.0
const ROLLING_HALF_EXT := 4800.0
const ROLLING_RES := 192
const RECENTER_DIST := 1400.0

var origin_lon: float = 118.78
var origin_lat: float = 24.78
var geo_scale: float = 20.0

var rolling_geo = null
var ocean_node: Node3D = null
var _terrain_mat: ShaderMaterial = null
var _stone_mat: StandardMaterial3D = null
var _tile_mat: StandardMaterial3D = null
var _wood_mat: StandardMaterial3D = null
var _fire_mat: StandardMaterial3D = null

## Vector2i(cx, cz) -> {root, has_land, beacon_nodes, tri_count}
var _active_chunks: Dictionary = {}
## port_id -> {id, name, lat, lon, world_xz, dock_xz, chunk, beacon_pos, dock_ready}
var _ports: Dictionary = {}
var _port_list: Array = []

var _current_chunk: Vector2i = Vector2i(999999, 999999)
var _total_loaded: int = 0
var _total_unloaded: int = 0
var _recenter_count: int = 0
var _initialized: bool = false


func setup(p_ocean: Node3D, p_origin_lon: float = 118.78, p_origin_lat: float = 24.78, p_geo_scale: float = 20.0) -> bool:
	ocean_node = p_ocean
	origin_lon = p_origin_lon
	origin_lat = p_origin_lat
	geo_scale = maxf(p_geo_scale, 1.0)

	_init_materials()

	rolling_geo = _GeoHeight.new()
	if not rolling_geo.load_sources(origin_lon, origin_lat, geo_scale):
		push_error("SeaChunkStreamer3D: 地理源加载失败")
		return false
	rolling_geo.bake_region(0.0, 0.0, ROLLING_HALF_EXT, ROLLING_RES)
	if ocean_node != null and ocean_node.has_method("bind_geo_height"):
		ocean_node.call("bind_geo_height", rolling_geo)

	_load_ports()
	_initialized = true
	return true


func _init_materials() -> void:
	_terrain_mat = ShaderMaterial.new()
	var sh := load(_CoastShaderPath) as Shader
	if sh != null:
		_terrain_mat.shader = sh

	_stone_mat = StandardMaterial3D.new()
	_stone_mat.albedo_color = Color(0.56, 0.52, 0.45)
	_stone_mat.roughness = 0.88

	_tile_mat = StandardMaterial3D.new()
	_tile_mat.albedo_color = Color(0.20, 0.22, 0.24)
	_tile_mat.roughness = 0.68

	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color(0.32, 0.21, 0.13)
	_wood_mat.roughness = 0.82

	_fire_mat = StandardMaterial3D.new()
	_fire_mat.albedo_color = Color(1.0, 0.74, 0.30)
	_fire_mat.emission_enabled = true
	_fire_mat.emission = Color(1.0, 0.60, 0.20)
	_fire_mat.emission_energy_multiplier = 4.2


static func chunk_of(wx: float, wz: float) -> Vector2i:
	return Vector2i(int(floor(wx / CHUNK_SIZE)), int(floor(wz / CHUNK_SIZE)))


static func chunk_center(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * CHUNK_SIZE, (float(c.y) + 0.5) * CHUNK_SIZE)


func _load_ports() -> void:
	_ports.clear()
	_port_list.clear()
	if not FileAccess.file_exists(_PortsJsonPath):
		return
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(_PortsJsonPath)) != OK:
		return
	var arr: Array = (j.data as Dictionary).get("ports", [])
	for p in arr:
		if not (p is Dictionary):
			continue
		var d: Dictionary = p
		var pid := str(d.get("id", ""))
		if pid == "":
			continue
		var lat := float(d.get("lat", 24.87))
		var lon := float(d.get("lon", 118.68))
		var w_xz: Vector2 = rolling_geo.lonlat_to_world(lon, lat)
		var cc := chunk_of(w_xz.x, w_xz.y)
		var rec := {
			"id": pid,
			"name": str(d.get("name", pid)),
			"lat": lat,
			"lon": lon,
			"world_xz": w_xz,
			"dock_xz": w_xz + Vector2(180.0, 120.0),
			"chunk": cc,
			"beacon_pos": Vector3(w_xz.x, 4.0, w_xz.y),
			"dock_ready": false,
		}
		_ports[pid] = rec
		_port_list.append(rec)


func update_stream(ship_xz: Vector2) -> Dictionary:
	if not _initialized:
		return {}
	var recentered := false
	var r_center: Vector2 = rolling_geo.baked_center
	if ship_xz.distance_to(r_center) > RECENTER_DIST:
		rolling_geo.bake_region(ship_xz.x, ship_xz.y, ROLLING_HALF_EXT, ROLLING_RES)
		if ocean_node != null and ocean_node.has_method("bind_geo_height"):
			ocean_node.call("bind_geo_height", rolling_geo)
		_recenter_count += 1
		recentered = true

	var target_c := chunk_of(ship_xz.x, ship_xz.y)
	var loaded_now := 0
	var unloaded_now := 0
	if target_c != _current_chunk:
		_current_chunk = target_c
		var want := {}
		for dz in range(-ACTIVE_RADIUS, ACTIVE_RADIUS + 1):
			for dx in range(-ACTIVE_RADIUS, ACTIVE_RADIUS + 1):
				var cc := Vector2i(target_c.x + dx, target_c.y + dz)
				want[cc] = true
				if not _active_chunks.has(cc):
					_load_chunk(cc)
					loaded_now += 1
		var to_drop: Array = []
		for cc in _active_chunks.keys():
			if not want.has(cc):
				to_drop.append(cc)
		for cc in to_drop:
			_unload_chunk(cc)
			unloaded_now += 1

	return {
		"chunk_coord": target_c,
		"active_chunks": _active_chunks.size(),
		"loaded_now": loaded_now,
		"unloaded_now": unloaded_now,
		"recentered_geo": recentered,
	}


func _load_chunk(cc: Vector2i) -> void:
	var center := chunk_center(cc)
	var half_ext := CHUNK_SIZE * 0.5 + PAD_M # 2000m -> total 4000m
	var full_res := int(round((half_ext * 2.0) / STEP_M)) + 1 # 81
	var pad_cells := int(round(PAD_M / STEP_M)) # 8
	var core_n := full_res - pad_cells * 2 # 65 (8..72 -> 3200m strictly)

	var cgeo = _GeoHeight.new()
	if not cgeo.load_sources(origin_lon, origin_lat, geo_scale):
		return
	var bi: Dictionary = cgeo.bake_region(center.x, center.y, half_ext, full_res)
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [cc.x, cc.y]
	add_child(root)

	var has_land := float(bi.get("land_ratio", 0.0)) > 0.0005
	var tri_count := 0
	if has_land:
		var vcount := core_n * core_n
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var uvs := PackedVector2Array()
		verts.resize(vcount)
		norms.resize(vcount)
		uvs.resize(vcount)

		var x_min := center.x - CHUNK_SIZE * 0.5
		var z_min := center.y - CHUNK_SIZE * 0.5
		for iz in range(core_n):
			var gi := iz + pad_cells
			var wz := z_min + float(iz) * STEP_M
			for ix in range(core_n):
				var gx := ix + pad_cells
				var wx := x_min + float(ix) * STEP_M
				var idx := iz * core_n + ix
				var h: float = cgeo.height_buf[gi * full_res + gx]
				verts[idx] = Vector3(wx, h, wz)
				uvs[idx] = Vector2(float(ix) / float(core_n - 1), float(iz) / float(core_n - 1))

		# 利用含 PAD_M 的完整缓冲做跨边界无缝中心差分法线
		for iz in range(core_n):
			var gi := iz + pad_cells
			for ix in range(core_n):
				var gx := ix + pad_cells
				var hl: float = cgeo.height_buf[gi * full_res + (gx - 1)]
				var hr: float = cgeo.height_buf[gi * full_res + (gx + 1)]
				var hu: float = cgeo.height_buf[(gi - 1) * full_res + gx]
				var hd: float = cgeo.height_buf[(gi + 1) * full_res + gx]
				var nor := Vector3(hl - hr, STEP_M * 2.0, hu - hd).normalized()
				norms[iz * core_n + ix] = nor

		var idx_arr := PackedInt32Array()
		idx_arr.resize((core_n - 1) * (core_n - 1) * 6)
		var k := 0
		for iz in range(core_n - 1):
			var row0 := iz * core_n
			var row1 := (iz + 1) * core_n
			for ix in range(core_n - 1):
				var a := row0 + ix
				var b := row0 + ix + 1
				var c := row1 + ix + 1
				var d := row1 + ix
				idx_arr[k] = a
				idx_arr[k + 1] = b
				idx_arr[k + 2] = c
				idx_arr[k + 3] = a
				idx_arr[k + 4] = c
				idx_arr[k + 5] = d
				k += 6
		tri_count = idx_arr.size() / 3

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = idx_arr
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "Terrain"
		mi.mesh = mesh
		mi.material_override = _terrain_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)

	# 锚定本 Chunk 内的真实港口 3D 望楼灯塔与栈桥泊位
	for rec in _port_list:
		if rec["chunk"] != cc:
			continue
		var w_xz: Vector2 = rec["world_xz"]
		var anchor: Dictionary = cgeo.find_shore_anchor(w_xz.x, w_xz.y, 20.0, 120.0)
		if bool(anchor.get("ok", false)):
			var bp: Vector3 = anchor["pos"]
			var g: Vector2 = anchor["grad_xz"]
			_build_port_beacon(root, str(rec["id"]), bp, g)
			rec["beacon_pos"] = bp
			var sea_dir := -g
			if sea_dir.length_squared() < 1e-4:
				sea_dir = Vector2(0.7, 0.7).normalized()
			var dock_guess := Vector2(bp.x, bp.z) + sea_dir * 160.0
			var dock_xz: Vector2 = cgeo.find_open_water_near(dock_guess.x, dock_guess.y, -110.0, 950.0)
			rec["dock_xz"] = dock_xz
			rec["dock_ready"] = true
		else:
			rec["dock_xz"] = cgeo.find_open_water_near(w_xz.x, w_xz.y, -110.0, 950.0)
			rec["dock_ready"] = true

	_active_chunks[cc] = {"root": root, "has_land": has_land, "tri_count": tri_count}
	_total_loaded += 1


func _unload_chunk(cc: Vector2i) -> void:
	if not _active_chunks.has(cc):
		return
	var e: Dictionary = _active_chunks[cc]
	var r: Node3D = e["root"]
	if r != null and is_instance_valid(r):
		r.queue_free()
	_active_chunks.erase(cc)
	_total_unloaded += 1


func _build_port_beacon(parent: Node3D, port_id: String, pos: Vector3, grad_land: Vector2) -> void:
	var beacon := Node3D.new()
	beacon.name = "Beacon_%s" % port_id
	beacon.position = Vector3(pos.x, maxf(pos.y, 1.5), pos.z)
	var sea_dir := -grad_land
	if sea_dir.length_squared() < 1e-4:
		sea_dir = Vector2(0.7, 0.7).normalized()
	beacon.rotation.y = atan2(sea_dir.x, sea_dir.y)
	parent.add_child(beacon)

	var base := MeshInstance3D.new()
	var base_m := BoxMesh.new()
	base_m.size = Vector3(14.0, 12.0, 14.0)
	base.mesh = base_m
	base.material_override = _stone_mat
	base.position = Vector3(0.0, -3.5, 0.0)
	beacon.add_child(base)

	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.2
	cyl.bottom_radius = 4.6
	cyl.height = 18.0
	cyl.radial_segments = 8
	tower.mesh = cyl
	tower.material_override = _stone_mat
	tower.position = Vector3(0.0, 11.2, 0.0)
	beacon.add_child(tower)

	for layer in range(2):
		var eave := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.4 if layer == 1 else 2.6
		cone.bottom_radius = 5.4 if layer == 0 else 4.2
		cone.height = 2.8 if layer == 0 else 3.4
		cone.radial_segments = 8
		eave.mesh = cone
		eave.material_override = _tile_mat
		eave.position = Vector3(0.0, 19.6 + float(layer) * 4.2, 0.0)
		beacon.add_child(eave)

	var lantern := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.25
	sph.height = 2.0
	lantern.mesh = sph
	lantern.material_override = _fire_mat
	lantern.position = Vector3(0.0, 21.8, 0.0)
	beacon.add_child(lantern)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.32)
	light.light_energy = 9.0
	light.omni_range = 180.0
	light.position = Vector3(0.0, 22.0, 0.0)
	beacon.add_child(light)

	var pier := MeshInstance3D.new()
	var pier_m := BoxMesh.new()
	pier_m.size = Vector3(6.0, 1.4, 44.0)
	pier.mesh = pier_m
	pier.material_override = _wood_mat
	pier.position = Vector3(0.0, -maxf(pos.y, 1.5) + 1.8, 28.0)
	beacon.add_child(pier)


func get_port(port_id: String) -> Dictionary:
	return _ports.get(port_id, {})


func get_ports_info() -> Array:
	return _port_list.duplicate(true)


func get_nearby_dock_port(ship_xz: Vector2, preferred_id: String = "") -> Dictionary:
	var best_d := DOCK_RADIUS + 1.0
	var best: Dictionary = {}
	for rec in _port_list:
		var dxz: Vector2 = rec["dock_xz"]
		var d := ship_xz.distance_to(dxz)
		if d <= DOCK_RADIUS:
			var pid := str(rec["id"])
			# 同圈存在多港时，优先命中玩家当前导航目标港
			if preferred_id != "" and pid == preferred_id:
				return {
					"ok": true,
					"id": pid,
					"name": str(rec["name"]),
					"dist_m": d,
					"dock_xz": dxz,
				}
			if d < best_d:
				best_d = d
				best = {
					"ok": true,
					"id": pid,
					"name": str(rec["name"]),
					"dist_m": d,
					"dock_xz": dxz,
				}
	return best if not best.is_empty() else {"ok": false}


func get_stats() -> Dictionary:
	var land_n := 0
	for e in _active_chunks.values():
		if bool(e["has_land"]):
			land_n += 1
	return {
		"current_chunk": _current_chunk,
		"active_chunk_count": _active_chunks.size(),
		"land_chunk_count": land_n,
		"total_loaded": _total_loaded,
		"total_unloaded": _total_unloaded,
		"recenter_count": _recenter_count,
		"port_count": _port_list.size(),
		"rolling_center": rolling_geo.baked_center if rolling_geo != null else Vector2.ZERO,
	}
