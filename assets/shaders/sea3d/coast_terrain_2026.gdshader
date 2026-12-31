shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 2026 真实海岸线与海岛程序化 PBR 着色（KOEI 90 年代暗调厚涂油画风格）：
//   - 陡峭海蚀玄武岩/赭石崖壁 + 暗松黛绿山林 + 远山青黛轮廓
//   - 顶点级世界坐标无缝岩崖起伏增强 + 动态拍岸白沫线

uniform vec3 sand_color : source_color = vec3(0.46, 0.40, 0.30);
uniform vec3 wet_rock_color : source_color = vec3(0.12, 0.12, 0.11);
uniform vec3 cliff_color : source_color = vec3(0.30, 0.25, 0.20);
uniform vec3 cliff_dark : source_color = vec3(0.13, 0.13, 0.125);
uniform vec3 cliff_ochre : source_color = vec3(0.38, 0.27, 0.17);
uniform vec3 forest_low : source_color = vec3(0.075, 0.145, 0.088);
uniform vec3 forest_high : source_color = vec3(0.055, 0.112, 0.108);
uniform vec3 ridge_tint : source_color = vec3(0.11, 0.17, 0.20);
uniform vec3 surf_foam_color : source_color = vec3(0.88, 0.90, 0.85);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

const mat2 ROT_T = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = ROT_T * p * 2.04 + vec2(15.7, 9.1);
		a *= 0.5;
	}
	return v / 0.9375;
}

float crag_height(vec2 wxz) {
	float r1 = 1.0 - abs(fbm4(wxz * 0.0055 + vec2(3.2, -1.9)) * 2.0 - 1.0);
	float r2 = 1.0 - abs(fbm4(wxz * 0.014 - vec2(4.7, 2.8)) * 2.0 - 1.0);
	return (r1 * r1 * 12.0 + r2 * 4.5 - 4.0);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// 仅在陆地与海岸崖壁叠加世界空间连续的山崖起伏，绝不破坏 Chunk 边界无缝连续性
	float land_k = smoothstep(0.6, 16.0, wp.y);
	if (land_k > 0.001) {
		wp.y += crag_height(wp.xz) * land_k;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	}
	v_world_pos = wp;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = v_world_pos.y;
	vec3 wn = normalize(v_world_normal);

	// 多尺度岩石褶皱与崖壁刻面法线（在世界空间求导，让远看海岸轮廓嶙峋有块面感）
	float eps = 4.0;
	float h_l = fbm4((v_world_pos.xz - vec2(eps, 0.0)) * 0.018);
	float h_r = fbm4((v_world_pos.xz + vec2(eps, 0.0)) * 0.018);
	float h_u = fbm4((v_world_pos.xz - vec2(0.0, eps)) * 0.018);
	float h_d = fbm4((v_world_pos.xz + vec2(0.0, eps)) * 0.018);
	vec3 macro_bump = normalize(wn + vec3((h_l - h_r) * 1.45, 0.0, (h_u - h_d) * 1.45));
	float slope = clamp(macro_bump.y, 0.0, 1.0);

	float n_macro = fbm4(v_world_pos.xz * 0.0065);
	float n_mid = fbm4(v_world_pos.xz * 0.022 + vec2(-3.1, 6.4));
	float n_fine = fbm4(v_world_pos.xz * 0.072 + vec2(4.1, -2.7));
	float strata = sin(h * 0.55 + n_mid * 5.2) * 0.5 + 0.5;
	float fissure = smoothstep(0.32, 0.72, 1.0 - abs(n_mid * 2.0 - 1.0));

	// 1. 暗调海蚀岩崖色（玄武灰褐 + 宋画赭石层理 + 暗裂隙阴影）
	vec3 rock = mix(cliff_dark, cliff_color, strata * 0.58 + n_fine * 0.42);
	rock = mix(rock, cliff_ochre, smoothstep(0.46, 0.84, n_mid) * 0.36);
	rock *= mix(0.68, 1.12, n_macro) * (1.0 - fissure * 0.24);

	// 2. 暗松苍林色（压低明度，融入厚涂油画暗调，高海拔渐入青黛山岚）
	float alt_k = smoothstep(32.0, 170.0, h);
	vec3 veg = mix(forest_low, forest_high, clamp(n_macro * 0.70 + alt_k * 0.50, 0.0, 1.0));
	veg = mix(veg, vec3(0.18, 0.20, 0.10), smoothstep(0.56, 0.86, n_mid) * 0.38);
	veg = mix(veg, ridge_tint, smoothstep(95.0, 230.0, h) * 0.65);
	veg *= 0.66 + 0.48 * n_fine;

	// 3. 坡度与海拔混合：近海低崖与陡坡大量露岩，缓坡与中高海拔覆暗松林冠
	float cliff_exposure = smoothstep(0.76, 0.94, slope + (n_macro - 0.5) * 0.20) * smoothstep(6.5, 24.0, h);
	vec3 land_col = mix(rock, veg, cliff_exposure);

	// 4. 狭长暗礁滩涂与潮间湿岩带（收敛过宽过亮的米白带）
	float beach_mask = (1.0 - smoothstep(0.8, 4.2, h)) * smoothstep(0.84, 0.96, slope);
	vec3 sand = sand_color * (0.78 + 0.28 * n_fine);
	land_col = mix(land_col, sand, beach_mask * 0.68);

	float wet_band = 1.0 - smoothstep(-0.3, 3.6, h);
	vec3 wet_col = mix(wet_rock_color, sand * 0.50, beach_mask * 0.55);
	land_col = mix(land_col, wet_col, wet_band * 0.90);

	// 5. 海浪拍岸白沫线（紧贴岸线 0..2.4m 处随时间呼吸起伏）
	float surf_wave = sin(v_world_pos.x * 0.045 + v_world_pos.z * 0.038 - TIME * 1.85 + n_mid * 6.0) * 0.5 + 0.5;
	float surf_band = (1.0 - smoothstep(-0.4, 2.2 + surf_wave * 0.9, abs(h - 0.45))) * smoothstep(-0.9, -0.1, h);
	float surf_foam = surf_band * smoothstep(0.28, 0.78, n_fine * 0.65 + surf_wave * 0.35);
	land_col = mix(land_col, surf_foam_color, clamp(surf_foam * 0.88, 0.0, 0.90));

	// 水下暗礁砂石海床
	if (h < -0.3) {
		float deep_k = smoothstep(-0.3, -16.0, h);
		vec3 bed = mix(sand * 0.62, vec3(0.05, 0.11, 0.14), deep_k);
		land_col = bed * (0.82 + 0.26 * n_fine);
	}

	// 细部岩理/林冠法线扰动
	float d_nx = fbm4((v_world_pos.xz + vec2(2.2, 0.0)) * 0.065) - fbm4((v_world_pos.xz - vec2(2.2, 0.0)) * 0.065);
	float d_nz = fbm4((v_world_pos.xz + vec2(0.0, 2.2)) * 0.065) - fbm4((v_world_pos.xz - vec2(0.0, 2.2)) * 0.065);
	vec3 bump_wn = normalize(macro_bump + vec3(-d_nx, 0.0, -d_nz) * mix(1.15, 0.62, cliff_exposure));
	NORMAL = normalize((VIEW_MATRIX * vec4(bump_wn, 0.0)).xyz);

	ALBEDO = land_col;
	ROUGHNESS = mix(mix(0.90, 0.32, wet_band * smoothstep(-2.0, 0.5, h)), 0.78, surf_foam);
	SPECULAR = mix(0.20, 0.52, wet_band);
}
