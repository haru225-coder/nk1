class_name SeaBattleBridge
## 3D 亲航遭遇与战后回流共享桥（海战方案 §2）。
## 入战：按海域风险 / 年代 / 名声 / 船队战力动态算敌我战力与敌船编组；
## 收战：胜局接回 SeaChart 的赏钱分账 + AfterAction + LandingRaid 正常清算链，
## 败局护航接任旗舰、无护航则送最近可达友港；全部只动既有账，不瞬移回写死的泉州。

const _Switches := preload("res://scripts/combat/CombatSwitches.gd")
const _Letterbox := preload("res://scripts/ui/CombatLetterbox.gd")
const _AfterAction := preload("res://scripts/combat/AfterAction.gd")
const _Landing := preload("res://scripts/combat/LandingRaid.gd")
const _CombatFx := preload("res://scripts/combat/CombatFx.gd")

const PIRATE_BASE := 220.0
const PATROL_BASE := 340.0
const PIRATE_MIN := 180.0
const PIRATE_MAX := 560.0
const PATROL_MIN := 320.0
const PATROL_MAX := 760.0
const PLAYER_POWER_MIN := 120.0
const FAME_MUL := 1.4
const FAME_CAP := 140.0
const FLEET_ADAPT_BASE := 0.75
const FLEET_ADAPT_DIV := 1200.0
const FLEET_ADAPT_MIN := 0.85
const FLEET_ADAPT_MAX := 1.35
const MAX_ON_FIELD := 8
const ESCORT_MAX := 3
const SEA_RISK_NEAR := 0.90
const SEA_RISK_MID := 1.10
const SEA_RISK_FAR := 1.28
const SEA_RISK_DEFAULT := 1.00
const NEAR_PORTS := ["xinghua", "xinghua_harbor", "quanzhou", "fuzhou", "zhangzhou", "wenzhou"]
const MID_PORTS := ["mingzhou", "penghu", "guangzhou", "ryukyu"]
const FAR_PORTS := ["jeju", "hakata", "kagoshima", "champa"]
const UNFRIENDLY_STATUSES := ["fallen", "closed"]
const COMBAT_FIRE_DELAY := 3.5
const ENEMY_SCALE_MIN := 0.8
const ENEMY_SCALE_MAX := 3.0
const PURSUIT_HIT_DMG := 5.0


# ── 单例与数据 ────────────────────────────────────────

static func _node(n: String) -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null(n)
	return null


static func _fleet() -> Node:
	return _node("Fleet")


static func _gs() -> Node:
	return _node("GameState")


static func _cal() -> Node:
	return _node("Calendar")


static func _econ() -> Node:
	return _node("Economy")


static func _gm() -> Node:
	return _node("GameManager")


static func _crew() -> Node:
	return _node("Crew")


## EscortWing / Voyage 直接写全局单例名，不能在 -s 探针的 preload 期先编译；运行时再取脚本。
static func _escort_script():
	var sc = load("res://scripts/combat/EscortWing.gd")
	return sc


static func max_on_field() -> int:
	var sc = _escort_script()
	if sc != null:
		var v = sc.get("MAX_ON_FIELD")
		if v != null:
			return int(v)
	return MAX_ON_FIELD


static func _escort_settle_note(data: Dictionary) -> String:
	if not (data.get("escort") is Dictionary):
		return ""
	var sc = _escort_script()
	if sc != null and sc.has_method("settle_note"):
		return str(sc.call("settle_note", data))
	return ""


static func _blockade_patrol() -> Array:
	var v := _node("Voyage")
	if v != null:
		var sc = v.get_script()
		if sc != null and sc.has_method("get_script_constant_map"):
			var cm = sc.call("get_script_constant_map")
			if cm is Dictionary and (cm as Dictionary).has("BLOCKADE_PATROL"):
				var val = (cm as Dictionary)["BLOCKADE_PATROL"]
				if val is Array:
					return val
	var sc2 = load("res://scripts/core/Voyage.gd")
	if sc2 != null and sc2.has_method("get_script_constant_map"):
		var cm2 = sc2.call("get_script_constant_map")
		if cm2 is Dictionary and (cm2 as Dictionary).has("BLOCKADE_PATROL"):
			var val2 = (cm2 as Dictionary)["BLOCKADE_PATROL"]
			if val2 is Array:
				return val2
	return []


static func _ports_list() -> Array:
	var gm := _gm()
	if gm != null:
		var pd = gm.get("ports_data")
		if pd is Dictionary:
			var arr = (pd as Dictionary).get("ports", [])
			if arr is Array:
				return arr
	var f := FileAccess.open("res://data/ports.json", FileAccess.READ)
	if f == null:
		return []
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		var arr2 = (d as Dictionary).get("ports", [])
		if arr2 is Array:
			return arr2
	return []


static func _port_def(port_id: String) -> Dictionary:
	for p in _ports_list():
		if p is Dictionary and str((p as Dictionary).get("id", "")) == port_id:
			return p
	return {}


static func _port_name(port_id: String) -> String:
	var gm := _gm()
	if gm != null and gm.has_method("get_port_name"):
		var nm := str(gm.call("get_port_name", port_id))
		if nm != "":
			return nm
	var p := _port_def(port_id)
	var nm2 := str(p.get("name", port_id))
	return nm2 if nm2 != "" else port_id


static func _good_name(gid: String) -> String:
	var gm := _gm()
	if gm != null and gm.has_method("get_good_name"):
		var nm := str(gm.call("get_good_name", gid))
		if nm != "":
			return nm
	return gid


static func _sea_here(context: Dictionary = {}) -> String:
	var key := str(context.get("sea_here", context.get("port", context.get("port_id", ""))))
	if key != "":
		return key
	var e := _econ()
	if e != null:
		var sh := str(e.get("sea_here"))
		if sh != "":
			return sh
	var gs := _gs()
	if gs != null:
		var lp := str(gs.get("last_port"))
		if lp != "":
			return lp
	return ""


static func _resolve_resume_port(context: Dictionary = {}) -> String:
	var sh := str(context.get("sea_here", context.get("port", context.get("port_id", ""))))
	if sh != "":
		return sh
	var e := _econ()
	if e != null:
		var eh := str(e.get("sea_here"))
		if eh != "":
			return eh
	var gs := _gs()
	if gs != null:
		return str(gs.get("last_port"))
	return ""


# ── 数值公式 ──────────────────────────────────────────

static func normalize_kind(kind_or_tag) -> String:
	var s := ""
	if kind_or_tag is Dictionary:
		var d = kind_or_tag
		s = str(d.get("kind", d.get("event", d.get("tag", d.get("type", "")))))
		if s == "":
			s = str(d.get("faction", ""))
	else:
		s = str(kind_or_tag)
	s = s.to_lower()
	if s.contains("blockade") or s.contains("run"):
		return "blockade"
	if s.contains("patrol") or s.contains("yuan"):
		return "yuan_patrol"
	return "pirate"


static func sea_risk_for(sea_or_port: String) -> float:
	if sea_or_port in NEAR_PORTS:
		return SEA_RISK_NEAR
	if sea_or_port in MID_PORTS:
		return SEA_RISK_MID
	if sea_or_port in FAR_PORTS:
		return SEA_RISK_FAR
	return SEA_RISK_DEFAULT


static func sea_zone_of(sea_or_port: String) -> String:
	if sea_or_port in NEAR_PORTS:
		return "near"
	if sea_or_port in MID_PORTS:
		return "middle"
	if sea_or_port in FAR_PORTS:
		return "far"
	return "unknown"


static func era_mul_for(year: int) -> float:
	if year <= 1273:
		return 1.00
	if year <= 1275:
		return 1.12
	if year <= 1277:
		return 1.25
	return 1.35


static func compute_player_power(fleet: Node = null) -> float:
	var f := fleet
	if f == null:
		f = _fleet()
	if f == null:
		return PLAYER_POWER_MIN
	var ships = f.get("ships")
	var total := 0.0
	if ships is Array:
		for s in ships:
			if not (s is Dictionary):
				continue
			var sd := s as Dictionary
			var type_id := str(sd.get("type", ""))
			var def: Dictionary = {}
			if f.has_method("ship_def"):
				var r = f.call("ship_def", type_id)
				if r is Dictionary:
					def = r
			var cannons := int(def.get("cannon_slots", 0))
			var dur := float(sd.get("durability", 0.0))
			var crew := int(sd.get("crew", 0))
			var armor := int(sd.get("armor_level", 1))
			total += dur * 0.5 + float(crew) * 4.0 + float(cannons) * 25.0 + float(armor) * 30.0
	return maxf(PLAYER_POWER_MIN, total)


static func _fame_now(context: Dictionary) -> float:
	if context.has("fame"):
		return maxf(0.0, float(context.get("fame", 0)))
	var gs := _gs()
	if gs != null:
		return maxf(0.0, float(int(gs.get("fame"))))
	return 0.0


static func _year_now(context: Dictionary) -> int:
	if context.has("year"):
		return int(context.get("year", 1255))
	var cal := _cal()
	if cal != null:
		return int(cal.get("year"))
	return 1255


static func compute_enemy_power(kind: String, sea_here: String, year: int, fame: int, player_power: float) -> float:
	var k := normalize_kind(kind)
	var base := PIRATE_BASE if k == "pirate" else PATROL_BASE
	var risk := sea_risk_for(sea_here)
	var era := era_mul_for(year)
	var fame_term := minf(FAME_CAP, float(maxi(0, fame)) * FAME_MUL)
	var adapt := clampf(FLEET_ADAPT_BASE + player_power / FLEET_ADAPT_DIV, FLEET_ADAPT_MIN, FLEET_ADAPT_MAX)
	var raw := (base * risk * era + fame_term) * adapt
	var lo := PIRATE_MIN if k == "pirate" else PATROL_MIN
	var hi := PIRATE_MAX if k == "pirate" else PATROL_MAX
	return clampf(raw, lo, hi)


# ── 入战规格 ──────────────────────────────────────────

static func _enemy_entries(kind: String, enemy_count: int) -> Array:
	if kind == "pirate":
		return [{"type": "pirate_boat", "count": enemy_count, "hull_hp": 100.0}]
	if kind == "blockade":
		var entries: Array = []
		var base_list = _blockade_patrol()
		if base_list is Array and not base_list.is_empty():
			for e in base_list:
				if e is Dictionary:
					var row: Dictionary = (e as Dictionary).duplicate(true)
					if not row.has("sprite"):
						row["sprite"] = "yuan_patrol"
					entries.append(row)
		else:
			entries.append({"type": "sea_falcon", "sprite": "yuan_patrol", "count": 1, "hull_hp": 120.0})
			entries.append({"type": "pirate_boat", "sprite": "yuan_patrol", "count": 2, "hull_hp": 100.0})
		return entries
	return [{"type": "sea_falcon", "sprite": "yuan_patrol", "count": 3, "hull_hp": 120.0}]


static func _enemy_total(entries: Array) -> int:
	var n := 0
	for e in entries:
		if e is Dictionary:
			n += maxi(1, int((e as Dictionary).get("count", 1)))
	return n


static func _guards_info(enemy_count: int, escort_n: int) -> Dictionary:
	var max_field := max_on_field()
	var escorts := clampi(escort_n, 0, ESCORT_MAX)
	var cap := maxi(0, max_field - 1 - enemy_count)
	escorts = mini(escorts, cap)
	var field_total := 1 + escorts + enemy_count
	return {
		"escort_max_on_field": max_field,
		"escort_cap": escorts,
		"field_total": field_total,
		"field_within_cap": field_total <= max_field,
		"enemy_count_within_cap": enemy_count <= max_field - 1,
		"v0928_8_first_round_zero_sink": true,
		"v0928_8_first_round_guard": true,
		"v0928_8_combat_fire_delay": COMBAT_FIRE_DELAY,
		"v0928_8_enemy_fire_stagger": true,
		"v0928_8_enemy_scale_min": ENEMY_SCALE_MIN,
		"v0928_8_enemy_scale_max": ENEMY_SCALE_MAX,
		"v0928_10_prize_naming": "enemy_name_add_ship_settle_prize",
		"v0928_10_prize_display_dup_marks": true,
	}


static func build_encounter_spec(kind_or_tag, context: Dictionary = {}) -> Dictionary:
	var kind := normalize_kind(kind_or_tag)
	var ctx := context.duplicate(true)
	var sea_here := _sea_here(ctx)
	var sea_name := str(ctx.get("sea_name", ""))
	if sea_name == "":
		sea_name = ("%s外海" % _port_name(sea_here)) if sea_here != "" else "外海"
	var year := _year_now(ctx)
	var fame := int(_fame_now(ctx))
	var player_power := float(ctx.get("player_power", compute_player_power()))
	var enemy_power := compute_enemy_power(kind, sea_here, year, fame, player_power)

	var enemy_count := 3
	var enemy_entries: Array = []
	if kind == "pirate":
		enemy_count = 2 if enemy_power < 300.0 else 3
		enemy_entries = _enemy_entries("pirate", enemy_count)
	elif kind == "blockade":
		enemy_entries = _enemy_entries("blockade", 3)
		enemy_count = _enemy_total(enemy_entries)
	else:
		enemy_entries = _enemy_entries("yuan_patrol", 3)
		enemy_count = 3

	var max_field := max_on_field()
	if enemy_count > max_field - 1:
		enemy_count = max_field - 1
		enemy_entries = _enemy_entries(kind, enemy_count)

	var fleet := _fleet()
	var escorts_avail := 0
	if fleet != null:
		var ships = fleet.get("ships")
		if ships is Array:
			escorts_avail = maxi(0, (ships as Array).size() - 1)
	var guard := _guards_info(enemy_count, mini(escorts_avail, ESCORT_MAX))

	var tag := str(kind_or_tag) if not (kind_or_tag is Dictionary) else kind
	var source: Dictionary = {}
	var raw_src = ctx.get("source", {})
	if raw_src is Dictionary:
		source = (raw_src as Dictionary).duplicate(true)
	if not source.has("scene"):
		source["scene"] = "open_sea_3d"
	source["event"] = kind
	source["port"] = sea_here
	if ctx.has("contact_id"):
		source["contact_id"] = str(ctx.get("contact_id"))
	elif not source.has("contact_id"):
		source["contact_id"] = ""

	var out := {
		"battle": true,
		"tag": tag,
		"kind": kind,
		"enemy_kind": kind,
		"enemy_power": enemy_power,
		"power": enemy_power,
		"player_power": player_power,
		"enemy_count": enemy_count,
		"enemy_entries": enemy_entries,
		"enemy": enemy_entries.duplicate(true),
		"sea_here": sea_here,
		"sea_port": sea_here,
		"sea_zone": sea_zone_of(sea_here),
		"sea_risk": sea_risk_for(sea_here),
		"era_mul": era_mul_for(year),
		"fame_term": minf(FAME_CAP, float(fame) * FAME_MUL),
		"fleet_adapt": clampf(FLEET_ADAPT_BASE + player_power / FLEET_ADAPT_DIV, FLEET_ADAPT_MIN, FLEET_ADAPT_MAX),
		"year": year,
		"fame": fame,
		"sea_name": sea_name,
		"source": source,
		"max_on_field": max_field,
		"escort_max_on_field": max_field,
		"escort_cap": int(guard.get("escort_cap", 0)),
		"field_total": int(guard.get("field_total", 0)),
		"first_round_zero_sink": true,
		"first_round_guard": true,
		"v0928_8": true,
		"v0928_8_first_round_zero_sink": true,
		"v0928_10": true,
		"v0928_10_prize_naming": "enemy_name_add_ship_settle_prize",
		"guards": guard,
	}
	if ctx.has("sea_seed"):
		out["sea_seed"] = ctx.get("sea_seed")
	if ctx.has("wind_bearing"):
		out["wind_bearing"] = ctx.get("wind_bearing")
	if ctx.has("wind_strength"):
		out["wind_strength"] = ctx.get("wind_strength")
	if ctx.has("water"):
		out["water"] = ctx.get("water")
	return out


## 规格 §2.3 入战别名：contact + 海域名等 → 可直接写 GameManager.pending_battle 的字典。
static func build_pending_battle(contact = {}, sea_here = "", sea_name = "", wind_bearing = 225.0, serial = 0) -> Dictionary:
	var ctx := {"sea_here": str(sea_here), "sea_name": str(sea_name), "wind_bearing": wind_bearing}
	var kind := normalize_kind(contact)
	if contact is Dictionary:
		var c = contact
		if c.has("contact_id") or c.has("id"):
			ctx["contact_id"] = str(c.get("contact_id", c.get("id", "")))
		if c.has("sea_seed"):
			ctx["sea_seed"] = c.get("sea_seed")
	ctx["sea_seed"] = int(ctx.get("sea_seed", 1255 + int(serial)))
	var spec := build_encounter_spec(kind, ctx)
	spec["serial"] = int(serial)
	return spec


# ── V0928-10 夺船入列 ─────────────────────────────────

## 夺船入列：存名沿用敌船名（单艘不编号；同名两艘以上由 Fleet.display_name 上屏加「・甲」「・乙」）。
## 不走 Fleet.prize_name；按战中船体余量折算耐久与水手（Fleet.settle_prize）。
static func register_prize_ship(type_id: String, ship_name: String = "", hull_frac: float = 1.0) -> Dictionary:
	var f := _fleet()
	if f == null or not f.has_method("add_ship"):
		return {"ok": false, "index": -1, "storage_name": "", "display_name": ""}
	var nm := ship_name.strip_edges()
	if nm == "" and f.has_method("ship_def"):
		var r = f.call("ship_def", type_id)
		if r is Dictionary:
			nm = str((r as Dictionary).get("name", ""))
	var ok := bool(f.call("add_ship", type_id, nm))
	if not ok:
		return {"ok": false, "index": -1, "storage_name": "", "display_name": ""}
	var ships = f.get("ships")
	var idx := (ships as Array).size() - 1 if ships is Array else -1
	if f.has_method("settle_prize"):
		f.call("settle_prize", idx, clampf(hull_frac, 0.0, 1.0))
	var dn := ""
	if f.has_method("display_name"):
		dn = str(f.call("display_name", idx))
	var stored := ""
	if ships is Array and idx >= 0 and idx < (ships as Array).size():
		stored = str(((ships as Array)[idx] as Dictionary).get("name", ""))
	return {"ok": true, "index": idx, "storage_name": stored, "display_name": dn}


# ── 胜局分账 ──────────────────────────────────────────

static func _phases_data() -> Dictionary:
	var f := FileAccess.open("res://data/combat_phases.json", FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


static func win_kind(data: Dictionary) -> String:
	var n: Dictionary = _Letterbox.fate_counts(data)
	var verdict := str(data.get("morale_verdict", ""))
	if int(n.get("struck", 0)) > 0 or verdict == "enemy_struck" or verdict == "enemy_broken":
		return "surrender"
	if bool(data.get("boarded", false)) or int(n.get("boarded", 0)) > 0 \
			or int(n.get("sunk", 0)) > 0 or int(n.get("burned", 0)) > 0:
		return ""
	return "fled" if int(n.get("fled", 0)) > 0 else ""


static func _spoil_by_outcome(data: Dictionary, fled_only: bool) -> int:
	var d := _phases_data()
	var spoil_cfg: Dictionary = d.get("spoil", {}) if d is Dictionary else {}
	var base: Array = spoil_cfg.get("base", []) if spoil_cfg is Dictionary else []
	if base.size() != 2:
		return int(randf_range(75, 300)) if fled_only else int(randf_range(150, 600))
	var lo := float(base[0])
	var hi := float(base[1])
	var by_fate: Dictionary = spoil_cfg.get("by_fate", {})
	var mul := func(fate: String, fallback: float) -> float:
		return float((by_fate.get(fate, {}) as Dictionary).get("mul", fallback))
	var n: Dictionary = _Letterbox.fate_counts(data)
	var verdict := str(data.get("morale_verdict", ""))
	var has_struck := int(n.get("struck", 0)) > 0 or verdict == "enemy_struck" or verdict == "enemy_broken"
	var has_boarded := bool(data.get("boarded", false)) or int(n.get("boarded", 0)) > 0
	var total := 0.0
	if has_struck:
		total = randf_range(lo, hi)
	elif fled_only:
		total = randf_range(lo, hi) * mul.call("fled", 0.5)
	elif has_boarded:
		total = 0.0
	else:
		total = randf_range(lo, hi) * mul.call("sunk", 0.333)
	if _Switches.on("crew_role_effects"):
		var crew := _crew()
		var lv := 0
		if crew != null and crew.has_method("level_of"):
			lv = int(crew.call("level_of", "zashi"))
		total *= 1.0 + float(spoil_cfg.get("zashi_spoil_mul_per_level", 0.1)) * float(lv)
	return maxi(0, int(round(total)))


static func _add_money(amount: int) -> void:
	if amount == 0:
		return
	var gs := _gs()
	if gs != null and gs.has_method("add_money"):
		gs.call("add_money", amount)


static func _add_fame(amount: int) -> Dictionary:
	if amount == 0:
		return {"gained": 0, "promoted": false, "title": {}}
	var gs := _gs()
	if gs != null and gs.has_method("add_fame"):
		var r = gs.call("add_fame", amount)
		if r is Dictionary:
			return r
	return {"gained": 0, "promoted": false, "title": {}}


static func _fleet_morale() -> int:
	var f := _fleet()
	return int(f.get("morale")) if f != null else 0


static func _set_fleet_morale(v: int) -> void:
	var f := _fleet()
	if f != null:
		f.set("morale", v)


static func _flagship_handoff() -> String:
	var f := _fleet()
	if f == null:
		return ""
	var ships = f.get("ships")
	if not (ships is Array) or (ships as Array).is_empty():
		return ""
	var arr := ships as Array
	if float((arr[0] as Dictionary).get("durability", 0.0)) > 0.0:
		return ""
	var next := -1
	for i in range(1, arr.size()):
		if float((arr[i] as Dictionary).get("durability", 0.0)) > 0.0:
			next = i
			break
	if next < 0:
		return ""
	var lost_name := str((arr[0] as Dictionary).get("name", "旗舰"))
	arr.remove_at(0)
	var gs := _gs()
	if gs != null:
		gs.set("berth_index", maxi(0, int(gs.get("berth_index")) - 1))
	var new_name := str((arr[0] as Dictionary).get("name", "护航船"))
	return "「%s」沉入海底，「%s」接任旗舰。" % [lost_name, new_name]


static func _default_choice_map(choices: Array) -> Dictionary:
	var chosen := {}
	for row in choices:
		if not (row is Dictionary):
			continue
		var key := str((row as Dictionary).get("key", ""))
		var opts = (row as Dictionary).get("options", [])
		var picked := ""
		if opts is Array:
			for o in opts:
				if o is Dictionary and bool((o as Dictionary).get("default", false)):
					picked = str((o as Dictionary).get("id", ""))
					break
			if picked == "" and not (opts as Array).is_empty() and (opts[0] is Dictionary):
				picked = str((opts[0] as Dictionary).get("id", ""))
		if key != "":
			chosen[key] = picked
	return chosen


## 落地一张战后收拾卡的选择：逐行照 AfterAction / LandingRaid 的算路真动全局并写札记。
static func apply_after_action(chosen: Dictionary, choices: Array, data: Dictionary, _context: Dictionary = {}) -> Dictionary:
	var notes := PackedStringArray()
	var money_total := 0
	var fame_total := 0
	var crew_added := 0
	var ships_drifted := 0
	var ship_added_name := ""
	var landing_res := {}
	var prize_choice: Array = []
	if choices is Array:
		prize_choice = (choices as Array).duplicate(true)
	var f := _fleet()
	for row in prize_choice:
		if not (row is Dictionary):
			continue
		var key := str((row as Dictionary).get("key", ""))
		var c := (row as Dictionary).duplicate(true)
		c["chosen"] = str(chosen.get(key, ""))
		if key == "landing":
			var lres: Dictionary = _Landing.layout(c, _total_crew(), _captain_power(), _morale_factor())
			if bool(lres.get("ok", false)):
				var lnote := _landing_settle(lres)
				if lnote != "":
					notes.append(lnote)
				money_total += maxi(0, int(lres.get("money", 0)))
				fame_total += int(lres.get("fame_gained", 0))
				landing_res = lres
			continue
		var r: Dictionary = _AfterAction.apply(c, "win", data)
		if not bool(r.get("ok", false)):
			continue
		var note := str(r.get("note", ""))
		if note != "":
			notes.append(note)
		var rmoney := int(r.get("money", 0))
		if rmoney != 0:
			_add_money(rmoney)
			money_total += rmoney
		var rfame := int(r.get("fame_gained", 0))
		if rfame != 0:
			var fr := _add_fame(rfame)
			fame_total += int(fr.get("gained", 0))
			if bool(fr.get("promoted", false)):
				notes.append("案册改题「%s」。" % str((fr.get("title", {}) as Dictionary).get("name", "")))
		var rc := int(r.get("crew_delta", 0))
		if rc > 0 and f != null and f.has_method("hire_crew"):
			var hired := int(f.call("hire_crew", rc))
			crew_added += hired if hired > 0 else rc
		var added_type := str(r.get("ship_added", ""))
		if added_type != "" and f != null:
			var nm := ""
			if f.has_method("ship_def"):
				var rr = f.call("ship_def", added_type)
				if rr is Dictionary:
					nm = str((rr as Dictionary).get("name", ""))
			if bool(f.call("add_ship", added_type, nm)):
				if f.has_method("settle_prize"):
					var ships = f.get("ships")
					var idx := (ships as Array).size() - 1 if ships is Array else -1
					f.call("settle_prize", idx, 1.0)
				ship_added_name = nm
		if str(r.get("pursuit_roll", "")) == "missed" and f != null:
			if f.has_method("damage_fleet"):
				f.call("damage_fleet", _AfterAction.pursuit_damage(data, PURSUIT_HIT_DMG))
		var drifted := int(r.get("boarded_drifted", 0))
		if drifted > 0 and f != null:
			var ships2 = f.get("ships")
			if ships2 is Array:
				for _i in drifted:
					if (ships2 as Array).size() > 1:
						(ships2 as Array).remove_at((ships2 as Array).size() - 1)
						ships_drifted += 1
	return {
		"ok": true,
		"notes": notes,
		"note": "".join(notes),
		"money": money_total,
		"fame_gained": fame_total,
		"crew_added": crew_added,
		"ships_drifted": ships_drifted,
		"ship_added": ship_added_name,
		"landing": landing_res,
	}


static func _total_crew() -> int:
	var f := _fleet()
	if f != null and f.has_method("total_crew"):
		return int(f.call("total_crew"))
	return 0


static func _captain_power() -> float:
	var f := _fleet()
	if f != null and f.has_method("captain_power"):
		return float(f.call("captain_power"))
	return 1.0


static func _morale_factor() -> float:
	var f := _fleet()
	if f != null and f.has_method("morale_factor"):
		return float(f.call("morale_factor"))
	return 1.0


static func _landing_settle(res: Dictionary) -> String:
	var won := bool(res.get("won", false))
	if int(res.get("money", 0)) > 0:
		_add_money(int(res.get("money", 0)))
	var fame_note := ""
	if int(res.get("fame_gained", 0)) != 0:
		var fr := _add_fame(int(res.get("fame_gained", 0)))
		fame_note = "名声加 %d。" % int(fr.get("gained", 0))
		if bool(fr.get("promoted", false)):
			fame_note += "案册改题「%s」。" % str((fr.get("title", {}) as Dictionary).get("name", ""))
	var crew_lost := 0
	var f := _fleet()
	var lost_n := int(res.get("crew_lost", 0))
	if lost_n > 0 and f != null and f.has_method("lose_crew_random"):
		crew_lost = int(f.call("lose_crew_random", lost_n))
	_set_fleet_morale(clampi(_fleet_morale() + int(res.get("morale_delta", 0)), 0, 100))
	var cargo: Dictionary = res.get("cargo", {})
	var loaded := _landing_load(cargo)
	var line := _Landing.note_of(res)
	if won:
		line += "搜出 %d 钱" % int(res.get("money", 0))
		var name_call := func(gid): return _good_name(str(gid))
		var cnote := _Landing.cargo_note(loaded, name_call)
		if cnote != "":
			line += "，%s搬回舱里" % cnote
		line += "。"
		var left := _Landing.cargo_units(cargo) - _Landing.cargo_units(loaded)
		if left > 0:
			line += "舱里塞不下，%d 件留在岸上。" % left
	elif crew_lost > 0:
		line += "折了 %d 人。" % crew_lost
	line += fame_note
	res["loaded"] = loaded
	res["note"] = line
	return line


static func _landing_load(cargo: Dictionary) -> Dictionary:
	var out := {}
	var f := _fleet()
	if f == null or not f.has_method("add_cargo"):
		return out
	for gid in cargo.keys():
		var want := int(cargo[gid])
		var took := 0
		for _i in maxi(0, want):
			if not bool(f.call("add_cargo", str(gid), 1, _Landing.WIN_CARGO_COST)):
				break
			took += 1
		if took > 0:
			out[str(gid)] = took
	return out


## 胜局回流：赏钱 / 名声 / 士气 / 护航札记 / 旗舰交代，随后走 AfterAction + LandingRaid。
## 默认把默认选项也落账（3D 直接续 game）；context.defer_choices / defer_after_action 为真时只返回 choices 待外部挂卡确认。
static func resolve_victory(battle_result: Dictionary, context: Dictionary = {}) -> Dictionary:
	var data := battle_result
	var ctx := context.duplicate(true)
	var src: Dictionary = {}
	var raw_src = ctx.get("source", data.get("source", {}))
	if raw_src is Dictionary:
		src = (raw_src as Dictionary).duplicate(true)
	var port := _sea_here(ctx)
	var dmg := float(data.get("player_damage", 0.0))
	var log_lines := PackedStringArray()

	var gs := _gs()
	var money_before := int(gs.get("money")) if gs != null else 0
	var fame_before := int(gs.get("fame")) if gs != null else 0
	var morale_before := _fleet_morale()

	var kind := win_kind(data)
	var surrendered := kind == "surrender"
	var fled_only := kind == "fled"
	var spoil := 0
	if _Switches.on("bounty_by_outcome"):
		spoil = _spoil_by_outcome(data, fled_only)
	else:
		spoil = int(randf_range(75, 300)) if fled_only else int(randf_range(150, 600))
	_add_money(spoil)
	var fame_res := _add_fame(3)
	var f := _fleet()
	if f != null:
		_set_fleet_morale(mini(100, _fleet_morale() + 5))
	var promo := "名声加 %d。" % int(fame_res.get("gained", 0))
	if bool(fame_res.get("promoted", false)):
		promo += "案册改题「%s」。" % str((fame_res.get("title", {}) as Dictionary).get("name", ""))
	var win_msg := _CombatFx.sea_win_note(spoil, int(dmg), promo)
	if surrendered:
		win_msg = _CombatFx.sea_surrender_note(spoil, int(dmg), promo)
	elif fled_only:
		win_msg = _CombatFx.sea_fled_note(spoil, int(dmg), promo)
	if bool(data.get("boarded", false)):
		win_msg = "接舷既定。" + win_msg
	if _Switches.on("after_action"):
		var sheet := _Letterbox.aftermath_note(_Letterbox.fates_of(data), int(data.get("rescued", 0)))
		if sheet != "":
			win_msg = sheet + win_msg
	log_lines.append(win_msg)
	var escort_note := _escort_settle_note(data)
	if escort_note != "":
		log_lines.append(escort_note)

	var choices: Array = []
	for row in _AfterAction.choices_for("win", data):
		choices.append(row)
	for row2 in _Landing.choices_for("win", src, port):
		choices.append(row2)

	var defer := bool(ctx.get("defer_choices", false)) or bool(ctx.get("defer_after_action", false))
	var chosen_in = ctx.get("chosen", {})
	var wants_apply := false
	var chosen_map: Dictionary = {}
	if chosen_in is Dictionary and not (chosen_in as Dictionary).is_empty():
		wants_apply = true
		chosen_map = (chosen_in as Dictionary).duplicate(true)
	elif not defer and not choices.is_empty():
		wants_apply = true
		chosen_map = _default_choice_map(choices)

	var after_res: Dictionary = {}
	var choices_applied := false
	if wants_apply and not choices.is_empty():
		after_res = apply_after_action(chosen_map, choices, data, ctx)
		choices_applied = true
		for ln in (after_res.get("notes", []) as PackedStringArray):
			log_lines.append(str(ln))

	var money_after := int(gs.get("money")) if gs != null else 0
	var fame_after := int(gs.get("fame")) if gs != null else 0
	var morale_after := _fleet_morale()
	var flagship_name := ""
	if f != null:
		var ships = f.get("ships")
		if ships is Array and not (ships as Array).is_empty():
			flagship_name = str(((ships as Array)[0] as Dictionary).get("name", ""))
	var log_arr: Array = []
	for ln2 in log_lines:
		log_arr.append(str(ln2))
	var summary: Array = log_arr.duplicate()
	var note_text := "".join(log_lines)
	var resume := {
		"mode": "in_place",
		"sea_here": port,
		"port": port,
		"flagship": flagship_name,
		"need_teleport": false,
		"position_kept": true,
	}
	return {
		"ok": true,
		"outcome": "win",
		"win_kind": kind,
		"spoil": spoil,
		"player_damage": dmg,
		"money_gained": money_after - money_before,
		"fame_gained": fame_after - fame_before,
		"morale_delta": morale_after - morale_before,
		"crew_added": int(after_res.get("crew_added", 0)),
		"escort_note": escort_note,
		"choices": choices,
		"choices_applied": choices_applied,
		"after_action": after_res,
		"log_lines": log_arr,
		"summary_lines": summary,
		"log": note_text,
		"note": note_text,
		"resume_mode": "in_place",
		"resume": resume,
		"port": port,
		"sea_here": port,
		"need_teleport": false,
		"flagship": flagship_name,
		"flagship_replaced": false,
		"escort_max_on_field": max_on_field(),
		"field_total": 1 + maxi(0, int(data.get("enemy_count", 0))),
		"first_round_zero_sink": true,
		"guards": _guards_info(maxi(0, int(data.get("enemy_count", 0))), 0),
	}


# ── 败局 / 脱战回流 ───────────────────────────────────

static func _prize_note_of(data: Dictionary) -> String:
	var mv: Dictionary = {}
	var raw_mv = data.get("stores_moved", {})
	if raw_mv is Dictionary:
		mv = raw_mv
	return _CombatFx.sea_prize_note(data.get("prizes", []), int(mv.get("water", 0)), int(mv.get("food", 0)))


static func _all_cargo_now() -> Dictionary:
	var out := {}
	var f := _fleet()
	if f == null:
		return out
	var ships = f.get("ships")
	if not (ships is Array):
		return out
	for s in (ships as Array):
		if not (s is Dictionary):
			continue
		var cargo = (s as Dictionary).get("cargo", {})
		if not (cargo is Dictionary):
			continue
		for gid in (cargo as Dictionary).keys():
			var entry = (cargo as Dictionary)[gid]
			var q := 0
			if entry is Dictionary:
				q = int((entry as Dictionary).get("qty", 0))
			else:
				q = int(entry)
			if q > 0:
				out[str(gid)] = int(out.get(str(gid), 0)) + q
	return out


static func resolve_defeat(battle_result: Dictionary, context: Dictionary = {}) -> Dictionary:
	var data := battle_result
	var ctx := context.duplicate(true)
	var port := _resolve_resume_port(ctx)
	var dmg := float(data.get("player_damage", 0.0))
	var f := _fleet()
	var log_lines := PackedStringArray()
	var morale_before := _fleet_morale()
	_set_fleet_morale(maxi(0, morale_before - 12))
	var flagship_replaced := false
	var need_teleport := false
	var nearest_port := ""
	var resume_mode := "in_place"
	var flagship_name := ""
	var cargo_lost: Dictionary = {}
	var ships_before := 1
	if f != null:
		var ships0 = f.get("ships")
		if ships0 is Array:
			ships_before = (ships0 as Array).size()
			if not (ships0 as Array).is_empty():
				flagship_name = str(((ships0 as Array)[0] as Dictionary).get("name", ""))
	var total_dur := 0.0
	if f != null and f.has_method("total_durability"):
		total_dur = float(f.call("total_durability"))
	var is_sunk := bool(data.get("sunk", false)) or total_dur <= 0.0
	if is_sunk:
		var fleet_gone := total_dur <= 0.0
		var can_handoff := _handoff_ready()
		if can_handoff and _Switches.on("flagship_handoff"):
			cargo_lost = f.call("clear_ship_cargo", 0)
			var lost_str := _cargo_str(cargo_lost)
			var prize_s := _prize_note_of(data)
			var sunk_msg := _CombatFx.sea_sunk_note(lost_str, int(dmg), false, prize_s)
			var handoff_s := _flagship_handoff()
			flagship_replaced = true
			resume_mode = "in_place"
			log_lines.append(_lose_aftermath(data) + sunk_msg + handoff_s)
		else:
			if fleet_gone:
				cargo_lost = _all_cargo_now()
				if f != null and f.has_method("clear_cargo"):
					f.call("clear_cargo")
				_restore_min_hull(f)
			else:
				cargo_lost = f.call("clear_ship_cargo", 0)
			var lost_str2 := _cargo_str(cargo_lost)
			var sunk_msg2 := _CombatFx.sea_sunk_note(lost_str2, int(dmg), true, "")
			nearest_port = find_nearest_friendly_port(port if port != "" else ctx.get("position", ""))
			need_teleport = true
			resume_mode = "nearest_port"
			var pname := _port_name(nearest_port)
			var port_line := "残船随潮漂到「%s」外。" % pname
			if fleet_gone:
				port_line = "旗舰沉没，货舱随船。" + port_line
			log_lines.append(_lose_aftermath(data) + sunk_msg2 + port_line)
	else:
		if f != null and f.has_method("lose_cargo_ratio"):
			cargo_lost = f.call("lose_cargo_ratio", 0.25)
		var lost_str3 := _cargo_str(cargo_lost)
		var prize_l := _prize_note_of(data)
		if str(data.get("morale_verdict", "")) == "player_struck" or bool(data.get("struck", false)):
			log_lines.append(_lose_aftermath(data) + _CombatFx.sea_struck_note(lost_str3, int(dmg), prize_l))
		else:
			log_lines.append(_lose_aftermath(data) + _CombatFx.sea_board_lose_note(lost_str3, int(dmg), prize_l))
		resume_mode = "in_place"
	var new_flagship_name := ""
	if f != null:
		var ships2 = f.get("ships")
		if ships2 is Array and not (ships2 as Array).is_empty():
			new_flagship_name = str(((ships2 as Array)[0] as Dictionary).get("name", ""))
	var escort_note := _escort_settle_note(data)
	if escort_note != "":
		log_lines.append(escort_note)
	var log_arr: Array = []
	for ln in log_lines:
		log_arr.append(str(ln))
	var note_text := "".join(log_lines)
	var morale_after := _fleet_morale()
	var effective_port := nearest_port if nearest_port != "" else port
	var resume := {
		"mode": resume_mode,
		"sea_here": effective_port,
		"port": effective_port,
		"nearest_port": nearest_port,
		"flagship": new_flagship_name,
		"need_teleport": need_teleport,
		"position_kept": not need_teleport,
	}
	return {
		"ok": true,
		"outcome": "lose",
		"player_damage": dmg,
		"money_gained": 0,
		"fame_gained": 0,
		"morale_delta": morale_after - morale_before,
		"cargo_lost": cargo_lost,
		"flagship_replaced": flagship_replaced,
		"flagship": new_flagship_name,
		"flagship_was": flagship_name,
		"new_flagship": new_flagship_name,
		"nearest_port": nearest_port,
		"nearest_port_name": _port_name(nearest_port) if nearest_port != "" else "",
		"need_teleport": need_teleport,
		"resume_mode": resume_mode,
		"resume": resume,
		"log_lines": log_arr,
		"summary_lines": log_arr.duplicate(),
		"log": note_text,
		"note": note_text,
		"port": effective_port,
		"sea_here": effective_port,
		"ships_before": ships_before,
		"ships_after": (f.get("ships") as Array).size() if f != null and f.get("ships") is Array else 0,
	}


static func _cargo_str(lost: Dictionary) -> String:
	var s := ""
	for gid in lost.keys():
		s += "%s %d　" % [_good_name(str(gid)), int(lost[gid])]
	return s


static func _lose_aftermath(data: Dictionary) -> String:
	if not _Switches.on("after_action"):
		return ""
	return _Letterbox.aftermath_note(_Letterbox.fates_of(data), int(data.get("rescued", 0)))


static func _handoff_ready() -> bool:
	var f := _fleet()
	if f == null:
		return false
	var ships = f.get("ships")
	if not (ships is Array) or (ships as Array).size() < 2:
		return false
	var arr := ships as Array
	if float((arr[0] as Dictionary).get("durability", 0.0)) > 0.0:
		return false
	for i in range(1, arr.size()):
		if float((arr[i] as Dictionary).get("durability", 0.0)) > 0.0:
			return true
	return false


static func _restore_min_hull(f: Node) -> void:
	if f == null:
		return
	var ships = f.get("ships")
	if not (ships is Array):
		return
	for s in (ships as Array):
		if not (s is Dictionary):
			continue
		var sd := s as Dictionary
		var mx := float(sd.get("max_durability", sd.get("durability", 1.0)))
		if mx <= 0.0:
			mx = 1.0
		var floor_hull := maxf(1.0, mx * 0.25)
		if float(sd.get("durability", 0.0)) < floor_hull:
			sd["durability"] = floor_hull


## 脱战 / 撤退（flee / disengaged）：保留夺船记录、扣 30×甲船体与 18% 舱货，不瞬移回港。
static func resolve_flee(battle_result: Dictionary, context: Dictionary = {}) -> Dictionary:
	var data := battle_result
	var ctx := context.duplicate(true)
	var port := _sea_here(ctx)
	var log_lines := PackedStringArray()
	var prize := _prize_note_of(data)
	var f := _fleet()
	var dmg := float(data.get("player_damage", 0.0))
	var cargo_lost: Dictionary = {}
	if bool(data.get("parted", false)) or str(ctx.get("outcome", "")) == "disengaged":
		if bool(data.get("gale", false)):
			log_lines.append("海风转厉，两边各自收帆。" + prize)
		else:
			log_lines.append(_CombatFx.sea_parted_note() + prize)
	else:
		if bool(data.get("flee_ok", false)):
			log_lines.append(_CombatFx.sea_flee_ok_note() + prize)
		else:
			if f != null and f.has_method("armor_damage_reduction") and f.has_method("damage_fleet"):
				f.call("damage_fleet", 30.0 * float(f.call("armor_damage_reduction")))
			if f != null and f.has_method("lose_cargo_ratio"):
				cargo_lost = f.call("lose_cargo_ratio", 0.18)
			var lost_str := _cargo_str(cargo_lost)
			var fail_msg := _CombatFx.sea_flee_fail_note(lost_str)
			if prize != "":
				fail_msg = fail_msg.rstrip("　 ")
				if not fail_msg.ends_with("。"):
					fail_msg += "。"
			log_lines.append(fail_msg + prize)
	var escort_note := _escort_settle_note(data)
	if escort_note != "":
		log_lines.append(escort_note)
	var log_arr: Array = []
	for ln in log_lines:
		log_arr.append(str(ln))
	var note_text := "".join(log_lines)
	var ships_after := 0
	if f != null and f.get("ships") is Array:
		ships_after = (f.get("ships") as Array).size()
	return {
		"ok": true,
		"outcome": str(ctx.get("outcome", "flee")),
		"player_damage": dmg,
		"money_gained": 0,
		"fame_gained": 0,
		"cargo_lost": cargo_lost,
		"flagship_replaced": false,
		"need_teleport": false,
		"resume_mode": "in_place",
		"resume": {"mode": "in_place", "sea_here": port, "port": port, "need_teleport": false, "position_kept": true},
		"port": port,
		"sea_here": port,
		"log_lines": log_arr,
		"summary_lines": log_arr.duplicate(),
		"log": note_text,
		"note": note_text,
		"ships_after": ships_after,
		"cooldown": 45.0,
		"push_away": 350.0,
	}


## 规格 §2.3 收战别名：按 outcome 分派。
static func settle_outcome(outcome: String, data: Dictionary, src: Dictionary = {}, sea_here: String = "") -> Dictionary:
	var ctx := {"source": src, "sea_here": sea_here}
	if outcome == "win":
		return resolve_victory(data, ctx)
	if outcome == "lose":
		return resolve_defeat(data, ctx)
	return resolve_flee(data, ctx)


# ── 最近可达友港 ──────────────────────────────────────

static func _is_friendly_port(pid: String, strict: bool = true) -> bool:
	var e := _econ()
	if e != null:
		if e.has_method("is_port_reachable") and not bool(e.call("is_port_reachable", pid)):
			return false
		if strict and e.has_method("war_status"):
			var st := str(e.call("war_status", pid))
			if st in UNFRIENDLY_STATUSES:
				return false
	var gs := _gs()
	if gs != null and gs.has_method("is_port_banned") and bool(gs.call("is_port_banned", pid)):
		return false
	return true


static func _geo_distance_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
	var r := 6371.0
	var p1 := deg_to_rad(lat1)
	var p2 := deg_to_rad(lat2)
	var dp := deg_to_rad(lat2 - lat1)
	var dl := deg_to_rad(lon2 - lon1)
	var a := sin(dp * 0.5) * sin(dp * 0.5) + cos(p1) * cos(p2) * sin(dl * 0.5) * sin(dl * 0.5)
	var c := 2.0 * atan2(sqrt(a), sqrt(maxf(0.0, 1.0 - a)))
	return r * c


static func _coord_from_any(pos_or_sea) -> Dictionary:
	var ports := _ports_list()
	var key := ""
	var lon := 0.0
	var lat := 0.0
	var has_pos := false
	if pos_or_sea is Dictionary:
		var d = pos_or_sea
		if d.has("lon") and d.has("lat"):
			lon = float(d.get("lon"))
			lat = float(d.get("lat"))
			has_pos = true
		if not has_pos:
			key = str(d.get("sea_here", d.get("port", d.get("port_id", ""))))
	elif pos_or_sea is Vector2:
		lon = (pos_or_sea as Vector2).x
		lat = (pos_or_sea as Vector2).y
		has_pos = true
	elif pos_or_sea is Vector3:
		lon = (pos_or_sea as Vector3).x
		lat = (pos_or_sea as Vector3).z
		has_pos = true
	elif pos_or_sea is String or pos_or_sea is StringName:
		key = str(pos_or_sea)
	if has_pos:
		return {"lon": lon, "lat": lat, "port": ""}
	if key != "":
		for p in ports:
			if p is Dictionary and str((p as Dictionary).get("id", "")) == key:
				return {"lon": float(p.get("lon", 0.0)), "lat": float(p.get("lat", 0.0)), "port": key}
	var fallback := ""
	var e := _econ()
	if e != null:
		fallback = str(e.get("sea_here"))
	if fallback == "":
		var gs := _gs()
		if gs != null:
			fallback = str(gs.get("last_port"))
	for p in ports:
		if p is Dictionary and str((p as Dictionary).get("id", "")) == fallback:
			return {"lon": float(p.get("lon", 0.0)), "lat": float(p.get("lat", 0.0)), "port": fallback}
	if ports is Array and not (ports as Array).is_empty():
		var first: Dictionary = (ports as Array)[0] if (ports as Array)[0] is Dictionary else {}
		return {"lon": float(first.get("lon", 0.0)), "lat": float(first.get("lat", 0.0)), "port": ""}
	return {"lon": 0.0, "lat": 0.0, "port": ""}


static func find_nearest_friendly_port(pos_or_sea) -> String:
	var ports := _ports_list()
	if ports.is_empty():
		return ""
	var base := _coord_from_any(pos_or_sea)
	var lat0 := float(base.get("lat", 0.0))
	var lon0 := float(base.get("lon", 0.0))
	var best := ""
	var best_d := INF
	for strict in [true, false]:
		best = ""
		best_d = INF
		for p in ports:
			if not (p is Dictionary):
				continue
			var pid := str((p as Dictionary).get("id", ""))
			if pid == "":
				continue
			if not _is_friendly_port(pid, strict):
				continue
			var d := _geo_distance_km(lat0, lon0, float(p.get("lat", 0.0)), float(p.get("lon", 0.0)))
			if d < best_d:
				best_d = d
				best = pid
		if best != "":
			return best
	return ""
