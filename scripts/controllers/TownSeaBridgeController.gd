extends RefCounted
## 从 Main.gd 原样搬出（lane wp-s6）：坊市双轨与 3D 出航桥接控制器。

const _TOWN_MAP_VIEW := preload("res://scripts/ui/TownMapView.gd")
const _TOWN_RT := preload("res://scripts/town/TownRuntime.gd")
const _TOWN_FLAVOR := preload("res://scripts/town/TownFlavor.gd")
const _DISTRICT_PAGE := preload("res://scripts/ui/DistrictPage.gd")
const _OPEN_SEA_ENTRY := preload("res://scripts/sea3d/OpenSeaEntry.gd")


static func _has_town_map(main: Control, port_id: String) -> bool:
	if port_id == "":
		return false
	return _TOWN_RT.has_town_map(port_id)


static func _should_auto_open_town_map(main: Control, port_id: String) -> bool:
	if GameState.is_ended() or GameState.siege_open() or main._siege_active() or main._shore_mode != "port":
		return false
	if not main._has_town_map(port_id):
		return false
	if main._town_map_return_pending and main._town_map_port == port_id:
		return true
	return _TOWN_RT.is_default_enabled()


static func _enrich_town_ctx(main: Control, port_id: String, ctx: Dictionary) -> Dictionary:
	var ap_left := int(ctx.get("tokens", 3))
	var month := int(ctx.get("month", Calendar.month))
	var day := int(ctx.get("day", Calendar.day))
	var monsoon := str(ctx.get("monsoon", "calm"))
	var slot: String = _TOWN_FLAVOR.resolve_time_slot(ap_left)
	var preset: String = _TOWN_FLAVOR.resolve_ambient_preset(port_id, month, day, monsoon, slot)
	ctx["time_slot"] = slot
	ctx["ambient_preset"] = preset
	ctx["has_districts"] = not main._DISTRICT_BOOK.districts_of(port_id).is_empty()
	ctx["open_world_roam"] = (DisplayServer.get_name() != "headless")
	return ctx


static func _open_town_map(main: Control, focus_lm: String = "", notice: String = "") -> void:
	var port_id: String = main.current_scene_id
	if not main._has_town_map(port_id):
		if main._town_map_port != "" and main._has_town_map(main._town_map_port):
			port_id = main._town_map_port
		else:
			return
	if GameState.is_ended() or GameState.siege_open() or main._siege_active():
		return
	main._close_companion_deck()
	main._close_companion_preview()
	main._close_ledger()
	main._dismiss_banner()
	main._close_chars_wire()
	main._close_vision_stage()
	if is_instance_valid(main._codex) and not bool(main._codex.get("_closing")):
		main._codex.call("close_codex")

	main._town_map_return_pending = false
	main._town_map_port = port_id
	var map_data: Dictionary = _TOWN_RT.load_map_data(port_id)
	if map_data.is_empty():
		return
	main._town_map_data_cache = map_data
	var target_lm := focus_lm
	if target_lm == "" and main._town_map_return_landmark != "":
		target_lm = main._town_map_return_landmark
	var show_back: bool = true
	var ctx: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, target_lm, notice, show_back, true))
	var resolved: Dictionary = _TOWN_RT.resolve_schedule(port_id, ctx)
	main._town_last_resolved = resolved
	var meta_labels: Dictionary = _TOWN_RT.build_meta_labels(port_id, map_data, ctx)

	if not is_instance_valid(main._town_map_view):
		var v: Control = _TOWN_MAP_VIEW.new()
		v.name = "TownMapView"
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		main.add_child(v)
		v.connect("facility_requested", main._on_town_facility_requested)
		v.connect("district_requested", main._on_town_district_requested)
		v.connect("errand_requested", main._on_town_errand_requested)
		v.connect("npc_requested", main._on_town_npc_requested)
		v.connect("special_event_requested", main._on_town_special_event_requested)
		v.connect("leave_port_requested", main._on_town_leave_port)
		v.connect("wait_day_requested", main._on_town_wait_day)
		v.connect("directory_requested", main._on_town_directory)
		v.connect("ledger_requested", main._on_town_ledger_requested)
		v.connect("companions_requested", main._on_town_companions_requested)
		v.connect("save_requested", main._on_town_save_requested)
		v.connect("codex_requested", main._on_town_codex_requested)
		v.connect("return_shore_requested", main._on_town_return_shore)
		v.connect("landmark_arrived", main._on_town_landmark_arrived)
		v.connect("leave_port_3d_requested", main._on_town_leave_port_3d)
		main._town_map_view = v

	main._town_map_view.call("setup", map_data, resolved, ctx, meta_labels)
	var init_lm := str(ctx.get("current_landmark", map_data.get("entry_landmark", "houzhu_dock")))
	GameState.town_landmark = init_lm
	main._town_map_return_landmark = init_lm
	main._town_map_view.visible = true
	main._town_map_view.move_to_front()


static func _close_town_map(main: Control, clear_return: bool = true) -> void:
	if clear_return:
		main._town_map_return_pending = false
	if is_instance_valid(main._town_map_view):
		main._town_map_view.visible = false


static func _return_to_town_map_if_pending(main: Control, port_id: String) -> bool:
	if not main._town_map_return_pending or main._town_map_port == "" or main._town_map_port != port_id:
		return false
	if GameState.is_ended() or GameState.siege_open() or main._siege_active():
		main._town_map_return_pending = false
		return false
	main.npc_mode.visible = false
	main.investigation_mode.visible = false
	main.port_mode.visible = true
	main.current_scene_id = port_id
	main._set_background_file(main._port_bg(port_id))
	main._open_town_map(main._town_map_return_landmark)
	return true


static func _on_town_landmark_arrived(main: Control, lm_id: String) -> void:
	if lm_id != "":
		GameState.town_landmark = lm_id
		main._town_map_return_landmark = lm_id
		var kind := "lane"
		for lm in main._town_map_data_cache.get("landmarks", []):
			if lm is Dictionary and str(lm.get("id", "")) == lm_id:
				kind = str(lm.get("icon_kind", "lane"))
				break
		if kind == "port":
			main._SFX.play(main, &"dist_water")
		elif kind == "temple":
			main._SFX.play(main, &"dist_bell")
		elif kind == "office" or kind == "market":
			main._SFX.play(main, &"dist_door")
		else:
			main._SFX.play(main, &"dist_air")


static func _on_town_facility_requested(main: Control, fid: String, lm_id: String) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	main._town_map_return_pending = true
	main._town_map_return_landmark = lm_id
	GameState.town_landmark = lm_id
	if is_instance_valid(main._town_map_view):
		main._town_map_view.visible = false
	var target := fid
	if port_id == "xinghua" and target in main.PROLOGUE_ONLY_FACILITIES and not ("quanzhou" in GameState.visited_ports):
		main.load_scene(target)
		return
	if target in main.REMAPPED_FACILITIES:
		target = port_id + "_" + target.trim_prefix("city_")
	main.load_scene(target)


static func _on_town_district_requested(main: Control, did: String, lm_id: String) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	main._town_map_return_pending = true
	main._town_map_return_landmark = lm_id
	GameState.town_landmark = lm_id
	if is_instance_valid(main._town_map_view):
		main._town_map_view.visible = false
	_DISTRICT_PAGE.open_district(main, port_id, did)


static func _on_town_npc_requested(main: Control, npc_id: String, lm_id: String) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	main._town_map_return_pending = true
	main._town_map_return_landmark = lm_id
	GameState.town_landmark = lm_id
	main._town_npc_pinned = _TOWN_RT.is_npc_pinned_in_schedule(main._town_last_resolved, npc_id)
	var fallback_name := npc_id
	var ch: Dictionary = GameManager.character_for_npc(npc_id)
	if not ch.is_empty() and str(ch.get("name", "")) != "":
		fallback_name = str(ch.get("name", npc_id))
	if is_instance_valid(main._town_map_view):
		main._town_map_view.visible = false
	main.port_mode.visible = false
	main._town_map_port = port_id
	main._show_npc_mode(npc_id, fallback_name)


static func _on_town_special_event_requested(main: Control, lm_id: String) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	var ctx_now: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, "", true, true))
	var res: Dictionary = _TOWN_RT.apply_special_event(port_id, lm_id, main._town_map_data_cache, ctx_now)
	var msg := str(res.get("msg", ""))
	if bool(res.get("ok", false)):
		main._SFX.play(main, &"cs_seal")
	if msg != "":
		main.log_msg(msg)
	main.update_status_panel()
	if is_instance_valid(main._town_map_view) and main._town_map_view.visible:
		var next_ctx: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, UiTheme.plain_log(msg), true, true))
		var next_resolved: Dictionary = _TOWN_RT.resolve_schedule(port_id, next_ctx)
		var next_meta: Dictionary = _TOWN_RT.build_meta_labels(port_id, main._town_map_data_cache, next_ctx)
		main._town_last_resolved = next_resolved
		main._town_map_view.call("refresh_state", next_resolved, next_ctx, next_meta)


static func _on_town_wait_day(main: Control) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	main._town_map_return_pending = true
	main._town_map_return_landmark = GameState.town_landmark
	if is_instance_valid(main._town_map_view):
		main._town_map_view.visible = false
	main.current_scene_id = port_id
	main._on_shore_wait()


static func _on_town_leave_port(main: Control) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	var note := ""
	if GameState.is_ended():
		note = "此局已终，不再出港。"
	elif not Fleet.can_sail():
		note = "水手不足，先去船屋雇人。"
	elif Fleet.supply_days() < 2:
		note = "水粮撑不过两日，先补给再启航。"
	if note != "":
		main._on_set_sail()
		if is_instance_valid(main._town_map_view) and main._town_map_view.visible:
			var ctx_warn: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, note, true, true))
			main._town_map_view.call("refresh_state", main._town_last_resolved, ctx_warn)
		return
	var owed: int = GameState.permit_topup(port_id)
	if owed > 0 and GameState.money < owed:
		main._on_set_sail()
		if is_instance_valid(main._town_map_view) and main._town_map_view.visible:
			var ctx_due: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, "补抽解 %d 钱不足，暂不能出港。" % owed, true, true))
			main._town_map_view.call("refresh_state", main._town_last_resolved, ctx_due)
		return
	main._close_town_map(true)
	main._on_set_sail()


static func _on_town_directory(main: Control) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	main._town_map_return_pending = true
	main._town_map_return_landmark = GameState.town_landmark
	if is_instance_valid(main._town_map_view):
		main._town_map_view.visible = false
	_DISTRICT_PAGE.open_index(main, port_id)


static func _on_town_return_shore(main: Control) -> void:
	main._close_town_map(true)
	if main.current_scene_id != "" and main.current_scene_id == main._town_map_port:
		main.port_mode.visible = true
		main.update_status_panel()


static func _on_tavern_toast_intel(main: Control, port_id: String) -> void:
	var res: Dictionary = _TOWN_RT.apply_tavern_toast_intel(main, port_id)
	if not bool(res.get("ok", false)):
		var msg := str(res.get("msg", ""))
		if msg != "":
			main.log_msg(msg)
	main.update_status_panel()
	main.load_scene(main.current_scene_id)


static func _town_npc_can_deep(main: Control, npc_id: String) -> bool:
	var ok: bool = _TOWN_RT.npc_can_deep(npc_id, main._town_npc_pinned)
	return ok


static func _town_npc_block_reason(main: Control, npc_id: String) -> String:
	var reason: String = _TOWN_RT.npc_block_reason(npc_id, main._town_npc_pinned)
	return reason


static func _town_npc_consume_deep(main: Control, npc_id: String) -> void:
	var pinned: bool = main._town_npc_pinned
	_TOWN_RT.npc_consume_deep(npc_id, pinned)


static func _on_npc_deep_talk(main: Control, npc_id: String, n_name: String) -> void:
	var res: Dictionary = _TOWN_RT.apply_npc_deep_talk(npc_id, n_name, main._town_npc_pinned)
	main.update_status_panel()
	main._set_npc_speech(str(res.get("speech", "")))
	if bool(res.get("ok", false)):
		main._show_npc_mode(npc_id, n_name)


static func _on_npc_gift(main: Control, npc_id: String, n_name: String) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else GameState.last_port
	var res: Dictionary = _TOWN_RT.apply_npc_gift(npc_id, n_name, port_id, main._town_npc_pinned)
	main.update_status_panel()
	main._set_npc_speech(str(res.get("speech", "")))
	if bool(res.get("ok", false)):
		main._show_npc_mode(npc_id, n_name)


static func _on_town_facility_leave_hook(main: Control) -> bool:
	var port_id: String = main._town_map_port
	return main._return_to_town_map_if_pending(port_id)


static func _on_set_sail_3d(main: Control, allow_scene_change: bool = true) -> Dictionary:
	var res: Dictionary = _OPEN_SEA_ENTRY.depart_to_open_sea(main, allow_scene_change)
	return res


static func _on_town_leave_port_3d(main: Control) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	var gate: Dictionary = _OPEN_SEA_ENTRY.check_depart_gate(main)
	if not bool(gate.get("ok", false)):
		var note := str(gate.get("short", "暂不能出港。"))
		if is_instance_valid(main._town_map_view) and main._town_map_view.visible:
			var ctx_warn: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, note, true, true))
			main._town_map_view.call("refresh_state", main._town_last_resolved, ctx_warn)
		return
	var owed: int = GameState.permit_topup(port_id)
	if owed > 0 and GameState.money < owed:
		_OPEN_SEA_ENTRY.depart_to_open_sea(main, false)
		if is_instance_valid(main._town_map_view) and main._town_map_view.visible:
			var ctx_due: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, "补抽解 %d 钱不足，暂不能出港。" % owed, true, true))
			main._town_map_view.call("refresh_state", main._town_last_resolved, ctx_due)
		return
	main._close_town_map(true)
	_OPEN_SEA_ENTRY.depart_to_open_sea(main, true)


static func _on_town_ledger_requested(main: Control) -> void:
	if is_instance_valid(main._town_map_view):
		main._town_map_view.call("close_brief")
	main._toggle_ledger()
	if is_instance_valid(main._ledger_layer) and main._ledger_layer.visible:
		main.move_child(main._ledger_layer, main.get_child_count() - 1)


static func _on_town_companions_requested(main: Control) -> void:
	if is_instance_valid(main._town_map_view):
		main._town_map_view.call("close_brief")
	main._open_companion_deck("")
	if is_instance_valid(main._companion_deck):
		main._companion_deck.move_to_front()


static func _on_town_save_requested(main: Control) -> void:
	if is_instance_valid(main._town_map_view):
		main._town_map_view.call("close_brief")
	main._show_save_dialog(false)
	if is_instance_valid(main._save_host):
		main._save_host.move_to_front()


static func _on_town_codex_requested(main: Control) -> void:
	if is_instance_valid(main._town_map_view):
		main._town_map_view.call("close_brief")
	main._open_codex("")
	if is_instance_valid(main._codex):
		main._codex.move_to_front()


static func _on_town_errand_requested(main: Control, lm_id: String, ix_id: String, opt_id: String) -> void:
	var port_id: String = main._town_map_port if main._town_map_port != "" else main.current_scene_id
	var ctx_now: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, "", true, true))
	var res: Dictionary = _TOWN_RT.apply_landmark_errand(port_id, lm_id, ix_id, opt_id, main._town_map_data_cache, ctx_now)
	var msg := str(res.get("msg", ""))
	if bool(res.get("ok", false)):
		main._SFX.play(main, &"cs_seal")
	if msg != "":
		main.log_msg(msg)
	main.update_status_panel()
	if is_instance_valid(main._town_map_view) and main._town_map_view.visible:
		var next_ctx: Dictionary = main._enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, UiTheme.plain_log(msg), true, true))
		var next_resolved: Dictionary = _TOWN_RT.resolve_schedule(port_id, next_ctx)
		var next_meta: Dictionary = _TOWN_RT.build_meta_labels(port_id, main._town_map_data_cache, next_ctx)
		main._town_last_resolved = next_resolved
		main._town_map_view.call("refresh_state", next_resolved, next_ctx, next_meta)
