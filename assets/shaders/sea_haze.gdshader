shader_type canvas_item;
render_mode blend_mix, unshaded;

/// 海上水气与宋画远海地平线（lane atmos + 地平线专项）：
/// 全屏一层，位于 HUD 之下、战船海面之上。保留冷青四角暗角（接舷时收紧聚焦），
/// 并在顶匾下沿至 SCREEN_UV.y ≈ 0.27 之间绘制纯确定性水天相接地平线带：
///   - 天光远霭渐变（随风力 / 天气切换宋画矿物色阶）
///   - 随风流徙的远天淡墨层云（带镜头轻视差）
///   - 近岸海域淡青远屿剪影（外洋 island_amount = 0，纯水天一色）
/// 画面 y > 0.27 战船区保持清透；镜头拉近或接舷时自动淡退地平线带。

uniform float amount : hint_range(0.0, 1.0) = 0.5;
uniform vec4 cold : source_color = vec4(0.05, 0.10, 0.13, 1.0);
uniform vec4 sky : source_color = vec4(0.82, 0.86, 0.84, 1.0);
/// 接舷时收紧暗角并淡退地平线（0–1）
uniform float focus : hint_range(0.0, 1.0) = 0.0;

// ── 地平线与大气透视参数 ──
uniform float horizon_amount : hint_range(0.0, 1.0) = 0.85;
uniform float horizon_y : hint_range(0.08, 0.34) = 0.245;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.55;
uniform float island_amount : hint_range(0.0, 1.0) = 0.0;
uniform float fog_amount : hint_range(0.0, 1.0) = 0.18;
uniform float wind_drift = 0.0;
uniform float parallax_x = 0.0;
uniform float u_time = 0.0;

uniform vec4 sky_top : source_color = vec4(0.76, 0.83, 0.84, 1.0);
uniform vec4 horizon_glow : source_color = vec4(0.89, 0.87, 0.79, 1.0);
uniform vec4 cloud_tint : source_color = vec4(0.42, 0.50, 0.54, 1.0);
uniform vec4 island_tint : source_color = vec4(0.24, 0.36, 0.40, 1.0);

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.04 + vec2(7.1, 3.7);
		a *= 0.5;
	}
	return v / 0.875;
}

// 宋画淡青远屿双峰轮廓（周期性连续分布，默认视角恰落于左右开阔海天窗口）
float island_near_height(float q) {
	// 左窗平缓双屿（避开左侧号令面板与正中风向牌）
	float left_a = exp(-pow((q - 0.326) / 0.048, 2.0)) * 0.056;
	float left_b = exp(-pow((q - 0.386) / 0.025, 2.0)) * 0.036;
	// 右窗主次群山（礁屿 + 主峰 + 远麓，构成宋画不对称平衡）
	float right_c = exp(-pow((q - 0.616) / 0.019, 2.0)) * 0.029;
	float right_a = exp(-pow((q - 0.668) / 0.044, 2.0)) * 0.072;
	float right_b = exp(-pow((q - 0.724) / 0.030, 2.0)) * 0.044;
	float ridge_tex = 0.88 + 0.12 * sin(q * 68.0 + 0.7) * cos(q * 31.0 - 0.4);
	return (left_a + left_b + right_c + right_a + right_b) * ridge_tex;
}

float island_far_height(float q) {
	float l_far = exp(-pow((q - 0.278) / 0.058, 2.0)) * 0.046;
	float l_mid = exp(-pow((q - 0.412) / 0.038, 2.0)) * 0.038;
	float r_far = exp(-pow((q - 0.632) / 0.062, 2.0)) * 0.054;
	float r_tail = exp(-pow((q - 0.752) / 0.042, 2.0)) * 0.040;
	float ridge_tex = 0.90 + 0.10 * sin(q * 48.0 - 0.9);
	return (l_far + l_mid + r_far + r_tail) * ridge_tex;
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// 1. 保留原有冷青四角暗角（接舷时收紧聚焦）
	vec2 d = (uv - 0.5) * vec2(1.25, 1.0);
	float r = length(d);
	float vig = smoothstep(0.45 - focus * 0.12, 0.95 - focus * 0.2, r);
	float top_legacy = smoothstep(0.26, 0.0, uv.y) * 0.42;
	float a_v = vig * (0.34 + focus * 0.30) * amount;
	float a_s = top_legacy * 0.14 * amount * (1.0 - focus);
	vec3 base_rgb = mix(cold.rgb, sky.rgb, a_s / max(a_v + a_s, 1e-4));
	float base_a = clamp(a_v + a_s, 0.0, 1.0);

	// 2. 宋画远海地平线带（随镜头拉近与接舷 focus 自动淡退）
	float h_vis = horizon_amount * clamp(amount * 1.65, 0.0, 1.0) * (1.0 - focus);
	vec3 h_rgb = base_rgb;
	float h_a = 0.0;

	if (h_vis > 0.004 && uv.y < 0.40) {
		float hy = horizon_y;
		vec2 fuv = vec2(uv.x * 4.6 + wind_drift * 0.14 + parallax_x * 0.08, uv.y * 10.5 + 0.5);
		float fn = fbm3(fuv);
		float mist_wave = (fn - 0.5) * 0.012;

		// 2a. 天光远霭带（柔宽底边消解硬线，重心落在 y ∈ [0.10, hy]）
		float sky_grad = clamp((uv.y - 0.100) / max(hy - 0.100, 0.01), 0.0, 1.0);
		vec3 sky_col = mix(sky_top.rgb, horizon_glow.rgb, smoothstep(0.06, 1.0, sky_grad));
		float sky_top_fade = smoothstep(0.04, 0.112, uv.y);
		float sky_bot_fade = 1.0 - smoothstep(hy - 0.032 + mist_wave, hy + 0.048 + mist_wave, uv.y);
		float sky_a = (0.48 + 0.20 * fog_amount) * sky_top_fade * sky_bot_fade * h_vis;

		h_rgb = sky_col;
		h_a = sky_a;

		// 2b. 随风流徙的远天淡墨层云（横向拉长 fbm + 风偏 + 轻视差）
		float cloud_band = smoothstep(0.095, 0.135, uv.y) * (1.0 - smoothstep(hy - 0.024, hy + 0.012, uv.y));
		if (cloud_band > 0.001 && cloud_amount > 0.01) {
			vec2 cuv = vec2(uv.x * 4.2 + wind_drift * 0.18 + parallax_x * 0.06, uv.y * 13.5 + u_time * 0.005);
			vec2 cuv2 = vec2(uv.x * 7.8 + wind_drift * 0.11 + parallax_x * 0.04 + 2.4, uv.y * 20.0 - 1.3);
			float cn = fbm3(cuv) * 0.65 + fbm3(cuv2) * 0.35;
			float cloud_mask = smoothstep(0.40, 0.78, cn) * cloud_band;
			float c_a = cloud_mask * cloud_amount * (0.28 + 0.18 * fog_amount) * h_vis;
			float na = c_a + h_a * (1.0 - c_a);
			h_rgb = (cloud_tint.rgb * c_a + h_rgb * h_a * (1.0 - c_a)) / max(na, 1e-4);
			h_a = clamp(na, 0.0, 0.80);
		}

		// 2c. 柔宽天水微茫交界雾带（带横向云气疏密起伏，消除水平亮杠；y > 0.365 清澈归零）
		float seam = exp(-pow((uv.y - hy - mist_wave * 0.45) / 0.046, 2.0));
		float lower_mist = smoothstep(0.365, hy + 0.005, uv.y) * smoothstep(hy - 0.035, hy + 0.014, uv.y);
		float m_a = (seam * (0.075 + 0.105 * fog_amount) * (0.42 + 0.58 * fn) + lower_mist * (0.10 + 0.22 * fog_amount) * (0.48 + 0.52 * fn)) * h_vis;
		vec3 m_col = mix(horizon_glow.rgb, sky_top.rgb, 0.28);
		float m_na = m_a + h_a * (1.0 - m_a);
		h_rgb = (m_col * m_a + h_rgb * h_a * (1.0 - m_a)) / max(m_na, 1e-4);
		h_a = clamp(m_na, 0.0, 0.78);

		// 2d. 近岸海域淡青远屿双层剪影（标准 Over 合成于天光与雾气之上；外洋 island_amount = 0 纯水天一色）
		if (island_amount > 0.01 && uv.y <= hy + 0.010 && uv.y >= hy - 0.105) {
			float q = mod(uv.x + parallax_x * 0.10 + 10.0, 1.0);
			float base_fade = 1.0 - smoothstep(hy - 0.004, hy + 0.007, uv.y);
			float mist_melt = smoothstep(hy + 0.003, hy - 0.026, uv.y);

			// 远层青嶂（更淡更宽，拉开宋画远近层次）
			float far_h = island_far_height(q) * (0.92 + 0.18 * island_amount);
			float far_y = hy - far_h;
			float far_sil = smoothstep(far_y - 0.0028, far_y + 0.0028, uv.y) * base_fade;
			float far_a = far_sil * (0.30 + 0.30 * mist_melt) * (0.68 * island_amount) * h_vis;
			vec3 far_col = mix(horizon_glow.rgb, mix(island_tint.rgb, vec3(0.14, 0.23, 0.28), 0.35), 0.56 + 0.18 * mist_melt);
			float f_na = far_a + h_a * (1.0 - far_a);
			h_rgb = (far_col * far_a + h_rgb * h_a * (1.0 - far_a)) / max(f_na, 1e-4);
			h_a = clamp(f_na, 0.0, 0.84);

			// 近层主屿（峰尖青黛、山脚入雾）
			float near_h = island_near_height(q) * (0.94 + 0.20 * island_amount);
			float near_y = hy - near_h;
			float near_sil = smoothstep(near_y - 0.0020, near_y + 0.0022, uv.y) * base_fade;
			float near_a = near_sil * (0.42 + 0.58 * mist_melt) * clamp(0.88 * island_amount, 0.0, 0.88) * h_vis;
			vec3 deep_ink = mix(island_tint.rgb, vec3(0.09, 0.16, 0.21), 0.48);
			vec3 near_col = mix(horizon_glow.rgb, deep_ink, 0.62 + 0.34 * mist_melt);
			float n_na = near_a + h_a * (1.0 - near_a);
			h_rgb = (near_col * near_a + h_rgb * h_a * (1.0 - near_a)) / max(n_na, 1e-4);
			h_a = clamp(n_na, 0.0, 0.86);
		}
	}

	float out_a = clamp(base_a + h_a * (1.0 - base_a * 0.35), 0.0, 0.80);
	vec3 out_rgb = mix(base_rgb, h_rgb, clamp(h_a / max(base_a + h_a, 1e-4), 0.0, 1.0));
	COLOR = vec4(out_rgb, out_a);
}
