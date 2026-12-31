shader_type spatial;
render_mode depth_draw_always, cull_disabled, specular_schlick_ggx;

// 2026 Forward+ 真 3D 物理海面（KOEI 90s 暗调厚涂油画观感增强版）：
//   - 与 SeaWaveField.gd 严格同源的 8 波段 Gerstner 定向涌浪 + 片元级多向旋转碎波法线（零条纹）
//   - 浪谷深靛青 / 浪坡石绿 / 浪峰次表面碧光透射（SSS）+ 碎浪白沫
//   - Beer-Lambert 物理水深吸收 + 近岸屏幕折射透底 + 浅滩泛黄着水
//   - 物理 Schlick 菲涅尔（白天抑制苍白灰雾反光、完整保留黄昏橙金熔金反光）+ 双层太阳高光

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
uniform vec3 shallow_color : source_color = vec3(0.15, 0.42, 0.39);
uniform vec3 mid_color : source_color = vec3(0.06, 0.21, 0.30);
uniform vec3 deep_color : source_color = vec3(0.022, 0.078, 0.145);
uniform vec3 sss_color : source_color = vec3(0.14, 0.52, 0.46);
uniform vec3 foam_color : source_color = vec3(0.90, 0.91, 0.86);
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
varying float v_wave_y;
varying float v_dist;

const mat2 ROT_A = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
const mat2 ROT_B = mat2(vec2(0.54, 0.84), vec2(-0.84, 0.54));
const mat2 ROT_C = mat2(vec2(-0.72, 0.69), vec2(-0.69, -0.72));

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// 连续梯度值噪声（五次 Hermite 平滑，避免二阶导数不连续带来的条纹）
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

// 每层旋转的 FBM，彻底消除世界坐标轴对齐条纹
float fbm3_rot(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = ROT_A * p * 2.03 + vec2(17.3, 9.7);
		a *= 0.5;
	}
	return v / 0.875;
}

// 解析微浪梯度：叠加 5 组非共线方向短波 + 旋转域扭曲噪声，杜绝水平条带与塑料感
vec2 detail_wave_grad(vec2 wp, float t, float micro_fade, float ultra_fade) {
	vec2 g = vec2(0.0);
	vec2 wdir = normalize(wind_dir + vec2(1e-5, 0.0));
	vec2 wperp = vec2(-wdir.y, wdir.x);

	// 1. 4 组中短波解析斜率（在三角形之间补出真实浪脊起伏）
	vec2 d1 = normalize(wdir * 0.92 + wperp * 0.39);
	vec2 d2 = normalize(wdir * 0.76 - wperp * 0.65);
	vec2 d3 = normalize(wdir * 0.42 + wperp * 0.91);
	vec2 d4 = normalize(-wdir * 0.35 + wperp * 0.94);

	float warp = (fbm3_rot(ROT_B * wp * 0.055 + wdir * t * 0.14) - 0.5) * 2.4;
	float p1 = dot(wp, d1) * 0.52 - t * 1.48 + warp * 0.55;
	float p2 = dot(wp, d2) * 0.86 - t * 1.85 - warp * 0.45;
	float p3 = dot(wp, d3) * 1.42 - t * 2.25 + warp * 0.35;
	float p4 = dot(wp, d4) * 2.28 - t * 2.85;

	g += d1 * cos(p1) * 0.16 * micro_fade;
	g += d2 * cos(p2) * 0.125 * micro_fade;
	g += d3 * cos(p3) * 0.085 * micro_fade;
	g += d4 * cos(p4) * 0.055 * ultra_fade;

	// 2. 双尺度旋转域扭曲噪声微法线（沿旋转坐标系差分，零轴向条纹）
	vec2 q1 = ROT_A * wp * 0.22 + vec2(t * 0.36, -t * 0.21);
	vec2 q2 = ROT_C * wp * 0.58 + vec2(-t * 0.44, t * 0.31);
	float eps = 0.14;
	float n10 = fbm3_rot(q1);
	float n1x = fbm3_rot(q1 + vec2(eps, 0.0));
	float n1y = fbm3_rot(q1 + vec2(0.0, eps));
	vec2 g1 = transpose(ROT_A) * vec2(n10 - n1x, n10 - n1y) * (1.35 * micro_fade);

	float n20 = fbm3_rot(q2);
	float n2x = fbm3_rot(q2 + vec2(eps, 0.0));
	float n2y = fbm3_rot(q2 + vec2(0.0, eps));
	vec2 g2 = transpose(ROT_C) * vec2(n20 - n2x, n20 - n2y) * (0.95 * ultra_fade);

	g += g1 + g2;
	return g;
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
	float shallow_k = mix(0.24, 1.0, smoothstep(-10.0, -140.0, sdf_m));
	float dist_damp = 1.0 - smoothstep(320.0, 3200.0, cam_dist);

	vec3 disp = vec3(0.0);
	vec3 n = vec3(0.0, 1.0, 0.0);
	float j_sum = 0.0;

	for (int i = 0; i < 8; i++) {
		vec4 wa = wave_a[i];
		vec4 wb = wave_b[i];
		float wl = wb.x;
		float freq_fade = (wl < 18.0) ? dist_damp : mix(0.38, 1.0, dist_damp);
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
	if (sdf_m > 3.5) {
		world_out.y -= smoothstep(3.5, 18.0, sdf_m) * 1.4;
	}

	VERTEX = (inverse(MODEL_MATRIX) * vec4(world_out, 1.0)).xyz;
	v_world_pos = world_out;
	v_wave_normal = normalize(vec3(n.x * 1.35, max(n.y, 0.16), n.z * 1.35));
	v_wave_y = disp.y;
	v_crest = clamp(j_sum * 1.85 + smoothstep(0.28, 1.25, disp.y) * 0.50, 0.0, 1.0);
	v_dist = cam_dist;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec4 geo = sample_geo(wp);
	float sdf_m = geo.g;
	float geo_depth = max(0.0, -geo.r);
	float dist_shore = max(0.0, -sdf_m);

	// 1. 多向旋转解析碎浪微法线（消除塑料平整感与条纹）
	float micro_fade = 1.0 - smoothstep(220.0, 2400.0, v_dist);
	float ultra_fade = 1.0 - smoothstep(45.0, 420.0, v_dist);
	vec2 dg = detail_wave_grad(wp, u_time, micro_fade, ultra_fade);
	float micro_str = 0.62 + 0.58 * wind_strength;
	vec3 wn = normalize(v_wave_normal + vec3(dg.x * micro_str, 0.0, dg.y * micro_str));
	vec3 view_dir_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	if (dot(wn, view_dir_w) < 0.04) {
		wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), 0.35));
	}

	// 2. 物理水深与屏幕折射（Beer-Lambert 指数吸收：Shallow 翡翠石绿 → Mid 黛青 → Deep 墨靛）
	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float optical_depth = 32.0;
	if (raw_d > 0.0001) {
		vec4 bg_view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
		if (abs(bg_view.w) > 1e-5) {
			optical_depth = max(0.0, -(bg_view.z / bg_view.w) - (-VERTEX.z));
		}
	}
	float eff_depth = mix(min(optical_depth, 28.0), geo_depth, clamp(smoothstep(160.0, 820.0, v_dist) * 0.72 + (optical_depth > 25.0 ? 0.55 : 0.0), 0.0, 0.92));
	if (geo_enabled > 0.5 && geo_depth < 6.5) {
		eff_depth = min(eff_depth, geo_depth * 1.35 + 0.15);
	}

	float refract_mask = (geo_enabled > 0.5) ? (1.0 - smoothstep(1.5, 8.5, geo_depth)) * (1.0 - smoothstep(4.0, 12.0, optical_depth)) : 0.0;
	vec2 refract_off = wn.xz * clamp(eff_depth * 0.008, 0.0, 0.022) * (1.0 - smoothstep(100.0, 500.0, v_dist)) * refract_mask;
	vec3 under_col = textureLod(screen_tex, clamp(SCREEN_UV + refract_off, vec2(0.002), vec2(0.998)), 0.0).rgb;

	float abs_s = 1.0 - exp(-eff_depth * 0.30);
	float abs_d = 1.0 - exp(-eff_depth * 0.09);
	vec3 water_body = mix(shallow_color, mid_color, abs_s);
	water_body = mix(water_body, deep_color, abs_d);

	// 2b. 油画级浪谷压深与浪坡深浅层次（让白天海面也具有雄浑深浅起伏）
	float macro_patch = fbm3_rot(ROT_B * wp * 0.011 + wind_dir * u_time * 0.03);
	float trough_k = smoothstep(0.15, -0.75, v_wave_y);
	float slope_k = clamp(1.0 - wn.y, 0.0, 1.0);
	water_body = mix(water_body, deep_color * 0.62, trough_k * 0.52);
	water_body = mix(water_body, mid_color * 1.18, smoothstep(0.35, 0.85, macro_patch) * 0.28);
	water_body += shallow_color * slope_k * 0.18;

	vec3 refracted = mix(under_col, water_body, clamp(1.0 - exp(-eff_depth * 0.45), 0.18, 0.98));

	// 3. Schlick 菲涅尔 + 天空反射
	// 识别黄昏暖橙色（r - b > 0.12），完整保留黄昏熔金观感；白天冷亮地平线适度压深避免灰白塑料感
	float dusk_warmth = clamp((sky_reflect_horizon.r - sky_reflect_horizon.b) * 3.2, 0.0, 1.0);
	float ndv = clamp(dot(wn, view_dir_w), 0.0, 1.0);
	float fresnel = clamp(0.025 + 0.70 * pow(1.0 - ndv, 4.4), 0.0, 0.72);
	vec3 refl_d = reflect(-view_dir_w, wn);
	float rup = clamp(refl_d.y, 0.0, 1.0);

	vec3 day_horizon_tamed = mix(sky_reflect_horizon * 0.56, sky_reflect_zenith * 1.25 + vec3(0.02, 0.09, 0.15), 0.62);
	vec3 eff_horizon = mix(day_horizon_tamed, sky_reflect_horizon * 0.90, dusk_warmth);
	vec3 eff_zenith = mix(sky_reflect_zenith * 0.78, sky_reflect_zenith * 0.92, dusk_warmth);
	vec3 sky_refl = mix(eff_horizon, eff_zenith, pow(rup, 0.45));

	vec3 s_dir = normalize(sun_dir);
	float rsun = max(dot(refl_d, s_dir), 0.0);
	// 双层太阳碎金高光（宽缎面波光 + 锐利碎金闪点）
	float glint_broad = pow(rsun, 28.0) * 0.48;
	float glint_sharp = pow(rsun, 220.0) * 2.65;
	sky_refl += sun_color * (glint_broad + glint_sharp);

	float refl_mix = mix(0.46, 0.78, dusk_warmth);
	vec3 col = mix(refracted, sky_refl, fresnel * refl_mix);

	// 迎光浪面轻提暖亮，背光浪面压出暗调厚涂体积感
	float ndl = clamp(dot(wn, s_dir), 0.0, 1.0);
	col *= mix(0.76, 1.14, smoothstep(0.10, 0.78, ndl));
	col += sun_color * pow(rsun, 360.0) * (0.45 + 0.55 * micro_fade) * 1.25;

	// 3b. 浅滩沙色带（「水色发黄」：兼顾近岸浅水区与开放海域暗礁浅滩事件区，边缘叠加旋转浑沙羽流）
	float shoal_noise = fbm3_rot(ROT_A * wp * 0.048 + vec2(3.1, -2.4));
	float shoal_k_depth = (1.0 - smoothstep(shoal_depth_full, max(shoal_depth_fade, shoal_depth_full + 0.001), eff_depth)) * shoal_strength;
	float shoal_k_reef = 0.0;
	if (reef_count > 0.5 && shoal_strength > 0.005) {
		for (int i = 0; i < 8; i++) {
			if (float(i) >= reef_count) {
				break;
			}
			vec4 rp = reef_pts[i];
			float rd = distance(wp, rp.xy);
			float rr = max(rp.z, 1.0);
			float plume_r = rr * (3.6 + 1.4 * shoal_noise);
			float rk = (1.0 - smoothstep(rr * 0.85, plume_r, rd)) * rp.w;
			shoal_k_reef = max(shoal_k_reef, rk);
		}
		shoal_k_reef *= shoal_strength;
	}
	float shoal_k = clamp(max(shoal_k_depth, shoal_k_reef), 0.0, 1.0);
	vec3 murky_shoal = mix(shoal_tint_color * 0.78, shoal_tint_color * 1.12, shoal_noise);
	col = mix(col, murky_shoal, clamp(shoal_k * (1.0 - fresnel * 0.35), 0.0, 0.92));

	// 4. 浪峰次表面散射（逆光碧绿透光）
	float sss_view = pow(clamp(dot(view_dir_w, -s_dir + wn * 0.42), 0.0, 1.0), 2.8);
	float sss_k = (v_crest * 0.95 + smoothstep(0.05, 0.65, 1.0 - abs(ndv)) * 0.25) * sss_view * (0.52 + 0.55 * wind_strength);
	col += sss_color * sss_k * 0.85;

	// 5. 多层真实海岸拍岸碎浪（Surf & Swash）+ 旋转细碎白沫纹理
	float foam_n = fbm3_rot(ROT_A * wp * 0.13 + vec2(u_time * 0.15, -u_time * 0.10));
	float foam_fine = fbm3_rot(ROT_B * wp * 0.58 - wind_dir * u_time * 0.36);
	float foam_grain = vnoise(ROT_C * wp * 1.38 + vec2(u_time * 0.22, -u_time * 0.18));
	float foam_turb = smoothstep(0.24, 0.78, foam_fine * 0.64 + foam_grain * 0.36);
	float surf_foam = 0.0;
	if (geo_enabled > 0.5 && dist_shore < 118.0 && sdf_m < 4.0) {
		float shore_env = (1.0 - smoothstep(10.0, 112.0, dist_shore)) * smoothstep(-3.0, 0.6, -sdf_m);
		float swash = sin(dist_shore * 0.28 - u_time * 2.25 + foam_n * 4.2);
		float breakers = smoothstep(0.30, 0.85, swash) * shore_env * (0.45 + 0.55 * foam_turb);
		float edge_wash = (1.0 - smoothstep(0.0, 15.0, dist_shore)) * (0.52 + 0.48 * foam_turb);
		surf_foam = clamp(max(breakers * 0.94, edge_wash * 0.96), 0.0, 1.0);
	}

	// 6. 大洋波峰白头浪（风涛阈值与增益可调）
	float crest_foam = smoothstep(foam_crest_lo, max(foam_crest_hi, foam_crest_lo + 0.001), v_crest + (foam_n - 0.42) * 0.40) * (0.34 + 0.58 * wind_strength) * (0.36 + 0.64 * foam_turb) * foam_gain;

	// 7. 船体碎沫 V 型开尔文尾浪与艏波
	float wake_foam = 0.0;
	if (ship_speed > 0.35) {
		vec2 rel = wp - ship_pos.xz;
		vec2 fwd = normalize(ship_fwd + vec2(1e-5, 0.0));
		vec2 right = vec2(-fwd.y, fwd.x);
		float along = dot(rel, fwd);
		float across = abs(dot(rel, right));
		float spd_k = clamp(ship_speed / 5.5, 0.0, 1.0);
		float w_noise = smoothstep(0.22, 0.80, fbm3_rot(vec2(along * 0.34 - u_time * 1.4, across * 0.72)) * 0.62 + foam_grain * 0.38);
		if (along > -4.0 && along < 5.6) {
			float bow_r = abs(across - max(0.0, 4.6 - along) * 0.48);
			float bow_m = (1.0 - smoothstep(0.25, 1.35, bow_r)) * smoothstep(-2.5, 3.0, along) * (1.0 - smoothstep(4.2, 5.6, along));
			wake_foam = max(wake_foam, bow_m * (0.55 + 0.55 * w_noise) * 0.92 * spd_k);
		}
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

	// 7b. 暗礁/浅滩周期拍礁白沫圈（紧贴礁石边缘强碎浪 + 外扩细碎浪环）
	float reef_foam = 0.0;
	for (int i = 0; i < 8; i++) {
		if (float(i) >= reef_count) {
			break;
		}
		vec4 rp = reef_pts[i];
		float rd = distance(wp, rp.xy);
		float rr = max(rp.z, 0.5);
		float core_wash = 1.0 - smoothstep(rr * 0.55, rr * 1.25, rd);
		float outer_ring = (1.0 - smoothstep(rr * 1.0, rr * 2.15, rd)) * smoothstep(rr * 0.45, rr * 0.95, rd);
		float pulse = 0.50 + 0.50 * sin(rd * 1.15 - u_time * 2.4 + float(i) * 1.7 + foam_n * 3.0);
		float rf = max(core_wash * (0.68 + 0.32 * foam_turb), outer_ring * pulse * (0.45 + 0.55 * foam_turb)) * rp.w;
		reef_foam = max(reef_foam, rf);
	}
	reef_foam = clamp(reef_foam, 0.0, 1.0);

	float total_foam = clamp(max(surf_foam, max(crest_foam * 0.85, max(wake_foam, reef_foam))), 0.0, 0.96);
	col = mix(col, foam_color, total_foam);

	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(0.045 + 0.085 * (1.0 - micro_fade), 0.78, total_foam);
	SPECULAR = mix(0.68, 0.14, total_foam);
	ALPHA = clamp(mix(0.82, 1.0, smoothstep(0.0, 2.4, eff_depth)), 0.82, 1.0);
}
