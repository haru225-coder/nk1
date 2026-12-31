class_name SeaGeoHeight
extends RefCounted
## 真实地理高程与海岸有向距离场（SDF）烘焙器（2026 真 3D 物理海疆内核）。
## 严格仅读取 mapdata_2048.png 的 A（陆地掩膜）与 R（陆地高程），严禁依赖已被清零的海侧 G/B 通道；
## 在 CPU 端用快速 2-pass Chamfer 距离变换重建双向海岸 SDF（陆内 > 0、海岸线 = 0、海侧 < 0），
## 并叠加纯确定性分形湾岬细节以消除 2km 像素块感，输出 RGBAF 纹理供 GPU 海洋与地形实时采样。

const _ChartProj := preload("res://scripts/chart/ChartProjection.gd")

const MAPDATA_PATH := "res://assets/map/mapdata_2048.png"
const PROJ_PATH := "res://data/chart_projection.json"

## 1:20 地理压缩比例（真实 20 m = 3D 世界 1.0 m）
var geo_scale: float = 20.0
## 3D 世界原点对应的真实经纬度（泉州湾口东南开阔深水区）
var origin_lon: float = 118.78
var origin_lat: float = 24.78

var proj = null
var map_img: Image = null
var map_w: int = 0
var map_h: int = 0
var _origin_px: Vector2 = Vector2.ZERO
var _m_per_px_x: float = 1.0
var _m_per_px_z: float = 1.0

## 当前已烘焙区域
var baked_center: Vector2 = Vector2.ZERO
var baked_half_extent: float = 3600.0
var baked_res: int = 256
var height_buf: PackedFloat32Array = PackedFloat32Array()
var sdf_buf: PackedFloat32Array = PackedFloat32Array()
var macro_buf: PackedFloat32Array = PackedFloat32Array()
var mask_buf: PackedFloat32Array = PackedFloat32Array()
var geo_texture: ImageTexture = null
var is_loaded: bool = false
var is_baked: bool = false


func load_sources(p_origin_lon: float = 118.78, p_origin_lat: float = 24.78, p_geo_scale: float = 20.0) -> bool:
	origin_lon = p_origin_lon
	origin_lat = p_origin_lat
	geo_scale = maxf(p_geo_scale, 1.0)
	proj = _ChartProj.from_json(PROJ_PATH)
	if proj == null or not bool(proj.loaded):
		push_error("SeaGeoHeight: 投影参数加载失败")
		return false
	var tex := load(MAPDATA_PATH) as Texture2D
	if tex == null:
		push_error("SeaGeoHeight: 无法加载 %s" % MAPDATA_PATH)
		return false
	map_img = tex.get_image()
	if map_img == null or map_img.is_empty():
		push_error("SeaGeoHeight: mapdata 图像为空")
		return false
	if map_img.is_compressed():
		map_img.decompress()
	if map_img.get_format() != Image.FORMAT_RGBA8:
		map_img.convert(Image.FORMAT_RGBA8)
	map_w = map_img.get_width()
	map_h = map_img.get_height()
	_refresh_origin_metrics()
	is_loaded = true
	return true


func _refresh_origin_metrics() -> void:
	_origin_px = proj.to_px(origin_lon, origin_lat)
	var km_px: float = proj.km_per_px_at(origin_lon, origin_lat)
	var m_world_per_chart_px: float = km_px * 1000.0 / geo_scale
	_m_per_px_x = m_world_per_chart_px
	_m_per_px_z = m_world_per_chart_px


## 经纬度 → 3D 世界 XZ（+X 正东，-Z 正北；即 +Z 正南与 mapdata 像素 Y 同向）
func lonlat_to_world(lon: float, lat: float) -> Vector2:
	var px: Vector2 = proj.to_px(lon, lat)
	var dpx := px - _origin_px
	return Vector2(dpx.x * _m_per_px_x, dpx.y * _m_per_px_z)


## 3D 世界 XZ → 经纬度
func world_to_lonlat(wx: float, wz: float) -> Vector2:
	var px := _origin_px + Vector2(wx / _m_per_px_x, wz / _m_per_px_z)
	return proj.from_px(px)


## 双线性采样 mapdata_2048.png，返回 Vector2(R_elev_norm, A_land_mask)
func sample_mapdata_ra(lon: float, lat: float) -> Vector2:
	if map_img == null:
		return Vector2.ZERO
	var chart_px: Vector2 = proj.to_px(lon, lat)
	var fx: float = chart_px.x * float(map_w) / float(proj.canvas_w) - 0.5
	var fy: float = chart_px.y * float(map_h) / float(proj.canvas_h) - 0.5
	fx = clampf(fx, 0.0, float(map_w - 2))
	fy = clampf(fy, 0.0, float(map_h - 2))
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	var c00 := map_img.get_pixel(x0, y0)
	var c10 := map_img.get_pixel(x0 + 1, y0)
	var c01 := map_img.get_pixel(x0, y0 + 1)
	var c11 := map_img.get_pixel(x0 + 1, y0 + 1)
	var r0 := lerpf(c00.r, c10.r, tx)
	var r1 := lerpf(c01.r, c11.r, tx)
	var a0 := lerpf(c00.a, c10.a, tx)
	var a1 := lerpf(c01.a, c11.a, tx)
	return Vector2(lerpf(r0, r1, ty), lerpf(a0, a1, ty))


static func _hash2(ix: int, iy: int) -> float:
	var n: int = ix * 374761393 + iy * 668265263
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0x7fffffff) / 2147483647.0


static func _vnoise(x: float, y: float) -> float:
	var ix := int(floor(x))
	var iy := int(floor(y))
	var fx := x - float(ix)
	var fy := y - float(iy)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var a := _hash2(ix, iy)
	var b := _hash2(ix + 1, iy)
	var c := _hash2(ix, iy + 1)
	var d := _hash2(ix + 1, iy + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)


static func _fbm(x: float, y: float, octaves: int = 4) -> float:
	var v := 0.0
	var a := 0.5
	var norm := 0.0
	var px := x
	var py := y
	for _i in range(octaves):
		v += a * _vnoise(px, py)
		norm += a
		var nx := px * 1.98 - py * 0.62 + 13.7
		var ny := px * 0.62 + py * 1.98 + 7.3
		px = nx
		py = ny
		a *= 0.5
	return v / maxf(norm, 1e-4)


static func _chamfer_pass(dist: PackedFloat32Array, res: int) -> void:
	var d1 := 1.0
	var d2 := 1.41421356
	# Forward pass
	for y in range(res):
		var row := y * res
		for x in range(res):
			var idx := row + x
			var v := dist[idx]
			if x > 0:
				v = minf(v, dist[idx - 1] + d1)
			if y > 0:
				var up := idx - res
				v = minf(v, dist[up] + d1)
				if x > 0:
					v = minf(v, dist[up - 1] + d2)
				if x + 1 < res:
					v = minf(v, dist[up + 1] + d2)
			dist[idx] = v
	# Backward pass
	for y in range(res - 1, -1, -1):
		var row := y * res
		for x in range(res - 1, -1, -1):
			var idx := row + x
			var v := dist[idx]
			if x + 1 < res:
				v = minf(v, dist[idx + 1] + d1)
			if y + 1 < res:
				var dn := idx + res
				v = minf(v, dist[dn] + d1)
				if x + 1 < res:
					v = minf(v, dist[dn + 1] + d2)
				if x > 0:
					v = minf(v, dist[dn - 1] + d2)
			dist[idx] = v


## 烘焙指定世界中心 ±half_extent 区域的真实海岸 SDF 与 3D 地形高度图（RGBAF）。
## RGBAF 通道：R = height_m, G = sdf_m (陆>0 / 海<0), B = macro_elev_norm, A = land_mask (0..1)
func bake_region(center_wx: float = 0.0, center_wz: float = 0.0, half_extent: float = 6400.0, grid_res: int = 256) -> Dictionary:
	if not is_loaded:
		push_error("SeaGeoHeight: 尚未调用 load_sources()")
		return {}
	baked_center = Vector2(center_wx, center_wz)
	baked_half_extent = maxf(half_extent, 200.0)
	baked_res = clampi(grid_res, 64, 512)
	var total := baked_res * baked_res
	var step_m := (baked_half_extent * 2.0) / float(baked_res - 1)

	height_buf.resize(total)
	sdf_buf.resize(total)
	macro_buf.resize(total)
	mask_buf.resize(total)

	var is_land := PackedByteArray()
	is_land.resize(total)

	# 1. 采样 mapdata A/R，并叠加柔和湾岬分形雕刻消除低分块感
	for iy in range(baked_res):
		var wz := baked_center.y - baked_half_extent + float(iy) * step_m
		for ix in range(baked_res):
			var wx := baked_center.x - baked_half_extent + float(ix) * step_m
			var ll := world_to_lonlat(wx, wz)
			var ra := sample_mapdata_ra(ll.x, ll.y)
			var macro_r := ra.x
			var raw_a := ra.y
			var coast_jitter := (_fbm(wx * 0.0014 + 4.1, wz * 0.0014 - 2.3, 3) - 0.5) * 0.24
			var ridge_jitter := (_fbm(wx * 0.0042 - 1.7, wz * 0.0042 + 6.9, 3) - 0.5) * 0.09
			var mask_val := clampf(raw_a + coast_jitter * smoothstep(0.02, 0.25, raw_a) * smoothstep(0.98, 0.72, raw_a) + ridge_jitter * (1.0 - absf(raw_a * 2.0 - 1.0)), 0.0, 1.0)
			var idx := iy * baked_res + ix
			mask_buf[idx] = mask_val
			macro_buf[idx] = macro_r
			is_land[idx] = 1 if mask_val >= 0.46 else 0

	# 2. 基于掩膜执行 2-pass Chamfer 双向欧氏距离变换
	var big := float(baked_res) * 4.0
	var d_out := PackedFloat32Array()
	var d_in := PackedFloat32Array()
	d_out.resize(total)
	d_in.resize(total)
	d_out.fill(big)
	d_in.fill(big)

	for iy in range(baked_res):
		for ix in range(baked_res):
			var idx := iy * baked_res + ix
			var l := is_land[idx]
			var boundary := false
			if ix > 0 and is_land[idx - 1] != l:
				boundary = true
			elif ix + 1 < baked_res and is_land[idx + 1] != l:
				boundary = true
			elif iy > 0 and is_land[idx - baked_res] != l:
				boundary = true
			elif iy + 1 < baked_res and is_land[idx + baked_res] != l:
				boundary = true
			if boundary:
				d_out[idx] = 0.0
				d_in[idx] = 0.0
			elif l == 1:
				d_out[idx] = 0.0
			else:
				d_in[idx] = 0.0

	_chamfer_pass(d_out, baked_res)
	_chamfer_pass(d_in, baked_res)

	var min_h := 9999.0
	var max_h := -9999.0
	var land_cells := 0
	var rgba := PackedFloat32Array()
	rgba.resize(total * 4)

	# 3. 合成平滑物理高程（陆地雄浑丘陵山峰 + 海侧平缓浅滩与深海坡降）
	for iy in range(baked_res):
		var wz := baked_center.y - baked_half_extent + float(iy) * step_m
		for ix in range(baked_res):
			var wx := baked_center.x - baked_half_extent + float(ix) * step_m
			var idx := iy * baked_res + ix
			var l := is_land[idx]
			if l == 1:
				land_cells += 1
			var signed_px := d_in[idx] if l == 1 else -d_out[idx]
			var sdf_m := signed_px * step_m
			# 亚像素级微平顺（避免阶梯折线）
			var soft_shift := (mask_buf[idx] - 0.46) * step_m * 0.85
			sdf_m += clampf(soft_shift, -step_m * 0.65, step_m * 0.65)
			sdf_buf[idx] = sdf_m

			var h := 0.0
			if sdf_m >= 0.0:
				var coast_ramp := smoothstep(0.0, 210.0, sdf_m)
				var high_ramp := smoothstep(65.0, 1150.0, sdf_m)
				var macro_elev := macro_buf[idx] * macro_buf[idx] * 4000.0
				var macro_h := clampf(macro_elev * 0.36, 22.0, 240.0)
				var ridge_n := _fbm(wx * 0.0021 + 1.3, wz * 0.0021 - 4.7, 4)
				var ridged := pow(clampf(1.0 - absf(ridge_n * 2.0 - 1.0), 0.0, 1.0), 1.25)
				var headland_n := _fbm(wx * 0.0038 - 5.4, wz * 0.0038 + 2.1, 3)
				var headland_k := smoothstep(0.32, 0.74, headland_n)
				var crag_n := 1.0 - absf(_fbm(wx * 0.0085 - 3.1, wz * 0.0085 + 2.5, 3) * 2.0 - 1.0)
				# 陡峭海蚀岬角悬崖（近岸即起 18~52m 崖壁）+ 起伏山岭轮廓（最高 ~290m）
				var cliff_shelf := smoothstep(0.0, 44.0, sdf_m) * (10.0 + 34.0 * headland_k * (0.45 + 0.55 * ridged) + 12.0 * crag_n)
				var ridge_peaks := coast_ramp * (32.0 + macro_h * 0.55 * (0.35 + 0.95 * ridged)) + high_ramp * (macro_h * 0.48 + ridged * 105.0)
				h = cliff_shelf + ridge_peaks + (crag_n - 0.35) * 20.0 * coast_ramp
				h = maxf(h, 0.30)
			else:
				var sea_d := -sdf_m
				var shelf := smoothstep(0.0, 140.0, sea_d) * 5.8
				var slope := smoothstep(90.0, 950.0, sea_d) * 28.0
				var deep := smoothstep(800.0, 3200.0, sea_d) * 16.0
				var seabed_n := (_fbm(wx * 0.0045 + 7.2, wz * 0.0045 + 1.1, 2) - 0.5) * 2.0 * smoothstep(20.0, 260.0, sea_d)
				h = -(shelf + slope + deep + maxf(seabed_n, -2.0))
				h = minf(h, -0.15)

			height_buf[idx] = h
			min_h = minf(min_h, h)
			max_h = maxf(max_h, h)

			var o := idx * 4
			rgba[o] = h
			rgba[o + 1] = sdf_m
			rgba[o + 2] = macro_buf[idx]
			rgba[o + 3] = mask_buf[idx]

	var img := Image.create_from_data(baked_res, baked_res, false, Image.FORMAT_RGBAF, rgba.to_byte_array())
	geo_texture = ImageTexture.create_from_image(img)
	is_baked = true

	var qz_world := lonlat_to_world(118.68, 24.87)
	var origin_info := sample_terrain(0.0, 0.0)
	return {
		"res": baked_res,
		"half_extent": baked_half_extent,
		"step_m": step_m,
		"land_ratio": float(land_cells) / float(total),
		"min_h": min_h,
		"max_h": max_h,
		"quanzhou_world": qz_world,
		"origin_sdf_m": float(origin_info["sdf_m"]),
		"origin_depth_m": float(origin_info["depth_m"]),
	}


## 在烘焙区域内查找距离 target_wx/target_wz 最近、满足 sdf_m ∈ [min_sdf, max_sdf] 的陆地岸线点（用于放灯塔与码头）
func find_shore_anchor(target_wx: float, target_wz: float, min_sdf: float = 20.0, max_sdf: float = 90.0) -> Dictionary:
	if not is_baked:
		return {"ok": false}
	var step_m := (baked_half_extent * 2.0) / float(baked_res - 1)
	var best_d2 := 1e18
	var best_x := target_wx
	var best_z := target_wz
	var best_h := 6.0
	var found := false
	for iy in range(4, baked_res - 4):
		var wz := baked_center.y - baked_half_extent + float(iy) * step_m
		for ix in range(4, baked_res - 4):
			var wx := baked_center.x - baked_half_extent + float(ix) * step_m
			var idx := iy * baked_res + ix
			var s := sdf_buf[idx]
			if s < min_sdf or s > max_sdf:
				continue
			var dx := wx - target_wx
			var dz := wz - target_wz
			var d2 := dx * dx + dz * dz
			if d2 < best_d2:
				best_d2 = d2
				best_x = wx
				best_z = wz
				best_h = height_buf[idx]
				found = true
	if not found:
		return {"ok": false}
	var info := sample_terrain(best_x, best_z)
	return {
		"ok": true,
		"pos": Vector3(best_x, best_h, best_z),
		"grad_xz": info["grad_xz"],
		"sdf_m": info["sdf_m"],
	}


## 在烘焙区域内寻找距离指定目标最近且足够开阔的深水锚点（sdf_m <= min_sea_sdf）。
func find_open_water_near(target_wx: float, target_wz: float, min_sea_sdf: float = -280.0, max_radius: float = 2400.0) -> Vector2:
	if not is_baked:
		return Vector2(target_wx, target_wz)
	var cur := sample_terrain(target_wx, target_wz)
	if float(cur["sdf_m"]) <= min_sea_sdf:
		return Vector2(target_wx, target_wz)
	var step_m := (baked_half_extent * 2.0) / float(baked_res - 1)
	var best_d2 := max_radius * max_radius
	var best := Vector2(target_wx, target_wz)
	for iy in range(4, baked_res - 4, 2):
		var wz := baked_center.y - baked_half_extent + float(iy) * step_m
		for ix in range(4, baked_res - 4, 2):
			var wx := baked_center.x - baked_half_extent + float(ix) * step_m
			var s := sdf_buf[iy * baked_res + ix]
			if s > min_sea_sdf:
				continue
			var dx := wx - target_wx
			var dz := wz - target_wz
			var d2 := dx * dx + dz * dz
			if d2 < best_d2:
				best_d2 = d2
				best = Vector2(wx, wz)
	return best


## O(1) 双线性 CPU 查询任意世界 XZ 的高度、海岸 SDF（陆>0/海<0）、水深与陆向梯度
func sample_terrain(wx: float, wz: float) -> Dictionary:
	if not is_baked:
		return {"height": -20.0, "sdf_m": -1000.0, "depth_m": 20.0, "is_land": false, "grad_xz": Vector2.ZERO}
	var span := baked_half_extent * 2.0
	var u := clampf((wx - (baked_center.x - baked_half_extent)) / span, 0.0, 1.0)
	var v := clampf((wz - (baked_center.y - baked_half_extent)) / span, 0.0, 1.0)
	var fx := clampf(u * float(baked_res - 1), 0.0, float(baked_res - 2))
	var fy := clampf(v * float(baked_res - 1), 0.0, float(baked_res - 2))
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := fx - float(x0)
	var ty := fy - float(y0)
	var i00 := y0 * baked_res + x0
	var i10 := i00 + 1
	var i01 := i00 + baked_res
	var i11 := i01 + 1

	var h := lerpf(lerpf(height_buf[i00], height_buf[i10], tx), lerpf(height_buf[i01], height_buf[i11], tx), ty)
	var s := lerpf(lerpf(sdf_buf[i00], sdf_buf[i10], tx), lerpf(sdf_buf[i01], sdf_buf[i11], tx), ty)
	var step_m := span / float(baked_res - 1)
	var sx_l := sdf_buf[i00]
	var sx_r := sdf_buf[i10]
	var sz_u := sdf_buf[i00]
	var sz_d := sdf_buf[i01]
	var grad := Vector2((sx_r - sx_l) / step_m, (sz_d - sz_u) / step_m)
	if grad.length_squared() > 1e-6:
		grad = grad.normalized()
	return {
		"height": h,
		"sdf_m": s,
		"depth_m": maxf(0.0, -h),
		"is_land": s >= 0.0,
		"grad_xz": grad,
	}
