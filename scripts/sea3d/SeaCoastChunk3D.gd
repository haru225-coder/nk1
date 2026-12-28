class_name SeaCoastChunk3D
extends Node3D
## 真实 3D 海岸线地形网格与宋式港口石筑望楼灯塔锚点。
## 使用中心加密非线性网格（192×192 覆盖 ±7200m，无缝延伸至物理地平线），法线由 SeaGeoHeight 解析差分生成。

const TERRAIN_SHADER := "res://assets/shaders/sea3d/coast_terrain_2026.gdshader"
const GRID_N := 184

var terrain_mesh_inst: MeshInstance3D = null
var beacon_root: Node3D = null
var beacon_pos: Vector3 = Vector3.ZERO
var _mat: ShaderMaterial = null


func build_from_geo(geo, quanzhou_world: Vector2) -> Dictionary:
	if terrain_mesh_inst != null:
		terrain_mesh_inst.queue_free()
		terrain_mesh_inst = null
	if beacon_root != null:
		beacon_root.queue_free()
		beacon_root = null

	if geo == null or not bool(geo.is_baked):
		return {"ok": false}

	var center: Vector2 = geo.baked_center
	var half_ext: float = geo.baked_half_extent * 0.985
	var n := GRID_N
	var vcount := n * n
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(vcount)
	norms.resize(vcount)
	uvs.resize(vcount)

	# 预先采样高度，利用中心非线性加密把更多三角形留给近景岸线与海岛
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	xs.resize(n)
	zs.resize(n)
	for i in range(n):
		var t := (float(i) / float(n - 1)) * 2.0 - 1.0
		var curved := signf(t) * (0.42 * absf(t) + 0.58 * pow(absf(t), 1.85))
		xs[i] = center.x + curved * half_ext
		zs[i] = center.y + curved * half_ext

	for iz in range(n):
		var wz := zs[iz]
		var v_uv := float(iz) / float(n - 1)
		for ix in range(n):
			var wx := xs[ix]
			var idx := iz * n + ix
			var sample: Dictionary = geo.sample_terrain(wx, wz)
			verts[idx] = Vector3(wx, float(sample["height"]), wz)
			uvs[idx] = Vector2(float(ix) / float(n - 1), v_uv)

	# 平滑中心差分法线
	for iz in range(n):
		var iz0 := maxi(iz - 1, 0)
		var iz1 := mini(iz + 1, n - 1)
		for ix in range(n):
			var ix0 := maxi(ix - 1, 0)
			var ix1 := mini(ix + 1, n - 1)
			var pl := verts[iz * n + ix0]
			var pr := verts[iz * n + ix1]
			var pu := verts[iz0 * n + ix]
			var pd := verts[iz1 * n + ix]
			var tx := pr - pl
			var tz := pd - pu
			var nor := tz.cross(tx)
			if nor.y < 0.0:
				nor = -nor
			norms[iz * n + ix] = nor.normalized() if nor.length_squared() > 1e-6 else Vector3.UP

	var idx_arr := PackedInt32Array()
	idx_arr.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for iz in range(n - 1):
		var row0 := iz * n
		var row1 := (iz + 1) * n
		for ix in range(n - 1):
			var a := row0 + ix
			var b := row0 + ix + 1
			var c := row1 + ix + 1
			var d := row1 + ix
			# 逆时针绕序 (+Y 朝上)
			idx_arr[k] = a
			idx_arr[k + 1] = b
			idx_arr[k + 2] = c
			idx_arr[k + 3] = a
			idx_arr[k + 4] = c
			idx_arr[k + 5] = d
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx_arr

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	_mat = ShaderMaterial.new()
	var sh := load(TERRAIN_SHADER) as Shader
	if sh != null:
		_mat.shader = sh

	terrain_mesh_inst = MeshInstance3D.new()
	terrain_mesh_inst.name = "CoastTerrainMesh"
	terrain_mesh_inst.mesh = mesh
	terrain_mesh_inst.material_override = _mat
	terrain_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(terrain_mesh_inst)

	# 宋式泉州港口岸线石筑望楼灯塔与木质栈桥
	var anchor: Dictionary = geo.find_shore_anchor(quanzhou_world.x, quanzhou_world.y, 18.0, 95.0)
	if bool(anchor.get("ok", false)):
		_build_song_beacon(anchor["pos"], anchor["grad_xz"])

	return {
		"ok": true,
		"verts": vcount,
		"tris": idx_arr.size() / 3,
		"beacon_ok": beacon_root != null,
		"beacon_pos": beacon_pos,
	}


func _build_song_beacon(pos: Vector3, grad_land: Vector2) -> void:
	beacon_pos = pos
	beacon_root = Node3D.new()
	beacon_root.name = "QuanzhouBeacon"
	beacon_root.position = Vector3(pos.x, maxf(pos.y, 1.5), pos.z)
	# 面向海侧（梯度反向）
	var sea_dir := -grad_land
	if sea_dir.length_squared() < 1e-4:
		sea_dir = Vector2(0.7, 0.7).normalized()
	beacon_root.rotation.y = atan2(sea_dir.x, sea_dir.y)
	add_child(beacon_root)

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.56, 0.52, 0.45)
	stone_mat.roughness = 0.88

	var tile_mat := StandardMaterial3D.new()
	tile_mat.albedo_color = Color(0.20, 0.22, 0.24)
	tile_mat.roughness = 0.68

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = Color(0.32, 0.21, 0.13)
	wood_mat.roughness = 0.82

	var fire_mat := StandardMaterial3D.new()
	fire_mat.albedo_color = Color(1.0, 0.74, 0.30)
	fire_mat.emission_enabled = true
	fire_mat.emission = Color(1.0, 0.60, 0.20)
	fire_mat.emission_energy_multiplier = 4.2

	# 夯土石基台（深入山体防止悬空）
	var base := MeshInstance3D.new()
	var base_m := BoxMesh.new()
	base_m.size = Vector3(14.0, 12.0, 14.0)
	base.mesh = base_m
	base.material_override = stone_mat
	base.position = Vector3(0.0, -3.5, 0.0)
	beacon_root.add_child(base)

	# 塔身（六角仿宋石塔风格）
	var tower := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 3.2
	cyl.bottom_radius = 4.6
	cyl.height = 18.0
	cyl.radial_segments = 8
	tower.mesh = cyl
	tower.material_override = stone_mat
	tower.position = Vector3(0.0, 11.2, 0.0)
	beacon_root.add_child(tower)

	# 双重檐攒尖顶
	for layer in range(2):
		var eave := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.4 if layer == 1 else 2.6
		cone.bottom_radius = 5.4 if layer == 0 else 4.2
		cone.height = 2.8 if layer == 0 else 3.4
		cone.radial_segments = 8
		eave.mesh = cone
		eave.material_override = tile_mat
		eave.position = Vector3(0.0, 19.6 + float(layer) * 4.2, 0.0)
		beacon_root.add_child(eave)

	# 烽火灯笼盆 + 暖光
	var lantern := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.15
	sph.height = 1.9
	lantern.mesh = sph
	lantern.material_override = fire_mat
	lantern.position = Vector3(0.0, 21.6, 0.0)
	beacon_root.add_child(lantern)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.32)
	light.light_energy = 8.0
	light.omni_range = 160.0
	light.omni_attenuation = 1.2
	light.position = Vector3(0.0, 22.0, 0.0)
	beacon_root.add_child(light)

	# 朝海伸出的木质码头栈桥
	var pier := MeshInstance3D.new()
	var pier_m := BoxMesh.new()
	pier_m.size = Vector3(6.0, 1.4, 42.0)
	pier.mesh = pier_m
	pier.material_override = wood_mat
	pier.position = Vector3(0.0, -maxf(pos.y, 1.5) + 1.8, 28.0)
	beacon_root.add_child(pier)
