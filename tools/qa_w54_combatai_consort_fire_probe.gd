extends SceneTree
## lane w54-combatai 敌船放舷躲僚船探针（headless，经门锁跑；真 WorldMap 海战场）。
##   godot --headless --path . -s res://tools/qa_w54_combatai_consort_fire_probe.gd
## 病：敌船放舷不看射线（PirateShip._process_firing 只护航查 _friend_in_line），旧弹一路低飞、先碰到哪条船算哪条，
## 打不中靶的那几发照直飞到最远射程——两三艘围着旗舰打时隔着僚船就放，挨打的是僚船：旗舰一炮不放的快船二八个种子里，
## 两场一艘快船被僚船打沉、两场各挨掉二到五成。
## 修：敌船放舷前看这一舷射线直到旧弹最远射程，横向让开僚船船身半宽 + 余量 + 散布张开的那一份；僚船此刻的位置、
## 按它航速推到弹飞到时的位置，有一处落在里头就不放、这一舷留着装好的（PirateShip._consort_in_fire）。
##   一、隔着僚船不放：A 正横对着旗舰、B 横在两船中间 → A 照常调 _process_firing，矢石不减、场上不出 A 的弹（回退即红：A 放了、弹出膛）
##   二、B 挪出射线（横开 400 px）→ 同一调用 A 就放（矢石 −1、出膛 cannon_count 发）——有僚船在场不等于一直不放
##   三、B 在靶后、还在旧弹射程里（A 起算 780 px）→ 不放（打偏的弹飞过去正落在它身上）；挪到射程外（1120 px）→ 照放
##   四、B 此刻离射线 250 px、却正横着朝射线开（弹飞到时它已开进来）→ 不放；同处背着射线开走 → 照放
##   五、降了的僚船也躲：B 降幡停在线上 → A 不放
##   六、整场：旗舰一炮不放（快船二，开战种子 23 —— 修前两艘对射、一艘被僚船打沉），两艘照常开炮、没有一艘被僚船打沉、
##       误伤至多一发（僚船在弹飞的那半秒里打舵、长船身扫进射线的那种不收——为它封死整条航道敌船就太憋；
##       gates 不带 --fixed-fps，整场有随机性，回退必红的硬判在前五节摆拍）
## 摆拍里 B 船首与射线平行（横向只占船体椭圆的半宽）；船体椭圆按 Ballistics.hull_footprint（海战船身是三维视口贴图，半长两三百 px）。
## 判词：末行 QA_W54_COMBATAI_CONSORT_FIRE PASS|FAIL cases=N fails=K；有失败退 1；本进程 SCRIPT ERROR 也判红。

const TAG := "QA_W54_COMBATAI_CONSORT_FIRE"
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const BATTLE_SEED_KEY := "battle_seed"
## 第六节整场的时长（战场秒）与种子：修前这一场 35 秒上下一艘快船被僚船打沉
const WHOLE_S := 45.0
const WHOLE_SEED := 23

var _fleet: Node = null
var _gm: Node = null
var _cases := 0
var _fails := 0
var _tally: ScriptErrTally
var _reported := false


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_check(false, "主流程跑到收尾（%s）" % _tally.abort_note())
		_report()


func _check(ok: bool, msg: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		_fails += 1
		print("  ✗ " + msg)


func _report() -> void:
	_reported = true
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _cases, _fails])
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	await process_frame
	_fleet = root.get_node("Fleet")
	_gm = root.get_node("GameManager")
	var gs: Node = root.get_node("GameState")
	var saved := {"ships": (_fleet.get("ships") as Array).duplicate(true), "morale": _fleet.get("morale"),
		"pb": (_gm.get("pending_battle") as Dictionary).duplicate(true), "martial": gs.get("martial")}
	var wm: Node = await _stage(4100)
	_check(wm != null, "海战起得来（快船二）")
	if wm != null:
		var foes := _foes(wm)
		var own: Node2D = wm.get("ship")
		var a: Node2D = foes[0]
		var b: Node2D = foes[1]
		for f in foes:
			f.set_physics_process(false)  # 摆拍：敌将不挪船，开不开炮只看这一调用
		var ab: Vector2 = (load("res://scripts/combat/Ballistics.gd") as GDScript).call("hull_footprint", b)
		print("  （僚船船体椭圆 半长 %.0f / 半宽 %.0f px）" % [ab.x, ab.y])
		print("== 一、隔着僚船不放")
		var r := _volley(wm, own, a, b, Vector2(0.0, -210.0))
		_check(not bool(r["fired"]) and int(r["balls"]) == 0,
			"A 正横对旗舰、B 横在两船中间：A 不放（矢石 %d → %d、出弹 %d）" % [int(r["v0"]), int(r["v1"]), int(r["balls"])])
		print("== 二、B 挪出射线就放")
		r = _volley(wm, own, a, b, Vector2(400.0, -210.0))
		_check(bool(r["fired"]) and int(r["balls"]) == int(a.get("cannon_count")),
			"B 横开 400 px：A 放这一舷（矢石 %d → %d、出弹 %d / 一舷 %d 门）" % [int(r["v0"]), int(r["v1"]), int(r["balls"]), int(a.get("cannon_count"))])
		print("== 三、B 在靶后：射程里不放、射程外照放")
		r = _volley(wm, own, a, b, Vector2(0.0, 360.0))
		_check(not bool(r["fired"]), "B 在靶后、离 A 780 px（旧弹射程里）：A 不放（矢石 %d → %d）" % [int(r["v0"]), int(r["v1"])])
		r = _volley(wm, own, a, b, Vector2(0.0, 700.0))
		_check(bool(r["fired"]), "B 在靶后、离 A 1120 px（出了射程）：A 照放（矢石 %d → %d）" % [int(r["v0"]), int(r["v1"])])
		print("== 四、B 正朝射线开过来")
		r = _volley(wm, own, a, b, Vector2(-250.0, -210.0), Vector2(400.0, 0.0))
		_check(not bool(r["fired"]), "B 离射线 250 px、正横着以 400 px/s 开向射线：A 不放（矢石 %d → %d）" % [int(r["v0"]), int(r["v1"])])
		r = _volley(wm, own, a, b, Vector2(-250.0, -210.0), Vector2(-400.0, 0.0))
		_check(bool(r["fired"]), "同处、却是背着射线开走：A 照放（矢石 %d → %d）" % [int(r["v0"]), int(r["v1"])])
		print("== 五、降了的僚船也躲")
		b.call("strike_colours", "探针")
		b.set("struck", true)
		r = _volley(wm, own, a, b, Vector2(0.0, -210.0))
		_check(not bool(r["fired"]), "B 降幡停在两船中间：A 不放（矢石 %d → %d）" % [int(r["v0"]), int(r["v1"])])
		await _drop(wm)
	print("== 六、整场：旗舰一炮不放，敌船谁也不挨僚船的弹")
	await _whole()
	_fleet.set("ships", saved["ships"])
	_fleet.set("morale", saved["morale"])
	_gm.set("pending_battle", saved["pb"])
	gs.set("martial", saved["martial"])
	_report()


## 起一场：旗舰福船 60 人，快船二。撞上大风两散的种子（开战当帧收战）换种子重起
func _stage(sd: int) -> Node:
	for _try in 8:
		_fleet.set("ships", [{"type": "fu_ship_medium", "name": "试船", "crew": 60, "sail_level": 1, "armor_level": 1,
			"cargo": {}, "durability": 300.0, "max_durability": 300.0}])
		_fleet.set("morale", 60)
		_fleet.set("escorts_in_battle", [])
		root.get_node("GameState").set("martial", 50)
		_gm.set("pending_battle", {"battle": true, "power": 300.0, "player_power": 300.0,
			"enemy": [{"type": "pirate_boat", "count": 2}], "sea_name": "泉州外海", BATTLE_SEED_KEY: sd + 1_000_000,
			"sea_seed": sd + 7_000_000, "source": {"scene": "qa_w54_combatai"}})
		var wm: Node = (load("res://scenes/WorldMap.tscn") as PackedScene).instantiate()
		root.add_child(wm)
		await process_frame
		await process_frame
		if not bool(wm.get("resolved")) and _foes(wm).size() == 2:
			return wm
		wm.set("resolved", true)
		wm.queue_free()
		await process_frame
		sd += 1
	return null


static func _foes(wm: Node) -> Array:
	var out: Array = []
	for c in wm.get_children():
		if String(c.name).begins_with("PirateShip") and not c.is_queued_for_deletion() and float(c.get("hull_hp")) > 0.0:
			out.append(c)
	return out


static func _balls_of(wm: Node, shooter: Node) -> int:
	var n := 0
	for c in wm.get_children():
		if c is Area2D and c.get("shooter") == shooter and not c.is_queued_for_deletion():
			n += 1
	return n


## 摆一拍：旗舰在原点、A 在 (0, -420) 船首朝东（旗舰在 A 右舷正横），B 在 b_at、船首朝南（与射线平行）、对地速度 b_vel；A 两舷装好、开炮总闸放开、矢石有余，
## 照 PirateShip._physics_process 的算法给夹角与距离，调一次 _process_firing。返回 {fired, v0, v1, balls}
func _volley(wm: Node, own: Node2D, a: Node2D, b: Node2D, b_at: Vector2, b_vel := Vector2.ZERO) -> Dictionary:
	own.position = Vector2.ZERO
	a.position = Vector2(0.0, -420.0)
	a.rotation = PI * 0.5
	a.velocity = Vector2.ZERO
	b.position = b_at
	b.rotation = PI  # 船首朝南，与 A 的右舷射线平行
	(b as CharacterBody2D).velocity = b_vel
	var cap = a.get("captain")
	if str(cap.get("state")) in ["disengage", "strike"]:
		cap.set("state", &"broadside")
	cap.set("_side_reload", {-1: 0.0, 1: 0.0})
	cap.set("volleys", maxi(int(cap.get("volleys")), 4))
	a.set("fire_timer", 0.0)
	var v0 := int(cap.get("volleys"))
	var before := _balls_of(wm, a)
	var angle_diff := Vector2.UP.rotated(a.rotation).angle_to(own.position - a.position)
	a.call("_process_firing", 1.0 / 60.0, angle_diff, a.position.distance_to(own.position))
	var v1 := int(cap.get("volleys"))
	var balls := _balls_of(wm, a) - before
	# 弹出膛了就收掉（下一拍重摆），免得飞出去砸到下一段的布景
	for c in wm.get_children():
		if c is Area2D and c.get("shooter") == a:
			c.queue_free()
	return {"fired": v1 < v0, "v0": v0, "v1": v1, "balls": balls}


func _drop(wm) -> void:  # 形参不带类型：收战后场子可能已释放
	if is_instance_valid(wm):
		wm.set("resolved", true)
		wm.queue_free()
	await process_frame
	await process_frame


## 六：开战种子 WHOLE_SEED 真打 WHOLE_S 秒（旗舰不升帆、不放炮）：敌船挨的每一分船体都只能是僚船打的；
## 沉没那一下船当帧释放、逐帧读不到，离树那一刻看船体见没见底
func _whole() -> void:
	var wm: Node = await _stage(WHOLE_SEED)
	_check(wm != null, "整场起得来（开战种子 %d）" % WHOLE_SEED)
	if wm == null:
		return
	var foes := _foes(wm)
	var hull0 := {}
	var names := {}
	var sunk := {}
	for f in foes:
		var id := (f as Node).get_instance_id()
		hull0[id] = float(f.get("hull_hp"))
		names[id] = String(f.name)
		var node: Node = f
		node.tree_exiting.connect(func() -> void:
			if float(node.get("hull_hp")) <= 0.0:
				sunk[id] = true)
	var lost := {}
	var rec: Array = []
	wm.battle_finished.connect(func(o: String, _d: Dictionary) -> void: rec.append(o))
	var shots := 0
	var vol := {}
	for f in foes:
		vol[f.get_instance_id()] = int(f.get("captain").get("volleys"))
	var t := 0.0
	while t < WHOLE_S and rec.is_empty() and is_instance_valid(wm):
		await physics_frame
		if not is_instance_valid(wm) or bool(wm.get("resolved")):
			break  # 收战了（旗舰不还手，多半是本队士气溃散），收战那一帧之后场子就拆
		t = float(wm.get("_battle_elapsed_s"))
		for f in foes:
			if not is_instance_valid(f):
				continue
			var id := (f as Node).get_instance_id()
			var hp := float(f.get("hull_hp"))
			if hp < float(hull0[id]):
				lost[id] = float(lost.get(id, 0.0)) + float(hull0[id]) - hp
				hull0[id] = hp
			var v := int(f.get("captain").get("volleys"))
			if v < int(vol[id]):
				shots += int(vol[id]) - v
				vol[id] = v
	var bits := PackedStringArray()
	var total := 0.0
	for id in names:
		total += float(lost.get(id, 0.0))
		bits.append("%s 挨 %.0f%s" % [names[id], float(lost.get(id, 0.0)), "（沉了）" if sunk.has(id) else ""])
	_check(shots >= 4, "两艘照常开炮（%.0f 秒里放了 %d 轮）——不是靠不放炮换来的" % [t, shots])
	_check(sunk.is_empty() and total <= 25.0, "旗舰一炮不放：没有一艘被僚船打沉、误伤至多一发（%s）" % "；".join(bits))
	await _drop(wm)
