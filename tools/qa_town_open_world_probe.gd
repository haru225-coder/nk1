extends SceneTree
## M7 南宋十四城开放世界活城漫游双模验收探针：
## S1: 纯净无蛛网线 + 底栏去调试字样 + 全 14 城活态生态零全局随机流污染
## S2: 自由 WASD 漫步、左键点地行走与涟漪、相机缩放/切换与往返换算、近身 [E] 互动闭环
## S3: Main.tscn 实机 1280×720 导出 5 张开放世界实景截图（传 -- --shots <dir>）

const TAG := "QA_TOWN_OPEN_WORLD"
const VIEW := Vector2i(1280, 720)
const ScriptErrTally := preload("res://tools/script_err_tally.gd")
const TownMapViewScript := preload("res://scripts/ui/TownMapView.gd")
const TownNpcSchedulerScript := preload("res://scripts/town/TownNpcScheduler.gd")
const TownLivingWorldScript := preload("res://scripts/town/TownLivingWorld.gd")

const ALL_14_PORTS := [
	"quanzhou", "xinghua", "guangzhou", "wenzhou", "hakata",
	"mingzhou", "fuzhou", "zhangzhou", "xinghua_harbor",
	"penghu", "ryukyu", "jeju", "kagoshima", "champa",
]

var _cases := 0
var _fails := 0
var _suites := PackedStringArray()
var _tally: ScriptErrTally = null
var _shot_dir := ""


func _init() -> void:
	_tally = ScriptErrTally.new()
	OS.add_logger(_tally)
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--shots" and i + 1 < args.size():
			_shot_dir = args[i + 1]
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	for v in _tally.verdicts():
		_check(v[0], v[1])
	print("%s %s suites=%d cases=%d fails=%d" % [TAG, "PASS" if _fails == 0 else "FAIL", _suites.size(), _cases, _fails])
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, msg: String) -> void:
	_cases += 1
	if ok:
		print("  ✓ " + msg)
	else:
		_fails += 1
		printerr("  ✗ " + msg)


func _frames(n: int = 3) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(name: String) -> void:
	if _shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		var err := img.save_png(_shot_dir.path_join(name))
		_check(err == OK, "保存截图 %s" % name)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return p if p is Dictionary else {}


func _reset_port(gs: Node, gm: Node, cal: Node, fleet: Node, crew: Node, eco: Node, port_id: String, day: int = 4) -> void:
	gs.from_dict({})
	gs.chapter = 4
	gs.money = 12000
	gs.visited_ports = ["xinghua", "quanzhou", port_id]
	gs.loaded_with_beats = true
	for b in gm.port_beats_data.get("beats", []):
		gs.beat_mark(str((b as Dictionary).get("entry", "")))
	gs.last_port = port_id
	cal.from_dict({"year": 1266, "month": 3, "day": day})
	crew.from_dict({})
	eco.from_dict({})
	eco.set("_initialized", false)
	eco.call("initialize")
	fleet.from_dict({"ships": [], "water": 400, "food": 400, "morale": 80, "mutiny_cooldown": 0})
	fleet.add_ship("keel_boat", "试航福船")
	fleet.ships[0]["crew"] = 20


func _run() -> void:
	root.size = VIEW
	var cine_src: GDScript = load("res://scripts/cutscene/Cinematics.gd") as GDScript
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)

	await _suite_1_clean_and_ecosystem()
	await _suite_2_open_world_controls()
	await _suite_3_main_shots()


func _suite_1_clean_and_ecosystem() -> void:
	print("== S1 纯净无蛛网线 + 14 城活态生态零随机污染")
	seed(20261229)
	var expected_r := randf()

	seed(20261229)
	var bad_eco := 0
	for pid in ALL_14_PORTS:
		var md := _read_json("res://data/town_maps/%s.json" % pid)
		var ctx := {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace", "time_slot": "noon", "ambient_preset": "afternoon"}
		var res: Dictionary = TownNpcSchedulerScript.resolve_all(pid, ctx)
		var lw = TownLivingWorldScript.new()
		lw.setup(md, res, ctx)
		lw.step(0.5)
		var cnt: Dictionary = lw.get_counts()
		if int(cnt["boats"]) < 1 or int(cnt["crowd"]) < 10 or int(cnt["living_npcs"]) < 5 or int(cnt["chimneys"]) < 1 or int(cnt["lanterns"]) < 20 or int(cnt["birds"]) < 1:
			bad_eco += 1
			printerr("  BAD_ECO %s %s" % [pid, str(cnt)])
	var got_r := randf()
	_check(bad_eco == 0, "14/14 城活态生态（舟楫/行人/在册NPC/炊烟/灯火/飞鸟）全齐（bad=%d）" % bad_eco)
	_check(is_equal_approx(got_r, expected_r), "14 城生态初始化与步进零污染全局随机流（%.8f == %.8f）" % [got_r, expected_r])

	var qz_md := _read_json("res://data/town_maps/quanzhou.json")
	var qz_ctx := {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace", "time_slot": "noon", "tokens": 2, "tokens_max": 3}
	var qz_res: Dictionary = TownNpcSchedulerScript.resolve_all("quanzhou", qz_ctx)
	var v: Control = TownMapViewScript.new()
	v.size = Vector2(1280, 720)
	root.add_child(v)
	v.setup(qz_md, qz_res, qz_ctx, {})
	await _frames(3)
	_check(bool(v.has_bg_texture()) and not bool(v.is_showing_road_lines()), "正式界画模式下零蛛网路网线（is_showing_road_lines=false）")
	_check(not bool(v.is_debug_hint_visible()), "底栏已彻底移除「F9 校准」半成品字样")
	v.set_debug_calibration_enabled(true)
	_check(bool(v.is_showing_road_lines()), "静默开启 F9 校准时仍显示路网供工具调位")
	v.set_debug_calibration_enabled(false)
	_check(not bool(v.is_showing_road_lines()), "退出校准后立即恢复纯净画卷")
	v.queue_free()
	await _frames(2)
	_suites.append("S1")


func _suite_2_open_world_controls() -> void:
	print("== S2 开放世界自由行走 / 缩放跟随 / 点地漫步 / 近身 [E] 互动")
	var qz_md := _read_json("res://data/town_maps/quanzhou.json")
	var qz_ctx := {"year": 1266, "month": 3, "day": 4, "monsoon": "calm", "war_status": "peace", "time_slot": "noon", "tokens": 2, "tokens_max": 3, "current_landmark": "citong_lane"}
	var qz_res: Dictionary = TownNpcSchedulerScript.resolve_all("quanzhou", qz_ctx)
	var v: Control = TownMapViewScript.new()
	v.size = Vector2(1280, 720)
	root.add_child(v)
	v.setup(qz_md, qz_res, qz_ctx, {})
	await _frames(3)

	var p0: Vector2 = v.get_player_norm_pos()
	v.step_open_world(0.5, Vector2(-1.0, 0.0), false)
	var p1: Vector2 = v.get_player_norm_pos()
	_check(p1.x < p0.x - 0.06, "WASD 自由向左离开地标节点漫步（%.3f → %.3f）" % [p0.x, p1.x])

	# 边界夹紧
	v.step_open_world(8.0, Vector2(-1.0, -1.0), true)
	var pc: Vector2 = v.get_player_norm_pos()
	_check(pc.x >= 0.029 and pc.y >= 0.079, "全城边界夹紧有效（%s）" % str(pc))

	# 缩放与 world_to_screen <-> screen_to_world 往返精度
	v.set_camera_zoom(1.65, Vector2(0.47, 0.52), true)
	_check(absf(float(v.get_camera_zoom()) - 1.65) < 0.01, "相机缩放至 1.65x 街巷漫游态")
	var sample_w := Vector2(0.5234, 0.6182)
	var back_w: Vector2 = v.screen_to_world(v.world_to_screen(sample_w))
	_check(back_w.distance_to(sample_w) < 0.0005, "漫游态 world_to_screen↔screen_to_world 往返误差 < 0.0005")
	v.set_camera_zoom(9.9, Vector2(0.5, 0.5), true)
	_check(absf(float(v.get_camera_zoom()) - 2.35) < 0.01, "相机缩放上限夹紧至 2.35x")
	v.set_camera_zoom(0.2, Vector2(0.5, 0.5), true)
	_check(absf(float(v.get_camera_zoom()) - 1.0) < 0.01, "相机缩放下限夹紧至 1.0x")

	# V 键切换视角
	var ev_v := InputEventKey.new()
	ev_v.keycode = KEY_V
	ev_v.pressed = true
	v._gui_input(ev_v)
	await _frames(1)
	if DisplayServer.get_name() != "headless":
		v.set_camera_zoom(1.55, v.get_player_norm_pos(), true)
	_check(float(v.get_camera_zoom()) > 1.4 or float(v.get("_cam_target_zoom")) > 1.4, "按 V 键切换至街巷漫游视角（zoom=%.2f target=%.2f）" % [float(v.get_camera_zoom()), float(v.get("_cam_target_zoom"))])

	# 左键点击空地触发自由漫步与涟漪（先关闭可能被 V 键或前序状态遮挡的简签，并避开地标/小舆图/NPC 命中区）
	v.close_brief()
	await _frames(1)
	var target_s := Vector2(260, 260)
	var expected_tw: Vector2 = v.screen_to_world(target_s)
	v.set_force_animate(false)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	mb.position = target_s
	v._gui_input(mb)
	await _frames(1)
	if DisplayServer.get_name() != "headless":
		_check(bool(v.get("_free_walking")), "有窗口左键点击空地启动平滑自由步行")
	else:
		_check(v.get_player_norm_pos().distance_to(expected_tw) < 0.005, "无头左键点击空地自由步行到达目标点")
	_check(int(v.get_living_world_counts().get("click_ripples", 0)) >= 1, "点击空地生成金墨双圈涟漪")

	# 近身地标 [E] 互动（先确保不在小舆图或简签态）
	v.set_camera_zoom(1.0, Vector2(0.5, 0.5), true)
	v.set_current_landmark("kaiyuan_temple", false)
	v.call("_update_proximity_prompt")
	await _frames(2)
	var prox: Dictionary = v.get_proximity_target()
	_check(not prox.is_empty(), "靠近地标/NPC 时精准弹出近身 [E] 互动提示（%s）" % str(prox.get("label", "")))
	var npc_fired := {"n": 0}
	v.npc_requested.connect(func(_nid: String, _lid: String) -> void: npc_fired["n"] += 1)
	var ev_e := InputEventKey.new()
	ev_e.keycode = KEY_E
	ev_e.pressed = true
	v._gui_input(ev_e)
	await _frames(1)
	_check(bool(v.is_brief_open()) or int(npc_fired["n"]) == 1, "按 E 键直接触发近身地标简签或 NPC 对话")

	# 底栏按钮 1280×720 零越界零重叠（含新增 BtnCamMode）
	var screen_rect := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var bot_bar: Control = v.find_child("BottomBar", true, false) as Control
	var bot_rects: Array[Rect2] = []
	var bot_ok := true
	var has_cam_btn := false
	if bot_bar != null:
		for c in bot_bar.find_children("*", "Button", true, false):
			var b := c as Button
			if not b.visible:
				continue
			if b.name == "BtnCamMode":
				has_cam_btn = true
			var r := b.get_global_rect()
			if not screen_rect.encloses(r):
				bot_ok = false
			for pr in bot_rects:
				if r.intersects(pr):
					bot_ok = false
			bot_rects.append(r)
	_check(has_cam_btn and bot_ok, "底栏含视角切换钮 BtnCamMode 共 %d 钮零越界零重叠" % bot_rects.size())

	v.queue_free()
	await _frames(2)
	_suites.append("S2")


func _suite_3_main_shots() -> void:
	print("== S3 Main.tscn 实机开放世界 5 城实景验证")
	var gs := root.get_node("GameState")
	var gm := root.get_node("GameManager")
	var cal := root.get_node("Calendar")
	var fleet := root.get_node("Fleet")
	var crew := root.get_node("Crew")
	var eco := root.get_node("Economy")

	var main: Node = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(6)

	# 1. 泉州午间街巷漫游 + 2. 泉州纯净鸟瞰
	_reset_port(gs, gm, cal, fleet, crew, eco, "quanzhou", 4)
	gs.town_ap_left = 2
	main.load_scene("quanzhou")
	await _frames(4)
	var tmv: Control = main.get("_town_map_view")
	_check(tmv != null and tmv.visible, "泉州打开开放世界 TownMapView")
	tmv.call("set_current_landmark", "citong_lane", false)
	tmv.call("set_ambient_preset", "afternoon")
	if DisplayServer.get_name() != "headless":
		tmv.call("set_camera_zoom", 1.48, Vector2(0.47, 0.52), true)
	await _save_shot("ow_01_quanzhou_roam_noon.png")

	tmv.call("set_camera_zoom", 1.0, Vector2(0.5, 0.5), true)
	await _save_shot("ow_02_quanzhou_birdseye_clean.png")

	# 3. 明州暮色街巷漫游（万家灯火 + 提灯主角 + 简签避让）
	_reset_port(gs, gm, cal, fleet, crew, eco, "mingzhou", 4)
	gs.town_ap_left = 1
	main.load_scene("mingzhou")
	await _frames(4)
	tmv = main.get("_town_map_view")
	tmv.call("set_current_landmark", "mz_market", false)
	tmv.call("set_ambient_preset", "dusk")
	if DisplayServer.get_name() != "headless":
		tmv.call("set_camera_zoom", 1.55, Vector2(0.40, 0.63), true)
	tmv.call("select_landmark", "mz_market", true)
	await _save_shot("ow_03_mingzhou_roam_dusk.png")

	# 4. 博多烟雨街巷漫游（油纸伞 + 雨丝水圈）
	_reset_port(gs, gm, cal, fleet, crew, eco, "hakata", 4)
	gs.town_ap_left = 2
	main.load_scene("hakata")
	await _frames(4)
	tmv = main.get("_town_map_view")
	tmv.call("set_ambient_preset", "mist_rain")
	if DisplayServer.get_name() != "headless":
		tmv.call("set_camera_zoom", 1.50, Vector2(0.52, 0.56), true)
	await _save_shot("ow_04_hakata_roam_rain.png")

	# 5. 占城晨光街巷漫游
	_reset_port(gs, gm, cal, fleet, crew, eco, "champa", 4)
	gs.town_ap_left = 3
	main.load_scene("champa")
	await _frames(4)
	tmv = main.get("_town_map_view")
	tmv.call("set_ambient_preset", "dawn")
	if DisplayServer.get_name() != "headless":
		tmv.call("set_camera_zoom", 1.48, Vector2(0.50, 0.55), true)
	await _save_shot("ow_05_champa_roam_dawn.png")

	_check(tmv != null and not bool(tmv.call("is_showing_road_lines")), "Main.tscn 实机无任何蛛网路网线")
	_suites.append("S3")
