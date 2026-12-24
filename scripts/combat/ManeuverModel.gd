extends RefCounted
## 机动模型（lane combat02）：船首向 × 风向 → 帆向（顶风 / 抢风 / 侧风 / 顺风）→ 对水航速；侧风 → 风压差横漂；
## 舵效随对水航速、转向半径按船型；海流叠成对地航速。另附开火舷角、接舷接近、上风位、抢风航向几组静态查询。
## 纯计算：不碰节点、不读 autoload。船型参数按 data/ships.json 的 id 写在 PROFILES（缺型按 DEFAULT_PROFILE）。
##
## 口径（宋元近海帆船）：
## - 篾篷硬帆受风八面，唯当头不可行（徐兢《宣和奉使高丽图经》客舟条）：船首进到风来向两侧 pinch 度以内帆就不吃风，
##   只剩惯性，船身受风还往回顶，船速往下掉、舵效跟着没了——过风掉头（调戗）要趁船还有速。
## - 顺风最快在斜顺风（风从船尾一侧来），正顺风略慢，侧风次之，抢风（贴着 pinch 走）最慢、横漂最大。
## - 风压差：侧风把船往下风推，船走的航迹偏离船首向；帆越满、船身越高越轻，偏得越多。
## - 舵效：舵要有水流过才管用，转向角速度 ≈ 对水航速 / 转向半径，封顶 yaw_max；无速时只剩橹桨拨头（oar_yaw）。
##   满帆转向半径放大（船身吃风侧倾、舵压重），半帆转得最紧。舵工每级多贴风 2°、转向半径小 5%。
## - 海流：整片水在动，对地速度 = 对水速度 + 流速；顺流沿船首向额外加一点推力、逆流拖慢，转向也随顺逆流略快略慢。
##
## 逐帧（一船一份实例；本件不挂 class_name，调用方 const ManeuverModel := preload("res://scripts/combat/ManeuverModel.gd")）：
##   var helm = ManeuverModel.new("fu_ship_medium", sail_level, helmsman_level)
##   var v: Vector2 = helm.step(heading, helm_input, gear, sea.wind_to, sea.wind_speed, sea.current_at(pos), dt, mods)
##   rotation += helm.yaw_rate * dt        # v 为对地速度（px/s），helm.snapshot() 取帆向 / 风压差角 / 转向半径
## mods（可选；缺键时 sail / rudder / hull / oar 按 1、row / yaw_drift 按 0）：sail 帆完好度 · rudder 舵完好度 ·
##   hull 船体（进水 / 破损拖慢）· oar 橹桨人手 · row 摇橹划桨出力（多桨船抢上风、无风时用），以上都是 0–1 的乘数；
##   yaw_drift 舵失灵时满速下每秒自偏的弧度（正为往右偏，随对水航速按比例）· gear_cap 帆装还挂得起几成（0–2，压住 gear）。
##   号令面板（CombatOrdersPanel 效力，WorldMap 对旗舰并进来；lane w53-2）：trim 帆力乘数（抢风加派缭手、专力装填抽走帆手，
##   0.5–1.5，不像 sail 那样夹在 1 以下）· helm 转向乘数（同 0.5–1.5）· pinch_delta 贴风（度，负 = 顶风区收窄、能更贴风走）。
##   给损伤模型、敌船 AI 接；WorldMap 对旗舰取船节点的 maneuver_mods()，没有就取 maneuver_factors()（lane combat04 的
##   speed / turn / yaw_drift / gear_cap 口径，换成 hull / rudder / yaw_drift / gear_cap）。

## 满帆、最佳帆向、参考风力下的对水航速（px/s）：与旧式 Ship 满帆顺风约 280–310 同量级，不改海战节奏
const V_REF := 285.0
const WIND_REF := 80.0
## 帆档（0 收帆 / 1 半帆 / 2 满帆）→ 吃风比例；→ 转向半径放大（满帆侧倾舵重）
const GEAR_SAIL := [0.0, 0.6, 1.0]
const GEAR_TURN := [1.0, 1.0, 1.25]
## 帆向分档（θ = 船首与风来向夹角，度）：θ < pinch 顶风 · < BEAM_FROM 抢风 · < RUN_FROM 侧风 · 其余顺风
const BEAM_FROM := 80.0
const RUN_FROM := 135.0
## 帆速曲线（θ → 吃风比例）：首点 θ 由 pinch 代入；pinch 以内 PINCH_SOFT 度里从 0 爬到首点，再往里为 0
const POLAR := [[0.0, 0.30], [72.0, 0.58], [90.0, 0.82], [120.0, 0.97], [140.0, 1.0], [160.0, 0.96], [180.0, 0.90]]
const PINCH_SOFT := 6.0
const PINCH_MIN := 40.0
## 转向掉速：舵压满时目标航速打的折扣
const TURN_BLEED := 0.25
## 减速相对加速的快慢：船重有惯性，松帆后滑行一段
const COAST := 0.55
## 调戗过风：船首在顶风区里、帆还挂着时，舵工拨帆把船首往过推（硬帆可以反吃风），比光靠舵快；
## 可用的转向角速度 = TACK_YAW × 吃风比例 × 风力乘数 × 本船 yaw_max
const TACK_YAW := 0.35
## 舵的响应、横漂的响应（1/s）；钩住敌船后停航的衰减（1/s）
const YAW_RESPONSE := 3.5
const LAT_RESPONSE := 1.6
const HOLD_DECAY := 4.0
## 舵工每级：多贴风 2°、转向半径小 5%；帆改装每级：航速 +6%、多贴风 1°
const HELMSMAN_PINCH := 2.0
const HELMSMAN_RADIUS := 0.05
const SAIL_LV_SPEED := 0.06
const SAIL_LV_PINCH := 1.0

## 开火射界缺省半宽：正横前后各 30°（床子弩、砲、火箭都架在两舷，船首船尾打不出齐射）
const ARC_HALF := 30.0
## 顺风射远、逆风射近的幅度（参考风力、正顺 / 正逆时）
const DOWNWIND_RANGE := 0.15
## 满帆正横风、参考风力时的侧倾（度）
const HEEL_MAX := 12.0
## 接舷：钩索抛出到两船拉拢的工夫（秒），风压差在这段里把两船压近或推开
const GRAPPLE_TIME := 2.0
## 上风抛钩 / 下风抛钩对够距的增减（参考风力、正上 / 正下风时）
const WEATHER_REACH := 0.18
## 相对航速超过它：两船对冲或擦舷而过，钩索挂不住（px/s）
const GRAPPLE_REL_MAX := 420.0
## 相对航速压够距：1.1 − 相对航速 / GRAPPLE_REL_SOFT，夹在 0.55–1.1
const GRAPPLE_REL_SOFT := 650.0
## 顺风 / 顶风对帆速的增减（参考风力、正顺 / 正顶时）：顺风 +15%、顶风 −25%
const WIND_RUN_BONUS := 0.15
const WIND_HEAD_PENALTY := 0.25
## 顺风 / 顶风对转向角速度的增减（参考风力、正顺 / 正顶时）
const WIND_TURN_BONUS := 0.10
const WIND_TURN_HEAD_PENALTY := 0.20
## 海流沿船首向的附加推力 / 转向修正：参考流速 42 px/s（同 SeaState.CURRENT_CAP）
const CURRENT_REF := 42.0
const CURRENT_ASSIST_K := 0.30
const CURRENT_TURN_K := 0.25

## 船型机动参数（id 同 data/ships.json）：
##   hull 船速系数（× V_REF）· radius 半帆时的最小转向半径 px · yaw_max 最大转向角速度 rad/s ·
##   pinch 顶风区半角（度，比这更贴风帆就不吃风）· leeway 帆面横推系数 · windage 船身受风系数（收帆也有）·
##   accel 加速响应 1/s（船越重越慢；减速按它乘 COAST）· oar 橹桨推进 px/s（mods.row 时才用）· oar_yaw 无速时橹桨拨头 rad/s
const PROFILES := {
	# 小艍船：尖底小船，转身快，船轻吃风偏得多
	"sampan": {"hull": 0.82, "radius": 170.0, "yaw_max": 1.30, "pinch": 52.0, "leeway": 0.24, "windage": 0.10,
		"accel": 1.30, "oar": 55.0, "oar_yaw": 0.40},
	"keel_boat": {"hull": 0.95, "radius": 255.0, "yaw_max": 0.95, "pinch": 50.0, "leeway": 0.20, "windage": 0.11,
		"accel": 0.95, "oar": 30.0, "oar_yaw": 0.22},
	# 福船：尖底高舷、龙骨深，贴风好、横漂小，身重转得慢
	"fu_ship_medium": {"hull": 0.97, "radius": 280.0, "yaw_max": 0.90, "pinch": 48.0, "leeway": 0.16, "windage": 0.12,
		"accel": 0.85, "oar": 25.0, "oar_yaw": 0.18},
	"canton_ship": {"hull": 0.95, "radius": 305.0, "yaw_max": 0.82, "pinch": 48.0, "leeway": 0.16, "windage": 0.12,
		"accel": 0.72, "oar": 22.0, "oar_yaw": 0.15},
	# 海鹘：两舷浮板，遇风涛不易倾侧，战船灵便
	"sea_falcon": {"hull": 1.05, "radius": 220.0, "yaw_max": 1.10, "pinch": 50.0, "leeway": 0.15, "windage": 0.10,
		"accel": 1.05, "oar": 70.0, "oar_yaw": 0.30},
	# 快船：狭长多桨，一面席帆贴不了风，靠桨手抢上风
	"pirate_boat": {"hull": 1.02, "radius": 190.0, "yaw_max": 1.20, "pinch": 58.0, "leeway": 0.26, "windage": 0.08,
		"accel": 1.25, "oar": 120.0, "oar_yaw": 0.50},
	"fu_ship_large": {"hull": 0.92, "radius": 365.0, "yaw_max": 0.68, "pinch": 48.0, "leeway": 0.15, "windage": 0.14,
		"accel": 0.60, "oar": 16.0, "oar_yaw": 0.10},
	# 神舟：巍如山岳，受风大，掉头要半个海面
	"divine_ship": {"hull": 0.85, "radius": 460.0, "yaw_max": 0.55, "pinch": 50.0, "leeway": 0.15, "windage": 0.16,
		"accel": 0.45, "oar": 12.0, "oar_yaw": 0.07},
}
const DEFAULT_PROFILE := {"hull": 0.95, "radius": 270.0, "yaw_max": 0.90, "pinch": 50.0, "leeway": 0.18,
	"windage": 0.12, "accel": 0.85, "oar": 25.0, "oar_yaw": 0.18}

## 查询没给风时按当场海况取（接舷接近用）；没开战再读船节点身上的 wind_vector / wind_strength，都没有按北风、参考风力
const _SeaState := preload("res://scripts/combat/SeaState.gd")
## 船节点上记船型的 meta 键：旗舰（Ship）身上没有 ship_type，WorldMap 开战时把 Fleet 旗舰船型记在这里
const META_HULL_TYPE := &"hull_type"

## 船型（ships.json id）与其机动参数
var hull_type := ""
var profile: Dictionary = DEFAULT_PROFILE
var sail_level := 1
var helmsman := 0
## 对水速度（船身坐标：fwd 沿船首，lat 向右舷为正）与转向角速度（rad/s，正为右转，即屏幕顺时针）
var v_fwd := 0.0
var v_lat := 0.0
var yaw_rate := 0.0
## 上一步的读数：船首与风来向夹角（度）、帆向字、船首向、对地速度（含流）、当时的流
var theta := 180.0
var sail_state := "顺风"
## 上一步实用的顶风区半角（度）：pinch_deg() 加上 mods.pinch_delta（号令抢风更贴风）；读数与状态条按它写帆向
var pinch_eff := -1.0
var facing := Vector2.UP
var ground := Vector2.ZERO
var drift := Vector2.ZERO
## 上一步实际用的顺逆风 / 顺逆流乘数与附加推力（读数 / 探针）
var wind_speed_factor_last := 1.0
var wind_turn_factor_last := 1.0
var current_assist_last := 0.0
var current_turn_factor_last := 1.0


func _init(ship_type_id := "", sail_lv := 1, helmsman_level := 0) -> void:
	hull_type = ship_type_id
	profile = profile_of(ship_type_id)
	sail_level = maxi(1, sail_lv)
	helmsman = clampi(helmsman_level, 0, 3)


## 本船此刻的顶风区半角（度）
func pinch_deg() -> float:
	return pinch_of(profile, sail_level, helmsman)


## 本船某帆档下的最小转向半径（px）
func turn_radius_min(gear: int) -> float:
	return float(profile["radius"]) * float(GEAR_TURN[clampi(gear, 0, 2)]) * (1.0 - HELMSMAN_RADIUS * helmsman)


## 本船在某对水航速、帆档下能转多快（rad/s）：舵效 = 航速 / 转向半径，封顶 yaw_max，无速时剩橹桨拨头；
## wind_theta / wind_speed 给了再乘顺逆风转向修正（横风为 1）
func turn_rate_cap(speed: float, gear: int, oar_mod := 1.0, wind_theta := 90.0, wind_speed := WIND_REF) -> float:
	var by_rudder := absf(speed) / maxf(turn_radius_min(gear), 1.0)
	var cap := minf(float(profile["yaw_max"]), maxf(by_rudder, float(profile["oar_yaw"]) * oar_mod))
	return cap * wind_turn_mul(wind_theta, wind_speed)


## 推进一帧。heading：船首单位向量（Vector2.UP.rotated(rotation)）；helm_input：−1 左舵 … 1 右舵；
## gear：0 收帆 / 1 半帆 / 2 满帆；wind_to / wind_speed / current：SeaState 读数；mods 见头注释。
## 返回对地速度（px/s）；yaw_rate 同步更新，调用方按它转船首。
func step(heading: Vector2, helm_input: float, gear: int, wind_to: Vector2, wind_speed: float,
		current: Vector2, dt: float, mods := {}) -> Vector2:
	var h := heading.normalized() if heading.length_squared() > 0.0 else Vector2.UP
	facing = h
	var r := Vector2(-h.y, h.x)
	var g := clampi(mini(gear, int(mods.get("gear_cap", 2))), 0, 2)
	var sail_mod := clampf(float(mods.get("sail", 1.0)), 0.0, 1.0)
	var rudder_mod := clampf(float(mods.get("rudder", 1.0)), 0.0, 1.0)
	var hull_mod := clampf(float(mods.get("hull", 1.0)), 0.1, 1.0)
	var oar_mod := clampf(float(mods.get("oar", 1.0)), 0.0, 1.0)
	var row := clampf(float(mods.get("row", 0.0)), 0.0, 1.0) * oar_mod
	var w := maxf(wind_speed, 0.0)
	var wt := wind_to.normalized() if wind_to.length_squared() > 0.0 else Vector2.ZERO
	theta = angle_off_wind(h, wt)
	var pinch := maxf(minf(PINCH_MIN, pinch_deg()), pinch_deg() + float(mods.get("pinch_delta", 0.0)))
	pinch_eff = pinch
	sail_state = sail_word(theta, pinch)
	var trim_mod := clampf(float(mods.get("trim", 1.0)), 0.5, 1.5)
	var helm_mod := clampf(float(mods.get("helm", 1.0)), 0.5, 1.5)
	# 帆推：帆向曲线 × 帆档 × 风力（开方：风大一倍船速多四成）× 顺逆风修正；摇橹划桨与帆推取大的
	var dir_mul := wind_speed_mul(theta, w)
	wind_speed_factor_last = dir_mul
	var drive := V_REF * float(profile["hull"]) * (1.0 + SAIL_LV_SPEED * (sail_level - 1)) * polar(theta, pinch) \
			* float(GEAR_SAIL[g]) * sail_mod * trim_mod * wind_mul(w) * dir_mul
	var fwd_target := maxf(drive, float(profile["oar"]) * row)
	# 船身受风：顺风往前推，顶风往回顶（帆不吃风时船会倒退）
	fwd_target += float(profile["windage"]) * w * wt.dot(h)
	# 顺流附加推力 / 逆流附加阻力（流压差另由 ground 叠加整股流速）
	var cur_assist := current_assist(current, h)
	current_assist_last = cur_assist
	fwd_target += cur_assist
	fwd_target *= hull_mod
	# 舵压重时掉速
	var yaw_max := maxf(float(profile["yaw_max"]), 0.01)
	fwd_target *= 1.0 - TURN_BLEED * clampf(absf(yaw_rate) / yaw_max, 0.0, 1.0)
	# 加速按 accel；松帆 / 顶风时船靠惯性往前冲一段才停（减速按 COAST 放慢），调戗过风靠的就是这股余速
	var k := float(profile["accel"]) * (1.0 if fwd_target > v_fwd else COAST)
	v_fwd += (fwd_target - v_fwd) * (1.0 - exp(-k * dt))
	# 风压差：帆面横推（随帆档）+ 船身受风，推向下风一舷
	var lat_target := (float(profile["leeway"]) * float(GEAR_SAIL[g]) * sail_mod + float(profile["windage"])) * w * wt.dot(r)
	v_lat += (lat_target - v_lat) * (1.0 - exp(-LAT_RESPONSE * dt))
	# 舵效：对水航速 / 转向半径，封顶 yaw_max；无速时橹桨拨头；顶风区里挂着帆还能拨帆过风
	var cur_turn := current_turn_mul(current, h)
	current_turn_factor_last = cur_turn
	var yaw_cap := turn_rate_cap(v_fwd, g, oar_mod, theta, w) * cur_turn
	wind_turn_factor_last = wind_turn_mul(theta, w)
	if theta < pinch and g > 0:
		yaw_cap = maxf(yaw_cap, TACK_YAW * float(GEAR_SAIL[g]) * sail_mod * wind_mul(w) * dir_mul * float(profile["yaw_max"]) * cur_turn)
	var yaw_target := clampf(helm_input, -1.0, 1.0) * yaw_cap * rudder_mod * helm_mod
	# 舵失灵自偏：随对水航速按比例（满速 V_REF 时即 yaw_drift）
	yaw_target += float(mods.get("yaw_drift", 0.0)) * clampf(v_fwd / V_REF, -1.0, 1.0)
	yaw_rate += (yaw_target - yaw_rate) * (1.0 - exp(-YAW_RESPONSE * dt))
	drift = current
	ground = h * v_fwd + r * v_lat + current
	return ground


## 钩住敌船（两船绑在一处）：航速、横漂、转向都衰减到 0，也不随流走开；返回对地速度
func hold(heading: Vector2, dt: float) -> Vector2:
	var h := heading.normalized() if heading.length_squared() > 0.0 else Vector2.UP
	facing = h
	var a := 1.0 - exp(-HOLD_DECAY * dt)
	v_fwd -= v_fwd * a
	v_lat -= v_lat * a
	yaw_rate -= yaw_rate * a
	drift = Vector2.ZERO
	ground = h * v_fwd + Vector2(-h.y, h.x) * v_lat
	return ground


## 读数（HUD / AI / 探针）：帆向、对水 / 对地航速、风压差角（对水航迹偏船首几度）、流压差角（对地航迹再偏对水航迹几度）、
## 对地航向方位、此刻转向半径。两个偏角都是正为偏右舷
func snapshot() -> Dictionary:
	var through := sqrt(v_fwd * v_fwd + v_lat * v_lat)
	var water := facing * v_fwd + Vector2(-facing.y, facing.x) * v_lat
	var drift_deg := 0.0
	if water.length_squared() > 1.0 and ground.length_squared() > 1.0:
		drift_deg = rad_to_deg(water.angle_to(ground))
	return {
		"type": hull_type,
		"theta": theta,
		"sail_state": sail_state,
		"pinch": pinch_eff if pinch_eff > 0.0 else pinch_deg(),
		"v_fwd": v_fwd,
		"v_lat": v_lat,
		"speed_water": through,
		"leeway_deg": rad_to_deg(atan2(v_lat, maxf(absf(v_fwd), 1.0))),
		"drift_deg": drift_deg,
		"course_deg": fposmod(rad_to_deg(atan2(ground.x, -ground.y)), 360.0),
		"yaw_rate": yaw_rate,
		"turn_radius": absf(v_fwd) / absf(yaw_rate) if absf(yaw_rate) > 0.001 else INF,
		"turn_radius_min": turn_radius_min(1),
		"ground": ground,
		"speed_ground": ground.length(),
		"current": drift,
		"wind_speed_mul": wind_speed_factor_last,
		"wind_turn_mul": wind_turn_factor_last,
		"current_assist": current_assist_last,
		"current_turn_mul": current_turn_factor_last,
	}


# ── 静态查询（不需要实例）──────────────────────────────────

## 船型参数（缺型、缺键按 DEFAULT_PROFILE 补齐）
static func profile_of(type_id: String) -> Dictionary:
	var p: Dictionary = DEFAULT_PROFILE.duplicate()
	p.merge(PROFILES.get(type_id, {}), true)
	return p


## 顶风区半角（度）：船型基准 − 舵工 − 帆改装，不低于 PINCH_MIN
static func pinch_of(p: Dictionary, sail_lv := 1, helmsman_level := 0) -> float:
	var base := float(p.get("pinch", DEFAULT_PROFILE["pinch"]))
	return maxf(PINCH_MIN, base - HELMSMAN_PINCH * clampi(helmsman_level, 0, 3) - SAIL_LV_PINCH * (maxi(1, sail_lv) - 1))


## 船首与风来向的夹角（度，0–180）：0 = 船首正对来风（当头），180 = 风从正船尾来
static func angle_off_wind(heading: Vector2, wind_to: Vector2) -> float:
	if wind_to.length_squared() == 0.0 or heading.length_squared() == 0.0:
		return 180.0
	return absf(rad_to_deg(heading.angle_to(-wind_to)))


## 帆向字：顶风 / 抢风 / 侧风 / 顺风
static func sail_word(theta_deg: float, pinch := 50.0) -> String:
	if theta_deg < pinch:
		return "顶风"
	if theta_deg < BEAM_FROM:
		return "抢风"
	if theta_deg < RUN_FROM:
		return "侧风"
	return "顺风"


## 帆速曲线：某帆向下帆能吃到几成风（0–1）
static func polar(theta_deg: float, pinch := 50.0) -> float:
	var first := float(POLAR[0][1])
	if theta_deg <= pinch - PINCH_SOFT:
		return 0.0
	if theta_deg < pinch:
		return first * (theta_deg - (pinch - PINCH_SOFT)) / PINCH_SOFT
	var prev_t := pinch
	var prev_f := first
	for i in range(1, POLAR.size()):
		var t := float(POLAR[i][0])
		var f := float(POLAR[i][1])
		if theta_deg <= t:
			return lerpf(prev_f, f, (theta_deg - prev_t) / maxf(t - prev_t, 0.001))
		prev_t = t
		prev_f = f
	return prev_f


## 风力对帆速的乘数：开方（风大一倍船速多四成），参考风力为 1，封顶 1.2
static func wind_mul(wind_speed: float) -> float:
	return clampf(sqrt(maxf(wind_speed, 0.0) / WIND_REF), 0.0, 1.2)


## 顺逆风的来向余弦：+1 正顺风（θ=180）、0 正横（θ=90）、−1 正顶风（θ=0）
static func wind_align(theta_deg: float) -> float:
	return clampf(-cos(deg_to_rad(theta_deg)), -1.0, 1.0)


## 顺 / 逆风对帆速的乘数（参考风力）：顺风到 1.15、横风 1.0、顶风 0.75；风力越强差越大
static func wind_speed_mul(theta_deg: float, wind_speed: float) -> float:
	var a := wind_align(theta_deg)
	var wr := clampf(wind_speed / WIND_REF, 0.0, 1.6)
	if a >= 0.0:
		return 1.0 + WIND_RUN_BONUS * a * wr
	return 1.0 + WIND_HEAD_PENALTY * a * wr


static func wind_speed_factor(theta_deg: float, wind_speed: float) -> float:
	return wind_speed_mul(theta_deg, wind_speed)


## 顺 / 逆风对转向角速度的乘数：顺风略增、顶风转钝，横风为 1
static func wind_turn_mul(theta_deg: float, wind_speed: float) -> float:
	var a := wind_align(theta_deg)
	var wr := clampf(wind_speed / WIND_REF, 0.0, 1.6)
	if a >= 0.0:
		return 1.0 + WIND_TURN_BONUS * a * wr
	return 1.0 + WIND_TURN_HEAD_PENALTY * a * wr


static func wind_turn_factor(theta_deg: float, wind_speed: float) -> float:
	return wind_turn_mul(theta_deg, wind_speed)


## 流在船首向上的投影（px/s，正则顺流、负则逆流）
static func current_along(current: Vector2, heading: Vector2) -> float:
	if heading.length_squared() <= 0.0:
		return 0.0
	return current.dot(heading.normalized())


## 顺逆流附加推力（px/s）：按投影乘 CURRENT_ASSIST_K，顺流助航、逆流拖慢
static func current_assist(current: Vector2, heading: Vector2) -> float:
	return current_along(current, heading) * CURRENT_ASSIST_K


## 顺逆流对舵效的修正：顺流舵水更急略灵、逆流略钝，夹在 0.75–1.25
static func current_turn_mul(current: Vector2, heading: Vector2) -> float:
	var ratio := current_along(current, heading) / maxf(CURRENT_REF, 1.0)
	return clampf(1.0 + CURRENT_TURN_K * ratio, 0.75, 1.25)


## 某船型在某帆向、帆档、风力下的定常对水航速（px/s，不计转向掉速与流）：AI 挑航向、探针对照用
## 帆向曲线 × 帆档 × 风力 × 顺逆风修正，船身受风另按风来向加减
static func sail_speed(type_id: String, theta_deg: float, gear: int, wind_speed: float, sail_lv := 1, helmsman_level := 0) -> float:
	var p := profile_of(type_id)
	var pinch := pinch_of(p, sail_lv, helmsman_level)
	var drive := V_REF * float(p["hull"]) * (1.0 + SAIL_LV_SPEED * (maxi(1, sail_lv) - 1)) * polar(theta_deg, pinch) \
			* float(GEAR_SAIL[clampi(gear, 0, 2)]) * wind_mul(wind_speed) * wind_speed_mul(theta_deg, wind_speed)
	# 船身受风：θ = 180 顺推、θ = 0 顶推
	return drive - float(p["windage"]) * maxf(wind_speed, 0.0) * cos(deg_to_rad(theta_deg))


## 计入顺逆流附加推力的定常航速（px/s）：用于探针 / AI / 状态条直接量顺流逆流之差
static func effective_sail_speed(type_id: String, heading: Vector2, gear: int, wind_to: Vector2, wind_speed: float,
		current := Vector2.ZERO, sail_lv := 1, helmsman_level := 0) -> float:
	var theta_deg := angle_off_wind(heading, wind_to)
	return sail_speed(type_id, theta_deg, gear, wind_speed, sail_lv, helmsman_level) + current_assist(current, heading)


## 一组可量化读数：顺逆风帆速乘数、转向乘数、顺逆流附加推力与合速，探针 / AI 直接读
static func wind_current_effects(type_id: String, heading: Vector2, gear: int, wind_to: Vector2, wind_speed: float,
		current := Vector2.ZERO, sail_lv := 1, helmsman_level := 0) -> Dictionary:
	var theta_deg := angle_off_wind(heading, wind_to)
	var water_speed := sail_speed(type_id, theta_deg, gear, wind_speed, sail_lv, helmsman_level)
	var assist := current_assist(current, heading)
	return {
		"theta_deg": theta_deg,
		"sail_state": sail_word(theta_deg, pinch_of(profile_of(type_id), sail_lv, helmsman_level)),
		"wind_speed_mul": wind_speed_mul(theta_deg, wind_speed),
		"wind_turn_mul": wind_turn_mul(theta_deg, wind_speed),
		"water_speed": water_speed,
		"current_along": current_along(current, heading),
		"current_assist": assist,
		"current_turn_mul": current_turn_mul(current, heading),
		"effective_speed": water_speed + assist,
		"tailwind_mul": wind_speed_mul(180.0, wind_speed),
		"beamwind_mul": wind_speed_mul(90.0, wind_speed),
		"headwind_mul": wind_speed_mul(0.0, wind_speed),
		"tailwind_turn_mul": wind_turn_mul(180.0, wind_speed),
		"headwind_turn_mul": wind_turn_mul(0.0, wind_speed),
	}


## 航速系数：某船首向在此风下满帆能走几成（最佳帆向、参考风力为 1，顶风为 0；船型按缺省参数）。
## 形参恰为 (船首向, 风去向, 风力)：敌船 AI 挑航向用（lane combat07 EnemyCaptainAI 的 speed_factor 钩子按这个形认）
static func speed_factor(heading: Vector2, wind_to: Vector2, wind_speed: float) -> float:
	return polar(angle_off_wind(heading, wind_to), float(DEFAULT_PROFILE["pinch"])) * wind_mul(wind_speed)


## 某船型在此航速、帆档下的转向半径（px）：低速按最小半径（再慢就是原地拨头），高速被 yaw_max 封住、半径随航速放大
static func turn_radius_of(type_id: String, speed: float, gear := 1, helmsman_level := 0) -> float:
	var p := profile_of(type_id)
	var r_min := float(p["radius"]) * float(GEAR_TURN[clampi(gear, 0, 2)]) * (1.0 - HELMSMAN_RADIUS * clampi(helmsman_level, 0, 3))
	var w := minf(float(p["yaw_max"]), maxf(absf(speed) / maxf(r_min, 1.0), float(p["oar_yaw"])))
	return absf(speed) / maxf(w, 0.001)


## 风压差横漂（对水，px/s 向量）：帆面横推（随帆档）+ 船身受风，推向下风一舷。
## boarding_approach 拿两船之差算谁被风压向谁。
static func leeway_drift(type_id: String, heading: Vector2, gear: int, wind_to: Vector2, wind_speed: float) -> Vector2:
	var p := profile_of(type_id)
	var h := heading.normalized() if heading.length_squared() > 0.0 else Vector2.UP
	var r := Vector2(-h.y, h.x)
	var wt := wind_to.normalized() if wind_to.length_squared() > 0.0 else Vector2.ZERO
	var coef := float(p["leeway"]) * float(GEAR_SAIL[clampi(gear, 0, 2)]) + float(p["windage"])
	return r * coef * maxf(wind_speed, 0.0) * wt.dot(r)


## 船节点 → 查询用的船况 {pos, vel, heading, type, gear}：位置取 global_position、船首 = Vector2.UP 转 global_rotation；
## 船型先认 ship_type（PirateShip），再认 meta hull_type（旗舰，WorldMap 开战时记）；帆档认 sail_gear，没有按满帆（2）
## 形参故意不写类型：传进来的船可能刚被打沉释放，带类型的形参收到已释放实例当场报错；判了才用，失效给缺省船况
static func hull_state_of(n) -> Dictionary:
	var out := {"pos": Vector2.ZERO, "vel": Vector2.ZERO, "heading": Vector2.UP, "type": "", "gear": 2}
	# 先判 is_instance_valid：对已释放实例做 is 判断当场报错（4.6.3 实测）
	if not is_instance_valid(n):
		return out
	if n is Node2D:
		out["pos"] = (n as Node2D).global_position
		out["heading"] = Vector2.UP.rotated((n as Node2D).global_rotation)
	var v = n.get("velocity")
	if v is Vector2:
		out["vel"] = v
	var t = n.get("ship_type")
	if t == null and n.has_meta(META_HULL_TYPE):
		t = n.get_meta(META_HULL_TYPE)
	if t != null:
		out["type"] = str(t)
	var g = n.get("sail_gear")
	if g != null:
		out["gear"] = int(g)
	return out


## a 相对 b 的上风程度（−1–1）：1 = b 在 a 的正下风（a 占上风），−1 = a 在 b 的正下风
static func weather_gauge(a_pos: Vector2, b_pos: Vector2, wind_to: Vector2) -> float:
	var d := b_pos - a_pos
	if d.length_squared() < 0.000001 or wind_to.length_squared() == 0.0:
		return 0.0
	return d.normalized().dot(wind_to.normalized())


## 上风位字：占上风 / 处下风 / 风位相当
static func gauge_word(gauge: float) -> String:
	if gauge > 0.35:
		return "占上风"
	if gauge < -0.35:
		return "处下风"
	return "风位相当"


## 往 to 去该走的船首向（单位向量）：直线不在顶风区就直走；目标在上风 pinch 以内就走贴风的一舷（抢风调戗），
## 取离直线近的那一舷。margin_deg 为贴风留的余量。
static func heading_toward(from: Vector2, to: Vector2, wind_to: Vector2, pinch_deg := 50.0, margin_deg := 4.0) -> Vector2:
	var want := (to - from).normalized() if (to - from).length_squared() > 0.0 else Vector2.UP
	if wind_to.length_squared() == 0.0:
		return want
	var wind_from := -wind_to.normalized()
	if absf(rad_to_deg(want.angle_to(wind_from))) >= pinch_deg + margin_deg:
		return want
	var off := deg_to_rad(pinch_deg + margin_deg)
	var port_tack := wind_from.rotated(off)
	var starboard_tack := wind_from.rotated(-off)
	return port_tack if port_tack.dot(want) >= starboard_tack.dot(want) else starboard_tack


## 开火舷角：target 在 shooter 的哪一舷、离正横几度、在不在两舷射界里，顺逆风、侧倾对射程与准头的修正。
## heading 为船首单位向量；gear 为 shooter 帆档（算侧倾）；arc_half_deg 为射界半宽（正横前后各几度）。返回：
##   distance · bearing_deg 目标舷角（−180–180，正为右舷）· side 1 右舷 / −1 左舷 / 0 不在两舷射界 ·
##   side_name「右舷」「左舷」「船首」「船尾」· off_beam_deg 离正横几度 · in_arc · quality 射界内 1（正横）→ 0（边）·
##   downwind 顺风射为正（已乘风力比）· range_mul 射程乘数（0.75–1.25）· heel_deg 侧倾 · lee_side 射向下风舷 ·
##   accuracy_mul 准头乘数（侧倾越大越差，0.75–1）
static func fire_arc(shooter_pos: Vector2, heading: Vector2, target_pos: Vector2, wind_to: Vector2, wind_speed: float,
		gear := 1, arc_half_deg := ARC_HALF) -> Dictionary:
	var h := heading.normalized() if heading.length_squared() > 0.0 else Vector2.UP
	var r := Vector2(-h.y, h.x)
	var to := target_pos - shooter_pos
	var dist := to.length()
	var u := to / dist if dist > 0.001 else h
	var bearing := rad_to_deg(h.angle_to(u))
	var off_beam := absf(absf(bearing) - 90.0)
	var in_arc := off_beam <= arc_half_deg
	var side := 0
	var side_name := "船首" if absf(bearing) < 90.0 else "船尾"
	if in_arc:
		side = 1 if bearing > 0.0 else -1
		side_name = "右舷" if side > 0 else "左舷"
	var wt := wind_to.normalized() if wind_to.length_squared() > 0.0 else Vector2.ZERO
	var wr := clampf(maxf(wind_speed, 0.0) / WIND_REF, 0.0, 1.6)
	var downwind := u.dot(wt) * wr
	# 侧倾：风往右舷吹（cross > 0）船就向右倾，右舷是下风舷——下风舷压低射近，上风舷翘起射远些
	var cross := wt.dot(r)
	var heel := HEEL_MAX * float(GEAR_SAIL[clampi(gear, 0, 2)]) * absf(cross) * minf(wr, 1.5)
	var heel_n := heel / HEEL_MAX
	var lee_side := side != 0 and absf(cross) > 0.05 and signf(cross) == float(side)
	var range_mul := 1.0 + DOWNWIND_RANGE * clampf(downwind, -1.3, 1.3)
	if side != 0:
		range_mul += (-0.06 if lee_side else 0.04) * heel_n
	return {
		"distance": dist,
		"bearing_deg": bearing,
		"side": side,
		"side_name": side_name,
		"off_beam_deg": off_beam,
		"in_arc": in_arc,
		"quality": clampf(1.0 - off_beam / maxf(arc_half_deg, 1.0), 0.0, 1.0),
		"downwind": downwind,
		"range_mul": clampf(range_mul, 0.75, 1.25),
		"heel_deg": heel,
		"lee_side": lee_side,
		"accuracy_mul": clampf(1.0 - 0.15 * heel_n, 0.75, 1.0),
	}


## 接舷接近：a 想钩 b。a / b 各是 {pos, vel, heading, type, gear}（vel 取对地速度即可：两船同在一股流里，相对速度里流抵消），
## 也可以直接给船节点（按 hull_state_of 取）。风可省：wind_to 为零向量 / wind_speed < 0 时依次取当场海况（SeaState.active()）、
## a / b 身上的 wind_vector / wind_strength，都没有按北风、参考风力。
## 够距 = base_reach × 相对航速折扣 × 上风增减 + 风压差（两船横漂之差把 a 压向 b 的分量 × 抛钩拉拢的工夫）。返回：
##   distance · closing_speed 接近速度（正为在靠拢）· relative_speed（同 rel_speed）· weather_gauge / gauge_word（a 的上风位，
##   windward 取整成 1 / 0 / −1）· wind 用到的风力 · drift_closing 风压差压拢速度（px/s，正为风把 a 压向 b）· speed_mod ·
##   wind_mod · reach · base_reach · ok 够得着且不对冲 · reason 顶匾短语 / note 浮字整句（只在旧口径够得着、新口径被风或航速
##   挡下时才写，其余为空）
static func boarding_approach(a, b, wind_to := Vector2.ZERO, wind_speed := -1.0, base_reach := 140.0) -> Dictionary:
	# 船节点已释放 / 给了空：够不着（不按原点上两条假船算）
	if not (a is Dictionary or is_instance_valid(a)) or not (b is Dictionary or is_instance_valid(b)):
		return {"distance": INF, "relative_speed": 0.0, "rel_speed": 0.0, "reach": 0.0, "base_reach": base_reach,
			"ok": false, "reason": "", "note": ""}
	var sa: Dictionary = a if a is Dictionary else hull_state_of(a)
	var sb: Dictionary = b if b is Dictionary else hull_state_of(b)
	var wind := _query_wind(wind_to, wind_speed, a, b)
	wind_to = wind[0]
	var pa: Vector2 = sa.get("pos", Vector2.ZERO)
	var pb: Vector2 = sb.get("pos", Vector2.ZERO)
	var va: Vector2 = sa.get("vel", Vector2.ZERO)
	var vb: Vector2 = sb.get("vel", Vector2.ZERO)
	var d := pa.distance_to(pb)
	var u := (pb - pa) / d if d > 0.001 else Vector2.ZERO
	var rel := va - vb
	var rel_speed := rel.length()
	var ws: float = wind[1]
	var wr := clampf(ws / WIND_REF, 0.0, 1.3)
	var gauge := weather_gauge(pa, pb, wind_to)
	var ha: Vector2 = sa.get("heading", Vector2.UP)
	var hb: Vector2 = sb.get("heading", Vector2.UP)
	var drift_a := leeway_drift(str(sa.get("type", "")), ha, int(sa.get("gear", 1)), wind_to, ws)
	var drift_b := leeway_drift(str(sb.get("type", "")), hb, int(sb.get("gear", 1)), wind_to, ws)
	var drift_closing := (drift_a - drift_b).dot(u)
	var speed_mod := clampf(1.1 - rel_speed / GRAPPLE_REL_SOFT, 0.55, 1.1)
	var wind_mod := 1.0 + WEATHER_REACH * gauge * wr
	var drift_reach := clampf(drift_closing * GRAPPLE_TIME, -0.25 * base_reach, 0.25 * base_reach)
	var reach := clampf(base_reach * speed_mod * wind_mod + drift_reach, 0.5 * base_reach, 1.4 * base_reach)
	var too_fast := rel_speed > GRAPPLE_REL_MAX
	var ok := d <= reach and not too_fast
	var reason := ""
	var note := ""
	if not ok and d <= base_reach:
		var speed_loss := base_reach * (1.0 - speed_mod)
		var wind_loss := base_reach * speed_mod * (1.0 - wind_mod) - drift_reach
		if too_fast:
			reason = "对冲太快　钩不住"
			note = "两船对冲太快，钩索挂不住。"
		elif speed_loss >= wind_loss:
			reason = "快慢悬殊　钩不住"
			note = "两船快慢相差太大，钩索挂不住。"
		elif gauge < -0.2:
			reason = "身处下风　靠不上"
			note = "身处下风，风势把船推开，钩索够不着。"
		else:
			reason = "风势推开　靠不上"
			note = "风势把两船推开，钩索够不着。"
	return {
		"distance": d,
		"closing_speed": rel.dot(u),
		"relative_speed": rel_speed,
		"rel_speed": rel_speed,
		"weather_gauge": gauge,
		"windward": 1 if gauge > 0.35 else (-1 if gauge < -0.35 else 0),
		"gauge_word": gauge_word(gauge),
		"wind": ws,
		"drift_closing": drift_closing,
		"speed_mod": speed_mod,
		"wind_mod": wind_mod,
		"reach": reach,
		"base_reach": base_reach,
		"ok": ok,
		"reason": reason,
		"note": note,
	}


## 查询的风 [吹向单位向量, 风力]：给了用给的；没给按当场海况；没开战读 a / b 船节点身上的 wind_vector / wind_strength；
## 都没有按北风（吹向正南）、参考风力
static func _query_wind(wind_to: Vector2, wind_speed: float, a = null, b = null) -> Array:
	var wt := wind_to
	var ws := wind_speed
	var sea = _SeaState.active()
	if sea != null:
		if wt.length_squared() == 0.0:
			wt = sea.wind_to
		if ws < 0.0:
			ws = sea.wind_speed
	for n in [a, b]:
		if not is_instance_valid(n):
			continue
		if wt.length_squared() == 0.0:
			var nv = n.get("wind_vector")
			if nv is Vector2 and nv.length_squared() > 0.0:
				wt = nv
		if ws < 0.0:
			var nw = n.get("wind_strength")
			if nw != null:
				ws = float(nw)
	if wt.length_squared() == 0.0:
		wt = Vector2(0, 1)
	if ws < 0.0:
		ws = WIND_REF
	return [wt.normalized(), ws]
