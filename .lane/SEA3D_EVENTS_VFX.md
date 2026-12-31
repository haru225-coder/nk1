# NK1 3D 亲航海上事件 · 视觉方案（SEA3D_EVENTS_VFX）

- 作者：Hane（美术 / 场景 / 特效 / 界面表现）
- 基线：`origin/main` = `e288b26a308df269fc3fbd4d1fcb3d9a35ae7bcc`（在 `/workspace/oc/kimi-nk1` 本地已有该 commit，未 fetch；全部用 `git --no-optional-locks … show e288b26a:<path>` 只读导出到 `/tmp/sea3d_vfx/src/` 后阅读）
- 性质：**只做设计**。没有写入、checkout、stash 或提交任何仓库工作树，没有推送，没有改 `districts.json`，没有跑付费 API 或 GPU（概念图用的是平台自带生图）。
- 标注约定：**现状** = 在 e288b26a 代码里实际读到的名字和值；**设计值** = 本文新给的建议值，落地后要按截图微调。
- 素材：`/workspace/hane-nk1/staging/sea3d-events/`（见 §8 与该目录 `manifest.json`）。

---

## 0. 与派单描述不一致的真实情况（先看）

| 项 | 实际情况 |
|---|---|
| Hana 玩法稿 `SEA3D_EVENTS_SPEC.md` | **到本文写完时仍不存在**（`/workspace/oc/major-upgrade-design/` 下没有，全盘 find 也没有）。本文事件 id 一律以代码为准：`scripts/core/Voyage.gd` 的 `enum EventKind { NONE, CALM, CURRENT, STORM, PIRATE, MERCHANT, DISCOVERY, MUTINY, SHOAL, LOST, REQUISITION, YUAN_PATROL, REFUGEE, BLOCKADE, TREASURE }`。Hana 稿出来后，若另起了 3D 事件 id，需要做一张映射表。 |
| 「闹舱」 | 代码里的标题是 **「哗变」**（`Voyage.mutiny_event()` 返回 `"title": "哗变"`，kind = `EventKind.MUTINY`）；「闹舱」只出现在 `SeaChart.gd` 注释里（「低于线就闹舱」）。触发条件：`Fleet.mutiny_ready()` = `at_sea and morale <= MUTINY_LINE and mutiny_cooldown <= 0 and _crew_can_leave()`，`MUTINY_LINE := 18`，`MORALE_MAX := 100`，`MUTINY_COOLDOWN_DAYS := 5`。 |
| 「难民」 | 代码标题 **「难民船」**，`EventKind.REFUGEE`，只在战时（`now >= YUAN_FROM` 且航段处于 besieged/fallen）以 5% 抽取。 |
| 「发现」「宝物」 | 代码标题分别是 **「岸影」**（`DISCOVERY`，`discovery_id`）和 **「寻访」**（`TREASURE`，`treasure_id`）。 |
| 「漂流船」「沉船残骸」「漂浮货箱」 | 旧海图事件表里**没有**这三个独立事件 id。旧事件只有上表 15 个 kind。本文把它们当作 3D 里「发现 / 寻访 / 难民」的可视载体来设计，具体对应哪个 kind 由 Hana 稿 / Hano 定（见 §7）。 |
| 3D 场景文件 | `scenes/OpenSea3D.tscn` 只有一个挂脚本的 `Node3D`，**没有** WorldEnvironment / 灯光节点；天空、环境、太阳都在 `scripts/sea3d/SeaSky3D.gd` 里用代码创建。 |
| 渲染器 | `project.godot`：`config/features=PackedStringArray("4.6", "Forward Plus")`，视口 1280×720。Forward+ 支持体积雾、SSAO、Glow，但 headless 下要关（现状已关）。 |
| 雨 | 3D 海疆里**没有任何雨粒子**。`assets/fx/rain_streak.png` 存在，但只是贴图资产。 |
| 3D 里的事件 | `PLAYABILITY_AUDIT_e288b26a.md` §4.2 写明：3D 海里旧海图每日事件都不会发生，「代码里搜不到 `Voyage.` 的调用」。与本次派单前提一致。 |
| `UI_AGENTS.md` | 在仓库 `docs/UI_AGENTS.md`（e288b26a 版本，149 行），不在 `major-upgrade-design/`。 |

---

## 1. 现状盘点（真实读到的节点、uniform、参数）

### 1.1 天空与环境：`scripts/sea3d/SeaSky3D.gd`

`_build()` 创建：
- `WorldEnvironment`（节点名 `"WorldEnvironment"`），`Environment` 属性：`background_mode = BG_SKY`，`ambient_light_source = AMBIENT_SOURCE_SKY`，`reflected_light_source = REFLECTION_SOURCE_SKY`，`tonemap_mode = TONE_MAPPER_AGX`，`tonemap_white = 1.15`，`fog_enabled = true`，`fog_mode = FOG_MODE_EXPONENTIAL`，`fog_aerial_perspective = 0.72`，`fog_sky_affect = 0.35`。
- 非 headless：`ssao_enabled = true`（`ssao_intensity 1.15`、`ssao_radius 1.4`），`glow_enabled = true`（`glow_intensity 0.28`、`glow_bloom 0.08`、`glow_hdr_threshold 1.15`）。
- headless：`ssao_enabled = false`、`glow_enabled = false`、`volumetric_fog_enabled = false`。
- `DirectionalLight3D` 节点名 `"SunLight"`（非 headless 开阴影，4 splits，`directional_shadow_max_distance = 320.0`）；补光 `"SkyFillLight"`（`light_color Color(0.62, 0.74, 0.84)`，`light_energy 0.24`）。
- `Sky`：`PROCESS_MODE_REALTIME`，`radiance_size = RADIANCE_SIZE_256`，材质用 `assets/shaders/sea3d/sky_modern_2026.gdshader`。

预设 `PRESETS`（`apply_preset(preset_id)`）与连续日夜 `DAY_KEYS`（`apply_time_of_day(hour)`）最终都走 `_apply_dict(p)`，写入：`sun.rotation_degrees / light_color / light_energy`，`env.ambient_light_energy / fog_light_color / fog_density / tonemap_exposure`，体积雾只在非 headless 且 `vol_fog` 为真时开，且 `volumetric_fog_density = 0.008`（写死）、`volumetric_fog_albedo = fog_tint`；天空材质参数 `sky_zenith, sky_horizon, fog_tint, sun_tint, cloud_lit, cloud_shade, cloud_coverage, cloud_speed, sun_glow`。

| 预设 | sun_energy | ambient_energy | cloud_coverage | cloud_speed | sun_glow | fog_density | vol_fog | exposure |
|---|---|---|---|---|---|---|---|---|
| morning 破晓晨光 | 1.65 | 0.45 | 0.50 | 0.008 | 1.45 | 0.00023 | false | 1.0 |
| clear 晴空朗日 | 1.95 | 0.50 | 0.46 | 0.009 | 1.20 | 0.00017 | false | 1.0 |
| dusk 落日熔金 | 1.55 | 0.36 | 0.56 | 0.011 | 1.85 | 0.00022 | false | 1.04 |
| yashan_fog 崖山重雾 | 0.82 | 0.58 | 0.84 | 0.013 | 0.45 | 0.00056 | true | 0.96 |

`OpenSea3D.set_weather_preset(preset_id)` 调 `sky.apply_preset` 后 `ocean.sync_sky(sky)`；按键 1–4 分别对应 morning / clear / dusk / yashan_fog，并关掉 `auto_day_cycle`。`OpenSea3D` 每帧若 `auto_day_cycle` 则按 `day_hour` 走 `apply_time_of_day`。**注意**：任何风暴调色如果直接改 `env`，下一帧可能被日夜循环覆盖，必须做成叠在日夜结果之上的一层（见 §2.4）。

### 1.2 天空 shader：`assets/shaders/sea3d/sky_modern_2026.gdshader`

uniform：`sky_zenith`、`sky_horizon`、`fog_tint`、`sun_tint`、`cloud_lit`、`cloud_shade`、`cloud_coverage`（0–1，默认 0.48）、`cloud_speed`（0–0.08，默认 0.008）、`sun_glow`（0–3，默认 1.2）、`mie_power`（默认 12.0，`SeaSky3D` 不写它）。
云的形状：`density = smoothstep(1.0 - cloud_coverage - 0.16, 1.0 - cloud_coverage + 0.34, n_base*0.76 + n_detail*0.24)`，只在 `up > 0.015` 且 `cloud_coverage > 0.02` 时画；云底高度**没有**参数，投影用 `proj_y = max(up + 0.08, 0.095)`。所以「乌云压低」目前只能靠加大 `cloud_coverage`、压暗 `cloud_shade/cloud_lit` 来近似。

### 1.3 海面：`scripts/sea3d/SeaOcean3D.gd` + `assets/shaders/sea3d/ocean_modern_2026.gdshader`

- 网格节点名 `"OceanSurface"`，材质 `ocean_mat`，径向环 0 → `MAX_RADIUS 8500`。
- shader uniform：`depth_tex`、`screen_tex`、`geo_map`、`wave_a[8]`、`wave_b[8]`、`wind_dir`（默认 (-0.62, 0.78)）、`wind_strength`（0–1，默认 0.58）、`u_time`、`geo_center`、`geo_half_extent`（默认 6400）、`geo_enabled`（默认 0）、`sun_dir`、`sun_color`、`sky_reflect_zenith`、`sky_reflect_horizon`、`shallow_color`、`mid_color`、`deep_color`、`sss_color`（默认 (0.16, 0.58, 0.52)）、`foam_color`（默认 (0.92, 0.94, 0.91)）、`ship_pos`、`ship_fwd`、`ship_speed`。
- `SeaOcean3D.sync_sky(sky_node)` 写 `sun_dir, sun_color, sky_reflect_zenith, sky_reflect_horizon, shallow_color, mid_color, deep_color`；`bind_wave_field` 调 `wave_field.apply_to_material`，写 `wave_a, wave_b, wind_dir, wind_strength`；`sync_ship` 写 `ship_pos, ship_fwd, ship_speed`。
- 白头浪（现状公式）：`crest_foam = smoothstep(0.55, 0.90, v_crest + (foam_n - 0.44) * 0.38) * (0.28 + 0.56 * wind_strength) * (0.38 + 0.62 * foam_turb)`，最后 `total_foam = clamp(max(surf_foam, max(crest_foam * 0.80, wake_foam)), 0.0, 0.96)`。阈值 0.55 / 0.90 是**写死的常量**，没有 uniform。
- 拍岸浪：`geo_enabled > 0.5 && dist_shore < 118.0 && sdf_m < 4.0` 时计算 `surf_foam`。
- 浅水颜色：`abs_s = 1 - exp(-eff_depth * 0.34)`，`abs_d = 1 - exp(-eff_depth * 0.085)`，`water_body = mix(shallow, mid, abs_s)` 再 `mix(…, deep, abs_d)`；`eff_depth` 由屏幕深度与 `geo_map` 的 R 通道（height_m）融合，`geo_enabled > 0.5 && geo_depth < 6.5` 时 `eff_depth = min(eff_depth, geo_depth * 1.35 + 0.15)`。透明度 `ALPHA = mix(0.76, 1.0, smoothstep(0.0, 3.2, eff_depth))`。
- `geo_map` 通道（`SeaGeoHeight.gd` 注释）：R = height_m，G = sdf_m（陆 > 0 / 海 < 0），B = macro_elev_norm，A = land_mask。

### 1.4 波浪场：`scripts/sea3d/SeaWaveField.gd`

- `wind_strength` 在 `configure()` 里被夹到 **[0.08, 1.0]**。
- `amp_scale = lerp(0.32, 1.38, wind_strength)`，`steep_scale = lerp(0.55, 1.12, wind_strength)`；8 段基准波幅 0.72 / 0.44 / 0.28 / 0.17 / 0.105 / 0.068 / 0.042 / 0.025。
- `OpenSea3D._sync_monsoon_from_calendar()`：`strength = clamp(Calendar.get_monsoon_strength() * 0.72, 0.25, 0.92)`，默认 0.56。所以常态 `wind_strength` 在 0.25–0.92 之间。
- 船体浮力、相机防穿水都从同一个 `SeaWaveField` 采样，所以改 `wind_strength` 会同时改变浪高、船的起伏和 shader 里的白沫量，这是好事（三者一致）。

### 1.5 船与水深：`scripts/sea3d/SeaShip3D.gd`

- `current_depth_m`（`SeaGeoHeight.sample_terrain` 返回的 `depth_m = max(0, -height)`）、`current_sdf_m`、`grounded_warning = current_sdf_m > -65.0`。
- `get_buoyancy_state()` 返回 `depth_m`、`sdf_m`、`grounded_warning` 等。
- `OpenSea3D._refresh_hud()` 在 `grounded_warning` 为真时在左上信息行末尾加 `" 【浅滩】"`（文字，Label 渲染）。
- 近岸减速 `shoal_damp = clamp((-sdf_m - 12) / 48, 0.25, 1)`；碰撞安全线 `safe_sdf := -16.0`。
- 艏浪花 `BowSpray3D`（CPUParticles3D，amount 42，lifetime 0.55，`speed > 3.2` 时发射；headless 不建）。
- `TYPE_VISUAL_SCALES` 里有 `"sampan": 0.78`，但 `DEFAULT_MESH` 是 `song_quanzhou.glb`，仓库 `assets/ships/` 下没有单独的舢板模型（只有 champa、dashi_sewn_armed、dashi_sewn_merchant、japan_quasi、japan_quasi_war、song_quanzhou）。

**水深与离岸距离的关系**（按 `SeaGeoHeight.bake_region` 海床公式 `h = -(shelf + slope + deep)`，忽略噪声，Python 实算）：

| 离岸 `-sdf_m`（场景单位） | 0 | 16 | 30 | 50 | 65 | 100 | 140 | 200 | 300 | 500 |
|---|---|---|---|---|---|---|---|---|---|---|
| `depth_m` | 0.00 | 0.21 | 0.68 | 1.69 | 2.59 | 4.66 | 6.07 | 7.06 | 9.99 | 18.82 |

结论：现状「浅滩」警告按 **sdf（离岸距离）** 触发，不按水深；`depth_m` 在离岸 65 处只有约 2.6。另外 `rolling_geo` 为 `ROLLING_HALF_EXT 4800`、`ROLLING_RES 192`，每格约 **50.3 场景单位**，所以 geo 图里**不可能**有独立的小块暗礁或沙洲；离岸礁石需要单独摆放（§3.3）。

### 1.6 相机：`scripts/sea3d/SeaCamera3D.gd`

`cam` 节点名 `"SeaCam3D"`，`fov 52`，`near 0.45`，`far 16000`；`MIN_DIST 14`、`MAX_DIST 260`；`trigger_shake(amp = 0.35, dur = 0.16)`，headless 直接返回。

### 1.7 HUD：`scripts/sea3d/OpenSea3D.gd`

- `CanvasLayer` 名 `"OpenSeaHUD"`，`layer = 5`；`PortBeaconsOverlay`（Control，画港口与船只的屏幕标签）；`OpenSeaMapOverlay`（M 键舆图）。
- 面板样式 `_make_panel_sb(bg, border, bw)`：圆角 4，内容边距 12/14/8/8。
- 左上信息板：底 `Color(0.07, 0.10, 0.12, 0.68)`，边 `Color(0.79, 0.69, 0.45, 0.54)`，位置 (18, 16)。
- 顶部居中短注条 `_notice_bar`：锚点 0.5，左右 -220 / 220，`offset_top 104`，底 `Color(0.11, 0.09, 0.07, 0.86)`，边 `Color(0.86, 0.74, 0.44, 0.82)`；`_show_notice(msg, dur = 4.2)`。
- 中下提示条 `DockPrompt`：锚在底部中央，左右 -215 / 215，`offset_top -98`、`offset_bottom -48`，底 `Color(0.11, 0.09, 0.07, 0.88)`，边 `Color(0.88, 0.74, 0.44, 0.85)`，边宽 2。
- 商船卡 `MerchantCard`：中央，-238/238/42/196，底 `Color(0.09, 0.10, 0.08, 0.94)`，边 `Color(0.84, 0.72, 0.44, 0.90)`。
- 遇敌卡 `EncounterCard`：中央，-215/215/56/174，底 `Color(0.11, 0.08, 0.06, 0.92)`，边 `Color(0.86, 0.42, 0.28, 0.90)`，标题色 `Color(0.98, 0.78, 0.52)`。
- 罗盘 `CompassBox`：右上，`offset_left -204`、`offset_right -14`、`offset_top 14`；`CompassWidget` 调 `set_orders_visible(false)`，下方 `_compass_nav_lbl`。
- 字体 `res://assets/fonts/LXGWWenKai-Medium.ttf`。
- 屏幕标签 `_draw_port_beacons()`：船只标签只画 `d_m <= 1200` 的 contact，挂点 `pos3 + (0, 8.8, 0)`，字号 13，敌 `Color(0.96, 0.46, 0.36)`、非敌 `Color(0.68, 0.90, 0.78)`，描边 `Color(0.03, 0.04, 0.05, 0.90)`；非优先标签最多 7 个。
- 按键：W/S 帆档、A/D 操舵、G 定针、Tab 倍率、T 日夜、M 舆图、E 入港、F 海讯、1–4 天气；遇敌卡上 Enter/Space 接战、Esc 避让。
- 遇敌触发：`traffic.get_nearest_hostile(sxz, 148.0)`；商船 `get_nearest_merchant(sxz, 175.0)`。

### 1.8 罗盘：`scripts/ui/CompassWidget.gd`

`WIDGET_SIZE (180, 232)`，隐藏三策后高 196；`DIAL_CENTER (90, 88)`，`DIAL_RADIUS 74`，`WIND_ARC_RADIUS 80`。颜色常量：`COL_INK (0.155, 0.133, 0.106)`、`COL_SILK (0.914, 0.855, 0.725, 0.95)`、`COL_CINNABAR (0.643, 0.196, 0.161)`、`COL_AZURITE (0.184, 0.380, 0.498)`、`COL_BRONZE (0.32, 0.27, 0.20)`、`COL_WIND_FAIR (0.18, 0.45, 0.40)`、`COL_WIND_BEAM (0.66, 0.49, 0.20)`、`COL_WIND_FOUL (0.62, 0.22, 0.18)`、`COL_WIND_CALM (0.45, 0.41, 0.35)`。注释写明「严禁高饱和红绿灯色」。headless 默认关微颤（`set_force_wobble`）。**没有任何水深接口。**

### 1.9 舆图：`scripts/sea3d/OpenSeaMapOverlay.gd`

`set_contacts(p_contacts)` 接收 contact 数组；绘制时敌方画朱点 `Color(0.86, 0.22, 0.16, 0.92)` 半径 4，商舶画素菱 `Color(0.86, 0.94, 0.88, 0.88)`；图例框在右上 182×88。

### 1.10 海况词表：`data/combat_sea_state.json`

- 风级 0–8：静 jing、一级・动叶、二级・鸣条、三级・摇枝、四级・堕叶、五级・折小枝、六级・折大枝、七级・折木飞沙 zhemu、八级・拔树 bashu；`wind_strength = 级 × 20`。
- 浪档 `sea`：0 平、1 微浪、2 中浪、3 大浪、4 狂涛。对应：4 级 → 2 中浪，5–6 级 → 3 大浪，7–8 级 → 4 狂涛。
- 天气：clear 晴（visibility_bu 600）、overcast 阴（450）、rain 雨（250）、fog 雾（80）、night 夜（120）。
- 水域 shoal_risk：coast 0.04、rumb 0.0、offshore 0.0、harbor 0.08；潮候 shoal_mul：涨 0.7、满 0.5、落 1.3、干 1.8。

### 1.11 旧海图事件（`Voyage.gd` / `SeaChart.gd`）

| kind | 标题 | 现状后果（摘要） |
|---|---|---|
| STORM | 风涛 | `severity = randf_range(0.3, 1.0)`；每船船体损伤 `12.0 * severity * 减伤`；易碎货损失；士气 `-int(8 * severity)` |
| SHOAL | 浅滩 | 每船 `SHOAL_HULL := 5.0`；士气 -3；`progress_mult = SHOAL_PROGRESS := 0.35` |
| MUTINY | 哗变 | 不进随机表，士气低于线时替换当日事件；结算在 `Fleet.resolve_mutiny` |
| REFUGEE | 难民船 | 收留：水粮各 -20%、名声 +4、士气 +3；分水米：水粮各 -10%、名声 +1；不停：士气 -3 |
| DISCOVERY | 岸影 | 费 1 日近岸细看，记入册子 |
| TREASURE | 寻访 | 按酒馆线索绕到近岸 |
| CALM / CURRENT / LOST / PIRATE / MERCHANT / REQUISITION / YUAN_PATROL / BLOCKADE | 无风带 / 顺流 / 迷航 / … | 本文只在需要时引用 |

---

## 2. 风涛（EventKind.STORM「风涛」）

参考图：`concepts/concept_storm.jpg`（乌云压低、斜雨幕、白浪成片、远处雨雾吞掉地平线）。

### 2.1 分档（设计值，对齐 combat_sea_state 词表与旧 severity）

| 档 | 建议对应 | 旧 `severity` 参考 | 浪档 sea |
|---|---|---|---|
| S0 常态 | 当前日夜 / 预设 | — | 0–2 |
| S1 起风 | 风级 4–5（堕叶 / 折小枝） | 0.30–0.50 | 2–3 |
| S2 风涛 | 风级 6（折大枝） | 0.50–0.80（`STORM_HEAVY_AT := 0.8` 以下） | 3 大浪 |
| S3 狂涛 | 风级 7–8（折木飞沙 / 拔树） | ≥ 0.80 | 4 狂涛 |

### 2.2 可直接调的现有参数（设计值）

颜色写成 Godot `Color(r, g, b)` 浮点，括号后附 hex。这些值是**叠加目标**：在当前日夜 / 预设结果与下表之间按风暴权重 w∈[0,1] 插值，而不是替换预设。

| 参数（现状名） | S0 常态（clear 现状） | S1 起风 | S2 风涛 | S3 狂涛 |
|---|---|---|---|---|
| `SeaWaveField.configure(wind_dir, wind_strength)` 的 wind_strength | 0.25–0.92（随季风） | max(当前, 0.72) | max(当前, 0.86) | 1.00（上限） |
| ↳ 对应 8 波幅之和（实算） | 1.08–2.40 | 2.00 | 2.28 | 2.55 |
| 天空 `cloud_coverage` | 0.46 | 0.70 | 0.86 | 0.97 |
| 天空 `cloud_speed` | 0.009 | 0.018 | 0.030 | 0.045 |
| 天空 `cloud_lit` | (0.96, 0.95, 0.91) | (0.62, 0.63, 0.62) #9EA19E | (0.46, 0.47, 0.47) #757878 | (0.34, 0.35, 0.36) #57595C |
| 天空 `cloud_shade` | (0.43, 0.51, 0.58) | (0.30, 0.32, 0.34) #4D5257 | (0.20, 0.21, 0.23) #33363B | (0.13, 0.14, 0.16) #212429 |
| 天空 `sky_zenith` | (0.11, 0.28, 0.46) | (0.20, 0.24, 0.28) #333D47 | (0.15, 0.17, 0.20) #262B33 | (0.10, 0.11, 0.13) #1A1C21 |
| 天空 `sky_horizon` | (0.68, 0.79, 0.81) | (0.50, 0.53, 0.54) #80878A | (0.38, 0.40, 0.41) #616669 | (0.28, 0.29, 0.30) #474A4D |
| 天空 `sun_glow` | 1.20 | 0.70 | 0.35 | 0.15 |
| `sun.light_energy`（SunLight） | 1.95 | 1.30 | 0.85 | 0.55 |
| `sun.light_color` | (1.0, 0.94, 0.82) | (0.86, 0.87, 0.86) | (0.78, 0.80, 0.82) | (0.70, 0.73, 0.76) |
| `env.ambient_light_energy` | 0.50 | 0.52 | 0.50 | 0.46 |
| `env.fog_light_color` | (0.65, 0.75, 0.78) | (0.52, 0.56, 0.58) #858F94 | (0.42, 0.45, 0.47) #6B7378 | (0.33, 0.35, 0.37) #54595E |
| `env.fog_density` | 0.00017 | 0.00045 | 0.00090 | 0.00160 |
| `env.tonemap_exposure` | 1.0 | 0.96 | 0.92 | 0.88 |
| `env.volumetric_fog_enabled` | false | false | true（非 headless） | true（非 headless） |
| `env.volumetric_fog_density`（现状开时写死 0.008） | — | — | 0.010 | 0.016 |
| 海面 `sky_reflect_zenith` / `sky_reflect_horizon` | 同天空 | 同本列天空 | 同本列天空 | 同本列天空 |
| 海面 `shallow_color` | (0.20, 0.54, 0.49) | (0.18, 0.42, 0.40) | (0.15, 0.32, 0.32) | (0.12, 0.25, 0.26) |
| 海面 `mid_color` | (0.09, 0.29, 0.38) | (0.08, 0.23, 0.30) | (0.06, 0.17, 0.23) | (0.05, 0.13, 0.18) |
| 海面 `deep_color` | (0.032, 0.11, 0.19) | (0.03, 0.09, 0.15) | (0.025, 0.07, 0.12) | (0.02, 0.055, 0.095) |
| 海面 `foam_color` | (0.92, 0.94, 0.91) | (0.88, 0.90, 0.87) | (0.84, 0.86, 0.83) | (0.80, 0.82, 0.79) |
| 海面 `sun_color` | (1.0, 0.92, 0.76) | (0.80, 0.80, 0.76) | (0.66, 0.67, 0.66) | (0.55, 0.56, 0.56) |

说明：
- 暗部：美术规范的暗部下限约 #2A2418 是针对底图的。3D 海面夜里本来就更暗（DAY_KEYS 子夜 deep 为 (0.015, 0.045, 0.095)），S3 的 `deep_color` 约 #050E18，也低于这个下限。为保持可读，S3 不再往下压，靠白沫和浪形读浪。若 Hano 要求 3D 也严格遵守，可把 S3 `deep_color` 提到 (0.05, 0.08, 0.10)。S3 `cloud_shade` #212429 接近下限。
- 能见度估算：指数雾透过率 exp(-density × 距离)。按透过率 5% 折算，S1 ≈ 6,660、S2 ≈ 3,330、S3 ≈ 1,870 场景单位；乘 `GEO_SCALE 20` 再除 `LI_METERS 576`，约合 231 / 116 / 65 里。这只是相对参考，最终以截图为准。
- 夜间遇风涛：以当前夜间值为 S0 再向风暴值插值，但 `fog_density` 取两者较大值，`sun.light_energy` 不低于夜间值的 0.8 倍，避免全黑。

### 2.3 需要新加的东西

| 新项 | 节点 / 位置 | 建议参数（设计值） | 原因 |
|---|---|---|---|
| 风暴权重层 | 新脚本 `scripts/sea3d/SeaStormLook3D.gd`（建议名），由 `OpenSea3D` 持有 | `set_storm(level:int, weight:float)`；每帧在 `sky.apply_time_of_day` / `apply_preset` 之后再叠一次 | 防止日夜循环覆盖风暴调色；不改 `SeaSky3D.PRESETS` |
| 雨幕 | `GPUParticles3D`（Forward+ 可用）名 `"StormRain3D"`，挂在 `SeaCamera3D/SeaCam3D` 下，`local_coords = true` | 发射盒 60×30×60 场景单位，位于相机上方 18；`direction` 随 `wind_dir` 倾斜 12° / 20° / 28°（S1/S2/S3）；初速 22 / 28 / 34；lifetime 1.2；amount S1 600、S2 1400、S3 2400；贴图 `assets/fx/rain_streak.png`，billboard Y，长宽比约 1:8；颜色 `Color(0.74, 0.78, 0.80, 0.30 / 0.38 / 0.46)` | 现状没有雨 |
| 雨丝屏幕层（低配替代） | `CanvasLayer`（layer 4，在 HUD 之下）+ `ColorRect` 全屏 shader | 新增 `assets/shaders/sea3d/rain_screen_2026.gdshader`：`rain_amount` 0.25 / 0.5 / 0.8，`rain_slant` 同上倾角，`rain_color` 同上 | 粒子贵时用 |
| 浪尖飞沫 | `CPUParticles3D` `"StormSpray3D"`，挂船 `HullYaw` 附近 | amount 24 / 60 / 110；lifetime 0.8；顺风方向；复用 `BowSpray3D` 的球形网格和材质思路（`albedo_color Color(0.94, 0.96, 0.96, 0.38)`） | 狂涛舷边溅水 |
| 白沫阈值 | 海面 shader 新 uniform `foam_crest_lo`（默认 0.55）、`foam_crest_hi`（默认 0.90）、`foam_gain`（默认 1.0） | S1：0.50 / 0.86 / 1.10；S2：0.44 / 0.80 / 1.25；S3：0.38 / 0.74 / 1.40 | 现状阈值写死 |
| 云底压低 | 天空 shader 新 uniform `cloud_base`（默认 0.08，即现状 `up + 0.08`） | S1 0.07、S2 0.05、S3 0.035；`SeaSky3D._apply_dict` 需要把它一起写入 | 现状没有云底参数 |
| 镜头晃动 | 复用 `SeaCamera3D.trigger_shake` | S2 每 6–9 s 一次 amp 0.12 dur 0.5；S3 每 3–5 s 一次 amp 0.22 dur 0.6；「减少晃动」开启时不做 | 已有接口，headless 自动跳过 |
| 闪电（可选，仅 S3） | `SunLight.light_energy` 瞬时 +0.8，0.12 s 回落 | 间隔 ≥ 9 s；「减少闪烁」开启时关闭 | 避免频闪 |

### 2.4 过渡时长（设计值）

| 过渡 | 时长 | 曲线 | 顺序 |
|---|---|---|---|
| S0 → S1 起风 | 6.0 s | smoothstep | 先云量与风速（0–4 s），再雾与光（2–6 s） |
| S1 → S2 风涛 | 5.0 s | smoothstep | 雨在 1.5 s 后开始，雨量 3 s 内升满 |
| S2 → S3 狂涛 | 4.0 s | smoothstep | 体积雾最后 2 s 打开 |
| 突发事件直接进 S2 | 3.0 s | ease-out | 同时顶部短注条提示 |
| 退出 S3 → S0 | 10.0 s | smoothstep | 雨先停（前 4 s），云与雾后散 |
| 退出 S2/S1 → S0 | 8.0 s | smoothstep | 同上 |
| 倍率 4x / 12x | 过渡时长不随倍率缩短 | — | 避免高倍率下闪变 |

实现建议：风暴层自己保存「当前权重」并逐帧逼近目标，`OpenSea3D._process` 在日夜更新之后调用它。

### 2.5 HUD 配合

- 左上信息板下缘加一枚浪级图标 `icon_sea_0…4` + 风矢 `icon_wind_arrow`（沿用 `HANE_WAVE2_SPEC.md` §5.2 的画法与配色），不写字；风级可用 8 格刻度 `wind_scale_cells` 点亮。
- 进入 S2 时用 `_notice_bar` 出一条短注（文字由 Label 渲染，允许）。

### 2.6 性能预算与低配降级（设计值，需实测）

| 项 | 高配 | 中配 | 低配 |
|---|---|---|---|
| 雨 | GPUParticles3D 2400 | GPUParticles3D 1000 | 屏幕雨丝 shader，不开粒子 |
| 体积雾 | S2/S3 开 | 仅 S3 开 | 关，改 `fog_density` ×1.25 |
| 飞沫 | 110 | 60 | 24 |
| 海面泡沫噪声 | 现状 4 层微法线 | 现状 | 不变（不新增采样） |
| 闪电 | 可开 | 可开 | 关 |
| 目标新增帧耗时（1280×720） | ≤ 1.5 ms | ≤ 1.0 ms | ≤ 0.5 ms |

新增海面 uniform 只改阈值与乘子，不增加纹理采样；天空 `cloud_base` 不增加 fbm 次数。

---

## 3. 浅滩和暗礁（EventKind.SHOAL「浅滩」）

参考图：`concepts/concept_shoal_reef.jpg`（近岸浅水由沙黄绿过渡到石青再过渡到深靛，礁石露头周围一圈白浪）。

### 3.1 水色变浅的范围与渐变（设计值）

现状海面已经按 `eff_depth` 从 `shallow_color` 过渡到 `mid_color`、`deep_color`，但 `shallow_color` 是偏青绿的「翡翠石绿」，在暮色和远处不够显眼。建议**新增**三个 uniform，而不是改现有颜色：

| 新 uniform | 默认（= 不改变现状） | 建议设计值 | 含义 |
|---|---|---|---|
| `shoal_tint_color` | 等于 `shallow_color` | (0.62, 0.58, 0.36) #9E945C，偏沙黄绿 | 极浅水的沙底色 |
| `shoal_depth_full` | 0.0 | 1.2 | 水深 ≤ 此值时完全显示沙底色 |
| `shoal_depth_fade` | 0.0 | 5.0 | 水深 ≥ 此值时完全回到现状水色 |
| `shoal_strength` | 0.0 | 0.75（白天）/ 0.55（黄昏）/ 0.40（夜） | 混合强度 |

混合写法（设计）：`shoal_k = (1 - smoothstep(shoal_depth_full, shoal_depth_fade, eff_depth)) * shoal_strength`，在现有 `water_body` 之后 `col = mix(col, shoal_tint_color, shoal_k * (1 - fresnel * 0.5))`，掠射角保留反射，免得远处一片黄。

按 §1.5 的表换算：`depth_m ≤ 1.2` 约在离岸 ≤ 45；`depth_m = 5.0` 约在离岸 105–110。所以沙色带大致出现在离岸 110 以内，和现状 `grounded_warning`（sdf > -65）相比提前约 45 场景单位可见，给玩家留出转向余地。

数据来源：不需要新 mask。`eff_depth` 已经融合了 `geo_map` R 通道的水深；但 geo 图每格约 50 单位，沙色带边缘会比较软，这正好适合渐变。

### 3.2 暗礁露头与浪花（设计值）

- 暗礁不能靠 geo 图表现（分辨率不够），需要**摆放礁石网格**：建议新脚本 `scripts/sea3d/SeaReefField3D.gd`，在事件生成时按种子放置 1–4 块 `MeshInstance3D`（低模礁石，材质用 `coast_terrain_2026.gdshader` 的 `wet_rock_color (0.24, 0.22, 0.19)` 同色系）。
- 礁石周围浪花：海面 shader 新 uniform `reef_pts[8]`（vec4：xz = 位置，z = 半径，w = 强度）与 `reef_count`；片段里 `reef_foam = Σ (1 - smoothstep(r*0.8, r*1.6, dist)) * (0.55 + 0.45 * sin(dist * 0.9 - u_time * 2.0 + 相位)) * w`，并入 `total_foam`。
- 水下暗礁（不露头）：不放网格，只在 `reef_pts` 里给 `w = 0.45`，表现为周期性翻白，周期约 3.5 s。
- 潮汐：可按 combat_sea_state 的潮候 shoal_mul（干潮 1.8、落潮 1.3）调整露头高度 ±0.4 场景单位；是否接潮汐由玩法稿决定。

### 3.3 水深提示（CompassWidget / HUD）

原则：**图里不能有字**；但用字体（LXGWWenKai）由 Label 或 `draw_string` 渲染的数字属于游戏 UI 文字，允许。图标本身只用刻度、铅锤、色带和闪烁表达。

方案（设计）：新增独立控件 `scripts/ui/DepthSoundingWidget.gd`（建议名），挂在 `CompassBox` 里、罗盘下方，不改 `CompassWidget.gd` 内部绘制。
- 尺寸 40×200 的色带 `depth_strip.png` 缩放到 20×120 显示；色带自上而下：深水 `indigo #1f3a4d` → `stone_blue #3b6e7a` → 浅 `#7f9a6a` → 极浅沙 `#b8a66e`，底部搁浅区加朱砂斜纹。
- 左侧 6 道刻度（对应 knot 记号），不标数字。
- 铅锤 `icon_plumb_lead.png` 放在色带左侧，指针 `depth_pointer.png` 指向当前水深位置。
- 映射（设计值）：位置 t = clamp(depth_m / 8.0, 0, 1)，顶端 t = 1（≥ 8），底端 t = 0。
- 档位：

| 档 | 条件（设计值） | 表现 |
|---|---|---|
| 深水 | depth_m ≥ 6.0 | 指针在靛蓝段，静止 |
| 渐浅 | 3.0 ≤ depth_m < 6.0 | 指针进入石青段 |
| 浅 | 1.8 ≤ depth_m < 3.0 | 指针进入浅绿段；色带外框变 gold |
| 危险 | depth_m < 1.8 或 `grounded_warning` | 指针进入沙色 / 朱纹段；外框以 1.2 Hz 在 gold 与 cinnabar 之间呼吸；「减少闪烁」时改为常亮 cinnabar 外框 |
| 搁浅 | sdf_m > -16（碰撞安全线） | 铅锤图标下沉到底并轻晃一次 |

- 可选数字：在铅锤旁用 Label 显示 `depth_m` 一位小数（字体渲染，允许），默认关闭，设置里可开。
- 声音提示不在本文范围。

---

## 4. 漂流船、难民舢板、沉船残骸、漂浮货箱

参考图：`concepts/concept_drift.jpg`。

### 4.1 对象与建议的事件对应（待定）

| 可视对象 | 可能对应的旧 kind | 说明 |
|---|---|---|
| 漂流船（无人、斜桅、破帆） | DISCOVERY「岸影」或新事件 | 旧表无此 id |
| 难民舢板 | REFUGEE「难民船」 | 原文「一条超载的渔船」 |
| 沉船残骸 | DISCOVERY 或 TREASURE | 旧表无此 id |
| 漂浮货箱 | TREASURE「寻访」 | 旧表无此 id |

### 4.2 远处标识（设计值）

| 对象 | 3D 本体 | 远景标识（屏幕空间，画在 `PortBeaconsOverlay`） | 舆图标记（`OpenSeaMapOverlay`） |
|---|---|---|---|
| 漂流船 | `SeaShip3D` 复用 `song_quanzhou.glb`，帆缩到 0.62（同 `sail_gear == 0` 的收拢比例），船体倾斜 8° | `marker_drift_ship.png` | `map_marker_drift.png` |
| 难民舢板 | 需要新模型或用 `song_quanzhou.glb` 缩到 0.5 以下代替（见 §7）；船上挥动的布用 0.6×0.4 的小 quad，摆动 1.5 Hz | `marker_refugee_sampan.png` | `map_marker_refugee.png` |
| 沉船残骸 | 新做 2–3 块断板 + 斜插断桅的简单网格 | `marker_wreck.png`，上空 `marker_seabirds.png` 盘旋 | `map_marker_wreck.png` |
| 漂浮货箱 | 木箱网格 + 绳索十字捆扎 | `marker_cargo_crate.png`；近黄昏加 `marker_glint.png` 微光（湿木反光，alpha 0.35–0.7 呼吸，周期 2.4 s） | `map_marker_crate.png` |

距离与能见度规则（设计值，距离为场景单位）：

| 距离 | 晴 / 常态 | 风涛 S2 以上或雾 |
|---|---|---|
| > 1200 | 不显示（与现状船只标签 1200 上限一致） | 不显示 |
| 700–1200 | 只显示 3D 剪影；难民舢板的挥布可见；残骸上空海鸟可见（海鸟在雾中仍可见到约 900） | 只显示海鸟 / 挥布 |
| 300–700 | 显示远景标识图标，alpha 从 0.45 升到 0.9，尺寸 24 → 32 px | 400 以内才显示 |
| 交互半径内 | 标识缩小到 24 px 并上移，让位给交互提示 | 同左 |

- 标识颜色：难民、漂流用 `paper`/`silk`；货箱微光用 `gold_light`；不使用高饱和色。
- 标识不写距离数字；若要显示距离，用 Label 渲染（允许），默认不显示，避免和港口标签抢位置。沿用 `_draw_port_beacons` 的避让逻辑（重叠下移 20 px）。

### 4.3 靠近后的交互提示（设计值）

| 项 | 设计 |
|---|---|
| 交互半径 | 难民舢板 120、漂流船 110、残骸 90、货箱 70（场景单位）。参照现状：敌船遇敌 148、商船 175、靠港 `DOCK_RADIUS 220` |
| 水面高亮 | 目标周围水面椭圆环：可交互 `highlight_ring_interact.png`（`gold_light`），仅发现未进入 `highlight_ring_seen.png`（`silk` 虚线）。用 `Decal` 或贴在水面上方 0.15 的 quad，随波上下浮动取 `SeaWaveField.sample_surface_y` |
| 描边 | 目标网格外扩描边 1.5 px，颜色 `gold_light #ecd08a`；Forward+ 可用 next_pass 描边材质。低配可只用水面环 |
| 提示框 | 复用 `DockPrompt` 的位置（底部中央，offset_top -98、offset_bottom -48），外观用 `prompt_frame_9slice.png`（九宫格边距 14 px）；与 `DockPrompt` 同时满足时，靠港优先 |
| 按键提示 | `keycap_blank.png` 放在提示框左侧，键名用 Label 渲染在键帽上（字体文字，允许） |
| 按键选择 | E 已用于入港、F 已用于海讯。建议漂流物交互用 **R**（现状未占用），或在 E 空闲时复用 E。待 Hano 定（§7） |
| 出现动效 | 进入半径时提示框 0.18 s 淡入并上移 6 px；离开时 0.12 s 淡出 |
| 事件卡 | 需要选择时（难民：收留 / 分水米 / 不停）沿用 `MerchantCard` 的样式与位置，按钮横排 |

---

## 5. 闹舱和人心（EventKind.MUTINY「哗变」，俗称闹舱）

### 5.1 人心值（士气）显示（设计值）

- 数据：`Fleet.morale`，上限 `MORALE_MAX := 100`；闹舱线 `MUTINY_LINE := 18`。
- 位置：左上信息板下方，新增小组件 `scripts/ui/CrewMoraleWidget.gd`（建议名），宽 180、高 36。
- 图标 32×32 四态：

| 状态 | 条件（设计值） | 图标 | 状态条颜色 |
|---|---|---|---|
| 安定 | morale ≥ 60 | `icon_morale_steady.png`（三人并立） | `gold #c9a14a` |
| 不安 | 40 ≤ morale < 60 | `icon_morale_uneasy.png`（一人转暗） | `silk #cdb88f` |
| 浮动 | 19 ≤ morale < 40 | `icon_morale_unrest.png`（举臂、横桨，上缘朱弧） | `#b8843a`（介于 gold 与 cinnabar，设计值） |
| 闹舱 | morale ≤ 18 且满足 `mutiny_ready()` 其他条件 | `icon_morale_mutiny.png`（朱砂外圈） | `cinnabar #b0302a`，外加 `gold_light` 1 px 内边 |

- 状态条：宽 132、高 8，底 `ink_black` 80%，边 1 px `gold` 54%；填充宽度 = morale / 100。在 18% 处画一道 1 px `cinnabar` 刻线（闹舱线），不写数字。可选在条右侧用 Label 显示数值（字体文字，允许），默认关闭。
- 不只靠颜色：四态图标的人形姿态不同（并立 / 一人暗 / 举臂横桨 / 朱圈），色弱玩家也能分辨。

### 5.2 闹舱预警（设计值）

| 阶段 | 条件 | 表现 |
|---|---|---|
| 预警 | 19 ≤ morale < 30 | `icon_mutiny_warning.png`（48×48 菱形牌，桅与松帆、横桨）出现在人心组件右侧，alpha 0.75，不闪 |
| 临界 | morale ≤ 18 但冷却未尽或无人可走 | 菱形牌常亮，外框 `cinnabar` |
| 爆发 | `Fleet.mutiny_ready()` 为真并触发事件 | 菱形牌 0.9 Hz 呼吸（alpha 0.6 ↔ 1.0），持续到玩家处理；同时镜头不晃，避免晕动。「减少闪烁」时改为常亮 + 外圈加粗到 3 px |

- 预警牌对比度：`cinnabar` 在 `ink_black` 上只有 3.09:1，所以菱形牌必须保留 `gold` 内线和 `ink_black` 底，靠形状和金色内线识别，不能只靠红色。

### 5.3 事件提示框（设计值）

- 闹舱发生时弹出事件卡，沿用 `EncounterCard` 的位置（中央 -215/215/56/174）与底色 `Color(0.11, 0.08, 0.06, 0.92)`，边框改为 `cinnabar` 色系 `Color(0.69, 0.19, 0.16, 0.90)`（#b0302a），标题色沿用 `Color(0.98, 0.78, 0.52)`。
- 选项按 `Fleet` 现有三条路：散钱（`MUTINY_BRIBE_*`）、放人（`MUTINY_DISMISS_*`）、镇压（`MUTINY_SUPPRESS_*`）。按钮样式沿用现有 Button。
- 卡面左侧放 `icon_morale_mutiny.png` 48×48。
- 航行不中断：卡弹出时船保持可操舵还是暂停，由玩法稿决定；视觉上若暂停，海面与雨继续动，HUD 不灰化。

### 5.4 与海战 HUD 一致

- 海战船体破损烟火三档见 `HANE_WAVE2_SPEC.md` §5.1；闹舱不复用火烟，避免和「船着火」混淆。
- 风矢、浪级图标沿用 §5.2 规格：32×32（@2x 64×64），外描边 2 px `ink_black`。

---

## 6. 统一规范

### 6.1 色板

| 用途 | 颜色 | 来源 |
|---|---|---|
| 面板底 | `ink_black #0d0b09` / `ink #1a1612`，透明度沿用现状面板 0.86–0.94 | UI_AGENTS token；现状 3D HUD 面板是近似色 |
| 描边 / 普通强调 | `gold #c9a14a` | token |
| 可交互高亮 / 焦点 | `gold_light #ecd08a` | token |
| 危险 / 闹舱 | `cinnabar #b0302a`，深色 `cinnabar_dark #8e2420` | token |
| 水深深水段 | `indigo #1f3a4d`、`stone_blue #3b6e7a` | token |
| 水深浅水段 | `#7f9a6a`、`#b8a66e` | 设计值（取自美术规范受光水面 #B8A66E） |
| 文字 | `paper #e9dcc0`、`silk #cdb88f` | token |
| 不可用 | `disabled #9a9080` | token |

UI_AGENTS 规定「脚本常量不得保存色值」，新 HUD 控件应走 theme / StyleBox 或 `UiTheme`，不要在脚本里写新的浮点色。透明度只用约定档（1.00 / 0.97 / 0.96 / 0.90 / 0.88）；现状 3D HUD 的 0.86、0.68 等是既有值，新控件不要再新增档位。

### 6.2 宋时代考据禁忌

- 船：福船、沙船、渔船、小艍；硬帆（篾篷），不要三角软帆、不要近代蒸汽船。
- 灯：船上夜航用敞口陶油盏或灯笼，不要玻璃马灯。
- 旗帜：素色或单色旗、号带，旗面不写字。
- 货箱：木箱、竹篓、绳捆；不要金属集装箱、铁箍木桶（铁箍可疑时用藤箍）。
- 难民：宋式衣冠，不要辫发、斗笠形制避免明清样式。
- 测深：铅锤（绳上涂脂取海底泥沙）符合宋代航海做法；不要近代机械测深仪。
- 任何图、图标、贴图里不出现汉字、数字、字母、水印、签名。

### 6.3 图标尺寸与导出

| 类 | 尺寸 @1x | @2x | 格式 |
|---|---|---|---|
| 人心、远景标识、浪级、风矢 | 32×32 | 64×64 | SVG 源 + 透明 PNG |
| 闹舱预警牌 | 48×48 | 96×96 | 同上 |
| 舆图标记 | 16×16 | 32×32 | 同上 |
| 水深色带 | 40×200（显示 20×120） | 80×400 | 透明 PNG |
| 提示框 | 96×64 九宫格，边距 14 | 192×128 | 透明 PNG |
| 键帽 | 28×28 九宫格，边距 8 | 56×56 | 透明 PNG |
| 水面高亮环 | 96×40 | 192×80 | 透明 PNG |

命名沿用 `assets/ui/nk1/icons/icon_*` 与 `@2x` 的方式。本次草稿是 PIL 画的 PNG，只作参考，不是最终资产。

### 6.4 可读性对比度（WCAG 相对亮度比，实算）

| 前景 | 在 ink_black 上 | 在 ink 上 |
|---|---|---|
| paper | 14.47 | 13.25 |
| gold_light | 13.06 | 11.95 |
| silk | 10.15 | 9.29 |
| gold | 8.12 | 7.44 |
| 浅水沙 #b8a66e | 8.16 | 7.47 |
| disabled | 6.24 | 5.72 |
| stone_blue | 3.46 | 3.17 |
| cinnabar | 3.09 | 2.83 |

规则：
- 图标线条一律带 `ink_black` 外描边（2 px @1x），这样放在亮海面或白浪上也看得清。
- `cinnabar` 与 `stone_blue` 不能单独承担状态含义，必须配合形状（朱圈、斜纹、姿态）。
- 水深色带相邻段之间亮度差不大（绿与沙 1.29:1），所以位置由铅锤指针和刻度决定，颜色只作辅助。
- 风暴中 HUD 背后变暗，文字仍用 `paper`，必要时给 Label 加 3 px 描边（现状提示文字已有 outline_size 3）。

### 6.5 QA / headless 稳定开关（参照 LivingBackdrop）

现状参照：
- `LivingBackdrop.attach` 在 `Kit.is_headless()` 时什么都不做、返回 null。
- `SeaSky3D` 用 `DisplayServer.get_name() == "headless"` 关阴影、SSAO、Glow、体积雾。
- `SeaShip3D._build_bow_spray`、`CombatStage3D` 火烟、`SeaCamera3D.trigger_shake` 在 headless 下不建 / 不执行。
- `CompassWidget` headless 默认关微颤。

设计要求：
1. 雨粒子、飞沫、闪电、镜头晃动、标识呼吸、预警闪烁在 headless 下一律不创建或不播放。
2. 风暴调色（天空、雾、海面颜色、浪强）在 headless 下**照常计算**，这样探针可以读参数断言；只是不启用体积雾。
3. 新增一个稳定开关 `sea3d_event_fx_static`（建议名，放 `CombatSwitches` 或新配置），打开后：过渡时长为 0、所有呼吸 / 闪烁停在固定相位、雨粒子固定种子、云时间可用 `ocean.set_ocean_time` 固定。
4. 探针建议读取：`sky.env.fog_density`、`ocean.ocean_mat.get_shader_parameter("wind_strength")`、`ship.get_buoyancy_state()["depth_m"]`，以及风暴层当前档位。

---

## 7. 待 Hano 拍板的开放问题

1. Hana 的 `SEA3D_EVENTS_SPEC.md` 尚未落盘；3D 事件 id 是否直接沿用 `Voyage.EventKind`？
2. 「漂流船 / 沉船残骸 / 漂浮货箱」在旧表里没有独立 id，它们分别挂到 DISCOVERY、TREASURE，还是新增 kind？
3. 漂流物交互键：用新键 R，还是在 E 空闲时复用 E？
4. 难民舢板没有专用模型，是否新做舢板，还是暂用缩小的 `song_quanzhou.glb`？
5. 风暴是否改 `SeaWaveField.wind_strength`（会同时改变船的起伏和航速手感），还是只改视觉？
6. 水深提示是否显示数字（字体渲染，允许），默认开还是关？
7. 暗礁是否接受潮汐影响露头高度？
8. S3 狂涛的 `deep_color` 是否需要满足底图暗部下限 #2A2418？
9. 闹舱事件卡弹出时是否暂停操船？

---

## 8. 素材清单

目录 `/workspace/hane-nk1/staging/sea3d-events/`，详见 `manifest.json`。

- `concepts/concept_storm.jpg` 1280×720：风涛氛围。
- `concepts/concept_shoal_reef.jpg` 1280×720：浅滩与暗礁。
- `concepts/concept_drift.jpg` 1280×720：漂流船、难民舢板、货箱、残骸。
- `icons/`：32 个透明 PNG 草稿（人心四态、闹舱预警、水深色带、铅锤、指针、提示框、键帽、高亮环、远景标识、舆图标记、浪级、风矢、风级刻度）。

三张概念图和全部图标都已逐张查看：没有可读文字，没有近代元素。概念图中桅顶小旗为素色。

---

## 9. dsh 并行拆单表

| 单号 | 内容 | 独占文件（建议） | 依赖 | 验收方法 |
|---|---|---|---|---|
| V1 | 风暴调色层 | 新增 `scripts/sea3d/SeaStormLook3D.gd` | 无 | 探针设置 S1/S2/S3，读 `env.fog_density`、天空 `cloud_coverage` 等于 §2.2；日夜推进后值不被覆盖；过渡时长符合 §2.4 |
| V2 | 海面泡沫阈值与浅滩色 | `assets/shaders/sea3d/ocean_modern_2026.gdshader`、`scripts/sea3d/SeaOcean3D.gd`（只加 setter） | 无 | 新 uniform 取默认值时截图与基线一致；设 §3.1 值后浅水出现沙色带 |
| V3 | 天空云底 | `assets/shaders/sea3d/sky_modern_2026.gdshader`、`scripts/sea3d/SeaSky3D.gd`（只加写入） | V1 接口约定 | `cloud_base` 默认 0.08 时与基线一致 |
| V4 | 雨幕与飞沫 | 新增 `scripts/sea3d/SeaStormFx3D.gd`、可选 `assets/shaders/sea3d/rain_screen_2026.gdshader` | V1 | headless 下不创建粒子；各档粒子数符合 §2.3 |
| V5 | 暗礁摆放与浪花 | 新增 `scripts/sea3d/SeaReefField3D.gd`；海面 shader `reef_pts` 与 V2 同文件 | V2 | 礁石周围出现周期白浪；headless 正常 |
| V6 | 水深控件 | 新增 `scripts/ui/DepthSoundingWidget.gd` | 素材 depth_strip 等 | 给定 depth_m 时指针位置符合 §3.3 映射；危险档闪烁可被「减少闪烁」关闭 |
| V7 | 人心与闹舱 HUD | 新增 `scripts/ui/CrewMoraleWidget.gd` | 素材 morale 图标 | morale 取 80/50/30/15 时图标与条色对应 §5.1；`mutiny_ready()` 时预警呼吸 |
| V8 | 漂流物远景标识与交互提示 | 新增 `scripts/sea3d/SeaDriftMarkers3D.gd`；`OpenSea3D.gd` 只加挂接 | 玩法稿确定对象与 kind | 距离分段显示符合 §4.2；进入交互半径出现提示框；与 DockPrompt 冲突时靠港优先 |
| V9 | 舆图标记 | `scripts/sea3d/OpenSeaMapOverlay.gd` | V8 数据 | 舆图上漂流物标记与图例不重叠 |
| V10 | 漂流物 3D 模型 | 新增资产（仓外 staging 先做） | §7 第 4 条 | 无文字、宋式、比例与 `SeaShip3D` 一致 |
| V11 | 稳定开关与探针 | 新增 `tools/qa_sea3d_events_vfx_probe.gd` | V1–V8 | headless 跑通，输出各档参数 |

并行注意：V2 与 V5 都改海面 shader，需同一人或先后合并；V1 与 V3 都涉及天空参数写入，先约定 `cloud_base` 由谁写。`OpenSea3D.gd` 的挂接集中到一单（V8）最后做，减少冲突。
