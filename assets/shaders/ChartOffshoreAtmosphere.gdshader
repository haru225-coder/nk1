shader_type canvas_item;
render_mode blend_mix;
// S3 外洋氛围压迫感层：只作用在港名 / 地名 / 船标 / 罗盘 / UI 之下。
// 依据屏幕 UV 计算柔和深石青四角暗角，并依托 mapdata 陆地掩膜仅在海域叠加淡青灰漂移海雾。

uniform sampler2D mapdata : filter_linear, repeat_disable;
uniform vec2 canvas_px = vec2(4096.0, 4318.0);
uniform vec4 view_rect = vec4(0.0, 0.0, 4096.0, 4318.0);
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.0;
uniform float fog_density : hint_range(0.0, 1.0) = 0.0;
uniform float clarity_tint : hint_range(-0.1, 0.1) = 0.0;
uniform float horizon_haze : hint_range(0.0, 0.6) = 0.0;
uniform vec3 horizon_color = vec3(0.76, 0.82, 0.79);
uniform float u_time = 0.0;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(9.7, 5.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	// UV 是 2x2 白纹理的局部 UV，screen_uv 用屏幕坐标（0..1），确保无论镜头平移/缩放，四角暗角都准确落在画面四周
	vec2 centered = (SCREEN_UV - vec2(0.5)) * vec2(1.92, 1.80);
	float dist = length(centered);
	float vig = smoothstep(0.42, 1.05, dist) * vignette_strength;

	vec2 world_pos = view_rect.xy + UV * view_rect.zw;
	vec2 map_uv = world_pos / max(canvas_px, vec2(1.0));
	float in_bounds = step(0.0, map_uv.x) * step(map_uv.x, 1.0) * step(0.0, map_uv.y) * step(map_uv.y, 1.0);
	float land = mix(0.0, texture(mapdata, clamp(map_uv, vec2(0.0), vec2(1.0))).a, in_bounds);
	float sea = 1.0 - land;

	// 双层缓速漂移淡青灰海雾，陆地仅保留 0.12 余晕以保山川清晰
	vec2 fp1 = world_pos * 0.00145 + vec2(u_time * 0.018, -u_time * 0.009);
	vec2 fp2 = world_pos * 0.0029 + vec2(-u_time * 0.012, u_time * 0.015);
	float f1 = fbm(fp1);
	float f2 = fbm(fp2 + vec2(3.7, 1.9));
	float fog_shape = smoothstep(0.28, 0.78, f1 * 0.62 + f2 * 0.38);
	float fog_mask = mix(0.10, 1.0, sea);
	float fog_a = fog_shape * fog_density * fog_mask * 0.68;

	// 海图上沿与外洋深海远缘的克制宋画「海天远岚」（仅限海面，不越陆地、不画生硬直线）
	float top_mist_band = smoothstep(0.31, 0.12, SCREEN_UV.y) * smoothstep(0.03, 0.13, SCREEN_UV.y);
	float mist_fbm = fbm(vec2(SCREEN_UV.x * 4.5 + u_time * 0.012, SCREEN_UV.y * 8.0 - 0.8));
	float horizon_a = top_mist_band * (0.48 + 0.52 * mist_fbm) * sea * horizon_haze;

	// 色彩：四角深石青墨色暗角 + 海域淡青灰海雾 + 海天远岚；傍岸叠极轻微暖亮绢光
	vec3 vig_col = vec3(0.045, 0.075, 0.108);
	vec3 fog_col = vec3(0.60, 0.66, 0.67);
	vec3 clear_col = vec3(0.97, 0.93, 0.83);

	float base_a = vig + fog_a;
	vec3 rgb = mix(fog_col, vig_col, clamp(vig / max(base_a, 0.0001), 0.0, 1.0));
	float total_a = base_a;
	if (horizon_a > 0.001) {
		rgb = mix(rgb, horizon_color, clamp(horizon_a / max(total_a + horizon_a, 0.0001), 0.0, 0.85));
		total_a += horizon_a;
	}
	if (clarity_tint > 0.0) {
		float clear_a = clarity_tint * 0.95 * sea;
		rgb = mix(rgb, clear_col, clamp(clear_a / max(total_a + clear_a, 0.0001), 0.0, 1.0));
		total_a += clear_a;
	}

	COLOR = vec4(rgb, clamp(total_a, 0.0, 0.68));
}
