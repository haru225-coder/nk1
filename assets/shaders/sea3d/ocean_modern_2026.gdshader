shader_type spatial;
render_mode depth_draw_always, cull_disabled, specular_schlick_ggx;

// 2026 Forward+ 真 3D 物理海面：
//   - 与 SeaWaveField.gd 严格同源的 8 波段 Gerstner 定向涌浪
//   - Beer-Lambert 物理水深吸收 + 近岸屏幕折射透底（浅滩翡翠石绿 → 深海花青）
//   - 真实弯曲海岸线多层拍岸白浪（Surf & Swash）
//   - 波峰次表面碧光散射（SSS）+ 碎浪白冠 + 船体 V 型开尔文尾浪
//   - 物理 Schlick 菲涅尔反射 + GGX 太阳碎金高光 + 远景高度雾无缝融入物理地平线

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D geo_map : repeat_disable, filter_linear;

uniform vec4 wave_a[8]; // xy = dir_xz, z = amp, w = steepness
uniform vec4 wave_b[8]; // x = wavelength, y = speed, z = phase, w = k
uniform vec2 wind_dir = vec2(-0.62, 0.78);
uniform float wind_strength : hint_range(0.0, 1.0) = 0.58;
uniform float u_time = 0.0;

uniform vec2 geo_center = vec2(0.0, 0.0);
uniform float geo_half_extent = 6400.0;
uniform float geo_enabled = 0.0;

uniform vec3 sun_dir = vec3(-0.52, 0.36, -0.77);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.76);
uniform vec3 sky_reflect_zenith : source_color = vec3(0.14, 0.32, 0.48);
uniform vec3 sky_reflect_horizon : source_color = vec3(0.70, 0.79, 0.81);
uniform vec3 shallow_color : source_color = vec3(0.20, 0.52, 0.48);
uniform vec3 mid_color : source_color = vec3(0.09, 0.28, 0.36);
uniform vec3 deep_color : source_color = vec3(0.035, 0.11, 0.18);
uniform vec3 sss_color : source_color = vec3(0.16, 0.58, 0.52);
uniform vec3 foam_color : source_color = vec3(0.92, 0.94, 0.91);
uniform float foam_crest_lo : hint_range(0.0, 1.0) = 0.55;
uniform float foam_crest_hi : hint_range(0.0, 1.0) = 0.90;
uniform float foam_gain : hint_range(0.0, 3.0) = 1.0;

uniform vec3 shoal_tint_color : source_color = vec3(0.62, 0.58, 0.36);
uniform float shoal_depth_full = 0.0;
uniform float shoal_depth_fade = 0.0;
uniform float shoal_strength : hint_range(0.0, 1.0) = 0.0;

uniform vec4 reef_pts[8];
uniform float reef_count = 0.0;

uniform vec3 ship_pos = vec3(0.0, 0.0, 0.0);
uniform vec2 ship_fwd = vec2(0.0, -1.0);
uniform float ship_speed = 0.0;

varying vec3 v_world_pos;
varying vec3 v_wave_normal;
varying float v_crest;
varying float v_dist;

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

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.05 + vec2(7.1, 13.3);
		a *= 0.5;
	}
	return v / 0.875;
}

vec4 sample_geo(vec2 wxz) {
	if (geo_enabled < 0.5) {
		return vec4(-35.0, -2000.0, 0.0, 0.0);
	}
	vec2 uv = (wxz - (geo_center - vec2(geo_half_extent))) / (geo_half_extent * 2.0);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return vec4(-40.0, -3000.0, 0.0, 0.0);
	}
	return textureLod(geo_map, uv, 0.0);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cam_dist = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	vec4 geo = sample_geo(wp.xz);
	float sdf_m = geo.g;
	float shallow_k = mix(0.22, 1.0, smoothstep(-10.0, -140.0, sdf_m));
	float dist_damp = 1.0 - smoothstep(260.0, 2600.0, cam_dist);

	vec3 disp = vec3(0.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	float j_sum = 0.0;

	for (int i = 0; i < 8; i++) {
		vec4 wa = wave_a[i];
		vec4 wb = wave_b[i];
		float wl = wb.x;
		// 远景过滤高频短波防止摩尔闪烁
		float freq_fade = (wl < 18.0) ? dist_damp : mix(0.32, 1.0, dist_damp);
		float amp = wa.z * shallow_k * freq_fade;
		float q = wa.w;
		float k = wb.w;
		float spd = wb.y;
		vec2 d = wa.xy;
		float ph = k * (dot(d, wp.xz) - spd * u_time) + wb.z;
		float s = sin(ph);
		float c = cos(ph);
		disp.x += q * amp * d.x * c;
		disp.z += q * amp * d.y * c;
		disp.y += amp * s;
		float ka = k * amp;
		n.x -= d.x * ka * c;
		n.z -= d.y * ka * c;
		n.y -= q * ka * s;
		j_sum += q * ka * s;
	}

	vec3 world_out = wp + disp;
	// 仅在陆地深处微压海面避免远景 Z-fighting，浅滩保留波浪冲刷
	if (sdf_m > 3.5) {
		world_out.y -= smoothstep(3.5, 18.0, sdf_m) * 1.4;
	}

	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_out, 1.0)).xyz;
	v_world_pos = world_out;
	v_wave_normal = normalize(vec3(n.x, max(n.y, 0.16), n.z));
	v_crest = clamp(j_sum * 1.65 + smoothstep(0.35, 1.45, disp.y) * 0.45, 0.0, 1.0);
	v_dist = cam_dist;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec4 geo = sample_geo(wp);
	float sdf_m = geo.g;
	float geo_depth = max(0.0, -geo.r);
	float dist_shore = max(0.0, -sdf_m);

	// 1. 四层多向高频碎浪微法线（近景波光凛冽，远景自动降噪零摩尔闪烁）
	float micro_fade = 1.0 - smoothstep(160.0, 1800.0, v_dist);
	float ultra_fade = 1.0 - smoothstep(40.0, 320.0, v_dist);
	vec2 w1 = wp * 0.24 + wind_dir * u_time * 0.45;
	vec2 w2 = wp * 0.56 - vec2(wind_dir.y, -wind_dir.x) * u_time * 0.34;
	vec2 w3 = wp * 1.28 + (wind_dir * 0.72 + vec2(0.45, -0.52)) * u_time * 0.62;
	vec2 w4 = wp * 2.65 - wind_dir * u_time * 0.85;
	float h0 = fbm3(w1) * 0.42 + fbm3(w2) * 0.30 + vnoise(w3) * 0.18 + vnoise(w4) * 0.10 * ultra_fade;
	float hx = fbm3(w1 + vec2(0.08, 0.0)) * 0.42 + fbm3(w2 + vec2(0.08, 0.0)) * 0.30 + vnoise(w3 + vec2(0.08, 0.0)) * 0.18 + vnoise(w4 + vec2(0.08, 0.0)) * 0.10 * ultra_fade;
	float hz = fbm3(w1 + vec2(0.0, 0.08)) * 0.42 + fbm3(w2 + vec2(0.0, 0.08)) * 0.30 + vnoise(w3 + vec2(0.0, 0.08)) * 0.18 + vnoise(w4 + vec2(0.0, 0.08)) * 0.10 * ultra_fade;
	float micro_str = (0.42 + 0.52 * wind_strength) * micro_fade;
	vec3 micro_n = vec3((h0 - hx) * 2.9 * micro_str, 0.0, (h0 - hz) * 2.9 * micro_str);
	vec3 wn = normalize(v_wave_normal + micro_n);
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	if (dot(wn, view_dir_w) < 0.02) {
		wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), 0.35));
	}

	// 2. 物理水深与屏幕折射（Beer-Lambert 指数吸收：Shallow 翡翠石绿 → Deep 花青靛蓝）
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float optical_depth = 32.0;
	if (raw_d > 0.0001) {
		vec4 bg_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		if (abs(bg_view.w) > 1e-5) {
			optical_depth = max(0.0, -(bg_view.z / bg_view.w) - (-VERTEX.z));
		}
	}
	// 与地理物理海床取融合，避免远海深度精度波动
	float eff_depth = mix(min(optical_depth, 28.0), geo_depth, clamp(smoothstep(160.0, 820.0, v_dist) * 0.72 + (optical_depth > 25.0 ? 0.55 : 0.0), 0.0, 0.92));
	if (geo_enabled > 0.5 && geo_depth < 6.5) {
		eff_depth = min(eff_depth, geo_depth * 1.35 + 0.15);
	}

	float refract_mask = (geo_enabled > 0.5) ? (1.0 - smoothstep(1.5, 8.5, geo_depth)) * (1.0 - smoothstep(4.0, 12.0, optical_depth)) : 0.0;
	vec2 refract_off = wn.xz * clamp(eff_depth * 0.008, 0.0, 0.022) * (1.0 - smoothstep(100.0, 500.0, v_dist)) * refract_mask;
	vec3 under_col = textureLod(screen_tex, clamp(SCREEN_UV + refract_off, vec2(0.002), vec2(0.998)), 0.0).rgb;

	float abs_s = 1.0 - exp(-eff_depth * 0.34);
	float abs_d = 1.0 - exp(-eff_depth * 0.085);
	vec3 water_body = mix(shallow_color, mid_color, abs_s);
	water_body = mix(water_body, deep_color, abs_d);
	vec3 refracted = mix(under_col, water_body, clamp(1.0 - exp(-eff_depth * 0.42), 0.14, 0.96));

	// 3. Schlick 菲涅尔 + 程序化天空反射（压制过灰反射，保留宝石般翡翠/花青海水本色）
	float ndv = clamp(dot(wn, view_dir_w), 0.0, 1.0);
	float fresnel = clamp(0.02 + 0.72 * pow(1.0 - ndv, 4.2), 0.0, 0.74);
	vec3 refl_d = reflect(-view_dir_w, wn);
	float rup = clamp(refl_d.y, 0.0, 1.0);
	vec3 sky_refl = mix(sky_reflect_horizon * 0.88, sky_reflect_zenith * 0.92, pow(rup, 0.48));
	float rsun = max(dot(refl_d, normalize(sun_dir)), 0.0);
	sky_refl += sun_color * (pow(rsun, 32.0) * 0.55 + pow(rsun, 240.0) * 2.15);

	vec3 col = mix(refracted, sky_refl, fresnel * 0.78);

	// 3b. 浅滩沙色带（极浅水泛沙黄绿，掠射角保留反射）
	float shoal_k = (1.0 - smoothstep(shoal_depth_full, max(shoal_depth_fade, shoal_depth_full + 0.001), eff_depth)) * shoal_strength;
	col = mix(col, shoal_tint_color, clamp(shoal_k * (1.0 - fresnel * 0.5), 0.0, 1.0));

	// 4. 浪峰次表面散射（逆光碧绿透光）
	vec3 s_dir = normalize(sun_dir);
	float sss_view = pow(clamp(dot(view_dir_w, -s_dir + wn * 0.38), 0.0, 1.0), 3.0);
	float sss_k = (v_crest * 0.90 + smoothstep(0.08, 0.65, 1.0 - abs(ndv)) * 0.28) * sss_view * (0.48 + 0.55 * wind_strength);
	col += sss_color * sss_k * 0.72;

	// 5. 多层真实海岸拍岸碎浪（Surf & Swash）+ 细碎白沫纹理
	float foam_n = fbm3(wp * 0.14 + vec2(u_time * 0.15, -u_time * 0.10));
	float foam_fine = fbm3(wp * 0.62 - wind_dir * u_time * 0.38);
	float foam_grain = vnoise(wp * 1.45 + vec2(u_time * 0.22, -u_time * 0.18));
	float foam_turb = smoothstep(0.26, 0.78, foam_fine * 0.64 + foam_grain * 0.36);
	float surf_foam = 0.0;
	if (geo_enabled > 0.5 && dist_shore < 118.0 && sdf_m < 4.0) {
		float shore_env = (1.0 - smoothstep(10.0, 112.0, dist_shore)) * smoothstep(-3.0, 0.6, -sdf_m);
		float swash = sin(dist_shore * 0.28 - u_time * 2.25 + foam_n * 4.2);
		float breakers = smoothstep(0.32, 0.86, swash) * shore_env * (0.42 + 0.58 * foam_turb);
		float edge_wash = (1.0 - smoothstep(0.0, 14.0, dist_shore)) * (0.50 + 0.50 * foam_turb);
		surf_foam = clamp(max(breakers * 0.92, edge_wash * 0.95), 0.0, 1.0);
	}

	// 6. 大洋波峰白头浪（风涛阈值与增益可调）
	float crest_foam = smoothstep(foam_crest_lo, max(foam_crest_hi, foam_crest_lo + 0.001), v_crest + (foam_n - 0.44) * 0.38) * (0.28 + 0.56 * wind_strength) * (0.38 + 0.62 * foam_turb) * foam_gain;

	// 7. 船体碎沫 V 型开尔文尾浪与艏波（收窄两翼 + 高频泡沫打碎，告别雾束感）
	float wake_foam = 0.0;
	if (ship_speed > 0.35) {
		vec2 rel = wp - ship_pos.xz;
		vec2 fwd = normalize(ship_fwd + vec2(1e-5, 0.0));
		vec2 right = vec2(-fwd.y, fwd.x);
		float along = dot(rel, fwd); // >0 船前，<0 船后
		float across = abs(dot(rel, right));
		float spd_k = clamp(ship_speed / 5.5, 0.0, 1.0);
		float w_noise = smoothstep(0.22, 0.80, fbm3(vec2(along * 0.34 - u_time * 1.4, across * 0.72)) * 0.62 + foam_grain * 0.38);
		// 艏波 V 翼
		if (along > -4.0 && along < 5.6) {
			float bow_r = abs(across - max(0.0, 4.6 - along) * 0.48);
			float bow_m = (1.0 - smoothstep(0.25, 1.35, bow_r)) * smoothstep(-2.5, 3.0, along) * (1.0 - smoothstep(4.2, 5.6, along));
			wake_foam = max(wake_foam, bow_m * (0.55 + 0.55 * w_noise) * 0.92 * spd_k);
		}
		// 船后开尔文碎浪 + 中心翻白水花
		if (along <= 0.5 && along > -44.0) {
			float trail_d = -along;
			float v_half = 1.25 + trail_d * 0.21;
			float arm = 1.0 - smoothstep(0.22, 1.45 + trail_d * 0.032, abs(across - v_half));
			float center_wash = 1.0 - smoothstep(0.20, 1.25 + trail_d * 0.038, across);
			float tail_fade = exp(-trail_d * 0.068);
			float wf = (arm * 0.78 + center_wash * 0.52) * tail_fade * (0.28 + 0.78 * w_noise) * spd_k;
			wake_foam = max(wake_foam, wf);
		}
	}

	// 7b. 暗礁/浅滩周期白浪圈
	float reef_foam = 0.0;
	for (int i = 0; i < 8; i++) {
		if (float(i) >= reef_count) {
			break;
		}
		vec4 rp = reef_pts[i];
		float rd = distance(wp, rp.xy);
		float rr = max(rp.z, 0.001);
		float ring = 1.0 - smoothstep(rr * 0.8, rr * 1.6, rd);
		float pulse = 0.55 + 0.45 * sin(rd * 0.9 - u_time * 2.0 + float(i) * 1.7);
		reef_foam = max(reef_foam, ring * pulse * rp.w);
	}
	reef_foam = clamp(reef_foam, 0.0, 1.0);

	float total_foam = clamp(max(surf_foam, max(crest_foam * 0.80, max(wake_foam, reef_foam))), 0.0, 0.96);
	col = mix(col, foam_color, total_foam);

	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.032 + 0.075 * (1.0 - micro_fade), 0.78, total_foam);
	SPECULAR = mix(0.72, 0.14, total_foam);
	ALPHA = clamp(mix(0.76, 1.0, smoothstep(0.0, 3.2, eff_depth)), 0.76, 1.0);
}
