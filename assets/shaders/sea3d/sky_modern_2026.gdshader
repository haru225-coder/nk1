shader_type sky;

// 2026 物理瑞利/米氏散射 + 高空体积感层云穹顶（适配晨 / 晴 / 暮 / 崖山雾）。
// LIGHT0_DIRECTION 指向太阳所在方向（由 DirectionalLight3D 自动注入）。

uniform vec3 sky_zenith : source_color = vec3(0.11, 0.28, 0.44);
uniform vec3 sky_horizon : source_color = vec3(0.68, 0.78, 0.80);
uniform vec3 fog_tint : source_color = vec3(0.64, 0.74, 0.77);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.92, 0.76);
uniform vec3 cloud_lit : source_color = vec3(0.95, 0.94, 0.90);
uniform vec3 cloud_shade : source_color = vec3(0.42, 0.50, 0.56);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.48;
uniform float cloud_speed : hint_range(0.0, 0.08) = 0.008;
uniform float sun_glow : hint_range(0.0, 3.0) = 1.2;
uniform float mie_power : hint_range(2.0, 48.0) = 12.0;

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

float fbm5(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(11.3, 5.7);
		a *= 0.5;
	}
	return v / 0.96875;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float up = clamp(dir.y, -1.0, 1.0);
	float up_pos = max(up, 0.0);

	// 1. 瑞利散射垂直天色渐变（保留宋画天青/暖米通透层次）
	float horizon_band = pow(1.0 - up_pos, 3.2);
	float mid_band = pow(1.0 - up_pos, 1.15);
	vec3 col = mix(sky_zenith, sky_horizon, mid_band * 0.62 + horizon_band * 0.38);

	// 2. 米氏前向散射日晕 + 太阳圆盘
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float mie = pow(sun_dot, mie_power) * 0.42 + pow(sun_dot, 96.0) * 0.65;
	float sun_disk = smoothstep(0.99905, 0.99968, sun_dot);
	float above_h = smoothstep(-0.04, 0.06, up);
	col += sun_tint * (mie * sun_glow * 0.55 + sun_disk * 3.8 * sun_glow) * above_h;

	// 3. 高空体积感云海投影与前向银边散射
	if (up > 0.015 && cloud_coverage > 0.02) {
		float proj_y = max(up + 0.08, 0.095);
		vec2 cuv = dir.xz / proj_y * 1.15 + vec2(TIME * cloud_speed, -TIME * cloud_speed * 0.45);
		float n_base = fbm5(cuv);
		float n_detail = fbm5(cuv * 2.4 + vec2(4.2, -3.1) - vec2(TIME * cloud_speed * 0.6, 0.0));
		float density = smoothstep(1.0 - cloud_coverage - 0.16, 1.0 - cloud_coverage + 0.34, n_base * 0.76 + n_detail * 0.24);
		// 沿太阳方向微偏移采样模拟云厚自阴影与亮边
		vec2 sun_off = normalize(sun_dir.xz + vec2(1e-4, 0.0)) * 0.22;
		float n_sun = fbm5(cuv + sun_off);
		float lit = clamp(0.45 + (n_base - n_sun) * 3.2 + sun_dot * 0.35, 0.0, 1.0);
		vec3 c_col = mix(cloud_shade, cloud_lit, lit);
		c_col += sun_tint * pow(sun_dot, 6.0) * (1.0 - density * 0.65) * 0.38 * sun_glow;
		// 近地平线柔和融雾，避免硬切边
		float horizon_fade = smoothstep(0.015, 0.22, up);
		col = mix(col, c_col, density * horizon_fade * 0.86);
	}

	// 4. 海天交界大气雾融合（上下对称过渡，确保反射与海洋深度雾无缝接轨）
	float haze = exp(-abs(up) * 14.0);
	col = mix(col, fog_tint, haze * 0.72);
	if (up < 0.0) {
		float down_k = clamp(-up * 4.5, 0.0, 1.0);
		col = mix(fog_tint, sky_zenith * 0.28 + vec3(0.04, 0.09, 0.12), down_k);
	}

	COLOR = col;
}
