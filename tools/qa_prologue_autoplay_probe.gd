extends SceneTree

const Tally := preload("res://tools/script_err_tally.gd")

var _tally: Logger
var _cases: int = 0
var _fails: Array[String] = []
var _reported := false
var _sr = null


func _init() -> void:
	_tally = Tally.new()
	OS.add_logger(_tally)
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _reported:
		_expect(false, "main flow reached report: %s" % _tally.call("abort_note"))
		_report()


func _run() -> void:
	await process_frame
	_sr = load("res://scripts/controllers/SceneRunner.gd")
	_expect(_sr != null, "SceneRunner script loads")
	if _sr == null:
		_report()
		return
	_test_plan()
	_test_timeline()
	await _test_headless_bypass()
	_report()


func _expect(ok: bool, msg: String) -> void:
	_cases += 1
	if not ok:
		_fails.append(msg)
		print("FAIL ", msg)


func _approx(a: float, b: float, eps := 0.002) -> bool:
	return absf(a - b) <= eps


func _test_plan() -> void:
	var plan: Dictionary = _sr.get_prologue_autoplay_plan()
	_expect(int(plan.get("prologue_count", 0)) == 31, "prologue_count must be 31")
	_expect(int(plan.get("autoplay_count", 0)) == 24, "autoplay_count must be 24")
	_expect(int(plan.get("manual_count", 0)) == 7, "manual_count must be 7")
	_expect(int(plan.get("required_clicks", 0)) == 7, "required_clicks must be 7")
	_expect(int(plan.get("choice_count", 0)) == 4, "choice_count must be 4")
	_expect(int(plan.get("transition_count", 0)) == 8, "transition_count must be 8")
	_expect(int(plan.get("direct_count", 0)) == 16, "direct_count must be 16")
	_expect(_sr.count_prologue_required_clicks() == 7, "count_prologue_required_clicks must be 7")
	var autos: Array = plan.get("autoplay_ids", [])
	var manual: Array = plan.get("manual_ids", [])
	var choices: Array = plan.get("choice_ids", [])
	var transitions: Array = plan.get("transition_ids", [])
	var direct: Array = plan.get("direct_ids", [])
	_expect(autos.size() == 24, "autoplay_ids size 24")
	_expect(manual.size() == 7, "manual_ids size 7")
	_expect(choices.size() == 4, "choice_ids size 4")
	_expect(transitions.size() == 8, "transition_ids size 8")
	_expect(direct.size() == 16, "direct_ids size 16")
	_expect(not "cg_title" in autos, "cg_title must stay manual")
	_expect("cg_title" in manual, "cg_title in manual list")
	_expect("cg_choice_sea" in manual, "cg_choice_sea must stay manual")
	_expect("cg_choice_land" in manual, "cg_choice_land must stay manual")
	var manual_buttons: Array = plan.get("manual_button_ids", [])
	_expect(manual_buttons == ["cg_title", "cg_choice_sea", "cg_choice_land"], "manual single-button scenes are cg_title / cg_choice_sea / cg_choice_land")
	for sid in ["cg_narrate_table_5", "cg_veteran_3a", "cg_ana_speak_3", "cg_decision"]:
		_expect(sid in manual, "%s choice scene must be manual" % sid)
		_expect(sid in choices, "%s in choice_ids" % sid)
		_expect(not sid in autos, "%s must not autoplay" % sid)
	for sid in ["cg_choice_sea", "cg_choice_land"]:
		_expect(_sr.is_scene_autoplay(sid) == false, "%s is_scene_autoplay false" % sid)
	_expect(_sr.is_scene_autoplay("cg_world_north") == true, "title sand page autoplay true")
	_expect(_sr.is_scene_autoplay("cg_narrate_table") == true, "investigation autoplay true")
	_expect(transitions == ["cg_world_west", "cg_narrate_table", "cg_veteran", "cg_veteran_6", "cg_wine_shed_5", "cg_ana_enter", "cg_servant_enter", "cg_servant_speak"], "transition scene list")
	var rows: Array = plan.get("scenes", [])
	_expect(rows.size() == 31, "scene plan rows 31")
	var seen_ids: Array[String] = []
	var auto_seen := 0
	var transition_seen := 0
	var direct_seen := 0
	for item in rows:
		var row := item as Dictionary
		var sid := str(row.get("id", ""))
		_expect(not sid in seen_ids, "duplicate prologue id %s" % sid)
		seen_ids.append(sid)
		var is_auto := bool(row.get("autoplay", false))
		_expect(is_auto == _sr.is_scene_autoplay(sid), "autoplay flag matches API for %s" % sid)
		if is_auto:
			auto_seen += 1
		var pad := float(row.get("transition_pad", 0.0))
		var base := clampf(1.8 + float(int(row.get("chars", 0))) * 0.042, 3.0, 6.8)
		_expect(_approx(float(row.get("base_hold_sec", -1.0)), base), "base hold formula for %s" % sid)
		_expect(_approx(float(row.get("hold_sec", -1.0)), base + pad), "hold formula for %s" % sid)
		if bool(row.get("transition", false)):
			transition_seen += 1
			_expect(pad > 0.0, "transition pad positive for %s" % sid)
			_expect(_approx(_sr.prologue_transition_pad(sid), pad), "transition_pad API for %s" % sid)
		if bool(row.get("direct", false)):
			direct_seen += 1
			_expect(pad == 0.0, "direct scene pad zero for %s" % sid)
	_expect(auto_seen == 24, "scene rows autoplay 24")
	_expect(transition_seen == 8, "scene rows transition 8")
	_expect(direct_seen == 16, "scene rows direct 16")
	_expect(_approx(_sr.prologue_hold_seconds("cg_world_north", 0, 0.0), 3.0), "hold min clamp")
	_expect(_approx(_sr.prologue_hold_seconds("cg_world_north", 1000, 0.0), 6.8), "hold max clamp")
	_expect(_approx(_sr.prologue_hold_seconds("cg_world_north", 31, 5.0), 5.6), "hold VO lower bound")
	_expect(_approx(_sr.prologue_transition_pad("cg_narrate_table"), 0.8), "cg_narrate_table pad 0.8")
	_expect(_approx(_sr.prologue_transition_pad("cg_veteran"), 0.5), "cg_veteran pad 0.5")


func _test_timeline() -> void:
	var short_id := "cg_world_north"
	var playing_state := {"scene_id": short_id, "vo_duration": 4.0, "vo_playing": true}
	var r: Dictionary = _sr.simulate_autoplay_step(playing_state, 3.5)
	_expect(float(r.get("base_hold_sec", 99.0)) < 3.5, "VO test scene base hold shorter than 3.5s")
	_expect(not bool(r.get("advance", true)), "no advance while VO plays past base hold")
	_expect(_reason(r) == "vo_locked" and bool(r.get("vo_locked", false)), "VO lock reason flagged")
	r = _sr.simulate_autoplay_step(playing_state, 4.0)
	_expect(not bool(r.get("advance", true)), "no advance at VO duration while still playing")
	_expect(_reason(r) == "vo_locked", "still VO locked at VO duration")
	var r_far: Dictionary = _sr.simulate_autoplay_step(playing_state, 10.0)
	_expect(not bool(r_far.get("advance", true)), "no advance even far past VO duration while still playing")
	_expect(_reason(r_far) == "vo_locked", "still VO locked far past duration while playing")
	var short_vo: Dictionary = _sr.simulate_autoplay_step({"scene_id": short_id, "vo_duration": 1.0, "vo_playing": false}, 3.0)
	_expect(not bool(short_vo.get("advance", true)) and _reason(short_vo) == "hold", "short VO still waits for base hold")
	var mid: Dictionary = r.duplicate(true)
	mid["vo_playing"] = false
	var after_half: Dictionary = _sr.simulate_autoplay_step(mid, 0.5)
	_expect(not bool(after_half.get("advance", true)), "no advance 0.5s after VO end")
	_expect(_reason(after_half) == "vo_locked", "post-VO pause keeps lock")
	var after_full: Dictionary = _sr.simulate_autoplay_step(after_half, 0.2)
	_expect(bool(after_full.get("advance", false)), "advance after VO end plus 0.6s")
	_expect(_reason(after_full) == "advance", "advance reason after VO pause")
	var base_state := {"scene_id": short_id, "vo_duration": 0.0, "vo_playing": false}
	var before_hold: Dictionary = _sr.simulate_autoplay_step(base_state, 2.99)
	_expect(not bool(before_hold.get("advance", true)), "no advance before hold elapsed")
	_expect(_reason(before_hold) == "hold", "hold reason before hold elapsed")
	var hold_val := float(before_hold.get("base_hold_sec", 0.0))
	var after_hold: Dictionary = _sr.simulate_autoplay_step(base_state, hold_val + 0.05)
	_expect(bool(after_hold.get("advance", false)), "advance after hold elapsed")
	_expect(_reason(after_hold) == "advance", "advance reason after hold")
	var manual_plan: Dictionary = _sr.get_prologue_autoplay_plan()
	for sid in manual_plan.get("manual_ids", []):
		var mr: Dictionary = _sr.simulate_autoplay_step({"scene_id": str(sid)}, 100.0)
		_expect(not bool(mr.get("advance", true)), "manual scene never auto advances: %s" % sid)
		_expect(_reason(mr) == "manual", "manual reason for %s" % sid)
	var off_state := {"scene_id": short_id, "auto_on": false}
	var off_res: Dictionary = _sr.simulate_autoplay_step(off_state, 100.0)
	_expect(not bool(off_res.get("advance", true)), "auto_on false blocks advance")
	_expect(_reason(off_res) == "paused", "auto_on false reason paused")
	var paused_res: Dictionary = _sr.simulate_autoplay_step({"scene_id": short_id, "paused": true}, 100.0)
	_expect(not bool(paused_res.get("advance", true)), "paused blocks advance")
	_expect(_reason(paused_res) == "paused", "paused reason")
	var alias_res: Dictionary = _sr.simulate_prologue_step({"scene_id": short_id}, 100.0)
	_expect(bool(alias_res.get("advance", false)), "simulate_prologue_step alias works")


func _reason(res: Dictionary) -> String:
	return str(res.get("reason", ""))


func _test_headless_bypass() -> void:
	_expect(DisplayServer.get_name() == "headless", "probe must execute in headless display")
	var cine_src = load("res://scripts/cutscene/Cinematics.gd")
	if cine_src != null:
		cine_src.set("auto_opening", false)
		cine_src.set("opening_seen", true)
	var packed = load("res://scenes/Main.tscn") as PackedScene
	_expect(packed != null, "Main.tscn loads")
	if packed == null:
		return
	var main = packed.instantiate()
	_expect(main != null and main.get_script() != null, "Main script attached")
	if main == null:
		return
	root.add_child(main)
	await process_frame
	await process_frame
	_expect(str(main.get("current_scene_id")) != "", "Main entered initial scene")
	_expect(main.get_node_or_null("PrologueAutoplay") == null, "headless mounts no autoplay controller at boot")
	var explorer = main.find_child("TitleMapExplorer", true, false)
	_expect(explorer != null, "title page mounts TitleMapExplorer")
	_expect(explorer != null and bool(explorer.call("is_exploring")), "title page keeps ExplorerHint active")
	main.call("load_scene", "cg_world_north")
	await process_frame
	_expect(str(main.get("current_scene_id")) == "cg_world_north", "title sand autoplay scene loads in headless")
	_expect(explorer != null and not (explorer as Control).visible and not bool(explorer.call("is_exploring")),
		"prologue title sand page hides ExplorerHint")
	_expect(main.get_node_or_null("PrologueAutoplay") == null, "headless mounts no autoplay controller on title")
	_expect(main.find_child("PrologueAutoplayOverlay", true, false) == null, "headless creates no autoplay overlay on title")
	var sb = main.get("start_button")
	_expect(sb is Button and (sb as Button).visible, "headless title start button stays visible")
	await process_frame
	await process_frame
	_expect(str(main.get("current_scene_id")) == "cg_world_north", "headless title autoplay scene stays put")
	main.call("load_scene", "cg_title")
	await process_frame
	_expect(explorer != null and (explorer as Control).visible and bool(explorer.call("is_exploring")),
		"returning to title restores ExplorerHint")
	main.call("load_scene", "cg_narrate_table")
	await process_frame
	_expect(str(main.get("current_scene_id")) == "cg_narrate_table", "investigation autoplay scene loads in headless")
	_expect(main.get_node_or_null("PrologueAutoplay") == null, "headless mounts no autoplay controller on investigation")
	_expect(main.find_child("PrologueAutoplayOverlay", true, false) == null, "headless creates no autoplay overlay on investigation")
	var btns = main.call("_dialogue_choice_buttons")
	_expect(btns is Array and (btns as Array).size() >= 1, "headless investigation still builds single choice button")
	if btns is Array and (btns as Array).size() > 0:
		var b0 = (btns as Array)[0]
		_expect(b0 is Button and (b0 as Button).visible and not (b0 as Button).disabled, "headless autoplay keeps single choice button visible and enabled")
	main.queue_free()
	await process_frame


func _report() -> void:
	if _reported:
		return
	_reported = true
	var verdicts: Array = _tally.call("verdicts")
	for v in verdicts:
		_expect(bool(v[0]), str(v[1]))
	print("QA_PROLOGUE_AUTOPLAY cases=%d fails=%d" % [_cases, _fails.size()])
	if not _fails.is_empty():
		print("FAIL")
		for f in _fails:
			print("  - ", f)
		quit(1)
		return
	print("PASS")
	quit(0)
