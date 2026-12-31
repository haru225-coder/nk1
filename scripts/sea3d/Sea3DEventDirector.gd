class_name Sea3DEventDirector
extends Node3D
## 3D 海上事件导演器：14 类 Voyage 事件的触发、3D 操作判定、结算、波场/倍速/去重。

signal event_started(event: Dictionary)
signal event_settled(event: Dictionary, result: Dictionary)
signal event_missed(event: Dictionary, result: Dictionary)
signal battle_requested(request: Dictionary)
signal dock_opened(port_id: String)
signal notice(text: String)

const K_CALM := 1
const K_CURRENT := 2
const K_STORM := 3
const K_PIRATE := 4
const K_MERCHANT := 5
const K_DISCOVERY := 6
const K_MUTINY := 7
const K_SHOAL := 8
const K_LOST := 9
const K_REQUISITION := 10
const K_YUAN_PATROL := 11
const K_REFUGEE := 12
const K_BLOCKADE := 13
const K_TREASURE := 14

const KIND_NAMES := {
	1: "CALM", 2: "CURRENT", 3: "STORM", 4: "PIRATE", 5: "MERCHANT",
	6: "DISCOVERY", 7: "MUTINY", 8: "SHOAL", 9: "LOST", 10: "REQUISITION",
	11: "YUAN_PATROL", 12: "REFUGEE", 13: "BLOCKADE", 14: "TREASURE",
}

const COPY := {
	3: {
		"appear": "前头云脚压黑，白浪立起来了！快降帆，抢船头迎浪。",
		"correct": "帆降得及时，船头劈开大浪，舱底货箱没松动。",
		"wrong": "满帆吃了一记横浪，船身剧晃，货舱传出瓷器碎响。",
	},
	8: {
		"appear": "水色发黄，前头有沙脊暗礁！速转舵往深水绕开。",
		"correct": "舵扳得巧，船腹擦着深水边滑过浅滩。",
		"wrong": "船底闷响一声蹭上沙脊，船体受损，一时走不快。",
	},
	1: {
		"appear": "风歇了，帆布贴着桅杆不动。前侧海面有起皱风带，摇橹靠过去。",
		"correct": "船首钻进风带，帆面鼓了起来，没白白耗掉一整日。",
		"wrong": "海面静得像油，船停在雾里耗了一整日水粮。",
	},
	2: {
		"appear": "左前方现出一道顺流带，海藻顺水走得快！切进去挂满帆。",
		"correct": "吃住顺流，船尾白浪拉长，这一程能省下半日工夫。",
		"wrong": "船偏出流带，水势渐平，只能照旧赶路。",
	},
	9: {
		"appear": "海雾压下来，岸影不见了！降半帆，照罗盘闪点把船头扳正。",
		"correct": "针盘稳住了，雾缝里重新认出前头水路。",
		"wrong": "船在雾里兜了一大圈，傍晚才认出旧礁，白白退了一截。",
	},
	4: {
		"appear": "远海红帆贴着浪头切过来了，是海寇快船！趁风转向，或准备接战。",
		"correct": "借着侧风拉出船距，贼船追不上，渐渐落在了后头。",
		"wrong": "没能甩开，贼船抢到近前，两舷已经看得见刀光。",
	},
	5: {
		"appear": "右舷有一条白帆商舶缓行，靠过去按 F 可问行情、换货或补水。",
		"correct": "隔舷谈妥了价钱与港上风声，各自吹螺收帆分开。",
		"wrong": "",
	},
	6: {
		"appear": "左舷岸边白鸥成群，像是图上未记的旧地！靠拢停船按 E 放艇勘察。",
		"correct": "小艇量清了水深地貌，已记入海册，回市舶司可请赏格。",
		"wrong": "（未靠拢则船过雾合，留待下回再寻）",
	},
	14: {
		"appear": "岸澳外露出一截旧浮标，正合酒馆听来的线索！靠拢停船按 E 寻访。",
		"correct": "水手从岩缝里起出旧匣，照线索得了这件器物。",
		"wrong": "（未停船则线索仍留在册，后程可再寻）",
	},
	7: {
		"appear": "舱里水手围到桅下，桨横在舷边不肯拉帆！船已停住，必须立刻决断。",
		"correct": "闹舱平息下来，水手回到各自位子，重新听令升帆。",
		"wrong": "压服不住，几名水手抢了小艇与舱货散去，船上人心更冷。",
	},
	11: {
		"appear": "三条元军哨船从雾里斜插过来，喊着大元巡海落帆受检！停船按 F 受检，或接战脱身。",
		"correct": "引目验过，对方盖了陌生印记挥手放行，保住了船货。",
		"wrong": "舱底违禁被翻个底朝天，货遭起获，又罚了一笔银钱。",
	},
	12: {
		"appear": "前头一条超载渔船在浪里打横，甲板上有人挥着湿透的儒衫求水！靠拢按 E 处置。",
		"correct": "递过水米（或接人上船），老人握着船舷久久没松手，船上人心更齐。",
		"wrong": "船头没停，甲板上水手都没说话，舵工朝海里啐了一口。",
	},
	10: {
		"appear": "一条挂宋官旗的哨船横过航道，船头绿袍小官亮出征船文书！靠拢按 F 应对，或转舵避开。",
		"correct": "打点妥当（或借风甩脱），船队一条没少，照旧赶路。",
		"wrong": "没能甩开官船，册上记了「抗征」二字，当场挨罚。",
	},
	13: {
		"appear": "港外横着三条元军拦港船，封死了进港水道！要么冲过去硬闯，要么趁早掉头。",
		"correct": "撕开封锁线冲进港外泊位，一船米粮稳稳送到城下。",
		"wrong": "没冲破拦港阵线，船队受创被迫退离港外。",
	},
}

const WINDOWS := {
	K_STORM: 12.0, K_SHOAL: 10.0, K_CALM: 18.0,
	K_CURRENT: 14.0, K_LOST: 15.0,
}

const COOLDOWN_DAYS := {
	K_STORM: 2, K_SHOAL: 1, K_CALM: 3, K_CURRENT: 2, K_LOST: 2,
	K_MERCHANT: 2, K_REFUGEE: 3,
}

const DRIFT_OWNER := {
	"refugee_sampan": K_REFUGEE,
	"song_sampan": K_REFUGEE,
	"sampan": K_REFUGEE,
	"drifting_ship": K_DISCOVERY,
	"drift_ship": K_DISCOVERY,
	"song_quanzhou": K_DISCOVERY,
	"wreckage": K_TREASURE,
	"wreck": K_TREASURE,
	"cargo_crate": K_TREASURE,
	"cargo_crates": K_TREASURE,
	"crates": K_TREASURE,
}

const RUN_FAME_PER := 100
const RUN_FAME_MAX := 5
const PATROL_ENEMY := {"type": "sea_falcon", "sprite": "yuan_patrol", "count": 3, "hull_hp": 120.0}
const BERTH_EXCLUDE_M := 350.0
const NATURAL_CHECK_HOURS := 4.0
const NATURAL_MIN_GAP_HOURS := 6.0
const NATURAL_CHECK_CHANCE := 0.10
const DAY_SECONDS_AT_1X := 180.0

var ctx: Dictionary = {}
var visuals: Sea3DEventVisuals = null
var wave_field: SeaWaveField = null
var time_scale: float = 1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _active: Dictionary = {}
var _active_kind: int = 0
var _active_elapsed: float = 0.0
var _window: float = 0.0
var _start_sdf: float = 0.0
var _current_hold: float = 0.0
var _aligned_hold: float = 0.0
var _start_pos: Vector3 = Vector3.ZERO
var _storm_saved_strength: float = -1.0
var _storm_saved_dir: Vector2 = Vector2.ZERO
var _storm_applied: float = 0.0
var _storm_saved_preset: String = ""
var _storm_touched: bool = false
var _scale_before: float = 1.0
var _scale_locked: bool = false
var _cooldowns: Dictionary = {}
var _blockade_used: Dictionary = {}
var _shore_seen: Dictionary = {}
var _entered_requisition: bool = false
var _entered_pirate: bool = false
var _last_result: Dictionary = {}
var _auto_process: bool = false
var _ship: Node3D = null
var _owned_wave: SeaWaveField = null
var _pending_options: Dictionary = {}
var _dock_calls: int = 0
var _hail_calls: int = 0
var _event_seq: int = 0
var _entered_blockade: bool = false
var _battle_prompt_emitted: bool = false
var _voyage_clock_hours: float = 0.0
var _natural_check_hours: float = 0.0
var _last_event_clock_hours: float = -1.0


func _ready() -> void:
	set_process(true)
	if visuals == null:
		_ensure_visuals()


func _process(delta: float) -> void:
	if _auto_process:
		tick(delta, {})


func setup(p_ctx: Dictionary = {}) -> void:
	ctx = p_ctx.duplicate(false)
	_ship = ctx.get("ship", null) as Node3D
	if ctx.has("visuals"):
		visuals = ctx.get("visuals") as Sea3DEventVisuals
	if visuals == null:
		_ensure_visuals()
	else:
		visuals.setup(ctx)
	if ctx.has("wave_field") and ctx.get("wave_field") != null:
		wave_field = ctx.get("wave_field") as SeaWaveField
	if wave_field == null:
		_owned_wave = SeaWaveField.new()
		wave_field = _owned_wave
	if ctx.has("rng_seed"):
		_rng.seed = int(ctx.get("rng_seed", 0))
	else:
		_rng.seed = 1260
	if ctx.has("time_scale"):
		time_scale = float(ctx.get("time_scale", 1.0))
	if ctx.has("auto_process"):
		_auto_process = bool(ctx.get("auto_process", false))


func _ensure_visuals() -> void:
	if visuals != null and is_instance_valid(visuals):
		return
	visuals = Sea3DEventVisuals.new()
	visuals.name = "Sea3DEventVisuals"
	if not is_inside_tree():
		add_child(visuals)
	else:
		add_child(visuals)
	visuals.setup(ctx)


func set_auto_process(on: bool) -> void:
	_auto_process = on


func get_time_scale() -> float:
	return time_scale


func set_time_scale(mult: float) -> void:
	if _active_kind != 0 and _scale_locked:
		time_scale = 1.0
		_apply_host_time_scale(1.0)
		return
	time_scale = maxf(0.0, mult)
	_apply_host_time_scale(time_scale)


func _apply_host_time_scale(mult: float) -> void:
	var host = ctx.get("host", null)
	if host != null and is_instance_valid(host) and host.has_method("set_time_scale"):
		host.call("set_time_scale", mult)


func _read_host_time_scale() -> float:
	var host = ctx.get("host", null)
	if host != null and is_instance_valid(host):
		var v = host.get("time_scale")
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			return float(v)
	return time_scale


func _lock_time_scale() -> void:
	if _scale_locked:
		return
	_scale_before = _read_host_time_scale()
	if _scale_before <= 0.0:
		_scale_before = 1.0
	_scale_locked = true
	time_scale = 1.0
	_apply_host_time_scale(1.0)


func _unlock_time_scale() -> void:
	if not _scale_locked:
		return
	_scale_locked = false
	time_scale = _scale_before
	_apply_host_time_scale(_scale_before)


func _now_ym() -> String:
	var cal := get_node_or_null("/root/Calendar")
	if cal == null:
		return "%04d-%02d" % [1275, 1]
	return "%04d-%02d" % [int(cal.get("year")), int(cal.get("month"))]


func _kind_name(kind: int) -> String:
	return str(KIND_NAMES.get(kind, "NONE"))


func _copy_for(kind: int, field: String) -> String:
	var c: Dictionary = COPY.get(kind, {})
	return str(c.get(field, ""))


func _check_autoloads() -> bool:
	return get_node_or_null("/root/Fleet") != null and get_node_or_null("/root/Voyage") != null and get_node_or_null("/root/GameState") != null and get_node_or_null("/root/Calendar") != null


func resolve_drift_owner(token_or_key) -> int:
	var key := str(token_or_key).to_lower()
	if DRIFT_OWNER.has(key):
		return int(DRIFT_OWNER[key])
	for k in DRIFT_OWNER.keys():
		if key.contains(str(k)):
			return int(DRIFT_OWNER[k])
	return 0


func drift_owner_for(kind_or_name) -> int:
	return resolve_drift_owner(kind_or_name)


func get_drift_ownership() -> Dictionary:
	return {"refugee_sampan": K_REFUGEE, "song_sampan": K_REFUGEE, "drifting_ship": K_DISCOVERY, "wreckage": K_TREASURE, "cargo_crate": K_TREASURE}


func _next_event(kind: int, ev: Dictionary, opts: Dictionary) -> Dictionary:
	var out: Dictionary = ev.duplicate(true)
	if out.is_empty() or int(out.get("kind", 0)) != kind:
		out = _build_event(kind, out, opts)
	else:
		out["kind"] = kind
	out["kind"] = kind
	out["kind_name"] = _kind_name(kind)
	if not out.has("title") or str(out.get("title", "")) == "":
		out["title"] = _default_title(kind)
	out["appear_text"] = _copy_for(kind, "appear")
	out["correct_text"] = _copy_for(kind, "correct")
	out["wrong_text"] = _copy_for(kind, "wrong")
	if out.has("text") and not out.has("voyage_text"):
		out["voyage_text"] = str(out.get("text", ""))
	out["text"] = out["appear_text"]
	if not out.has("anchor_world") and opts.has("anchor_world"):
		out["anchor_world"] = opts.get("anchor_world")
	if not out.has("world_pos") and opts.has("world_pos"):
		out["world_pos"] = opts.get("world_pos")
	if not out.has("anchor_world") and opts.has("anchor"):
		out["anchor_world"] = opts.get("anchor")
	return out


func _default_title(kind: int) -> String:
	match kind:
		K_STORM: return "风涛"
		K_SHOAL: return "浅滩"
		K_CALM: return "无风带"
		K_CURRENT: return "顺流"
		K_LOST: return "迷航"
		K_PIRATE: return "不明船影"
		K_MERCHANT: return "海上相逢"
		K_DISCOVERY: return "发现"
		K_TREASURE: return "寻访"
		K_MUTINY: return "哗变"
		K_YUAN_PATROL: return "元军哨船"
		K_REFUGEE: return "难民船"
		K_REQUISITION: return "征船"
		K_BLOCKADE: return "拦港"
	return ""


func _build_event(kind: int, ev: Dictionary, opts: Dictionary) -> Dictionary:
	var out: Dictionary = ev.duplicate(true)
	if not out.has("kind"):
		out["kind"] = kind
	if not out.has("title"):
		out["title"] = _default_title(kind)
	var voy = get_node_or_null("/root/Voyage")
	match kind:
		K_STORM:
			if not out.has("severity"):
				out["severity"] = _rng.randf_range(0.3, 1.0)
		K_CALM:
			if not out.has("delay"):
				out["delay"] = 1
		K_CURRENT:
			if not out.has("bearing") and opts.has("bearing"):
				out["bearing"] = float(opts.get("bearing", 0.0))
		K_PIRATE:
			if not out.has("distance_m"):
				out["distance_m"] = 420.0
		K_MERCHANT:
			if voy != null and opts.get("fill_merchant", true):
				var from_id := str(opts.get("from_id", ""))
				var m: Dictionary = voy.call("_merchant_event", from_id)
				for k in m.keys():
					if not out.has(k):
						out[k] = m[k]
		K_DISCOVERY:
			if not out.has("discovery_id") and not out.has("id") and opts.has("discovery_id"):
				out["discovery_id"] = str(opts.get("discovery_id"))
			if not out.has("discovery_id") and not out.has("id") and voy != null:
				var from_id := str(opts.get("from_id", ""))
				var to_id := str(opts.get("to_id", ""))
				var d: Dictionary = voy.call("_discovery_event", from_id, to_id)
				if int(d.get("kind", 0)) == K_DISCOVERY:
					for k in d.keys():
						if not out.has(k):
							out[k] = d[k]
			if not out.has("discovery_id") and out.has("id"):
				out["discovery_id"] = str(out.get("id"))
		K_TREASURE:
			if not out.has("treasure_id") and not out.has("id") and opts.has("treasure_id"):
				out["treasure_id"] = str(opts.get("treasure_id"))
			if not out.has("treasure_id") and not out.has("id") and voy != null:
				var from_id := str(opts.get("from_id", ""))
				var to_id := str(opts.get("to_id", ""))
				var t: Dictionary = voy.call("_treasure_event", from_id, to_id)
				if int(t.get("kind", 0)) == K_TREASURE:
					for k in t.keys():
						if not out.has(k):
							out[k] = t[k]
			if not out.has("treasure_id") and out.has("id"):
				out["treasure_id"] = str(out.get("id"))
		K_MUTINY:
			if voy != null and opts.get("fill_mutiny", true):
				var me: Dictionary = voy.call("mutiny_event")
				for k in me.keys():
					if not out.has(k):
						out[k] = me[k]
		K_YUAN_PATROL:
			if voy != null and opts.get("fill_war", true):
				var pe: Dictionary = voy.call("_yuan_patrol_event")
				for k in pe.keys():
					if not out.has(k):
						out[k] = pe[k]
		K_REFUGEE:
			if voy != null and opts.get("fill_war", true):
				var re: Dictionary = voy.call("_refugee_event")
				for k in re.keys():
					if not out.has(k):
						out[k] = re[k]
		K_REQUISITION:
			if voy != null and opts.get("fill_war", true):
				var qe: Dictionary = voy.call("_requisition_event")
				for k in qe.keys():
					if not out.has(k):
						out[k] = qe[k]
		K_BLOCKADE:
			var pid := str(out.get("port_id", opts.get("port_id", "")))
			if pid != "":
				out["port_id"] = pid
				if voy != null and opts.get("fill_war", true):
					var be: Dictionary = voy.call("blockade_event", pid)
					for k in be.keys():
						if not out.has(k):
							out[k] = be[k]
	return out


func start_event(kind: int, ev: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	if kind < 1 or kind > 14:
		return {}
	if _active_kind != 0:
		return {}
	if not bool(opts.get("force", false)):
		if _last_event_clock_hours >= 0.0 and (_voyage_clock_hours - _last_event_clock_hours) < NATURAL_MIN_GAP_HOURS:
			return {}
	if not bool(opts.get("force", true)):
		if not can_trigger(kind, opts):
			return {}
	var event := _next_event(kind, ev, opts)
	_active_kind = kind
	_last_event_clock_hours = _voyage_clock_hours
	_natural_check_hours = 0.0
	_active = event
	_active_elapsed = 0.0
	_window = float(WINDOWS.get(kind, 0.0))
	_current_hold = 0.0
	_aligned_hold = 0.0
	_entered_requisition = false
	_entered_pirate = false
	_entered_blockade = false
	_battle_prompt_emitted = false
	_last_result = {}
	_pending_options = (opts.get("options", {}) as Dictionary).duplicate(true) if typeof(opts.get("options", {})) == TYPE_DICTIONARY else {}
	if opts.has("ship_state") and typeof(opts.get("ship_state")) == TYPE_DICTIONARY:
		_apply_ship_state_snapshot(opts.get("ship_state"))
	if event.has("distance_m"):
		_active["distance"] = float(event.get("distance_m"))
	if opts.has("distance"):
		_active["distance"] = float(opts.get("distance"))
	if opts.has("sdf"):
		_start_sdf = float(opts.get("sdf"))
		_active["sdf"] = _start_sdf
	else:
		var st0 := _ship_state({})
		_start_sdf = float(st0.get("sdf", 0.0))
	_start_pos = _state_pos(_ship_state({}))
	_lock_time_scale()
	if kind == K_STORM:
		_apply_storm(event, opts)
	elif kind == K_CALM:
		_apply_sky("yashan_fog")
	elif kind == K_LOST:
		_apply_sky("yashan_fog")
	elif kind == K_MUTINY:
		_force_ship_gear(0)
	elif kind == K_DISCOVERY:
		var did_seen := str(_active.get("discovery_id", _active.get("id", "")))
		if did_seen != "":
			_mark_seen("discovery:" + did_seen)
	elif kind == K_TREASURE:
		var tid_seen := str(_active.get("treasure_id", _active.get("id", "")))
		if tid_seen != "":
			_mark_seen("treasure:" + tid_seen)
	elif kind == K_BLOCKADE:
		_blockade_used[str(_active.get("port_id", ""))] = true
	if visuals != null:
		var st := _ship_state({})
		visuals.show_event(kind, _active, st)
	_active["elapsed"] = 0.0
	_active["window"] = _window
	_event_seq += 1
	_active["seq"] = _event_seq
	event_started.emit(_active.duplicate(true))
	notice.emit(str(_active.get("text", "")))
	return _active.duplicate(true)


func trigger_event(kind: int, ev: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	if not bool(opts.get("force", false)):
		opts = opts.duplicate(true)
		opts["force"] = false
		if not can_trigger(kind, opts):
			return {}
	else:
		opts = opts.duplicate(true)
	opts["force"] = true
	return start_event(kind, ev, opts)


func can_trigger(kind: int, opts: Dictionary = {}) -> bool:
	if _active_kind != 0 or kind < 1 or kind > 14:
		return false
	if int(_cooldowns.get(kind, 0)) > 0:
		return false
	if kind == K_STORM and (int(_cooldowns.get(K_CALM, 0)) > 0 or int(_cooldowns.get(K_SHOAL, 0)) > 0):
		return false
	if kind == K_CALM and (int(_cooldowns.get(K_STORM, 0)) > 0 or int(_cooldowns.get(K_SHOAL, 0)) > 0):
		return false
	if kind == K_SHOAL and (int(_cooldowns.get(K_STORM, 0)) > 0 or int(_cooldowns.get(K_CALM, 0)) > 0):
		return false
	if not _check_autoloads():
		return bool(opts.get("force", false))
	var fleet := get_node("/root/Fleet")
	if not bool(fleet.get("at_sea")) and not bool(opts.get("force", false)) and not bool(opts.get("allow_in_port", false)):
		return false
	var voy := get_node("/root/Voyage")
	var now := _now_ym()
	var sea_here := str(opts.get("sea_id", opts.get("from_id", "")))
	var eco := get_node_or_null("/root/Economy")
	if sea_here == "" and eco != null:
		sea_here = str(eco.get("sea_here"))
	match kind:
		K_MUTINY:
			return bool(fleet.call("mutiny_ready"))
		K_YUAN_PATROL:
			if now < "1276-01" or bool(voy.call("war_event_settled", K_YUAN_PATROL)):
				return false
			if sea_here != "":
				var st_yp := str(_war_status(sea_here))
				if not (st_yp == "fallen" or st_yp == "besieged" or st_yp == "contested"):
					return false
			return true
		K_REFUGEE:
			if now < "1276-01":
				return false
			if sea_here != "":
				var st_rf := str(_war_status(sea_here))
				if not (st_rf == "fallen" or st_rf == "besieged"):
					return false
			return true
		K_REQUISITION:
			if now < "1275-04" or bool(voy.call("war_event_settled", K_REQUISITION)):
				return false
			if sea_here != "":
				var st_rq := str(_war_status(sea_here))
				if not (st_rq == "loyal" or st_rq == "contested" or st_rq == "besieged"):
					return false
				if not _is_song_side(sea_here):
					return false
			return true
		K_BLOCKADE:
			var pid := str(opts.get("port_id", ""))
			if pid == "" or bool(_blockade_used.get(pid, false)):
				return false
			if str(_war_status(pid)) != "besieged":
				return false
			if int(fleet.call("cargo_qty", "grain", -1)) <= 0 and not bool(opts.get("force", false)):
				return false
			return true
		K_DISCOVERY:
			var from_id := str(opts.get("from_id", ""))
			var to_id := str(opts.get("to_id", ""))
			var did := str(opts.get("discovery_id", ""))
			if did != "":
				if bool(_seen("discovery:" + did)):
					return false
				return not bool(get_node("/root/GameState").call("has_found", did))
			var pool: Array = voy.call("_discovery_candidates", from_id, to_id)
			return not pool.is_empty()
		K_TREASURE:
			var from_id := str(opts.get("from_id", ""))
			var to_id := str(opts.get("to_id", ""))
			var tid := str(opts.get("treasure_id", ""))
			if tid != "":
				if bool(_seen("treasure:" + tid)):
					return false
				return not bool(get_node("/root/GameState").call("has_treasure", tid))
			var pool_t: Array = voy.call("_treasure_candidates", from_id, to_id)
			return not pool_t.is_empty()
		K_LOST:
			if opts.has("known_route"):
				return not bool(opts.get("known_route"))
			if opts.has("known"):
				return not bool(opts.get("known"))
			var from_id := str(opts.get("from_id", ""))
			var to_id := str(opts.get("to_id", ""))
			if from_id != "" and to_id != "":
				return not bool(voy.call("is_known_route", from_id, to_id))
			return true
		K_SHOAL:
			if opts.has("sdf"):
				return float(opts.get("sdf", -999)) > -360.0
			return true
	return true


func _war_status(port_id: String) -> String:
	var eco := get_node_or_null("/root/Economy")
	if eco == null or not eco.has_method("war_status"):
		return "loyal"
	return str(eco.call("war_status", port_id))


func _is_song_side(port_id: String) -> bool:
	var voy := get_node_or_null("/root/Voyage")
	if voy != null and voy.has_method("_is_song_war_port"):
		return bool(voy.call("_is_song_war_port", port_id, _war_status(port_id)))
	var status := _war_status(port_id)
	if status == "":
		status = "loyal"
	return status in ["loyal", "contested", "besieged"]


func _seen(key: String) -> bool:
	if _shore_seen.has(key):
		return true
	var voy := get_node_or_null("/root/Voyage")
	if voy != null:
		var raw = voy.get("_shore_seen_this_voyage")
		if typeof(raw) == TYPE_DICTIONARY:
			return (raw as Dictionary).has(key)
	return false


func _mark_seen(key: String) -> void:
	_shore_seen[key] = true
	var voy := get_node_or_null("/root/Voyage")
	if voy != null:
		var raw = voy.get("_shore_seen_this_voyage")
		if typeof(raw) == TYPE_DICTIONARY:
			(raw as Dictionary)[key] = true


func _state_pos(st: Dictionary) -> Vector3:
	for k in ["pos", "world_pos", "position", "ship_pos"]:
		if st.has(k):
			var v = st.get(k)
			if v is Vector3:
				return v
			if v is Vector2:
				return Vector3((v as Vector2).x, 0.0, (v as Vector2).y)
	return Vector3.ZERO


func _ship_state(st: Dictionary = {}) -> Dictionary:
	var out: Dictionary = st.duplicate(false) if st is Dictionary else {}
	if _ship != null and is_instance_valid(_ship):
		if not out.has("gear"):
			out["gear"] = int(_ship.get("sail_gear"))
		if not out.has("heading_rad"):
			out["heading_rad"] = float(_ship.get("heading_rad"))
		if not out.has("speed"):
			out["speed"] = float(_ship.get("speed"))
		if not out.has("world_pos") and not out.has("pos"):
			out["world_pos"] = _ship.global_position
	if not out.has("heading_rad"):
		out["heading_rad"] = 0.0
	if out.has("sail_gear") and not out.has("gear"):
		out["gear"] = int(out.get("sail_gear"))
	if not out.has("gear"):
		out["gear"] = 0
	return out


func _apply_ship_state_snapshot(st: Dictionary) -> void:
	if st.has("anchor_world") and not _active.has("anchor_world"):
		_active["anchor_world"] = st.get("anchor_world")
	if st.has("sdf"):
		_start_sdf = float(st.get("sdf"))
		_active["sdf"] = _start_sdf
	if st.has("distance"):
		_active["distance"] = float(st.get("distance"))
	if st.has("gear"):
		_force_ship_gear(int(st.get("gear")))


func _force_ship_gear(g: int) -> void:
	var gear := clampi(g, 0, 2)
	if _ship != null and is_instance_valid(_ship) and _ship.has_method("set_gear"):
		_ship.call("set_gear", gear)
	if _active_kind != 0:
		_active["gear"] = gear


func _apply_sky(preset: String) -> void:
	var sky = ctx.get("sky", null)
	if sky != null and is_instance_valid(sky):
		if _storm_saved_preset == "":
			_storm_saved_preset = str(sky.get("current_preset"))
		if sky.has_method("set_weather_preset"):
			sky.call("set_weather_preset", preset)


func _restore_sky() -> void:
	var sky = ctx.get("sky", null)
	if sky != null and is_instance_valid(sky) and sky.has_method("set_weather_preset"):
		var p := _storm_saved_preset if _storm_saved_preset != "" else "clear"
		sky.call("set_weather_preset", p)
	_storm_saved_preset = ""


func _storm_tier(severity: float, opts: Dictionary = {}) -> float:
	if opts.has("storm_tier"):
		return float(opts.get("storm_tier"))
	if severity < 0.45:
		return 0.72
	if severity < 0.78:
		return 0.86
	return 1.0


func _apply_storm(ev: Dictionary, opts: Dictionary = {}) -> void:
	if wave_field == null:
		_owned_wave = SeaWaveField.new()
		wave_field = _owned_wave
	if not _storm_touched:
		_storm_saved_strength = wave_field.wind_strength
		_storm_saved_dir = wave_field.wind_dir
		_storm_touched = true
	var sev := float(ev.get("severity", opts.get("severity", 0.7)))
	var tier := _storm_tier(sev, opts)
	var base := wave_field.wind_strength
	var target := clampf(maxf(base, tier), 0.08, 1.0)
	wave_field.configure(wave_field.wind_dir, target)
	_storm_applied = wave_field.wind_strength
	if ctx.has("ocean"):
		var ocean = ctx.get("ocean", null)
		if ocean != null and is_instance_valid(ocean) and ocean.has_method("bind_wave_field"):
			ocean.call("bind_wave_field", wave_field)
	_apply_sky("yashan_fog")


func _restore_storm_wave() -> void:
	if not _storm_touched:
		return
	if wave_field != null:
		var dir := _storm_saved_dir if _storm_saved_dir.length_squared() > 1e-6 else wave_field.wind_dir
		wave_field.configure(dir, _storm_saved_strength if _storm_saved_strength >= 0.0 else 0.58)
	_storm_touched = false
	_storm_saved_strength = -1.0
	_storm_applied = 0.0
	_restore_sky()


func get_wave_strength() -> float:
	return wave_field.wind_strength if wave_field != null else 0.0


func get_storm_wave_applied() -> float:
	return _storm_applied


func get_cooldown(kind: int) -> int:
	return int(_cooldowns.get(kind, 0))


func get_cooldowns() -> Dictionary:
	return _cooldowns.duplicate(true)


func get_active_event() -> Dictionary:
	return _active.duplicate(true)


func get_active_kind() -> int:
	return _active_kind


func has_active_event() -> bool:
	return _active_kind != 0


func get_last_result() -> Dictionary:
	return _last_result.duplicate(true)


func get_time_scale_locked() -> bool:
	return _scale_locked


func get_dock_calls() -> int:
	return _dock_calls


func get_hail_calls() -> int:
	return _hail_calls


func tick(delta: float, ship_state: Dictionary = {}) -> Dictionary:
	var dt := maxf(0.0, delta)
	var game_hours := _game_hours_for(dt)
	_voyage_clock_hours += game_hours
	if _active_kind == 0:
		return _maybe_natural_event(dt, ship_state, game_hours)
	var kind := _active_kind
	var st := _ship_state(ship_state)
	var merged: Dictionary = _merge_state(st, ship_state)
	_active_elapsed += dt
	_active["elapsed"] = _active_elapsed
	_active["gear"] = int(merged.get("gear", 0))
	if merged.has("heading_rad"):
		_active["heading_rad"] = float(merged.get("heading_rad", 0.0))
	var dist := _event_distance(merged)
	_active["distance"] = dist
	if merged.has("sdf"):
		_active["sdf"] = float(merged.get("sdf", 0.0))
	if kind == K_MUTINY:
		_force_ship_gear(0)
		merged["gear"] = 0
	if kind == K_STORM:
		if _storm_correct(merged):
			if _window > 0.0 and _active_elapsed >= _window:
				return resolve("correct", {"ship_state": merged})
		elif _active_elapsed >= _window:
			return resolve("wrong", {"ship_state": merged})
		if _window <= 0.0:
			return resolve("correct" if _storm_correct(merged) else "wrong", {"ship_state": merged})
	elif kind == K_SHOAL:
		if _active_elapsed >= _window:
			var ok := _shoal_correct(merged)
			return resolve("correct" if ok else "wrong", {"ship_state": merged})
	elif kind == K_CALM:
		if _active_elapsed >= _window:
			return resolve("correct" if _calm_correct(merged) else "wrong", {"ship_state": merged})
	elif kind == K_CURRENT:
		if int(merged.get("gear", 0)) >= 2 and bool(merged.get("in_current_band", merged.get("in_band", true))):
			_current_hold += dt
			_active["current_hold"] = _current_hold
		if _active_elapsed >= _window:
			return resolve("correct" if _current_hold >= 6.0 else "wrong", {"ship_state": merged})
	elif kind == K_LOST:
		if _lost_correct(merged):
			_aligned_hold += dt
			_active["aligned_hold"] = _aligned_hold
		else:
			_aligned_hold = 0.0
		if _active_elapsed >= _window:
			return resolve("correct" if _aligned_hold >= 4.0 else "wrong", {"ship_state": merged})
	elif kind == K_PIRATE:
		if dist <= 420.0:
			_entered_pirate = true
		if dist > 520.0 and (_entered_pirate or dist > 420.0):
			return resolve("correct", {"ship_state": merged})
		if dist <= 148.0 and not _battle_prompt_emitted:
			_battle_prompt_emitted = true
			_active["can_engage"] = true
			if bool(_pending_options.get("auto_battle", false)):
				return _pirate_battle(merged)
	elif kind == K_MERCHANT:
		if dist > 600.0:
			return resolve("miss", {"ship_state": merged, "reason": "far"})
	elif kind == K_DISCOVERY:
		if dist > 900.0:
			return resolve("miss", {"ship_state": merged, "reason": "away"})
	elif kind == K_TREASURE:
		if dist > 900.0:
			return resolve("miss", {"ship_state": merged, "reason": "away"})
	elif kind == K_REFUGEE:
		if dist > 450.0:
			return resolve("pass", {"ship_state": merged, "reason": "sailed_past"})
	elif kind == K_YUAN_PATROL:
		if dist > 520.0 and bool(_pending_options.get("auto_escape", false)):
			return resolve("escape", {"ship_state": merged})
	elif kind == K_REQUISITION:
		if dist <= 420.0:
			_entered_requisition = true
		if _entered_requisition and dist > 520.0:
			return resolve("evade", {"ship_state": merged})
	elif kind == K_BLOCKADE:
		if dist > 700.0:
			return resolve("turn_back", {"ship_state": merged})
		if dist < 200.0 and not _battle_prompt_emitted:
			_battle_prompt_emitted = true
			_active["can_engage"] = true
			if bool(_pending_options.get("auto_battle", false)):
				return _blockade_battle(merged)
	if visuals != null:
		visuals.tick(dt, merged, _active)
	return {}


func _merge_state(base: Dictionary, extra: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(false)
	if extra is Dictionary:
		for k in extra.keys():
			if k in ["gear", "heading_rad", "speed", "sdf", "distance", "pos", "world_pos", "position", "ship_pos", "in_current_band", "in_band", "heading_deg", "compass_bearing", "wind_angle"]:
				if extra.has(k):
					out[k] = extra[k]
	return out


func _event_distance(st: Dictionary) -> float:
	if st.has("event_distance"):
		return float(st.get("event_distance"))
	if st.has("distance"):
		return float(st.get("distance"))
	if _active.has("distance"):
		return float(_active.get("distance"))
	if _active.has("distance_m"):
		return float(_active.get("distance_m"))
	var pos := _state_pos(st)
	var ap := Vector3.ZERO
	var has_a := false
	if _active.has("anchor_world"):
		var av = _active.get("anchor_world")
		if av is Vector3:
			ap = av
			has_a = true
		elif av is Vector2:
			ap = Vector3((av as Vector2).x, 0.0, (av as Vector2).y)
			has_a = true
	elif _active.has("world_pos"):
		var wv = _active.get("world_pos")
		if wv is Vector3:
			ap = wv
			has_a = true
		elif wv is Vector2:
			ap = Vector3((wv as Vector2).x, 0.0, (wv as Vector2).y)
			has_a = true
	if has_a and (st.has("pos") or st.has("world_pos") or st.has("position") or st.has("ship_pos")):
		var dx := pos.x - ap.x
		var dz := pos.z - ap.z
		return sqrt(dx * dx + dz * dz)
	return 0.0


func _wind_upwind_heading() -> float:
	if wave_field == null:
		return 0.0
	var wd := wave_field.wind_dir
	return atan2(-wd.x, wd.y)


func _angle_diff(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


func _storm_correct(st: Dictionary) -> bool:
	if int(st.get("gear", 0)) > 1:
		return false
	if st.has("storm_aligned"):
		return bool(st.get("storm_aligned"))
	var h := float(st.get("heading_rad", 0.0))
	if st.has("heading_deg") and not st.has("heading_rad"):
		h = deg_to_rad(float(st.get("heading_deg")))
	var target := _wind_upwind_heading()
	if st.has("wind_angle"):
		target = deg_to_rad(float(st.get("wind_angle")))
	else:
		var cal := get_node_or_null("/root/Calendar")
		if cal != null and cal.has_method("get_wind_bearing"):
			var wb := float(cal.call("get_wind_bearing"))
			if wb >= 0.0:
				target = deg_to_rad(wb + 180.0)
	var diff := _angle_diff(h, target)
	var deg := rad_to_deg(diff)
	if deg <= 35.0:
		return true
	if absf(h) <= 0.001 and not st.has("heading_rad"):
		return true
	return false


func _shoal_correct(st: Dictionary) -> bool:
	if int(st.get("gear", 0)) <= 1 and (st.has("gear") or st.has("sail_gear")):
		return true
	if st.has("sdf"):
		var sdf := float(st.get("sdf", _start_sdf))
		if sdf - _start_sdf <= -80.0:
			return true
	if st.has("moved_away") and bool(st.get("moved_away")):
		return true
	return false


func _calm_correct(st: Dictionary) -> bool:
	if bool(st.get("in_wind_band", false)) or bool(st.get("in_band", false)):
		return true
	if st.has("gear") and int(st.get("gear", 0)) == 1:
		return true
	return false


func _lost_correct(st: Dictionary) -> bool:
	if st.has("lost_aligned"):
		return bool(st.get("lost_aligned"))
	if int(st.get("gear", 0)) > 1:
		return false
	var h := float(st.get("heading_rad", 0.0))
	var target := 0.0
	if st.has("compass_bearing"):
		target = deg_to_rad(float(st.get("compass_bearing")))
	elif st.has("compass_heading_rad"):
		target = float(st.get("compass_heading_rad"))
	elif _active.has("compass_bearing"):
		target = deg_to_rad(float(_active.get("compass_bearing")))
	elif ctx.has("compass_bearing"):
		target = deg_to_rad(float(ctx.get("compass_bearing")))
	else:
		target = float(ctx.get("target_heading_rad", 0.0))
	return rad_to_deg(_angle_diff(h, target)) <= 18.0


func _consume_supply_days(days: float) -> int:
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null:
		return 0
	var per: int = int(fleet.call("daily_supply_use"))
	var take: int = int(ceil(float(per) * days))
	var before_w := int(fleet.get("water"))
	var before_f := int(fleet.get("food"))
	var actual := mini(take, mini(before_w, before_f))
	fleet.set("water", maxi(0, before_w - take))
	fleet.set("food", maxi(0, before_f - take))
	return actual


func _damage_ships(amount: float) -> float:
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null:
		return 0.0
	return float(fleet.call("damage_each_ship", amount))


func _morale_add(delta: int) -> int:
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null:
		return 0
	var v := int(fleet.get("morale"))
	fleet.set("morale", clampi(v + delta, 0, 100))
	return int(fleet.get("morale"))


func _result_base(kind: int, outcome: String, event: Dictionary) -> Dictionary:
	var field := "correct" if outcome in ["correct", "ok", "success", "take", "share", "submitted", "win", "evade", "yield"] else "wrong"
	if kind == K_CURRENT and outcome == "wrong":
		field = "wrong"
	if kind == K_MERCHANT and outcome in ["miss", "ignore"]:
		field = "correct"
	if kind in [K_DISCOVERY, K_TREASURE] and outcome in ["miss", "bypass", "away"]:
		field = "wrong"
	if kind == K_BLOCKADE and outcome == "turn_back":
		field = "correct"
	return {
		"kind": kind,
		"kind_name": _kind_name(kind),
		"title": str(event.get("title", _default_title(kind))),
		"outcome": outcome,
		"copy": _copy_for(kind, field),
		"text": _copy_for(kind, field),
		"appear_text": _copy_for(kind, "appear"),
		"elapsed": _active_elapsed,
		"event": event.duplicate(true),
	}


func also_apply_cooldown(kind: int) -> void:
	if COOLDOWN_DAYS.has(kind):
		_cooldowns[kind] = int(COOLDOWN_DAYS[kind])


func _finish(result: Dictionary) -> Dictionary:
	var kind := _active_kind
	var event := _active.duplicate(true)
	var out := result
	if not out.has("kind"):
		out["kind"] = kind
		out["kind_name"] = _kind_name(kind)
	if not out.has("title"):
		out["title"] = str(event.get("title", _default_title(kind)))
	out["event"] = event
	out["elapsed"] = _active_elapsed
	if COOLDOWN_DAYS.has(kind):
		_cooldowns[kind] = int(COOLDOWN_DAYS[kind])
	if kind == K_YUAN_PATROL:
		pass
	if kind == K_MUTINY:
		out["mutiny_ready_after"] = false
	if kind == K_STORM or kind == K_CALM or kind == K_LOST:
		if kind == K_STORM:
			_restore_storm_wave()
		else:
			_restore_sky()
	if visuals != null:
		visuals.clear_event()
	_active_kind = 0
	_active = {}
	_window = 0.0
	_active_elapsed = 0.0
	_unlock_time_scale()
	_last_result = out.duplicate(true)
	if bool(out.get("missed", false)):
		event_missed.emit(event, out)
	else:
		event_settled.emit(event, out)
	if str(out.get("text", "")) != "":
		notice.emit(str(out.get("text", "")))
	return out.duplicate(true)


func resolve(choice: String = "", opts: Dictionary = {}) -> Dictionary:
	if _active_kind == 0:
		return {}
	var c := choice.to_lower()
	var kind := _active_kind
	var event := _active
	var st := _ship_state(opts.get("ship_state", {}) if typeof(opts.get("ship_state", {})) == TYPE_DICTIONARY else {})
	match kind:
		K_STORM:
			return _resolve_storm(c == "wrong" or c == "fail", event)
		K_SHOAL:
			return _resolve_shoal(c == "wrong" or c == "fail", event)
		K_CALM:
			return _resolve_calm(c == "wrong" or c == "fail", event)
		K_CURRENT:
			return _resolve_current(c == "wrong" or c == "fail", event)
		K_LOST:
			return _resolve_lost(c == "wrong" or c == "fail", event)
		K_PIRATE:
			return _resolve_pirate(c, event, st)
		K_MERCHANT:
			return _resolve_merchant(c, event, opts)
		K_DISCOVERY:
			return _resolve_discovery(c, event, st, opts)
		K_TREASURE:
			return _resolve_treasure(c, event, st, opts)
		K_MUTINY:
			return _resolve_mutiny(c, event, opts)
		K_YUAN_PATROL:
			return _resolve_patrol(c, event, st, opts)
		K_REFUGEE:
			return _resolve_refugee(c, event, opts)
		K_REQUISITION:
			return _resolve_requisition(c, event, opts)
		K_BLOCKADE:
			return _resolve_blockade(c, event, st, opts)
	return {}


func choose(choice: String = "", opts: Dictionary = {}) -> Dictionary:
	return resolve(choice, opts)


func settle_active(choice: String = "", opts: Dictionary = {}) -> Dictionary:
	return resolve(choice, opts)


func _resolve_storm(wrong: bool, event: Dictionary) -> Dictionary:
	var sev := float(event.get("severity", 0.7))
	var fleet := get_node_or_null("/root/Fleet")
	var armor := float(fleet.call("armor_damage_reduction")) if fleet != null and fleet.has_method("armor_damage_reduction") else 1.0
	var seam := float(fleet.call("seam_damage_reduction")) if fleet != null and fleet.has_method("seam_damage_reduction") else 1.0
	var res := _result_base(K_STORM, "wrong" if wrong else "correct", event)
	res["severity"] = sev
	if not wrong:
		var dmg := _damage_ships(3.6 * sev * armor * seam)
		_morale_add(-1)
		res["hull_damage"] = dmg
		res["cargo_lost"] = {}
		res["morale_delta"] = -1
		res["fragile_loss"] = 0
	else:
		var dmg2 := _damage_ships(12.0 * sev * armor * seam)
		var lost := _lose_fragile(sev, seam)
		_morale_add(-int(8.0 * sev))
		res["hull_damage"] = dmg2
		res["cargo_lost"] = lost
		res["morale_delta"] = -int(8.0 * sev)
		res["fragile_loss"] = _dict_sum(lost)
	return _finish(res)


func _lose_fragile(sev: float, seam: float) -> Dictionary:
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null:
		return {}
	var crew = get_node_or_null("/root/Crew")
	var crew_factor := 1.0
	if crew != null and crew.has_method("cargo_loss_factor"):
		crew_factor = float(crew.call("cargo_loss_factor"))
	var gm := get_node_or_null("/root/GameManager")
	var lost := {}
	var ships = fleet.get("ships")
	if not (ships is Array):
		return lost
	for s in ships:
		var cargo = s.get("cargo", {}) if s is Dictionary else {}
		if not (cargo is Dictionary):
			continue
		for gid in (cargo as Dictionary).keys():
			var entry = (cargo as Dictionary)[gid]
			var q := int(entry.get("qty", 0)) if entry is Dictionary else 0
			if q <= 0:
				continue
			var frag := 0.0
			if gm != null and gm.has_method("get_good_by_id"):
				var gd: Dictionary = gm.call("get_good_by_id", str(gid))
				frag = float(gd.get("fragile", 0.0))
			if frag <= 0.0:
				continue
			var l := int(ceil(float(q) * frag * sev * 0.5 * crew_factor * seam))
			l = mini(l, q)
			if l > 0:
				if fleet.has_method("remove_cargo"):
					fleet.call("remove_cargo", str(gid), l, -1)
				lost[str(gid)] = int(lost.get(str(gid), 0)) + l
	return lost


func _dict_sum(d: Dictionary) -> int:
	var n := 0
	for k in d.keys():
		n += int(d[k])
	return n


func _resolve_shoal(wrong: bool, event: Dictionary) -> Dictionary:
	var res := _result_base(K_SHOAL, "wrong" if wrong else "correct", event)
	if not wrong:
		var used := _consume_supply_days(0.1)
		res["hull_damage"] = 0.0
		res["morale_delta"] = 0
		res["supply_days"] = 0.1
		res["supplies_used"] = used
		res["progress_mult"] = 0.78
	else:
		var fleet := get_node_or_null("/root/Fleet")
		var armor := float(fleet.call("armor_damage_reduction")) if fleet != null and fleet.has_method("armor_damage_reduction") else 1.0
		var seam := float(fleet.call("seam_damage_reduction")) if fleet != null and fleet.has_method("seam_damage_reduction") else 1.0
		var dmg := _damage_ships(5.0 * armor * seam)
		_morale_add(-3)
		res["hull_damage"] = dmg
		res["morale_delta"] = -3
		res["progress_mult"] = 0.35
		res["speed_mult"] = 0.35
		res["speed_penalty_sec"] = 15.0
		res["speed_penalty"] = {"mult": 0.35, "seconds": 15.0}
	return _finish(res)


func _resolve_calm(wrong: bool, event: Dictionary) -> Dictionary:
	var res := _result_base(K_CALM, "wrong" if wrong else "correct", event)
	if not wrong:
		var used := _consume_supply_days(0.35)
		_morale_add(1)
		res["supply_days"] = 0.35
		res["supplies_used"] = used
		res["morale_delta"] = 1
		res["delay"] = 0.35
	else:
		var used2 := _consume_supply_days(1.0)
		res["supply_days"] = 1.0
		res["supplies_used"] = used2
		res["morale_delta"] = 0
		res["delay"] = 1
		res["speed_mult"] = 0.35
		res["speed_penalty_sec"] = 20.0
		res["speed_penalty"] = {"mult": 0.35, "seconds": 20.0}
	return _finish(res)


func _resolve_current(wrong: bool, event: Dictionary) -> Dictionary:
	var res := _result_base(K_CURRENT, "wrong" if wrong else "correct", event)
	if not wrong:
		_morale_add(1)
		res["speed_mult"] = 1.45
		res["speed_boost_sec"] = 30.0
		res["bonus_days"] = 0.5
		res["morale_delta"] = 1
		res["hold_time"] = _current_hold
	else:
		res["morale_delta"] = 0
		res["speed_mult"] = 1.0
	return _finish(res)


func _resolve_lost(wrong: bool, event: Dictionary) -> Dictionary:
	var res := _result_base(K_LOST, "wrong" if wrong else "correct", event)
	if not wrong:
		_morale_add(-1)
		res["morale_delta"] = -1
		res["progress_delta_days"] = 0.0
		res["aligned_hold"] = _aligned_hold
	else:
		_morale_add(-3)
		res["morale_delta"] = -3
		res["progress_delta_days"] = -0.55
		res["progress_mult"] = 0.45
		if ctx.has("host"):
			var host = ctx.get("host")
			if host != null and is_instance_valid(host) and host.has_method("apply_event_progress"):
				host.call("apply_event_progress", -0.55)
	return _finish(res)


func _resolve_pirate(c: String, event: Dictionary, _st: Dictionary) -> Dictionary:
	if c in ["fight", "engage", "battle"]:
		return _pirate_battle(_st)
	if c in ["wrong", "caught", "hard_evade", "hard"]:
		var fleet := get_node_or_null("/root/Fleet")
		var res := _result_base(K_PIRATE, "wrong", event)
		if fleet != null:
			var w := int(fleet.get("water"))
			var f := int(fleet.get("food"))
			fleet.set("water", maxi(0, w - 15))
			fleet.set("food", maxi(0, f - 15))
		_morale_add(-3)
		res["water_delta"] = -15
		res["food_delta"] = -15
		res["morale_delta"] = -3
		res["contact_cooldown_sec"] = 30.0
		res["outcome"] = "hard_evade" if c in ["hard_evade", "hard"] else "caught"
		if c in ["hard_evade", "hard"]:
			res["copy"] = _copy_for(K_PIRATE, "correct")
			res["text"] = _copy_for(K_PIRATE, "correct")
		return _finish(res)
	var ok := _result_base(K_PIRATE, "correct", event)
	ok["outcome"] = "evade"
	ok["contact_cooldown_sec"] = 30.0
	ok["safe_distance_m"] = 520.0
	return _finish(ok)


func _pirate_battle(st: Dictionary) -> Dictionary:
	var kind := _active_kind
	var event := _active.duplicate(true)
	var req := {
		"event": "pirate",
		"kind": kind,
		"power": int(round(_rng.randf_range(180.0, 520.0))),
		"enemy": [{"type": "pirate_boat", "count": 2, "hull_hp": 100.0}],
		"source": {"scene": "Sea3DEventDirector", "event": "pirate"},
		"position": _state_pos(st),
	}
	battle_requested.emit(req)
	var res := _result_base(kind, "battle", event)
	res["outcome"] = "battle"
	res["battle_request"] = req
	res["copy"] = _copy_for(kind, "appear")
	res["text"] = ""
	return _finish(res)


func _resolve_merchant(c: String, event: Dictionary, opts: Dictionary) -> Dictionary:
	if c in ["miss", "ignore", "leave", "pass"]:
		var miss := _result_base(K_MERCHANT, "miss", event)
		miss["outcome"] = "ignore"
		miss["supplies_delta"] = 0
		return _finish(miss)
	var choice := c
	if choice == "" or choice == "correct":
		choice = str(opts.get("action", ""))
	if choice == "" or choice == "correct":
		if event.has("good_id") or event.has("offer") and str(event.get("offer", "")) != "rumor":
			choice = "sell" if int(_merchant_offer_qty(event, "sell")) > 0 else "rumor"
		else:
			choice = "rumor"
	var res := _result_base(K_MERCHANT, "correct", event)
	res["action"] = choice
	var fleet := get_node_or_null("/root/Fleet")
	var gs := get_node_or_null("/root/GameState")
	match choice:
		"rumor", "ask", "deal", "trade":
			var port := str(event.get("rumor_port", opts.get("rumor_port", "")))
			var good := str(event.get("rumor_good", opts.get("rumor_good", "")))
			var rate := float(event.get("rumor_rate", opts.get("rumor_rate", 1.0)))
			if (port == "" or good == "") and event.has("good_id"):
				pass
			if port != "" and good != "" and gs != null and gs.has_method("note_rumor"):
				gs.call("note_rumor", port, good, rate)
				res["rumor"] = {"port": port, "good": good, "rate": rate}
			res["outcome"] = "correct"
		"supply", "water", "resupply":
			if gs != null and gs.has_method("spend_money"):
				var ok := bool(gs.call("spend_money", 120))
				if ok and fleet != null:
					fleet.set("water", int(fleet.get("water")) + 80)
					fleet.set("food", int(fleet.get("food")) + 80)
					res["water_delta"] = 80
					res["food_delta"] = 80
					res["money_delta"] = -120
					res["outcome"] = "correct"
				else:
					res["outcome"] = "insufficient"
					res["copy"] = ""
					res["text"] = ""
			else:
				res["outcome"] = "insufficient"
		"sell":
			var gid := str(event.get("good_id", opts.get("good_id", "")))
			var qty := int(event.get("qty", opts.get("qty", 0)))
			var unit := int(event.get("sell_price", event.get("unit_price", opts.get("unit_price", 0))))
			if fleet != null and gid != "" and qty > 0:
				var have := int(fleet.call("cargo_qty", gid, -1))
				var n := mini(qty, have)
				if n > 0 and bool(fleet.call("remove_cargo", gid, n, -1)):
					var gain := n * unit
					if gs != null and gs.has_method("add_money"):
						gs.call("add_money", gain)
					res["good_id"] = gid
					res["qty"] = n
					res["money_delta"] = gain
					res["outcome"] = "correct"
				else:
					res["outcome"] = "no_cargo"
		"buy":
			var gid_b := str(event.get("good_id", opts.get("good_id", "")))
			var qty_b := int(event.get("qty", opts.get("qty", 0)))
			var unit_b := int(event.get("buy_price", event.get("unit_price", opts.get("unit_price", 0))))
			if fleet != null and gid_b != "" and qty_b > 0:
				var cost := qty_b * unit_b
				if gs != null and bool(gs.call("spend_money", cost)):
					var idx := int(fleet.call("add_cargo", gid_b, qty_b, float(unit_b) * 0.95, -1))
					res["good_id"] = gid_b
					res["qty"] = qty_b
					res["money_delta"] = -cost
					res["outcome"] = "correct"
				else:
					res["outcome"] = "insufficient"
	return _finish(res)


func _merchant_offer_qty(ev: Dictionary, _mode: String) -> int:
	return int(ev.get("qty", 0))


func _resolve_discovery(c: String, event: Dictionary, _st: Dictionary, _opts: Dictionary) -> Dictionary:
	if c in ["miss", "bypass", "wrong", "ignore", "away"]:
		var res := _result_base(K_DISCOVERY, "miss", event)
		res["outcome"] = "bypass" if c != "away" else "away"
		res["recorded"] = false
		res["missed"] = true
		return _finish(res)
	var did := str(event.get("discovery_id", event.get("id", "")))
	var gs := get_node_or_null("/root/GameState")
	var gm := get_node_or_null("/root/GameManager")
	var res_ok := _result_base(K_DISCOVERY, "correct", event)
	res_ok["discovery_id"] = did
	res_ok["recorded"] = false
	if gm != null and gm.has_method("advance_days"):
		gm.call("advance_days", 1)
	res_ok["days_elapsed"] = 1
	if gs != null and gs.has_method("record_discovery") and did != "":
		res_ok["recorded"] = bool(gs.call("record_discovery", did))
	if gs != null and gs.has_method("add_fame"):
		var d := {}
		if gm != null and gm.has_method("get_discovery_by_id"):
			d = gm.call("get_discovery_by_id", did)
		var reward := int(d.get("value", 0)) / 10 if int(d.get("value", 0)) > 0 else 0
		if reward > 0:
			gs.call("add_fame", reward)
			res_ok["fame_delta"] = reward
	return _finish(res_ok)


func _resolve_treasure(c: String, event: Dictionary, _st: Dictionary, _opts: Dictionary) -> Dictionary:
	if c in ["miss", "bypass", "wrong", "ignore", "away"]:
		var res := _result_base(K_TREASURE, "miss", event)
		res["outcome"] = "bypass" if c != "away" else "away"
		res["found"] = false
		res["missed"] = true
		return _finish(res)
	var tid := str(event.get("treasure_id", event.get("id", "")))
	var gm := get_node_or_null("/root/GameManager")
	var gs := get_node_or_null("/root/GameState")
	var ok := _result_base(K_TREASURE, "correct", event)
	ok["treasure_id"] = tid
	ok["found"] = false
	if gm != null and gm.has_method("advance_days"):
		gm.call("advance_days", 1)
	ok["days_elapsed"] = 1
	if gs != null and gs.has_method("find_treasure_lead") and tid != "":
		ok["found"] = bool(gs.call("find_treasure_lead", tid))
	if not ok["found"] and gs != null and gs.has_method("add_treasure") and tid != "" and not bool(gs.call("has_treasure", tid)):
		ok["found"] = bool(gs.call("add_treasure", tid))
	return _finish(ok)


func _resolve_mutiny(c: String, event: Dictionary, opts: Dictionary) -> Dictionary:
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null:
		return {}
	var choice := c
	if choice == "" or choice == "correct":
		choice = "bribe"
	if choice == "wrong":
		choice = "suppress"
	var r: Dictionary = fleet.call("resolve_mutiny", choice)
	var res := _result_base(K_MUTINY, "correct", event)
	res["choice"] = choice
	res["mutiny"] = r
	res["outcome"] = str(r.get("outcome", ""))
	res["morale_delta"] = int(r.get("morale", int(fleet.get("morale")))) - int(opts.get("morale_before", int(r.get("morale", 0))))
	res["paid"] = int(r.get("paid", 0))
	res["crew_lost"] = int(r.get("crew_lost", 0))
	res["cargo_lost"] = r.get("cargo_lost", {})
	if res["outcome"] == "suppress_fail" or choice == "wrong":
		res = _result_base(K_MUTINY, "wrong", event)
		res["choice"] = "suppress"
		res["mutiny"] = r
		res["outcome"] = str(r.get("outcome", "suppress_fail"))
		res["paid"] = int(r.get("paid", 0))
		res["crew_lost"] = int(r.get("crew_lost", 0))
		res["cargo_lost"] = r.get("cargo_lost", {})
	elif res["outcome"] == "bribe":
		res["outcome"] = "bribe_ok"
	elif res["outcome"] == "dismiss":
		res["outcome"] = "dismiss_ok"
	elif res["outcome"] == "suppress_ok":
		res["outcome"] = "suppress_ok"
	return _finish(res)


func _resolve_patrol(c: String, event: Dictionary, _st: Dictionary, _opts: Dictionary) -> Dictionary:
	if c in ["fight", "engage", "battle"]:
		return _patrol_battle(_st)
	if c in ["flee", "escape", "run"]:
		var esc := _result_base(K_YUAN_PATROL, "correct", event)
		esc["outcome"] = "escaped"
		esc["settled_war_event"] = false
		esc["settles"] = false
		return _finish(esc)
	var fleet := get_node_or_null("/root/Fleet")
	var gs := get_node_or_null("/root/GameState")
	var voy := get_node_or_null("/root/Voyage")
	var contraband := 0
	if gs != null and gs.has_method("contraband_units"):
		contraband = int(gs.call("contraband_units"))
	var wrong := contraband > 0
	var res := _result_base(K_YUAN_PATROL, "wrong" if wrong else "correct", event)
	res["contraband_books"] = contraband
	res["fine"] = 0
	res["confiscated"] = 0
	if wrong:
		var money := int(gs.get("money")) if gs != null else 0
		var fine := mini(400, maxi(60, int(float(money) * 0.2)))
		fine = mini(fine, money)
		if gs != null:
			if gs.has_method("add_money"):
				gs.call("add_money", -fine)
			if gs.has_method("confiscate_contraband"):
				var conf = gs.call("confiscate_contraband")
				if conf is int:
					res["confiscated"] = conf
				elif conf is Dictionary:
					res["confiscated"] = int(conf.get("units", 0))
		_morale_add(-6)
		res["fine"] = fine
		res["money_delta"] = -fine
		res["morale_delta"] = -6
		res["outcome"] = "submitted_contraband"
	else:
		_morale_add(-2)
		res["morale_delta"] = -2
		res["outcome"] = "submitted"
	res["settled_war_event"] = true
	res["settles"] = true
	if voy != null and voy.has_method("settle_war_event"):
		voy.call("settle_war_event", K_YUAN_PATROL)
	return _finish(res)


func _patrol_battle(st: Dictionary) -> Dictionary:
	var event := _active.duplicate(true)
	var req := {
		"event": "yuan_patrol",
		"kind": K_YUAN_PATROL,
		"power": int(round(_rng.randf_range(320.0, 760.0))),
		"enemy": [PATROL_ENEMY.duplicate(true)],
		"source": {"scene": "SeaChart", "event": "yuan_patrol"},
		"position": _state_pos(st),
	}
	battle_requested.emit(req)
	var res := _result_base(K_YUAN_PATROL, "battle", event)
	res["outcome"] = "battle"
	res["battle_request"] = req
	res["settled_war_event"] = false
	res["copy"] = _copy_for(K_YUAN_PATROL, "appear")
	res["text"] = ""
	return _finish(res)


func _resolve_refugee(c: String, event: Dictionary, opts: Dictionary) -> Dictionary:
	var choice := c
	if choice == "" or choice == "correct":
		choice = str(opts.get("action", "take"))
	if choice == "wrong":
		choice = "pass"
	var fleet := get_node_or_null("/root/Fleet")
	var gs := get_node_or_null("/root/GameState")
	var res := _result_base(K_REFUGEE, "correct", event)
	res["choice"] = choice
	if choice in ["take", "rescue", "accept"]:
		if fleet != null:
			var w := int(fleet.get("water"))
			var f := int(fleet.get("food"))
			var dw := int(ceil(float(w) * 0.2))
			var df := int(ceil(float(f) * 0.2))
			fleet.set("water", maxi(0, w - dw))
			fleet.set("food", maxi(0, f - df))
			res["water_delta"] = -mini(dw, w)
			res["food_delta"] = -mini(df, f)
		_morale_add(3)
		if gs != null and gs.has_method("add_fame"):
			gs.call("add_fame", 4)
		res["fame_delta"] = 4
		res["morale_delta"] = 3
		res["outcome"] = "take"
	elif choice in ["share", "give"]:
		if fleet != null:
			var w2 := int(fleet.get("water"))
			var f2 := int(fleet.get("food"))
			var dw2 := int(ceil(float(w2) * 0.1))
			var df2 := int(ceil(float(f2) * 0.1))
			fleet.set("water", maxi(0, w2 - dw2))
			fleet.set("food", maxi(0, f2 - df2))
			res["water_delta"] = -mini(dw2, w2)
			res["food_delta"] = -mini(df2, f2)
		if gs != null and gs.has_method("add_fame"):
			gs.call("add_fame", 1)
		res["fame_delta"] = 1
		res["morale_delta"] = 0
		res["outcome"] = "share"
	else:
		_morale_add(-3)
		res["outcome"] = "pass"
		res["morale_delta"] = -3
		res["copy"] = _copy_for(K_REFUGEE, "wrong")
		res["text"] = _copy_for(K_REFUGEE, "wrong")
	return _finish(res)


func _requisition_bribe_cost() -> int:
	var gs := get_node_or_null("/root/GameState")
	var money := int(gs.get("money")) if gs != null else 0
	return maxi(100, int(float(money) * 0.15))


func _resolve_requisition(c: String, event: Dictionary, opts: Dictionary) -> Dictionary:
	var fleet := get_node_or_null("/root/Fleet")
	var gs := get_node_or_null("/root/GameState")
	var voy := get_node_or_null("/root/Voyage")
	var choice := c
	if choice == "" or choice == "correct":
		choice = "bribe"
	var res := _result_base(K_REQUISITION, "correct", event)
	res["choice"] = choice
	if choice in ["evade", "escape"]:
		res["outcome"] = "evaded"
		res["settled_war_event"] = false
		res["clear_ship"] = true
		return _finish(res)
	if choice in ["surrender", "give", "ship"]:
		var ships: Array = fleet.get("ships") if fleet != null else []
		if ships.size() > 1:
			var idx := 0
			var lowest := 1e18
			for i in range(ships.size()):
				var cap := float(fleet.call("ship_capacity", i)) if fleet.has_method("ship_capacity") else 0.0
				if cap < lowest:
					lowest = cap
					idx = i
			ships.remove_at(idx)
			if gs != null and gs.has_method("add_fame"):
				gs.call("add_fame", 6)
			_morale_add(-4)
			res["outcome"] = "surrender"
			res["ship_lost_index"] = idx
			res["fame_delta"] = 6
			res["morale_delta"] = -4
			if voy != null and voy.has_method("settle_war_event"):
				voy.call("settle_war_event", K_REQUISITION)
			res["settled_war_event"] = true
			return _finish(res)
		res["outcome"] = "surrender_no_second_ship"
		res["settled_war_event"] = false
		return _finish(res)
	if choice in ["bribe", "pay"]:
		var cost := _requisition_bribe_cost()
		var money := int(gs.get("money")) if gs != null else 0
		if cost > money:
			choice = "flee"
		else:
			if gs != null and gs.has_method("spend_money"):
				gs.call("spend_money", cost)
			res["outcome"] = "bribed"
			res["paid"] = cost
			res["money_delta"] = -cost
			if voy != null and voy.has_method("settle_war_event"):
				voy.call("settle_war_event", K_REQUISITION)
			res["settled_war_event"] = true
			return _finish(res)
	if choice in ["flee", "wrong", "run", "fail"]:
		return _requisition_flee(choice == "wrong" or choice == "fail", event)
	return _finish(res)


func _requisition_flee(force_fail: bool, event: Dictionary) -> Dictionary:
	var fleet := get_node_or_null("/root/Fleet")
	var gs := get_node_or_null("/root/GameState")
	var voy := get_node_or_null("/root/Voyage")
	var speed := float(fleet.call("fleet_speed")) if fleet != null and fleet.has_method("fleet_speed") else 60.0
	var chance := clampf(speed / 240.0, 0.2, 0.85)
	var succeed := false if force_fail else _rng.randf() < chance
	if succeed:
		var res := _result_base(K_REQUISITION, "correct", event)
		res["choice"] = "flee"
		res["outcome"] = "fled"
		res["flee_chance"] = chance
		res["settled_war_event"] = false
		return _finish(res)
	var bad := _result_base(K_REQUISITION, "wrong", event)
	bad["choice"] = "flee"
	bad["outcome"] = "flee_failed"
	bad["flee_chance"] = chance
	var money := int(gs.get("money")) if gs != null else 0
	var fine: int = mini(maxi(80, int(float(money) * 0.25)), money)
	if gs != null:
		if gs.has_method("add_money"):
			gs.call("add_money", -fine)
		if gs.has_method("add_fame"):
			gs.call("add_fame", -4)
	_morale_add(-5)
	bad["fine"] = fine
	bad["money_delta"] = -fine
	bad["fame_delta"] = -4
	bad["morale_delta"] = -5
	if voy != null and voy.has_method("settle_war_event"):
		voy.call("settle_war_event", K_REQUISITION)
	bad["settled_war_event"] = true
	return _finish(bad)


func _symbolic_pos(st: Dictionary) -> Vector3:
	return _state_pos(st)


func _resolve_blockade(c: String, event: Dictionary, st: Dictionary, opts: Dictionary) -> Dictionary:
	if c in ["battle", "engage", "fight"]:
		return _blockade_battle(st)
	if c in ["yield", "turn_back", "yield_turn", "retreat"]:
		var y := _result_base(K_BLOCKADE, "turn_back", event)
		y["outcome"] = "turn_back"
		y["ship_lost"] = 0
		y["cargo_lost"] = {}
		y["preserved"] = true
		return _finish(y)
	if c in ["lose", "wrong", "fail"]:
		var l := _result_base(K_BLOCKADE, "wrong", event)
		l["outcome"] = "lose"
		l["battle_result"] = "lose"
		l["ship_lost"] = 0
		return _finish(l)
	return _blockade_win(event, opts)


func _blockade_win(event: Dictionary, _opts: Dictionary) -> Dictionary:
	var pid := str(event.get("port_id", _active.get("port_id", "")))
	var fleet := get_node_or_null("/root/Fleet")
	var gs := get_node_or_null("/root/GameState")
	var eco := get_node_or_null("/root/Economy")
	var res := _result_base(K_BLOCKADE, "correct", event)
	res["port_id"] = pid
	res["outcome"] = "win"
	res["dock_open"] = true
	var qty_avail := int(fleet.call("cargo_qty", "grain", -1)) if fleet != null else 0
	var kept := 0
	if gs != null and gs.has_method("contract_kept"):
		kept = int(gs.call("contract_kept", "grain"))
	var sellable := maxi(0, qty_avail - kept)
	var cap := sellable
	if eco != null and eco.has_method("blockade_grain_cap"):
		cap = mini(sellable, int(eco.call("blockade_grain_cap", pid)))
	var qty := maxi(0, cap)
	var gold := 0
	if qty > 0 and fleet != null:
		if eco != null and eco.has_method("blockade_grain_unit"):
			gold = int(round(float(eco.call("blockade_grain_unit", pid)) * float(qty)))
		fleet.call("remove_cargo", "grain", qty, -1)
		if gs != null and gs.has_method("add_money"):
			gs.call("add_money", gold)
	var fame := mini(RUN_FAME_MAX, int(qty / RUN_FAME_PER))
	if fame > 0 and gs != null and gs.has_method("add_fame"):
		gs.call("add_fame", fame)
	res["grain_qty"] = qty
	res["money_gained"] = gold
	res["fame_delta"] = fame
	res["settled"] = true
	_blockade_used[pid] = true
	dock_opened.emit(pid)
	return _finish(res)


func _blockade_battle(st: Dictionary) -> Dictionary:
	var event := _active.duplicate(true)
	var pid := str(event.get("port_id", ""))
	var req := {
		"event": "blockade",
		"kind": K_BLOCKADE,
		"port_id": pid,
		"power": int(round(_rng.randf_range(320.0, 760.0))),
		"enemy": [
			{"type": "sea_falcon", "sprite": "yuan_patrol", "count": 1},
			{"type": "pirate_boat", "sprite": "yuan_patrol", "count": 2},
		],
		"source": {"scene": "Sea3DEventDirector", "event": "blockade", "port": pid},
		"position": _state_pos(st),
	}
	battle_requested.emit(req)
	var res := _result_base(K_BLOCKADE, "battle", event)
	res["outcome"] = "battle"
	res["battle_request"] = req
	res["copy"] = _copy_for(K_BLOCKADE, "appear")
	res["text"] = ""
	return _finish(res)


func _try_event_interact(kind: int, key: String, c: Dictionary) -> Dictionary:
	var st := _ship_state(c.get("ship_state", c))
	var dist := _event_distance(_merge_state(st, c))
	var gear := int(st.get("gear", 0))
	match kind:
		K_DISCOVERY:
			if key == "E" and dist <= 160.0 and gear == 0:
				return _interact_result(resolve("correct", {"ship_state": st}), "E")
		K_TREASURE:
			if key == "E" and dist <= 160.0 and gear == 0:
				return _interact_result(resolve("correct", {"ship_state": st}), "E")
		K_REFUGEE:
			if key == "E" and dist <= 160.0:
				var choice := str(c.get("refugee_choice", _pending_options.get("refugee_choice", "take")))
				return _interact_result(resolve(choice, {"ship_state": st}), "E")
		K_MERCHANT:
			if key == "F" and dist <= 175.0:
				var mchoice := str(c.get("merchant_choice", _pending_options.get("merchant_choice", "correct")))
				return _interact_result(resolve(mchoice, {"ship_state": st}), "F")
		K_YUAN_PATROL:
			if key == "F" and dist <= 180.0 and gear == 0:
				return _interact_result(resolve("submit", {"ship_state": st}), "F")
		K_REQUISITION:
			if key == "F" and dist <= 180.0:
				var rchoice := str(c.get("requisition_choice", _pending_options.get("requisition_choice", "correct")))
				return _interact_result(resolve(rchoice, {"ship_state": st}), "F")
		K_PIRATE:
			if key == "F" and dist <= 148.0:
				return _interact_result(_pirate_battle(st), "F")
		K_BLOCKADE:
			if key == "F" and dist <= 200.0:
				return _interact_result(_blockade_battle(st), "F")
		K_STORM:
			if key == "F" and bool(_pending_options.get("quick_resolve", false)):
				return _interact_result(resolve("correct", {"ship_state": st}), "F")
		K_SHOAL:
			if key == "F" and bool(_pending_options.get("quick_resolve", false)):
				return _interact_result(resolve("correct", {"ship_state": st}), "F")
		K_CURRENT:
			if key == "F" and bool(_pending_options.get("quick_resolve", false)):
				return _interact_result(resolve("correct", {"ship_state": st}), "F")
		K_CALM:
			if key == "F" and bool(_pending_options.get("quick_resolve", false)):
				return _interact_result(resolve("correct", {"ship_state": st}), "F")
		K_LOST:
			if key == "F" and bool(_pending_options.get("quick_resolve", false)):
				return _interact_result(resolve("correct", {"ship_state": st}), "F")
	return {}


func _interact_result(res: Dictionary, key: String) -> Dictionary:
	if res.is_empty():
		return {}
	var out := res.duplicate(true)
	out["handled"] = true
	out["key"] = key
	out["action"] = "interact"
	out["resolved"] = true
	return out


func select_nearest_event(events: Array, ship_pos = Vector3.ZERO, max_dist: float = 160.0) -> Dictionary:
	var best := {}
	var best_d := max_dist + 1.0
	var sp := _coerce_vec3(ship_pos)
	for raw in events:
		if not (raw is Dictionary):
			continue
		var ev: Dictionary = raw
		var ep = null
		if ev.has("anchor_world"):
			ep = ev.get("anchor_world")
		elif ev.has("world_pos"):
			ep = ev.get("world_pos")
		elif ev.has("position"):
			ep = ev.get("position")
		var d := float(ev.get("distance", ev.get("distance_m", 0.0)))
		if ep != null:
			d = sp.distance_to(_coerce_vec3(ep))
		if d <= max_dist and d < best_d:
			best_d = d
			best = ev
	return best


func _coerce_vec3(v) -> Vector3:
	if v is Vector3:
		return v
	if v is Vector2:
		return Vector3((v as Vector2).x, 0.0, (v as Vector2).y)
	return Vector3.ZERO


func context_interact(c: Dictionary = {}) -> Dictionary:
	var merged := _merge_context(c)
	var np = merged.get("nearby_port", ctx.get("nearby_port", null))
	var can_dock := bool(merged.get("can_dock", false))
	if np is Dictionary:
		can_dock = can_dock or bool((np as Dictionary).get("ok", false)) or bool((np as Dictionary).get("available", false))
	if not can_dock and merged.has("near_port_distance"):
		can_dock = float(merged.get("near_port_distance")) <= 80.0
	if can_dock:
		_dock_calls += 1
		var docked := {"action": "dock", "dock": true, "ok": true, "handled": true}
		if merged.has("dock") and merged.get("dock") is Callable:
			(merged.get("dock") as Callable).call()
		else:
			var host = ctx.get("host", null)
			if host != null and is_instance_valid(host):
				if host.has_method("trigger_dock"):
					host.call("trigger_dock", true)
				elif host.has_method("try_dock"):
					host.call("try_dock")
				elif host.has_method("dock_nearby"):
					host.call("dock_nearby")
		return docked
	if _active_kind != 0:
		var r := _try_event_interact(_active_kind, "E", merged)
		if not r.is_empty():
			return r
		# 事件尚未满足操作条件：仍返回当前事件状态
		if _active_kind in [K_DISCOVERY, K_TREASURE, K_REFUGEE]:
			var st := _ship_state(merged.get("ship_state", merged))
			return {"action": "context_event", "handled": true, "key": "E", "kind": _active_kind, "distance": _event_distance(_merge_state(st, merged)), "resolved": false}
	var events: Array = []
	if merged.has("events") and merged.get("events") is Array:
		events = merged.get("events")
	elif ctx.has("events") and ctx.get("events") is Array:
		events = ctx.get("events")
	if _active_kind != 0 and events.is_empty():
		events = [_active]
	var nearest := select_nearest_event(events, merged.get("ship_pos", merged.get("pos", merged.get("world_pos", Vector3.ZERO))))
	if not nearest.is_empty():
		var k := int(nearest.get("kind", 0))
		if k != 0:
			if k == _active_kind:
				var r2 := _try_event_interact(k, "E", merged)
				if not r2.is_empty():
					return r2
			else:
				var ev_res := _resolve_external_event(k, nearest, merged)
				if not ev_res.is_empty():
					return ev_res
		return {"action": "nearest_event", "handled": true, "event": nearest, "nearest": true, "resolved": false}
	return {"action": "none", "handled": false, "key": "E"}


func _resolve_external_event(kind: int, ev: Dictionary, c: Dictionary) -> Dictionary:
	match kind:
		K_REFUGEE:
			if _active_kind == 0:
				return {"action": "context_event", "handled": true, "key": "E", "kind": kind, "event": ev, "nearest": true}
		K_MERCHANT:
			return {"action": "context_event", "handled": true, "key": "E", "kind": kind, "event": ev, "nearest": true}
	return {"action": "nearest_event", "handled": true, "event": ev, "nearest": true}


func _merge_context(c: Dictionary) -> Dictionary:
	var out := ctx.duplicate(false)
	if c is Dictionary:
		for k in c.keys():
			out[k] = c[k]
	return out


func hail(c: Dictionary = {}) -> Dictionary:
	var merged := _merge_context(c)
	var st := _ship_state(merged.get("ship_state", merged))
	var state := _merge_state(st, merged)
	var dist := _event_distance(state)
	if _active_kind != 0 and _active_kind in [K_MERCHANT, K_YUAN_PATROL, K_REQUISITION]:
		if (merged.has("distance") or merged.has("event_distance") or _active.has("distance") or _active.has("distance_m") or _active.has("anchor_world") or merged.has("ship_state")):
			dist = _event_distance(state)
		else:
			dist = 0.0
		if dist <= 180.0 or (_active_kind == K_MERCHANT and dist <= 175.0):
			if _active_kind == K_YUAN_PATROL and int(state.get("gear", 0)) > 0:
				return {"action": "hail_blocked", "handled": true, "key": "F", "kind": _active_kind, "reason": "not_stopped", "distance": dist}
			var r := _try_event_interact(_active_kind, "F", merged)
			if not r.is_empty():
				return r
		return {"action": "hail_out_of_range", "handled": true, "key": "F", "kind": _active_kind, "distance": dist}
	if _active_kind != 0 and _active_kind == K_REFUGEE and (merged.get("context_key", "") == "F"):
		return {"action": "hail_refugee", "handled": true, "key": "F", "kind": K_REFUGEE}
	var nm = merged.get("nearby_merchant", ctx.get("nearby_merchant", null))
	var has_nm := false
	if nm is Dictionary:
		has_nm = bool((nm as Dictionary).get("ok", false)) or bool((nm as Dictionary).get("available", false)) or not (nm as Dictionary).is_empty()
	elif nm != null and nm != false:
		has_nm = true
	if has_nm:
		_hail_calls += 1
		if merged.has("hail") and merged.get("hail") is Callable:
			(merged.get("hail") as Callable).call()
		else:
			var host = ctx.get("host", null)
			if host != null and is_instance_valid(host):
				if host.has_method("_hail_merchant"):
					host.call("_hail_merchant", true)
				elif host.has_method("hail_nearby_merchant"):
					host.call("hail_nearby_merchant")
		return {"action": "hail", "hail": true, "ok": true, "handled": true, "key": "F"}
	return {"action": "hail_none", "handled": false, "key": "F"}


func _apply_control_key(keycode: int, state: Dictionary, merged: Dictionary) -> Dictionary:
	var kind := _active_kind
	if kind == K_MUTINY:
		_force_ship_gear(0)
		return {"action": "mutiny_blocked", "handled": true, "key": "blocked", "kind": K_MUTINY, "gear": 0, "resolved": false}
	var gear := int(state.get("gear", 0))
	var handled := false
	var action := ""
	match keycode:
		KEY_W:
			gear = mini(2, gear + 1)
			handled = true
			action = "sail_up"
		KEY_S:
			gear = maxi(0, gear - 1)
			handled = true
			action = "sail_down"
		KEY_A:
			handled = true
			action = "rudder_port"
		KEY_D:
			handled = true
			action = "rudder_starboard"
	if keycode in [KEY_W, KEY_S]:
		_force_ship_gear(gear)
		state["gear"] = gear
		if kind != 0:
			_active["gear"] = gear
	if handled:
		return {"action": action, "handled": true, "key": "control", "keycode": keycode, "gear": gear, "kind": kind}
	return {}


func handle_key(keycode: int, ship_state: Dictionary = {}, c: Dictionary = {}) -> Dictionary:
	var merged := _merge_context(c)
	var st := _ship_state(ship_state)
	if merged.has("ship_state") and merged.get("ship_state") is Dictionary:
		for k in (merged.get("ship_state") as Dictionary).keys():
			if not st.has(k) or (ship_state.is_empty()):
				st[k] = (merged.get("ship_state") as Dictionary)[k]
	if keycode in [KEY_W, KEY_S, KEY_A, KEY_D]:
		var r_ctl := _apply_control_key(keycode, st, merged)
		if not r_ctl.is_empty():
			return r_ctl
	var call_ctx := merged.duplicate(false)
	call_ctx["ship_state"] = _merge_state(st, merged)
	for k in ["gear", "distance", "event_distance", "sdf", "heading_rad", "heading_deg", "compass_bearing", "speed", "in_current_band", "in_band", "pos", "world_pos", "position", "ship_pos"]:
		if call_ctx["ship_state"].has(k):
			call_ctx[k] = call_ctx["ship_state"][k]
	if keycode == KEY_E:
		var rd := context_interact(call_ctx)
		return rd
	if keycode == KEY_F:
		if _active_kind in [K_STORM, K_SHOAL, K_CALM, K_CURRENT, K_LOST] and bool(_pending_options.get("quick_resolve", false)):
			var r_f := _try_event_interact(_active_kind, "F", call_ctx)
			if not r_f.is_empty():
				return r_f
		return hail(call_ctx)
	return {}


func handle_input(keycode: int, ship_state: Dictionary = {}, c: Dictionary = {}) -> Dictionary:
	return handle_key(keycode, ship_state, c)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var key := (event as InputEventKey).keycode
		if key in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_E, KEY_F] and _active_kind != 0:
			var r := handle_key(key, {}, {})
			if bool(r.get("handled", false)):
				get_viewport().set_input_as_handled()


func advance_day(days: int = 1) -> void:
	for _i in range(days):
		for kind in _cooldowns.keys():
			_cooldowns[kind] = maxi(0, int(_cooldowns[kind]) - 1)


func advance_days(days: int = 1) -> void:
	advance_day(days)


func begin_voyage() -> void:
	_cooldowns.clear()
	_blockade_used.clear()
	_shore_seen.clear()
	_entered_requisition = false
	_entered_pirate = false
	_entered_blockade = false
	_voyage_clock_hours = 0.0
	_natural_check_hours = 0.0
	_last_event_clock_hours = -1.0
	if _active_kind != 0:
		_force_abort_active()
	var voy := get_node_or_null("/root/Voyage")
	if voy != null and voy.has_method("begin_voyage"):
		voy.call("begin_voyage")


func _force_abort_active() -> void:
	if _active_kind == K_STORM:
		_restore_storm_wave()
	elif _active_kind in [K_CALM, K_LOST]:
		_restore_sky()
	if visuals != null:
		visuals.clear_event()
	_active_kind = 0
	_active = {}
	_active_elapsed = 0.0
	_unlock_time_scale()


func _game_hours_for(delta: float) -> float:
	var scale := maxf(time_scale, 0.1)
	return maxf(delta, 0.0) * scale * (24.0 / DAY_SECONDS_AT_1X)


func _resolve_target_port_distance(merged: Dictionary) -> float:
	var td = merged.get("target_port_distance", null)
	if (typeof(td) == TYPE_FLOAT or typeof(td) == TYPE_INT) and float(td) > 0.0:
		return float(td)
	var host = merged.get("host", ctx.get("host", null))
	var ship = merged.get("ship", ctx.get("ship", null))
	if host != null and is_instance_valid(host) and ship is Node3D:
		var pid := ""
		if host.has_method("get"):
			var hv = host.get("target_port_id")
			if hv != null:
				pid = str(hv)
		if pid != "":
			var streamer = host.get("streamer") if host.get("streamer") != null else null
			if streamer != null and is_instance_valid(streamer) and streamer.has_method("get_port"):
				var tp: Dictionary = streamer.call("get_port", pid)
				if not tp.is_empty():
					var dxz = tp.get("dock_xz", tp.get("world_xz", null))
					if dxz is Vector2:
						var sp: Vector3 = (ship as Node3D).global_position
						return Vector2(sp.x, sp.z).distance_to(dxz as Vector2)
	var pd = merged.get("port_distance", null)
	if (typeof(pd) == TYPE_FLOAT or typeof(pd) == TYPE_INT) and float(pd) > 0.0:
		return float(pd)
	return -1.0


func _is_in_target_berth(merged: Dictionary, target_dist: float) -> bool:
	if target_dist >= 0.0 and target_dist < BERTH_EXCLUDE_M:
		return true
	var to_id := str(merged.get("to_id", ""))
	var np = merged.get("nearby_port", ctx.get("nearby_port", {}))
	if np is Dictionary and bool((np as Dictionary).get("ok", false)):
		var nid := str((np as Dictionary).get("id", (np as Dictionary).get("port_id", "")))
		if nid != "" and (to_id == "" or nid == to_id):
			var nd = (np as Dictionary).get("dist_m", (np as Dictionary).get("dist", 0.0))
			if (typeof(nd) == TYPE_FLOAT or typeof(nd) == TYPE_INT) and float(nd) < BERTH_EXCLUDE_M:
				return true
	return false


func _maybe_natural_event(_delta: float, ship_state: Dictionary, game_hours: float) -> Dictionary:
	if not _check_autoloads():
		return {}
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null or not bool(fleet.get("at_sea")):
		_natural_check_hours = 0.0
		return {}
	if _last_event_clock_hours >= 0.0 and (_voyage_clock_hours - _last_event_clock_hours) < NATURAL_MIN_GAP_HOURS:
		_natural_check_hours = 0.0
		return {}
	_natural_check_hours += game_hours
	if _natural_check_hours < NATURAL_CHECK_HOURS:
		return {}
	_natural_check_hours -= NATURAL_CHECK_HOURS
	if _rng.randf() >= NATURAL_CHECK_CHANCE:
		return {}
	var merged := _merge_context(ship_state if ship_state is Dictionary else {})
	var eco := get_node_or_null("/root/Economy")
	var sea_id := str(merged.get("sea_id", ""))
	if sea_id == "" and eco != null:
		sea_id = str(eco.get("sea_here"))
	var from_id := str(merged.get("from_id", ""))
	if from_id == "":
		from_id = sea_id
	var to_id := str(merged.get("to_id", ""))
	if to_id == "":
		var host = merged.get("host", ctx.get("host", null))
		if host != null and is_instance_valid(host):
			var hv = host.get("target_port_id")
			if hv != null:
				to_id = str(hv)
	merged["from_id"] = from_id
	merged["to_id"] = to_id
	merged["sea_id"] = sea_id if sea_id != "" else from_id
	var target_dist := _resolve_target_port_distance(merged)
	merged["target_port_distance"] = target_dist
	if _is_in_target_berth(merged, target_dist):
		return {}
	if merged["sea_id"] != "" and eco != null:
		eco.set("sea_here", merged["sea_id"])
	return _trigger_staged_event(from_id, to_id, merged, target_dist)


func _trigger_staged_event(from_id: String, to_id: String, merged: Dictionary, port_dist: float) -> Dictionary:
	var fleet := get_node_or_null("/root/Fleet")
	if fleet == null:
		return {}
	if bool(fleet.call("mutiny_ready")):
		if can_trigger(K_MUTINY, merged):
			return start_event(K_MUTINY, {}, merged)
	if to_id != "" and not bool(_blockade_used.get(to_id, false)):
		var st_port := _war_status(to_id)
		if st_port == "besieged" and int(fleet.call("cargo_qty", "grain", -1)) > 0:
			if port_dist >= BERTH_EXCLUDE_M and port_dist <= 700.0:
				var bopts := merged.duplicate(true)
				bopts["port_id"] = to_id
				var b_chance := float(merged.get("blockade_chance", 0.4))
				var b_force := bool(merged.get("force_blockade", false))
				if (b_force or _rng.randf() < b_chance) and can_trigger(K_BLOCKADE, bopts):
					return start_event(K_BLOCKADE, {}, bopts)
	var war_ev := _roll_war_event(from_id, to_id, merged)
	if not war_ev.is_empty() and int(war_ev.get("kind", 0)) != 0:
		var wk := int(war_ev.get("kind", 0))
		if can_trigger(wk, merged):
			return start_event(wk, war_ev, merged)
	var reg_ev := _roll_regular_event(from_id, to_id, merged)
	if not reg_ev.is_empty() and int(reg_ev.get("kind", 0)) != 0:
		var rk := int(reg_ev.get("kind", 0))
		if can_trigger(rk, merged):
			return start_event(rk, reg_ev, merged)
	return {}


func step_day_advance(c: Dictionary = {}) -> Dictionary:
	var merged := _merge_context(c)
	advance_day(int(merged.get("days", 1)))
	if _active_kind != 0:
		return {}
	if not _check_autoloads():
		return {}
	var fleet := get_node("/root/Fleet")
	if not bool(fleet.get("at_sea")):
		return {}
	var port_dist := _resolve_target_port_distance(merged)
	merged["target_port_distance"] = port_dist
	if _is_in_target_berth(merged, port_dist):
		return {}
	var from_id := str(merged.get("from_id", ""))
	var to_id := str(merged.get("to_id", ""))
	var sea_id := str(merged.get("sea_id", ""))
	if sea_id != "":
		var eco0 := get_node_or_null("/root/Economy")
		if eco0 != null:
			eco0.set("sea_here", sea_id)
	return _trigger_staged_event(from_id, to_id, merged, port_dist)


func step_day_advance_hours(hours: float, c: Dictionary = {}) -> Dictionary:
	if hours < 24.0:
		return {}
	return step_day_advance(c)


func _roll_war_event(from_id: String, to_id: String, merged: Dictionary) -> Dictionary:
	var voy := get_node("/root/Voyage")
	var eco := get_node_or_null("/root/Economy")
	var fleet := get_node_or_null("/root/Fleet")
	var from_p := from_id
	var to_p := to_id
	if fleet != null and bool(fleet.get("at_sea")) and eco != null and str(eco.get("sea_here")) != "":
		from_p = str(eco.get("sea_here"))
		to_p = from_p
	if from_p == "" and to_p == "":
		if eco != null and str(eco.get("sea_here")) != "":
			from_p = str(eco.get("sea_here"))
			to_p = from_p
		else:
			return {}
	var now := _now_ym()
	var song_side := _is_song_side(from_p) if from_p != "" else false
	if from_p != to_p and to_p != "":
		song_side = song_side and _is_song_side(to_p)
	var yuan_side := false
	var war_zone := false
	for p in [from_p, to_p]:
		if p == "":
			continue
		var st := _war_status(p)
		if st == "fallen":
			yuan_side = true
			war_zone = true
		elif st == "besieged":
			war_zone = true
	if now >= "1276-01" and yuan_side and _rng.randf() < 0.06 and not bool(voy.call("war_event_settled", K_YUAN_PATROL)):
		var pe: Dictionary = voy.call("_yuan_patrol_event")
		if bool(merged.get("force_war", false)) or not bool(voy.call("war_event_settled", K_YUAN_PATROL)):
			return pe
	if now >= "1276-01" and war_zone and _rng.randf() < 0.05:
		return voy.call("_refugee_event")
	if now >= "1275-04" and song_side and _rng.randf() < 0.05 and not bool(voy.call("war_event_settled", K_REQUISITION)):
		return voy.call("_requisition_event")
	return {}


func _roll_regular_event(from_id: String, to_id: String, merged: Dictionary) -> Dictionary:
	var voy := get_node("/root/Voyage")
	var cal := get_node_or_null("/root/Calendar")
	var known := false
	if from_id != "" and to_id != "":
		known = bool(voy.call("is_known_route", from_id, to_id))
	var monsoon := 0.5
	if cal != null and cal.has_method("get_monsoon_strength"):
		monsoon = float(cal.call("get_monsoon_strength"))
	var open_disc := false
	if from_id != "" or to_id != "":
		var pool_d: Array = voy.call("_discovery_candidates", from_id, to_id)
		var pool_t: Array = voy.call("_treasure_candidates", from_id, to_id)
		open_disc = not pool_d.is_empty() or not pool_t.is_empty()
	else:
		open_disc = true
	var order := int(merged.get("order", Voyage.CourseOrder.RUMB))
	var w: Dictionary = voy.call("event_weights", order, monsoon, known, open_disc)
	var r := _rng.randf()
	var acc := 0.0
	for key in ["storm", "pirate", "calm", "current", "merchant"]:
		acc += float(w.get(key, 0.0))
		if r < acc:
			match key:
				"storm":
					return {"kind": K_STORM, "title": "风涛", "severity": _rng.randf_range(0.45, 1.0)}
				"pirate":
					return voy.call("pirate_sighting")
				"calm":
					return {"kind": K_CALM, "title": "无风带", "delay": 1}
				"current":
					return voy.call("_current_event", float(merged.get("bearing", 0.0)))
				"merchant":
					return voy.call("_merchant_event", from_id)
	acc += float(w.get("discovery", 0.0))
	if r < acc:
		if from_id != "" or to_id != "":
			var t: Dictionary = voy.call("_treasure_event", from_id, to_id)
			if int(t.get("kind", 0)) == K_TREASURE:
				return t
			var d: Dictionary = voy.call("_discovery_event", from_id, to_id)
			if int(d.get("kind", 0)) == K_DISCOVERY:
				return d
		return {}
	acc += float(w.get("shoal", 0.0))
	if r < acc:
		return {"kind": K_SHOAL, "title": "浅滩"}
	acc += float(w.get("lost", 0.0))
	if r < acc:
		if not known:
			return {"kind": K_LOST, "title": "迷航"}
	return {}


func get_state() -> Dictionary:
	var vs := {}
	if visuals != null:
		vs = visuals.get_visual_state()
	return {
		"active": _active_kind != 0,
		"kind": _active_kind,
		"kind_name": _kind_name(_active_kind) if _active_kind != 0 else "",
		"event": _active.duplicate(true),
		"elapsed": _active_elapsed,
		"window": _window,
		"time_scale": time_scale,
		"time_scale_locked": _scale_locked,
		"scale_before": _scale_before,
		"cooldowns": _cooldowns.duplicate(true),
		"wave_strength": get_wave_strength(),
		"storm_wave_applied": _storm_applied,
		"storm_touched": _storm_touched,
		"last_result": _last_result.duplicate(true),
		"visual": vs,
		"drifting": drift_owner_for("drifting_ship"),
		"refugee_sampan": drift_owner_for("refugee_sampan"),
		"wreckage": drift_owner_for("wreckage"),
		"dock_calls": _dock_calls,
		"hail_calls": _hail_calls,
		"blockade_used": _blockade_used.duplicate(true),
	}
