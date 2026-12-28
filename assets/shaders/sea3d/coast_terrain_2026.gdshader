shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 2026 真实海岸线与海岛程序化 PBR 着色（世界空间分层设色，零 UV 拉伸）：
//   - 水下浅滩砂石 / 潮间带湿岩 / 陡峭海蚀岩崖 / 闽南苍翠石绿山林 / 远山青黛

uniform vec3 sand_color : source_color = vec3(0.74, 0.67, 0.51);
uniform vec3 wet_rock_color : source_color = vec3(0.24, 0.22, 0.19);
uniform vec3 cliff_color : source_color = vec3(0.41, 0.37, 0.31);
uniform vec3 cliff_dark : source_color = vec3(0.24, 0.25, 0.24);
uniform vec3 forest_low : source_color = vec3(0.12, 0.23, 0.14);
uniform vec3 forest_high : source_color = vec3(0.10, 0.19, 0.17);
uniform vec3 ridge_tint : source_color = vec3(0.18, 0.26, 0.26);

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.04 + vec2(15.7, 9.1);
		a *= 0.5;
	}
	return v / 0.9375;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = v_world_pos.y;
	vec3 wn = normalize(v_world_normal);
	float slope = clamp(wn.y, 0.0, 1.0);

	// 宏观 + 微观双尺度无接缝程序纹理（增强岩崖裂理与山林层次）
	float n_macro = fbm4(v_world_pos.xz * 0.0075);
	float n_mid = fbm4(v_world_pos.xz * 0.024 + vec2(-3.1, 6.4));
	float n_fine = fbm4(v_world_pos.xz * 0.075 + vec2(4.1, -2.7));
	float strata = sin(h * 0.85 + n_mid * 4.2) * 0.5 + 0.5;

	// 1. 岩崖色（陡坡层理海蚀岩，略带宋画赭石/石青冷暖过渡）
	vec3 rock = mix(cliff_dark, cliff_color, strata * 0.62 + n_fine * 0.38);
	rock = mix(rock, vec3(0.46, 0.36, 0.25), smoothstep(0.45, 0.85, n_mid) * 0.28);
	rock *= 0.78 + 0.36 * n_macro;

	// 2. 林冠草坡色（闽南苍翠石绿 + 疏朗林间暖褐 + 高山青黛）
	float alt_k = smoothstep(28.0, 155.0, h);
	vec3 veg = mix(forest_low, forest_high, clamp(n_macro * 0.75 + alt_k * 0.45, 0.0, 1.0));
	veg = mix(veg, vec3(0.27, 0.32, 0.17), smoothstep(0.55, 0.85, n_mid) * 0.35);
	veg = mix(veg, ridge_tint, smoothstep(95.0, 210.0, h) * 0.62);
	veg *= 0.70 + 0.48 * n_fine;

	// 3. 坡度混合岩崖与山林（让丘陵迎海侧露出自然嶙峋岩壁）
	float grass_mask = smoothstep(0.68, 0.88, slope + (n_macro - 0.5) * 0.22 + (n_mid - 0.5) * 0.12) * smoothstep(2.6, 13.5, h);
	vec3 land_col = mix(rock, veg, grass_mask);

	// 4. 沙滩与湿润潮间带
	float beach_mask = (1.0 - smoothstep(1.2, 6.8, h)) * smoothstep(0.62, 0.90, slope);
	vec3 sand = sand_color * (0.85 + 0.25 * n_fine);
	land_col = mix(land_col, sand, beach_mask * 0.86);

	float wet_band = 1.0 - smoothstep(-0.3, 3.0, h);
	vec3 wet_col = mix(sand * 0.55, wet_rock_color, 1.0 - beach_mask);
	land_col = mix(land_col, wet_col, wet_band * 0.86);

	// 水下砂石海床（供近岸 Beer-Lambert 透明折射透底）
	if (h < -0.2) {
		float deep_k = smoothstep(-0.2, -16.0, h);
		vec3 bed = mix(sand * 0.78, vec3(0.08, 0.16, 0.19), deep_k);
		land_col = bed * (0.86 + 0.26 * n_fine);
	}

	// 微观岩理/林冠法线扰动（增加远山阳光刻面立体感）
	float d_nx = fbm4((v_world_pos.xz + vec2(3.5, 0.0)) * 0.055) - fbm4((v_world_pos.xz - vec2(3.5, 0.0)) * 0.055);
	float d_nz = fbm4((v_world_pos.xz + vec2(0.0, 3.5)) * 0.055) - fbm4((v_world_pos.xz - vec2(0.0, 3.5)) * 0.055);
	vec3 bump_wn = normalize(wn + vec3(-d_nx, 0.0, -d_nz) * mix(0.95, 0.55, grass_mask));
	NORMAL = normalize((VIEW_MATRIX * vec4(bump_wn, 0.0)).xyz);

	ALBEDO = land_col;
	ROUGHNESS = mix(0.88, 0.28, wet_band * smoothstep(-2.0, 0.4, h));
	SPECULAR = mix(0.22, 0.55, wet_band);
}
