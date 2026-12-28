shader_type canvas_item;
render_mode blend_mix;
// 古海图宋绢本青绿滤镜（S1）：叠加在 terrain 之上，零改动 terrain_4096.png 原图。
// 复用 mapdata_2048.png（A = 陆地掩膜），赋予暖米色绢纹经纬丝理与青绿山岚墨晕。

uniform sampler2D mapdata : filter_linear, repeat_disable;
uniform vec2 canvas_px = vec2(4096.0, 4318.0);
uniform float mode : hint_range(0.0, 1.0) = 0.0;
uniform float silk_strength : hint_range(0.0, 1.0) = 0.24;
uniform float verdigris_strength : hint_range(0.0, 1.0) = 0.20;
uniform float zoom = 0.6;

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
		p = p * 2.07 + vec2(11.3, 7.9);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec4 d = texture(mapdata, UV);
	float land = d.a;
	vec2 wp = UV * canvas_px;

	// 暖米色宋绢经纬织纹（规避大坐标浮点条纹）
	float warp = sin(fract(wp.x * 0.28) * 6.2831853) * 0.5 + 0.5;
	float weft = sin(fract(wp.y * 0.24) * 6.2831853) * 0.5 + 0.5;
	float weave = (warp * 0.55 + weft * 0.45) - 0.5;
	float cloud = fbm(wp * 0.0022 + vec2(4.1, 2.7)) - 0.5;
	float zoom_fade = smoothstep(0.28, 0.95, zoom);

	vec3 silk_tone = vec3(0.910, 0.850, 0.720) + weave * (0.04 + 0.03 * zoom_fade);
	vec3 verdigris_land = vec3(0.420, 0.540, 0.440) + cloud * 0.08;
	vec3 azurite_sea = vec3(0.320, 0.470, 0.540) + cloud * 0.07;

	// 陆地：海图模式叠青绿山岚浅染；舆图模式自动减弱以保留分层设色
	float chart_w = 1.0 - mode * 0.65;
	vec3 tint_land = mix(silk_tone, verdigris_land, 0.46 * chart_w);
	vec3 tint_sea = mix(silk_tone, azurite_sea, 0.34 * chart_w);
	vec3 tint = mix(tint_sea, tint_land, land);

	float alpha_land = clamp(silk_strength * 0.42 + verdigris_strength * 0.42 * chart_w + cloud * 0.04, 0.0, 0.26);
	float alpha_sea = clamp(silk_strength * 0.38 + verdigris_strength * 0.18 * chart_w + cloud * 0.03, 0.0, 0.22);
	float alpha = mix(alpha_sea, alpha_land, land);

	COLOR = vec4(tint, alpha);
}
